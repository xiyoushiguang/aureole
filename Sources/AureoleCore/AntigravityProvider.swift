import Foundation

/// Antigravity, Google's agent IDE, runs a language server on this Mac and writes where to reach it, with a
/// token for local callers, to ~/.gemini/antigravity/daemon/hub_<port>.json. The server's user status carries
/// each model's quota: the fraction left and when it resets. Aureole asks that local server and nothing else:
/// it never reads or uses the Google sign-in, and there is nothing to read while Antigravity is closed.
public struct AntigravityProvider: UsageProvider {
    public let id = ProviderID.antigravity
    public var daemonDir: URL
    /// The last reading, so a window keeps the length it was first seen with (see `AntigravityStatusDecoder`).
    public var previous: ProviderSnapshot?

    public init(daemonDir: URL? = nil, previous: ProviderSnapshot? = nil) {
        self.daemonDir = daemonDir ?? AntigravityHub.daemonDir
        self.previous = previous
    }

    /// Said while Antigravity is closed. Not a fault: the numbers come back when it runs.
    public static var closedNote: String { L10n.t("Antigravity is closed. Its numbers update the next time it runs.") }

    public func fetch() async throws -> ProviderSnapshot {
        guard let hub = AntigravityHub.find(in: daemonDir) else { throw ProviderError.expired(Self.closedNote) }
        var req = URLRequest(url: hub.statusURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 8
        req.httpBody = Data("{}".utf8)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        req.setValue(hub.csrfToken, forHTTPHeaderField: "X-Codeium-Csrf-Token")
        req.setValue(AureoleInfo.userAgent, forHTTPHeaderField: "User-Agent")
        let data: Data, http: HTTPURLResponse
        do {
            (data, http) = try await HTTPClient.local(req)
        } catch {
            // The file outlived its server (Antigravity quit or crashed and the process number went to another).
            throw ProviderError.expired(Self.closedNote)
        }
        switch http.statusCode {
        case 200:
            return try AntigravityStatusDecoder.decode(data, previous: previous)
        case 401, 403:
            // A server that restarted on the same port with a new token; the next hub file has it.
            throw ProviderError.expired(Self.closedNote)
        default:
            let body = String(data: data.prefix(200), encoding: .utf8) ?? ""
            throw ProviderError.http(http.statusCode, body)
        }
    }
}

/// Where the running Antigravity's language server listens, from its hub file.
public struct AntigravityHub: Equatable, Sendable {
    public let pid: Int32
    public let httpPort: Int
    public let csrfToken: String
    public let version: String?

    public var statusURL: URL {
        URL(string: "http://127.0.0.1:\(httpPort)/exa.language_server_pb.LanguageServerService/GetUserStatus")!
    }

    /// Antigravity keeps its data next to Gemini CLI's, in ~/.gemini.
    public static var root: URL { GeminiHooks.home.appendingPathComponent(".gemini/antigravity") }
    public static var daemonDir: URL { root.appendingPathComponent("daemon") }

    /// Antigravity has been installed and run on this Mac.
    public static var isInstalled: Bool {
        FileManager.default.fileExists(atPath: root.path)
            || FileManager.default.fileExists(atPath: "/Applications/Antigravity.app")
    }

    public static func parse(_ data: Data) -> AntigravityHub? {
        guard let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let port = (o["httpPort"] as? NSNumber)?.intValue, (1...65535).contains(port),
              let token = o["csrfToken"] as? String, !token.isEmpty else { return nil }
        return AntigravityHub(pid: (o["pid"] as? NSNumber)?.int32Value ?? 0, httpPort: port, csrfToken: token,
                              version: o["lsVersion"] as? String)
    }

    /// The newest hub file whose server is still running. A file left behind by a server that has gone is skipped.
    public static func find(in dir: URL, isAlive: (Int32) -> Bool = processIsAlive) -> AntigravityHub? {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey]
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys)) else { return nil }
        let hubs = files
            .filter { $0.lastPathComponent.hasPrefix("hub_") && $0.pathExtension == "json" }
            .map { ($0, (try? $0.resourceValues(forKeys: keys))?.contentModificationDate ?? .distantPast) }
            .sorted { $0.1 > $1.1 }
        for (url, _) in hubs {
            guard let data = try? Data(contentsOf: url), let hub = parse(data) else { continue }
            if hub.pid > 0, !isAlive(hub.pid) { continue }
            return hub
        }
        return nil
    }

    /// kill(pid, 0) answers "does this process exist" without touching it.
    public static func processIsAlive(_ pid: Int32) -> Bool {
        kill(pid, 0) == 0 || errno == EPERM
    }
}

/// Turns Antigravity's user status into windows: one per pool of models that share a quota (the thinking levels
/// of one model share one), the model picked by default first.
///
/// The status says how much is left and when it resets, not how long the window is. A window is taken to be a
/// week when its reset is more than a little over five hours away and five hours otherwise, and keeps the
/// length it was first given for as long as its reset time stays the same. The one case this gets wrong: a
/// first reading in the last five hours of a weekly window, which then shows as a 5-hour window until it resets.
public enum AntigravityStatusDecoder {
    public static func decode(_ data: Data, now: Date = Date(), previous: ProviderSnapshot? = nil) throws -> ProviderSnapshot {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let user = root["userStatus"] as? [String: Any] else {
            throw ProviderError.decode("Antigravity status has no userStatus")
        }
        let models = user["cascadeModelConfigData"] as? [String: Any] ?? [:]
        let configs = models["clientModelConfigs"] as? [[String: Any]] ?? []
        let groups = models["groupedModels"] as? [String: Any] ?? [:]
        let defaultModel = ((models["defaultOverrideModelConfig"] as? [String: Any])?["modelOrAlias"] as? [String: Any])?["model"] as? String

        struct Pool { var key: String; var name: String; var used: Double; var resets: Date?; var isDefault: Bool; var order: Int }
        var pools: [String: Pool] = [:]
        for (i, c) in configs.enumerated() {
            // A model the plan does not include comes with an empty quota.
            guard let quota = c["quotaInfo"] as? [String: Any] else { continue }
            let resets = DateParsing.parse(quota["resetTime"])
            let fraction = (quota["remainingFraction"] as? NSNumber)?.doubleValue
            guard fraction != nil || resets != nil else { continue }
            // Protobuf's JSON leaves zero out: a quota with a reset time and no fraction has nothing left.
            let used = min(100, max(0, (1 - (fraction ?? 0)) * 100))
            let modelId = c["modelId"] as? String ?? ""
            let label = c["label"] as? String ?? modelId
            let group = groups.keys.filter { !modelId.isEmpty && modelId.hasPrefix($0) }.max { $0.count < $1.count }
            let key = group ?? (modelId.isEmpty ? label : modelId)
            let name = group.flatMap { (groups[$0] as? [String: Any])?["displayName"] as? String } ?? baseName(label)
            let model = (c["modelOrAlias"] as? [String: Any])?["model"] as? String
            let isDefault = defaultModel != nil && model == defaultModel
            if var p = pools[key] {
                // The pool's models should agree; if they do not, the emptiest one is what limits the next request.
                p.used = max(p.used, used)
                p.resets = p.resets ?? resets
                p.isDefault = p.isDefault || isDefault
                pools[key] = p
            } else {
                pools[key] = Pool(key: key, name: name, used: used, resets: resets, isDefault: isDefault, order: i)
            }
        }
        guard !pools.isEmpty else {
            throw ProviderError.decode("no model quotas in Antigravity status (\(configs.count) models)")
        }
        let ordered = pools.values.sorted { ($0.isDefault ? 0 : 1, $0.order) < ($1.isDefault ? 0 : 1, $1.order) }
        var windows: [UsageWindow] = []
        for (n, p) in ordered.enumerated() {
            let length = windowLength(key: p.key, resets: p.resets, now: now, previous: previous)
            let main = n == 0
            let kind: WindowKind, label: String
            switch length {
            case fiveHours?:
                (kind, label) = main ? (.fiveHour, "5h") : (.other, p.name + " 5h")
            case week?:
                (kind, label) = main ? (.sevenDay, "Week") : (.other, p.name + " wk")
            default:
                (kind, label) = (.other, p.name)
            }
            windows.append(UsageWindow(key: p.key, label: label, kind: kind, usedPercent: p.used, resetsAt: p.resets, duration: length))
        }
        return ProviderSnapshot(provider: .antigravity, windows: windows, fetchedAt: now, planLabel: planName(user))
    }

    static let fiveHours: TimeInterval = 5 * 3600
    static let week: TimeInterval = 7 * 86400

    static func windowLength(key: String, resets: Date?, now: Date, previous: ProviderSnapshot?) -> TimeInterval? {
        guard let resets else { return nil }
        // The same window as last time keeps the length it was given then.
        if let p = previous?.windows.first(where: { $0.key == key }), let r = p.resetsAt, abs(r.timeIntervalSince(resets)) < 120 {
            return p.duration
        }
        let ahead = resets.timeIntervalSince(now)
        if ahead > fiveHours + 15 * 60 { return ahead <= week + 3600 ? week : nil }
        return ahead > 0 ? fiveHours : nil
    }

    /// "Gemini 4 Carbon (High)" → "Gemini 4 Carbon".
    static func baseName(_ label: String) -> String {
        guard label.hasSuffix(")"), let open = label.lastIndex(of: "(") else { return label }
        let base = label[..<open].trimmingCharacters(in: .whitespaces)
        return base.isEmpty ? label : base
    }

    /// "Antigravity Starter Quota" → "Starter".
    static func planName(_ user: [String: Any]) -> String? {
        guard var name = (user["userTier"] as? [String: Any])?["name"] as? String else { return nil }
        if name.hasPrefix("Antigravity ") { name.removeFirst("Antigravity ".count) }
        if name.hasSuffix(" Quota") { name.removeLast(" Quota".count) }
        name = name.trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }
}
