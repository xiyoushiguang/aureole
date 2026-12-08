import SwiftUI
import AureoleCore

/// Which window rides the horizon, with its history and forecast, and what goes in the top-right corner.
struct HorizonInputs {
    let main: ProviderID
    let window: UsageWindow?
    let prediction: Prediction?
    let samples: [Sample]
    /// The other provider, shown as a number in the top-right corner.
    let side: ProviderID?
    /// Any further providers (Antigravity, beside Claude and Codex), one line each under it.
    let others: [ProviderID]

    @MainActor
    init(store: UsageStore, settings: SettingsStore) {
        let enabled = ProviderID.allCases.filter { settings.isEnabled($0) }
        // Claude rides the horizon unless it is off or has nothing to show while Codex does.
        let main = enabled.first { store.snapshots[$0]?.primary != nil } ?? enabled.first ?? .claude
        self.main = main
        window = store.snapshots[main]?.primary
        // A forecast drawn from a number that could not be refreshed would still look like a promise: none is made.
        prediction = store.stale.contains(main) ? nil : store.predictions[main]
        samples = window.map { store.history.samples(provider: main, key: $0.key) } ?? []
        let side = enabled.first { $0 != main }
        self.side = side
        others = enabled.filter { $0 != main && $0 != side }
    }
}

enum HorizonColor {
    static let claudeBright = Color(hex: 0xEE8E6C)
    static let codexBright = Color(hex: 0x93ACFF)
    static let label = Color.white.opacity(0.62)

    /// A provider's colour for a large number on the dark panel.
    static func bright(_ p: ProviderID) -> Color {
        switch p {
        case .claude: return claudeBright
        case .codex: return codexBright
        default: return Theme.accent(p)
        }
    }
    /// The planet's night side, which the task lanes sit on.
    static let ground = Color(hex: 0x03040A)
    static let nowLine = Color.white.opacity(0.55)

    /// One colour per session in the "who used it" bands, largest share first; kept clear of Claude's orange,
    /// Codex's blue, the white of "done" and the amber that means "waiting".
    static let bandPalette: [Color] = [Color(hex: 0x5CD6E0), Color(hex: 0xB98AFF), Color(hex: 0xFF7FB0), Color(hex: 0xB5E86A)]

    /// The colour of a session's band, or nil when it has none of its own (not among the largest few).
    static func band(_ key: String, in attribution: QuotaAttribution?) -> Color? {
        if key == QuotaAttribution.other { return .white.opacity(0.28) }
        if key == HorizonBand.earlier { return .white.opacity(0.10) }
        guard let i = attribution?.order.firstIndex(of: key), i < bandPalette.count else { return nil }
        return bandPalette[i]
    }

    static func dot(_ lane: HorizonLane) -> Color {
        switch lane.role {
        case .waiting: return Theme.amber
        case .done: return Theme.done
        case .working:
            switch lane.session.provider {
            case .claude: return claudeBright
            case .codex: return codexBright
            case .task: return Theme.task
            case .gemini, .antigravity: return Theme.gemini
            case .opencode: return Theme.opencode
            }
        case .idle: return .white.opacity(0.45)
        case .background: return .white.opacity(0.3)
        }
    }
}

/// The sky says how the quota on the horizon is doing before any number is read: deep blue while there is
/// plenty, dusk when it will run short, embers when it is nearly gone, grey when the numbers are old.
enum SkyMood: Equatable {
    case calm, dusk, ember, stale

    /// `AUREOLE_SKY=flat` paints the plain night instead, to compare the two.
    static let enabled = ProcessInfo.processInfo.environment["AUREOLE_SKY"] != "flat"

    init(window: UsageWindow?, stale: Bool, runsDry: Bool) {
        guard let w = window, !stale else { self = .stale; return }
        if w.usedPercent >= 95 { self = .ember }
        else if w.usedPercent >= 80 || runsDry { self = .dusk }
        else { self = .calm }
    }

    var palette: SkyPalette {
        switch self {
        case .calm: return SkyPalette(low: 0x0B2150, bloom: 0xFFD9A8, limb: 0x6FA8FF, day: 0x16305F, starlight: 1)
        case .dusk: return SkyPalette(low: 0x33173A, bloom: 0xFFAE5C, limb: 0xFF9E6A, day: 0x3B2038, starlight: 1)
        case .ember: return SkyPalette(low: 0x46100F, bloom: 0xFF6A48, limb: 0xFF5C44, day: 0x451714, starlight: 1)
        case .stale: return SkyPalette(low: 0x16181D, bloom: 0x8F96A3, limb: 0x7C828E, day: 0x1B1D22, starlight: 0.45)
        }
    }
}

/// A colour kept as numbers, so two can be blended.
struct RGB: Equatable {
    var r, g, b: Double
    init(r: Double, g: Double, b: Double) { (self.r, self.g, self.b) = (r, g, b) }
    init(hex: UInt32) { self.init(r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255) }
    var color: Color { Color(red: r, green: g, blue: b) }
    static func mix(_ a: RGB, _ b: RGB, _ k: Double) -> RGB {
        RGB(r: a.r + (b.r - a.r) * k, g: a.g + (b.g - a.g) * k, b: a.b + (b.b - a.b) * k)
    }
    static let zero = RGB(r: 0, g: 0, b: 0)
    static func + (a: RGB, b: RGB) -> RGB { RGB(r: a.r + b.r, g: a.g + b.g, b: a.b + b.b) }
    static func - (a: RGB, b: RGB) -> RGB { RGB(r: a.r - b.r, g: a.g - b.g, b: a.b - b.b) }
    func scaled(by k: Double) -> RGB { RGB(r: r * k, g: g * k, b: b * k) }
    var squared: Double { r * r + g * g + b * b }
}

/// The colours of one sky.
struct SkyPalette: Equatable {
    /// The sky just above the horizon; it fades up into the panel's black.
    var low: RGB
    /// Light spreading from the sun.
    var bloom: RGB
    /// Air on the planet's edge.
    var limb: RGB
    /// The planet's surface where the sun's light falls.
    var day: RGB
    var starlight: Double

    init(low: UInt32, bloom: UInt32, limb: UInt32, day: UInt32, starlight: Double) {
        (self.low, self.bloom, self.limb, self.day, self.starlight) = (RGB(hex: low), RGB(hex: bloom), RGB(hex: limb), RGB(hex: day), starlight)
    }

    init(low: RGB, bloom: RGB, limb: RGB, day: RGB, starlight: Double) {
        (self.low, self.bloom, self.limb, self.day, self.starlight) = (low, bloom, limb, day, starlight)
    }

    /// Part of the way from one sky to another.
    static func mix(_ a: SkyPalette, _ b: SkyPalette, _ k: Double) -> SkyPalette {
        var p = a
        p.low = .mix(a.low, b.low, k); p.bloom = .mix(a.bloom, b.bloom, k)
        p.limb = .mix(a.limb, b.limb, k); p.day = .mix(a.day, b.day, k)
        p.starlight = a.starlight + (b.starlight - a.starlight) * k
        return p
    }
}

/// So SwiftUI can ease one sky into the next when the mood changes.
extension SkyPalette: VectorArithmetic {
    static var zero: SkyPalette { SkyPalette(low: .zero, bloom: .zero, limb: .zero, day: .zero, starlight: 0) }
    static func + (a: SkyPalette, b: SkyPalette) -> SkyPalette {
        SkyPalette(low: a.low + b.low, bloom: a.bloom + b.bloom, limb: a.limb + b.limb, day: a.day + b.day, starlight: a.starlight + b.starlight)
    }
    static func - (a: SkyPalette, b: SkyPalette) -> SkyPalette {
        SkyPalette(low: a.low - b.low, bloom: a.bloom - b.bloom, limb: a.limb - b.limb, day: a.day - b.day, starlight: a.starlight - b.starlight)
    }
    mutating func scale(by k: Double) {
        self = SkyPalette(low: low.scaled(by: k), bloom: bloom.scaled(by: k), limb: limb.scaled(by: k), day: day.scaled(by: k), starlight: starlight * k)
    }
    var magnitudeSquared: Double { low.squared + bloom.squared + limb.squared + day.squared + starlight * starlight }
}

/// One instant of the sky in motion. `--film` draws the panel frame by frame with these; the live panel has none
/// and its sky is at rest.
struct SkyFilm: Equatable {
    /// Seconds. Drives the stars' twinkle, the breathing of the planet's edge, the light that slides along it,
    /// the breathing of the lit stretch and the forecast's dashes.
    var t: Double = 0
    /// 1 while the numbers are live; towards 0 the sky stops moving (old numbers).
    var live: Double = 1
    /// A cross-fade between two moods, in place of the mood the numbers give.
    var palette: SkyPalette?
    /// A finished task's meteor, 0…1 along its fall.
    var meteor: Double?
    /// The star it leaves behind, 0…1 as it lights.
    var newStar: Double = 0
    /// The moment the panel shows, held still for the length of the film.
    var now: Date?
    /// 0 holds the slow breathing still (the planet's edge, the sun's light, the lit stretch) and leaves the rest
    /// moving. A GIF stores every pixel that changes: breathing changes most of the sky on every frame.
    var breath: Double = 1
}

private struct SkyFilmKey: EnvironmentKey { static let defaultValue: SkyFilm? = nil }
extension EnvironmentValues {
    var skyFilm: SkyFilm? {
        get { self[SkyFilmKey.self] }
        set { self[SkyFilmKey.self] = newValue }
    }
}

/// The planet under the lanes: night, with the sun's light pooling under "now".
struct GroundBackdrop: View, Animatable {
    let scene: HorizonScene
    /// Panel points per canvas unit.
    let scale: CGFloat
    /// False paints the plain night.
    let lit: Bool
    /// Eased from one mood to the next, in step with the sky above.
    var sky: SkyPalette

    var animatableData: SkyPalette {
        get { sky }
        set { sky = newValue }
    }

    var body: some View {
        Canvas { ctx, size in
            let all = Path(CGRect(origin: .zero, size: size))
            ctx.fill(all, with: .color(HorizonColor.ground))
            guard lit else { return }
            // The same light the arc's canvas paints on the planet, from the same sun: this view begins one
            // point above that canvas's bottom edge.
            ctx.translateBy(x: 0, y: 1 - scene.layout.height * scale)
            ctx.scaleBy(x: scale, y: scale)
            ctx.fill(Path(CGRect(x: 0, y: 0, width: scene.layout.width, height: scene.layout.height + size.height / scale)),
                     with: Self.light(sky, from: scene.sun))
        }
    }

    /// In the arc canvas's units.
    static func light(_ sky: SkyPalette, from sun: CGPoint) -> GraphicsContext.Shading {
        .radialGradient(Gradient(stops: [
            .init(color: sky.day.color.opacity(0.95), location: 0),
            .init(color: sky.day.color.opacity(0.50), location: 0.4),
            .init(color: sky.day.color.opacity(0), location: 1)]), center: sun, startRadius: 0, endRadius: 420)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

// MARK: - The panel

/// One layer: the horizon tells how the quota is going; under it, every session has a lane on the same
/// time axis — its past on the left of "now", its light on the "now" line, and what it is doing on the right.
struct HorizonPanel: View {
    @ObservedObject var store: UsageStore
    @ObservedObject var sessions: SessionStore
    @ObservedObject var ledger: LedgerStore
    @ObservedObject var settings: SettingsStore
    let width: CGFloat
    /// Room left for the lanes before they scroll.
    let lanesMaxHeight: CGFloat
    let pinned: Bool
    weak var actions: AppActions?
    @State private var lanesHeight: CGFloat = 0
    /// The session whose details card is showing: set by hovering its lane, kept while the card is hovered.
    /// `open Aureole.app --args -debugFocusLane <session id>` starts with one card up, for screenshots.
    @State private var focus: String? = UserDefaults.standard.string(forKey: "debugFocusLane")
    @State private var hoveredLane: String?
    @State private var hoveringCard = false
    @Environment(\.skyFilm) private var film

    static let laneHeight: CGFloat = 52

    var body: some View {
        // Every few seconds, so the time axis creeps along instead of jumping.
        TimelineView(.periodic(from: .now, by: 5)) { ctx in
            content(now: film?.now ?? ctx.date)
        }
        .frame(width: width)
    }

    @ViewBuilder
    private func content(now: Date) -> some View {
        let inputs = HorizonInputs(store: store, settings: settings)
        let board = settings.sessionsEnabled ? sessions.board : SessionBoard()
        let weights = attributionWeights(inputs, now: now)
        let scene = HorizonScene(layout: .band, now: now, window: inputs.window, samples: inputs.samples,
                                 prediction: inputs.prediction, sessions: board, weights: weights)
        let s = width / scene.layout.width
        let mood = SkyMood.enabled
            ? SkyMood(window: inputs.window, stale: store.stale.contains(inputs.main), runsDry: scene.dryFrom != nil || inputs.prediction?.exhaustsBeforeReset == true) : nil
        let sky = mood.map { film?.palette ?? $0.palette }
        let ambient = settings.ambientMotion && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        // The sky moves while the numbers are live; with old numbers it stands still.
        let moving = (ambient || SkyMotionView.pose != nil) && film == nil && mood != nil && mood != .stale
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                HorizonArc(inputs: inputs, now: now, board: board, weights: weights, used: inputs.window?.usedPercent ?? 0,
                           ambient: ambient, sky: sky, film: film, moving: moving, skyShown: sky ?? .zero, motion: moving ? 1 : 0)
                    // A change of mood takes its time, and the number sliding with it keeps the same pace.
                    .animation(.easeInOut(duration: SkyMotion.fade), value: SkyState(sky: sky, moving: moving))
                    .animation(.easeInOut(duration: 0.9), value: inputs.window?.usedPercent)
                HStack(alignment: .top, spacing: 16) {
                    // The waiting capsule sits under the conclusion, in the sky left of "now", which is otherwise empty.
                    VStack(alignment: .leading, spacing: 12) {
                        HorizonHeadlineView(inputs: inputs, store: store, windowCost: windowCost(inputs, now: now))
                        if !board.waiting.isEmpty {
                            WaitingCapsule(waiting: board.waiting, name: sessions.name(of:), actions: actions)
                        }
                    }
                    Spacer(minLength: 0)
                    SideNumber(inputs: inputs, store: store).fixedSize().padding(.top, 2)
                }
                .padding(.horizontal, 28).padding(.top, 8)
            }
            .frame(width: width, height: scene.layout.height * s)
            // Who used it sits on the planet's dark side, under the bands it explains and above the lanes.
            .overlay(alignment: .bottomLeading) {
                if let a = scene.attribution {
                    AttributionLegend(attribution: a, name: legendName)
                        .padding(.leading, 28).padding(.bottom, 6)
                }
            }

            lanes(scene, scale: s)
            footer
        }
        .background(alignment: .bottom) {
            // The planet's night side carries on under the lanes and the footer.
            GroundBackdrop(scene: scene, scale: s, lit: sky != nil, sky: sky ?? .zero).padding(.top, scene.layout.height * s - 1)
                .animation(.easeInOut(duration: SkyMotion.fade), value: sky)
        }
        .overlay(alignment: .topTrailing) {
            if let id = focus, let lane = scene.lanes.first(where: { $0.id == id }) {
                SessionCard(session: lane.session, name: sessions.name(of: lane.session), context: sessions.context[id],
                            fraction: sessions.contextFraction(id),
                            spend: LaneSpend(lane: lane, scene: scene, total: ledger.total(session: id)),
                            approval: sessions.approvals[id],
                            decide: { r, d in sessions.decide(r, d) },
                            sendAnswers: { r, a in sessions.answer(r, a) },
                            muted: sessions.isMuted(lane.session),
                            toggleMute: { sessions.setMuted(lane.session, !sessions.isMuted(lane.session)) },
                            actions: actions)
                    .id(id)
                    .frame(width: 318)
                    .onHover { inside in
                        hoveringCard = inside
                        if !inside { scheduleBlur() }
                    }
                    .padding(.trailing, 28).padding(.top, 84 * s)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: focus)
    }

    /// What each session of the main provider spent per minute since the window began; nil until the ledger has read.
    private func attributionWeights(_ inputs: HorizonInputs, now: Date) -> [Int: [String: Double]]? {
        guard ledger.ready, let w = inputs.window else { return nil }
        let from = w.resetsAt.flatMap { r in w.duration.map { r.addingTimeInterval(-$0) } } ?? now.addingTimeInterval(-6 * 3600)
        let weights = ledger.ledger.weights(provider: inputs.main, from: from)
        return weights.isEmpty ? nil : weights
    }

    /// The window so far at API prices.
    private func windowCost(_ inputs: HorizonInputs, now: Date) -> Double? {
        guard ledger.ready, let w = inputs.window, let r = w.resetsAt, let d = w.duration else { return nil }
        return ledger.cost(inputs.main, since: r.addingTimeInterval(-d))
    }

    private func legendName(_ id: String) -> String {
        if let s = sessions.sessions.first(where: { $0.sessionId == id }) { return sessions.name(of: s) }
        return ledger.name(of: id) ?? String(id.prefix(8))
    }

    private func laneHover(_ id: String, _ inside: Bool) {
        if inside {
            hoveredLane = id
            focus = id
        } else {
            if hoveredLane == id { hoveredLane = nil }
            scheduleBlur()
        }
    }

    /// Leaves the card up long enough to move the pointer onto it.
    private func scheduleBlur() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            if hoveredLane == nil && !hoveringCard { focus = nil }
        }
    }

    @ViewBuilder
    private func lanes(_ scene: HorizonScene, scale s: CGFloat) -> some View {
        if scene.lanes.isEmpty {
            ZStack(alignment: .leading) {
                LaneBackdrop(scene: scene, lane: nil, scale: s)
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.t(settings.sessionsEnabled ? "No agent sessions right now." : "Session tracking is off."))
                        .font(.system(size: 12)).foregroundStyle(HorizonColor.label)
                    if settings.sessionsEnabled, sessions.hookStatus == .notInstalled {
                        Text(L10n.t("Install the Claude Code hooks in Settings → Sessions to see them here."))
                            .font(.system(size: 11)).foregroundStyle(Theme.amber)
                    }
                }
                .padding(.leading, scene.layout.x(angle: scene.nowAngle) * s + 24)
            }
            .frame(height: Self.laneHeight)
        } else {
            ScrollView(.vertical, showsIndicators: lanesHeight > lanesMaxHeight) {
                VStack(spacing: 0) {
                    ForEach(scene.lanes) { lane in
                        LaneRow(scene: scene, lane: lane, scale: s, name: sessions.name(of: lane.session),
                                context: sessions.context[lane.id], fraction: sessions.contextFraction(lane.id),
                                spend: LaneSpend(lane: lane, scene: scene, total: ledger.total(session: lane.id)),
                                approvable: sessions.approvals[lane.id] != nil, actions: actions, onHover: { laneHover(lane.id, $0) })
                            .frame(height: Self.laneHeight)
                            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
                    }
                }
                // A session that starts waiting slides up to the top instead of jumping there.
                .animation(.spring(response: 0.45, dampingFraction: 0.86), value: scene.lanes.map { "\($0.id)|\($0.role)" })
                .background(GeometryReader { g in Color.clear.preference(key: LanesHeightKey.self, value: g.size.height) })
            }
            .frame(height: min(max(lanesHeight, Self.laneHeight), lanesMaxHeight))
            .onPreferenceChange(LanesHeightKey.self) { lanesHeight = $0 }
        }
    }

    private var footer: some View {
        HStack(spacing: 14) {
            Button(L10n.t("Refresh")) { actions?.refreshNow() }
            Button(L10n.t("Settings…")) { actions?.openSettings() }
            Button(L10n.t("Quit")) { actions?.quit() }
            UpdateLink()
            Spacer()
            key(.claude, L10n.t("Claude working"))
            key(.codex, L10n.t("Codex working"))
            // Other agents get a key only while one of their sessions is on the panel.
            ForEach([ProviderID.gemini, .opencode].filter { p in sessions.board.all.contains { $0.provider == p } }, id: \.self) { p in
                key(p, L10n.f("%@ working", p.displayName))
            }
            key(Theme.amber, L10n.t("Waiting on you"))
            key(Theme.done, L10n.t("Done"))
            HStack(spacing: 6) {
                Circle().stroke(Color.white.opacity(0.8), lineWidth: 2).frame(width: 9, height: 9)
                Text(L10n.t("Small ring = context used"))
            }
            .help(L10n.t("Context %% is an estimate (200k or 1M window)."))
            Button(L10n.t(pinned ? "Unpin" : "Pin")) { actions?.togglePinned() }
                .foregroundStyle(Color.white.opacity(0.78))
        }
        .buttonStyle(.plain)
        .font(.system(size: 10.5, weight: .medium))
        .foregroundStyle(HorizonColor.label)
        .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 14)
    }

    private func key(_ c: Color, _ text: String) -> some View {
        HStack(spacing: 6) {
            Capsule().fill(c).frame(width: 14, height: 6)
            Text(text)
        }
    }

    private func key(_ p: ProviderID, _ text: String) -> some View {
        HStack(spacing: 6) {
            if let stops = Theme.stops(p) {
                Capsule().fill(LinearGradient(colors: stops, startPoint: .leading, endPoint: .trailing)).frame(width: 14, height: 6)
            } else {
                Capsule().fill(Theme.accent(p)).frame(width: 14, height: 6)
            }
            Text(text)
        }
    }
}

private struct LanesHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

// MARK: - Arc

/// The arc's layers, stacked. Animatable on the usage number, so a new reading slides the curve, the
/// current point and the forecast up to their new place instead of jumping.
struct HorizonArc: View, Animatable {
    let inputs: HorizonInputs
    let now: Date
    let board: SessionBoard
    var weights: [Int: [String: Double]]?
    var used: Double
    /// Breathing glow and flowing forecast on; off for Reduce Motion or by choice.
    var ambient = true
    /// The colours the sky and the planet take from the quota; nil paints the plain night.
    var sky: SkyPalette?
    /// The instant of a film being drawn; nil on the live panel.
    var film: SkyFilm?
    /// Whether the sky's own motion runs: twinkling stars, the breathing edge, the sliding light, meteors.
    var moving = false
    /// The sky as drawn right now: part-way from the last mood to `sky` just after the mood changed.
    var skyShown: SkyPalette = .zero
    /// 1 while the sky moves, 0 at rest, eased between the two so the still sky and the moving one meet without a jump.
    var motion: Double = 0

    var animatableData: AnimatablePair<Double, AnimatablePair<SkyPalette, Double>> {
        get { AnimatablePair(used, AnimatablePair(skyShown, motion)) }
        set { used = newValue.first; skyShown = newValue.second.first; motion = newValue.second.second }
    }

    var body: some View {
        let scene = HorizonScene(layout: .band, now: now, window: window(used), samples: inputs.samples,
                                 prediction: inputs.prediction, sessions: board, weights: weights)
        // A film brings its own colours for every frame.
        let look = sky.map { film == nil ? skyShown : $0 }
        ZStack {
            HorizonCanvas(scene: scene, layer: .sky, sky: look, film: film, motion: film == nil ? motion : 0)
            // What moves in the sky is on Core Animation layers above the still picture.
            if film == nil, let sky {
                SkyMotion(scene: scene, sky: sky, moving: moving,
                          done: Dictionary(board.done.map { ($0.sessionId, $0.stateSince) }, uniquingKeysWith: { a, _ in a }))
                    .allowsHitTesting(false)
            }
            // The lit stretch breathes slowly: usage is being spent. The blurred glow is rendered once into a
            // bitmap and only that bitmap's opacity animates; animating the Canvas itself redrew the blur every
            // frame (a quarter of a CPU core while the panel was open).
            GeometryReader { geo in
                let k = geo.size.width / scene.layout.width
                let box = glowBox(scene)
                if let image = glowImage(scene, size: geo.size, crop: box) {
                    Group {
                        if ambient { BreathingImage(image: image) } else { Image(nsImage: image).resizable() }
                    }
                    // In a film, the same breath `BreathingImage` takes: 0.55 to 1 and back in 4.4 seconds.
                    .opacity(film.map { 1 - $0.breath * (0.225 + 0.225 * cos(2 * .pi * $0.t / 4.4)) } ?? 1)
                    .frame(width: box.width * k, height: box.height * k)
                    .position(x: box.midX * k, y: box.midY * k)
                }
            }
            HorizonCanvas(scene: scene, layer: .main, sky: look, film: film)
            if !ambient, let (from, to) = scene.forecast {
                // Still: the same dashes, not moving.
                GeometryReader { geo in
                    let k = geo.size.width / scene.layout.width
                    Path { p in p.move(to: CGPoint(x: from.x * k, y: from.y * k)); p.addLine(to: CGPoint(x: to.x * k, y: to.y * k)) }
                        // In a film the dashes move as `FlowingDashes` moves them: two dash lengths in 1.25 seconds.
                        .stroke(Theme.amber, style: StrokeStyle(lineWidth: 2 * k, dash: [5 * k, 5 * k], dashPhase: -(film?.t ?? 0) * 8 * k))
                }
            }
            // The forecast flows toward where it ends, a trend rather than a fixed line.
            if ambient, let (from, to) = scene.forecast {
                GeometryReader { geo in
                    let k = geo.size.width / scene.layout.width
                    FlowingDashes(points: [CGPoint(x: from.x * k, y: from.y * k), CGPoint(x: to.x * k, y: to.y * k)],
                                  color: NSColor(Theme.amber), lineWidth: 2 * k, dash: 5 * k)
                }
                .allowsHitTesting(false)
            }
        }
    }

    /// Where the glow is, in canvas units: the lit stretch and the sun, plus room for the blur.
    private func glowBox(_ scene: HorizonScene) -> CGRect {
        let L = scene.layout
        let pts = L.arc(from: scene.litFrom, to: scene.nowAngle, r: L.horizon, step: 1) + [scene.sun]
        let xs = pts.map(\.x), ys = pts.map(\.y)
        let margin: CGFloat = 70    // half the 40-wide stroke plus three times the 16-point blur
        return CGRect(x: xs.min()! - margin, y: ys.min()! - margin,
                      width: xs.max()! - xs.min()! + 2 * margin, height: ys.max()! - ys.min()! + 2 * margin)
            .intersection(CGRect(x: 0, y: 0, width: L.width, height: L.height))
    }

    /// The glow layer rendered once into a bitmap, cropped to `crop` (canvas units).
    @MainActor
    private func glowImage(_ scene: HorizonScene, size: CGSize, crop: CGRect) -> NSImage? {
        guard size.width > 0, !crop.isEmpty else { return nil }
        let k = size.width / scene.layout.width
        let r = ImageRenderer(content: HorizonCanvas(scene: scene, layer: .glow).frame(width: size.width, height: size.height))
        let scale = NSScreen.main?.backingScaleFactor ?? 2
        r.scale = scale
        guard let full = r.cgImage,
              let part = full.cropping(to: CGRect(x: crop.minX * k * scale, y: crop.minY * k * scale,
                                                  width: crop.width * k * scale, height: crop.height * k * scale)) else { return nil }
        return NSImage(cgImage: part, size: NSSize(width: crop.width * k, height: crop.height * k))
    }

    /// The window with `used` in place of its percentage, mid-animation.
    private func window(_ used: Double) -> UsageWindow? {
        guard let w = inputs.window else { return nil }
        return UsageWindow(key: w.key, label: w.label, kind: w.kind, usedPercent: used, resetsAt: w.resetsAt, duration: w.duration)
    }
}

/// Paints the quota on the horizon: lit stretch, usage curve, forecast, steady pace, reset, and "now".
/// Drawn as separate layers so the parts that move (the breathing glow; the flowing forecast is a Core
/// Animation layer of its own) never force the whole picture, with its blur, to be redrawn.
struct HorizonCanvas: View {
    /// `breath` and `glint` are the parts of the sky that Core Animation moves (see `SkyMotion`).
    enum Layer { case sky, breath, glint, glow, main }
    let scene: HorizonScene
    var layer: Layer = .main
    var sky: SkyPalette?
    var film: SkyFilm?
    /// How much of the moving sky is handed to `SkyMotion`'s layers, 0…1: this picture then leaves out the
    /// twinkling stars and the part of the edge's light that breathes.
    var motion: Double = 0

    var body: some View {
        Canvas { ctx, size in
            let L = scene.layout
            ctx.scaleBy(x: size.width / L.width, y: size.width / L.width)
            switch layer {
            case .sky: drawSky(&ctx, L)
            case .breath: drawBreath(&ctx, L)
            case .glint: drawGlint(&ctx, L)
            case .glow: drawGlow(&ctx, L)
            case .main: draw(&ctx, L)
            }
        }
    }

    /// How far the planet's edge and the sun's light dim at the bottom of a breath.
    static let edgeSwing = 0.28, bloomSwing = 0.14

    /// Light spreading from the sun on the horizon.
    private func paintBloom(_ ctx: inout GraphicsContext, _ L: HorizonLayout, _ sky: SkyPalette, share: Double) {
        let bloom = sky.bloom.color
        ctx.fill(Path(CGRect(x: 0, y: 0, width: L.width, height: L.height)), with: .radialGradient(Gradient(stops: [
            .init(color: bloom.opacity(0.30 * share), location: 0),
            .init(color: bloom.opacity(0.11 * share), location: 0.34),
            .init(color: bloom.opacity(0), location: 1)]), center: scene.sun, startRadius: 0, endRadius: 470))
    }

    /// The aureole: air on the planet's edge, bright by the sun and thinning into the night.
    private func paintAir(_ ctx: inout GraphicsContext, _ L: HorizonLayout, _ sky: SkyPalette, share: Double) {
        let all = Path(CGRect(x: 0, y: 0, width: L.width, height: L.height))
        let limb = sky.limb.color
        ctx.drawLayer { air in
            air.fill(all, with: .radialGradient(Gradient(stops: [
                .init(color: limb.opacity(0.62 * share), location: 0),
                .init(color: limb.opacity(0.20 * share), location: 0.28),
                .init(color: limb.opacity(0), location: 1)]), center: L.center, startRadius: L.horizon, endRadius: L.horizon + 58))
            air.blendMode = .destinationIn
            air.fill(all, with: .radialGradient(Gradient(colors: [.black, .black.opacity(0.30)]), center: scene.sun, startRadius: 80, endRadius: 640))
        }
    }

    /// Black at the top, where the panel grows out of the hardware notch.
    private func fadeTop(_ ctx: inout GraphicsContext, _ L: HorizonLayout) {
        ctx.blendMode = .destinationIn
        ctx.fill(Path(CGRect(x: 0, y: 0, width: L.width, height: L.height)), with: .linearGradient(Gradient(stops: [
            .init(color: .black.opacity(0), location: 0),
            .init(color: .black.opacity(0.5), location: 0.3),
            .init(color: .black, location: 0.62)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: L.height)))
    }

    /// The light that comes and goes with each breath; `SkyMotion` fades it in and out over the still sky.
    private func drawBreath(_ ctx: inout GraphicsContext, _ L: HorizonLayout) {
        guard let sky else { return }
        ctx.drawLayer { layer in
            paintBloom(&layer, L, sky, share: Self.bloomSwing)
            paintAir(&layer, L, sky, share: Self.edgeSwing)
            fadeTop(&layer, L)
        }
    }

    /// The light that slides along the edge, drawn at the top of the arc; `SkyMotion` turns it about the planet's centre.
    private func drawGlint(_ ctx: inout GraphicsContext, _ L: HorizonLayout) {
        guard let sky else { return }
        paintGlint(&ctx, L, sky, at: 0, strength: 0.85)
    }

    private func paintGlint(_ ctx: inout GraphicsContext, _ L: HorizonLayout, _ sky: SkyPalette, at angle: Double, strength: Double) {
        let all = Path(CGRect(x: 0, y: 0, width: L.width, height: L.height))
        let glint = RGB.mix(sky.limb, RGB(hex: 0xFFFFFF), 0.65).color
        ctx.drawLayer { edge in
            edge.fill(all, with: .radialGradient(Gradient(stops: [
                .init(color: glint.opacity(strength), location: 0),
                .init(color: glint.opacity(0), location: 1)]), center: L.center, startRadius: L.horizon, endRadius: L.horizon + Self.glintRise))
            edge.blendMode = .destinationIn
            edge.fill(all, with: .radialGradient(Gradient(colors: [.black, .black.opacity(0)]), center: L.point(angle, L.horizon + 4),
                                                 startRadius: 0, endRadius: Self.glintReach))
        }
    }

    /// How high above the edge the sliding light reaches, and how far along it.
    static let glintRise = 30.0, glintReach = 120.0

    /// One star of the sky, placed for a layout.
    struct Star {
        var at: CGPoint
        var r: Double
        /// Brightness at rest.
        var a: Double
        /// One in three twinkles, each at its own pace (seconds for a full twinkle) and out of step with the others.
        var twinkles: Bool
        var period: Double
        var phase: Double
    }

    /// Stars come out away from the sun, more of them ahead (the night still to come) than behind.
    static func stars(_ L: HorizonLayout, sun: CGPoint, starlight: Double) -> [Star] {
        seeds.enumerated().map { i, star in
            let x = star.x * L.width
            let dx = x - L.center.x
            let surface = L.center.y - (L.horizon * L.horizon - dx * dx).squareRoot()
            let y = 34 + star.y * max(0, surface - 46)
            let far = min(1, max(0, (hypot(x - sun.x, y - sun.y) - 120) / 380))
            return Star(at: CGPoint(x: x, y: y), r: star.r, a: star.a * far * (x < sun.x ? 0.45 : 1) * starlight, twinkles: i % 3 == 0,
                        period: 2.6 + 4 * (Double(i) * 0.618).truncatingRemainder(dividingBy: 1),
                        phase: (Double(i) * 0.371).truncatingRemainder(dividingBy: 1))
        }
    }

    private func drawSky(_ ctx: inout GraphicsContext, _ L: HorizonLayout) {
        let all = Path(CGRect(x: 0, y: 0, width: L.width, height: L.height))
        let bottom = CGPoint(x: 0, y: L.height)
        guard let sky else {
            // Fades in from the panel's top so it sits on either background without a seam.
            ctx.fill(all, with: .linearGradient(Gradient(colors: [Color(hex: 0x05060C).opacity(0), Color(hex: 0x0B1428).opacity(0.9)]),
                                                startPoint: .zero, endPoint: bottom))
            return
        }
        let low = sky.low.color
        // Motion, when a film asks for it. At rest every factor is 1; on the live panel `motion` hands the moving
        // share to Core Animation, and this picture keeps what never changes.
        let t = film?.t ?? 0
        let live = film?.live ?? 0
        func wave(_ period: Double, _ phase: Double = 0) -> Double { 0.5 + 0.5 * sin(2 * .pi * (t / period + phase)) }
        let breath = film?.breath ?? 1
        let edgeBreath = 1 - Self.edgeSwing * (film == nil ? motion : live * breath * wave(7))
        let bloomBreath = 1 - Self.bloomSwing * (film == nil ? motion : live * breath * wave(7, 0.12))
        // Gradients only, no blur: this layer is redrawn on every frame of a sliding number.
        ctx.drawLayer { layer in
            // The colour of the hour.
            layer.fill(all, with: .linearGradient(Gradient(stops: [
                .init(color: low.opacity(0.10), location: 0),
                .init(color: low.opacity(0.55), location: 0.5),
                .init(color: low, location: 1)]), startPoint: .zero, endPoint: bottom))
            paintBloom(&layer, L, sky, share: bloomBreath)
            for star in Self.stars(L, sun: scene.sun, starlight: sky.starlight) {
                var a = star.a, r = star.r
                if star.twinkles {
                    if film == nil {
                        a *= 1 - motion
                    } else if live > 0 {
                        let f = wave(star.period, star.phase)
                        a *= 1 - 0.75 * live * (1 - f)
                        r *= 1 + 0.35 * live * f
                    }
                }
                guard a > 0.03 else { continue }
                layer.fill(Path(ellipseIn: CGRect(x: star.at.x - r, y: star.at.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(a)))
            }
            paintAir(&layer, L, sky, share: edgeBreath)
            // Now and then a light slides along the edge, from the day behind into the night ahead.
            let cycle = t.truncatingRemainder(dividingBy: 9) / 4.5
            if live > 0, cycle < 1 {
                let eased = cycle * cycle * (3 - 2 * cycle)
                paintGlint(&layer, L, sky, at: L.minAngle - 3 + (L.maxAngle - L.minAngle + 6) * eased, strength: 0.85 * live * sin(.pi * cycle))
            }
            fadeTop(&layer, L)
        }
        // A task finished: a meteor falls, and leaves one more star in the sky.
        let from = CGPoint(x: 668, y: 12), to = CGPoint(x: 548, y: 64)
        if let m = film?.meteor, m > 0, m < 1 {
            let eased = 1 - (1 - m) * (1 - m)
            let head = CGPoint(x: from.x + (to.x - from.x) * eased, y: from.y + (to.y - from.y) * eased)
            let length = hypot(to.x - from.x, to.y - from.y)
            let tail = 84 * sin(.pi * m)
            let back = CGPoint(x: head.x - (to.x - from.x) / length * tail, y: head.y - (to.y - from.y) / length * tail)
            ctx.stroke(line([back, head]), with: .linearGradient(Gradient(colors: [.white.opacity(0), .white.opacity(0.95)]), startPoint: back, endPoint: head),
                       style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: head.x - 8, y: head.y - 8, width: 16, height: 16)),
                     with: .radialGradient(Gradient(colors: [.white.opacity(0.55), .white.opacity(0)]), center: head, startRadius: 0, endRadius: 8))
            ctx.fill(Path(ellipseIn: CGRect(x: head.x - 1.8, y: head.y - 1.8, width: 3.6, height: 3.6)), with: .color(.white))
        }
        if let k = film?.newStar, k > 0 {
            // It flares as it lights, then settles among the others.
            let flare = sin(.pi * min(1, k))
            let r = 1.5 + 1.2 * flare
            ctx.fill(Path(ellipseIn: CGRect(x: to.x - 9, y: to.y - 9, width: 18, height: 18)),
                     with: .radialGradient(Gradient(colors: [.white.opacity(0.5 * flare), .white.opacity(0)]), center: to, startRadius: 0, endRadius: 9))
            for (dx, dy) in [(1.0, 0.0), (0.0, 1.0)] {
                let reach = 10 * flare
                ctx.stroke(line([CGPoint(x: to.x - dx * reach, y: to.y - dy * reach), CGPoint(x: to.x + dx * reach, y: to.y + dy * reach)]),
                           with: .color(.white.opacity(0.8 * flare)), lineWidth: 0.8)
            }
            ctx.fill(Path(ellipseIn: CGRect(x: to.x - r, y: to.y - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(min(1, k) * 0.95)))
        }
    }

    /// Where the stars are, as fractions of the sky; the same sky every time.
    private static let seeds: [(x: Double, y: Double, r: Double, a: Double)] = {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func next() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((seed >> 33) & 0xFF_FFFF) / Double(0xFF_FFFF)
        }
        return (0..<110).map { _ in (x: next(), y: next(), r: 0.4 + next() * next() * 0.9, a: 0.25 + next() * 0.6) }
    }()

    /// The lit stretch of horizon and the sun, blurred; sits under the planet.
    private func drawGlow(_ ctx: inout GraphicsContext, _ L: HorizonLayout) {
        let lit = L.arc(from: scene.litFrom, to: scene.nowAngle, r: L.horizon)
        let sun = scene.sun
        let shading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Theme.claude, Theme.amber]), startPoint: L.point(scene.litFrom, L.horizon), endPoint: sun)
        ctx.addFilter(.blur(radius: 16))
        ctx.opacity = 0.75
        ctx.stroke(line(lit), with: shading, style: StrokeStyle(lineWidth: 40, lineCap: .round))
        ctx.fill(Path(ellipseIn: CGRect(x: sun.x - 26, y: sun.y - 26, width: 52, height: 52)), with: .color(Color(hex: 0xFFE2B0).opacity(0.9)))
    }

    private func line(_ pts: [CGPoint]) -> Path {
        var p = Path()
        p.addLines(pts)
        return p
    }

    private func label(_ ctx: inout GraphicsContext, _ text: String, at p: CGPoint, anchor: UnitPoint = .center,
                       size: CGFloat = 10, weight: Font.Weight = .regular, color: Color = HorizonColor.label) {
        ctx.draw(Text(text).font(.system(size: size, weight: weight).monospacedDigit()).foregroundColor(color), at: p, anchor: anchor)
    }

    private func draw(_ ctx: inout GraphicsContext, _ L: HorizonLayout) {
        let H = L.horizon
        let now = scene.nowAngle
        let nowX = L.x(angle: now)

        // No-quota stretch and the 100% line.
        let top = scene.hundredRadius
        if let a = scene.dryFrom, let b = scene.dryTo, b > a {
            var sector = line(L.arc(from: a, to: b, r: top))
            sector.addLines(L.arc(from: b, to: a, r: H))
            sector.closeSubpath()
            ctx.fill(sector, with: .color(Theme.amber.opacity(0.14)))
        }
        if scene.window != nil {
            ctx.stroke(line(L.arc(from: scene.litFrom, to: scene.dryFrom ?? L.maxAngle, r: top)), with: .color(.white.opacity(0.14)), lineWidth: 1)
            if let a = scene.dryFrom, let b = scene.dryTo, b > a {
                ctx.stroke(line(L.arc(from: a, to: b, r: top)), with: .color(Theme.amber), style: StrokeStyle(lineWidth: 2, dash: [5, 5]))
            }
            label(&ctx, "100%", at: L.point(scene.litFrom, top + 6), anchor: .bottomLeading)
        }

        // The glow of the lit stretch is its own layer (see `drawGlow`), underneath this one.
        let lit = L.arc(from: scene.litFrom, to: now, r: H)
        let sun = scene.sun
        let litShading = GraphicsContext.Shading.linearGradient(
            Gradient(colors: [Theme.claude, Theme.amber]), startPoint: L.point(scene.litFrom, H), endPoint: sun)

        // The planet; its night side continues under the panel as the lanes' ground.
        let c = L.center
        let planet = Path(ellipseIn: CGRect(x: c.x - H, y: c.y - H, width: 2 * H, height: 2 * H))
        ctx.fill(planet, with: .linearGradient(Gradient(colors: [Color(hex: 0x080B18), HorizonColor.ground]),
                                               startPoint: CGPoint(x: 0, y: L.point(0, H).y), endPoint: CGPoint(x: 0, y: L.height)))
        // Its surface catches the sun's light where the sun stands; `GroundBackdrop` carries it on under the lanes.
        if let sky { ctx.fill(planet, with: GroundBackdrop.light(sky, from: sun)) }

        // Usage so far, filled down to the horizon: one band per session when the ledger can tell who used it.
        if scene.curve.count >= 2, let first = scene.curve.first {
            if scene.bands.isEmpty {
                var area = line(scene.curve)
                area.addLines(L.arc(from: now, to: atan2(first.x - c.x, c.y - first.y) * 180 / .pi, r: H))
                area.closeSubpath()
                ctx.fill(area, with: .linearGradient(Gradient(colors: [HorizonColor.claudeBright.opacity(0.55), Theme.claude.opacity(0.10)]),
                                                     startPoint: CGPoint(x: 0, y: L.point(now, top).y), endPoint: CGPoint(x: 0, y: sun.y)))
            } else {
                for band in scene.bands {
                    guard band.polygon.count >= 4, let color = HorizonColor.band(band.key, in: scene.attribution) else { continue }
                    var p = line(band.polygon)
                    p.closeSubpath()
                    ctx.fill(p, with: .color(color.opacity(band.key == QuotaAttribution.other || band.key == HorizonBand.earlier ? 1 : 0.62)))
                    // A thin seam of night between bands keeps neighbours apart.
                    ctx.stroke(line(Array(band.polygon.prefix(band.polygon.count / 2))), with: .color(HorizonColor.ground.opacity(0.55)), lineWidth: 0.8)
                }
            }
            ctx.stroke(line(scene.curve), with: .color(HorizonColor.claudeBright),
                       style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }

        if scene.paceLine.count >= 2 {
            ctx.stroke(line(scene.paceLine), with: .color(.white.opacity(0.22)), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            // Label it where nothing else is written: right of "now" and clear of the no-quota stretch.
            let order = scene.paceLine.indices.sorted { abs($0 - scene.paceLine.count / 2) < abs($1 - scene.paceLine.count / 2) }
            let spot = order.map { scene.paceLine[$0] }.first { p in
                let a = atan2(p.x - c.x, c.y - p.y) * 180 / .pi
                let inDry = scene.dryFrom.map { from in a > from - 3 && a < (scene.dryTo ?? from) + 3 } ?? false
                return p.x > nowX + 60 && p.x < L.width - 60 && !inDry
            }
            if let p = spot { label(&ctx, L10n.t("Steady pace"), at: CGPoint(x: p.x, y: p.y + 8), anchor: .top) }
        }

        // The "Now" pill, drawn last. It keeps clear above the current point as usage climbs towards it, so the
        // point never sits on the pill's words.
        let pill = ctx.resolve(Text(L10n.f("Now %@", Formatting.clock(scene.clock.now)))
            .font(.system(size: 10, weight: .semibold).monospacedDigit()).foregroundColor(.black))
        let ts = pill.measure(in: CGSize(width: 200, height: 40))
        let box = CGRect(x: nowX - ts.width / 2 - 7, y: min(116, (scene.current?.y ?? .infinity) - 26), width: ts.width + 14, height: 16)

        // Forecast.
        // The dashed line itself flows on a Core Animation layer (`FlowingDashes`); the end point and words stay here.
        if let (_, to) = scene.forecast {
            if let at = scene.exhaustAt, scene.dryFrom != nil {
                ctx.fill(Path(ellipseIn: CGRect(x: to.x - 5, y: to.y - 5, width: 10, height: 10)), with: .color(Theme.amber))
                // Minutes from running out, the end point is right beside "now": its time goes above the pill.
                let beside = abs(to.x - nowX) < box.width / 2 + 24
                label(&ctx, Formatting.clock(at), at: CGPoint(x: to.x, y: beside ? min(to.y - 9, box.minY - 3) : to.y - 9),
                      anchor: .bottom, size: 11.5, weight: .bold, color: Theme.amber)
                if let a = scene.dryFrom, let b = scene.dryTo, let reset = scene.window?.resetsAt {
                    label(&ctx, L10n.f("No quota here, about %@", Formatting.countdown(reset.timeIntervalSince(at))),
                          at: L.point((a + b) / 2, (H + top) / 2 + 8), size: 10.5, color: .white.opacity(0.78))
                }
            }
        }

        // Horizon line, brighter where the window has been lit.
        ctx.stroke(line(L.arc(from: L.minAngle - 6, to: scene.litFrom, r: H)), with: .color(.white.opacity(0.18)), lineWidth: 2)
        ctx.stroke(line(L.arc(from: now, to: L.maxAngle + 6, r: H)), with: .color(.white.opacity(0.18)), lineWidth: 2)
        if scene.window != nil {
            ctx.stroke(line(lit), with: litShading, style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }

        // Time ticks, with faint guides dropping into the lanes on the past side.
        for t in scene.ticks {
            let p = L.point(t.angle, H)
            ctx.stroke(line([p, L.point(t.angle, H - 8)]), with: .color(.white.opacity(0.4)), lineWidth: 1)
            if t.kind == .hour, p.x < nowX - 4 {
                ctx.stroke(line([CGPoint(x: p.x, y: p.y + 26), CGPoint(x: p.x, y: L.height)]), with: .color(.white.opacity(0.06)), lineWidth: 1)
            }
            let text: String
            switch t.kind {
            case .hour: text = Formatting.clock(t.date)
            case .windowStart: text = L10n.f("%@ start", Formatting.clock(t.date))
            case .reset: text = L10n.f("%@ reset", Formatting.clock(t.date))
            }
            label(&ctx, text, at: L.point(t.angle, H - 18))
        }

        // "Now": straight down from its label, through the sun, on into the lanes.
        ctx.stroke(line([CGPoint(x: nowX, y: box.maxY), CGPoint(x: nowX, y: L.height)]), with: .color(HorizonColor.nowLine), lineWidth: 1.5)
        ctx.fill(Path(roundedRect: box, cornerRadius: 8), with: .color(.white))
        ctx.draw(pill, at: CGPoint(x: box.midX, y: box.midY))
        ctx.fill(Path(ellipseIn: CGRect(x: sun.x - 7, y: sun.y - 7, width: 14, height: 14)), with: .color(.white))
        if let cur = scene.current, let w = scene.window {
            let dot = CGRect(x: cur.x - 5, y: cur.y - 5, width: 10, height: 10)
            ctx.fill(Path(ellipseIn: dot), with: .color(HorizonColor.claudeBright))
            ctx.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 1.5)
            // Above-left of the point, unless that would sit on the "Now" pill (high usage): then below-right,
            // in the empty sky under the forecast rather than on top of the bands, and never on the pill.
            let clash = cur.y - 6 - 14 < box.maxY + 2 && cur.x - 10 > box.minX - 60
            label(&ctx, L10n.f("Used %d%%", Int(w.usedPercent.rounded())),
                  at: clash ? CGPoint(x: max(cur.x + 10, nowX + 8), y: max(cur.y + 8, box.maxY + 4)) : CGPoint(x: cur.x - 10, y: cur.y - 6),
                  anchor: clash ? .topLeading : .bottomTrailing, size: 10.5, weight: .semibold, color: HorizonColor.claudeBright)
        }
    }
}

// MARK: - Lanes

/// The drawn part of a lane: its track, its working/waiting stretches, the hour guides and the "now" line.
struct LaneBackdrop: View {
    let scene: HorizonScene
    let lane: HorizonLane?
    /// Panel points per canvas unit, the same scale the arc above is drawn at.
    let scale: CGFloat

    var body: some View {
        Canvas { ctx, size in
            let L = scene.layout
            func x(_ angle: Double) -> CGFloat { L.x(angle: angle) * scale }
            func bar(_ a: CGFloat, _ b: CGFloat, y: CGFloat) -> Path {
                var p = Path()
                p.move(to: CGPoint(x: a, y: y))
                p.addLine(to: CGPoint(x: b, y: y))
                return p
            }
            let nowX = x(scene.nowAngle)
            let y = size.height / 2
            for t in scene.ticks where t.kind == .hour && x(t.angle) < nowX - 4 {
                var p = Path()
                p.move(to: CGPoint(x: x(t.angle), y: 0))
                p.addLine(to: CGPoint(x: x(t.angle), y: size.height))
                ctx.stroke(p, with: .color(.white.opacity(0.06)), lineWidth: 1)
            }
            if let lane {
                ctx.stroke(bar(x(L.minAngle), nowX, y: y), with: .color(.white.opacity(0.06)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                for seg in lane.segments {
                    let p = bar(x(seg.from), x(seg.to), y: y)
                    let color: Color = lane.role.quiet ? .white.opacity(0.25)
                        : seg.kind == .waiting ? Theme.amber : Theme.accent(lane.session.provider)
                    if !lane.role.quiet, seg.kind != .waiting, let stops = Theme.stops(lane.session.provider) {
                        ctx.stroke(p, with: .linearGradient(Gradient(colors: stops), startPoint: CGPoint(x: x(seg.from), y: y),
                                                            endPoint: CGPoint(x: max(x(seg.to), x(seg.from) + 1), y: y)),
                                   style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    } else {
                        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    }
                    if seg.kind == .waiting, !lane.role.quiet {
                        // A white core tells waiting apart from Claude's similar orange.
                        ctx.stroke(p, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    }
                }
            }
            var now = Path()
            now.move(to: CGPoint(x: nowX, y: 0))
            now.addLine(to: CGPoint(x: nowX, y: size.height))
            ctx.stroke(now, with: .color(HorizonColor.nowLine), lineWidth: 1.5)
        }
    }
}

/// One session: past on the left, its light on the "now" line, and in words what it is doing.
struct LaneRow: View {
    let scene: HorizonScene
    let lane: HorizonLane
    let scale: CGFloat
    let name: String
    let context: Int?
    /// Context used, 0...1: reported by the status line when installed, else estimated from `context`.
    let fraction: Double?
    /// What it spent, and its share of the quota on the horizon.
    var spend: LaneSpend?
    /// A permission request can be answered from this lane's card.
    var approvable = false
    weak var actions: AppActions?
    var onHover: (Bool) -> Void = { _ in }
    @State private var hovered = false

    var body: some View {
        let s = lane.session
        let waiting = lane.role == .waiting
        let nowX = scene.layout.x(angle: scene.nowAngle) * scale
        Button { actions?.jump(to: s) } label: {
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(waiting ? Theme.amber.opacity(hovered ? 0.14 : 0.08)
                          : lane.role == .done ? Theme.done.opacity(hovered ? 0.12 : 0.06) : Color.white.opacity(hovered ? 0.06 : 0))
                    .padding(.horizontal, 12).padding(.vertical, 2)
                LaneBackdrop(scene: scene, lane: lane, scale: scale)
                SessionLight(lane: lane, context: fraction)
                    .position(x: nowX, y: HorizonPanel.laneHeight / 2)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        if let c = spend?.color {
                            RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 8, height: 8)
                        }
                        Text(name)
                            .font(.system(size: 13, weight: waiting ? .semibold : .medium))
                            .foregroundStyle(Color.white.opacity(lane.role.quiet ? 0.6 : 0.95))
                        Spacer(minLength: 8)
                        if lane.role == .background { BackgroundTag() }
                        if approvable {
                            Text(L10n.t("Approve here"))
                                .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Theme.amber)
                                .padding(.horizontal, 7).padding(.vertical, 1)
                                .overlay(Capsule().stroke(Theme.amber.opacity(0.7), lineWidth: 1))
                                .fixedSize()
                        }
                        SessionBadge(session: s, done: lane.role == .done)
                    }
                    HStack(spacing: 8) {
                        Text(doing(s))
                            .font(waiting ? .system(size: 11, design: .monospaced) : .system(size: 11))
                            .foregroundStyle(waiting ? Theme.amber.opacity(0.9) : Theme.dim)
                        Spacer(minLength: 8)
                        SessionMeta(session: s, context: fraction, spend: spend)
                    }
                }
                .lineLimit(1)
                .padding(.leading, nowX + 24).padding(.trailing, 28)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0; onHover($0) }
    }

    /// What it is doing (or asking) right now, in one line.
    private func doing(_ s: AgentSession) -> String {
        switch s.state {
        case .waitingPermission, .waitingInput:
            return s.waitingMessage ?? s.lastDetail ?? L10n.t("Waiting on you")
        case .working:
            if let t = s.lastTool { return [t, s.lastDetail].compactMap { $0 }.joined(separator: " · ") }
            return L10n.t(s.provider == .task ? "running" : "thinking")
        case .idle, .ended:
            return s.promptPreview.map { L10n.f("Last: %@", $0) } ?? (s.cwd as NSString).abbreviatingWithTildeInPath
        }
    }

}

/// One session's light: a context ring around a coloured core, an amber halo when it needs you.
/// News gets one gesture: a session that has just started waiting sends out ripples; one that has just
/// finished pops in its check mark. Old news only keeps the steady pulse.
struct SessionLight: View {
    let lane: HorizonLane
    let context: Double?
    /// Bumped to send out a ripple.
    @State private var ripples = 0
    @State private var popped = true

    /// A wait or finish this recent still counts as news when the panel opens on it.
    static let fresh: TimeInterval = 30

    var body: some View {
        let color = HorizonColor.dot(lane)
        ZStack {
            if lane.role == .waiting {
                // Both on Core Animation: as SwiftUI repeating animations they kept the app busy for as long as
                // anyone waited, even with the panel closed.
                PulsingCircle(diameter: 22, color: NSColor(Theme.amber), lineWidth: 2, scale: (1, 2.8), opacity: (0.9, 0),
                              period: 1.0, autoreverses: false, repeats: ripples > 0 ? 3 : 0, trigger: ripples, fps: 30)
                    .frame(width: 64, height: 64)
                PulsingCircle(diameter: 34, color: NSColor(Theme.amber.opacity(0.45)), lineWidth: 1.5)
                    .frame(width: 40, height: 40)
                Circle().fill(Theme.amber.opacity(0.6)).frame(width: 24, height: 24).blur(radius: 5)
            }
            if lane.role == .done {
                Circle().fill(color.opacity(0.55)).frame(width: 22, height: 22).blur(radius: 5)
                Circle().fill(color).frame(width: 15, height: 15)
                Image(systemName: "checkmark").font(.system(size: 8, weight: .black)).foregroundStyle(HorizonColor.ground)
            } else if lane.session.provider != .claude || context == nil {
                if !lane.role.quiet { Circle().fill(color.opacity(0.6)).frame(width: 16, height: 16).blur(radius: 4) }
                if lane.role == .working, let stops = Theme.stops(lane.session.provider) {
                    Circle().fill(AngularGradient(colors: stops + [stops[0]], center: .center)).frame(width: 11, height: 11)
                } else {
                    Circle().fill(color).frame(width: 11, height: 11)
                }
            } else {
                Circle().fill(HorizonColor.ground).frame(width: 22, height: 22)
                Circle().stroke(Color.white.opacity(0.2), lineWidth: 3).frame(width: 22, height: 22)
                Circle().trim(from: 0, to: context ?? 0)
                    .stroke(Color.white.opacity(lane.role.quiet ? 0.5 : 1), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 22, height: 22)
                Circle().fill(color).frame(width: 11, height: 11)
            }
        }
        .scaleEffect(popped ? 1 : 0.3)
        .frame(width: 40, height: 40)
        .onAppear { react(isNews: Date().timeIntervalSince(lane.session.stateSince) < Self.fresh) }
        .onChange(of: lane.role) { _, _ in react(isNews: true) }
    }

    private func react(isNews: Bool) {
        switch lane.role {
        case .waiting:
            if isNews { ripples += 1 }
        case .done:
            if isNews {
                popped = false
                withAnimation(.spring(response: 0.38, dampingFraction: 0.45)) { popped = true }
            }
        case .working, .idle, .background:
            break
        }
    }
}

/// Marks an unattended run (a script, `claude -p`, `codex exec`): shown, never announced.
struct BackgroundTag: View {
    var body: some View {
        Text(L10n.t("Background"))
            .font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.dim)
            .padding(.horizontal, 6).padding(.vertical, 1)
            .overlay(Capsule().stroke(Theme.dim.opacity(0.6), lineWidth: 1))
            .fixedSize()
            .help(L10n.t("Started without a terminal or with -p / exec. Shown here, never notified."))
    }
}

// MARK: - Waiting and details

/// "Needs you 2" with one button per waiting session; a click jumps to its terminal.
struct WaitingCapsule: View {
    let waiting: [AgentSession]
    let name: (AgentSession) -> String
    weak var actions: AppActions?

    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(Theme.amber).frame(width: 8, height: 8).shadow(color: Theme.amber.opacity(0.9), radius: 4)
            Text(L10n.f("Needs you %d", waiting.count))
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.amber).fixedSize()
            ForEach(waiting.prefix(2)) { s in
                Button { actions?.jump(to: s) } label: {
                    Text(SessionText.short(name(s)) + " ›")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                        .padding(.horizontal, 11).frame(height: 26)
                        .background(Capsule().fill(Theme.amber.opacity(0.22)))
                }
                .buttonStyle(.plain)
                .help(s.waitingMessage ?? s.cwd)
            }
            if waiting.count > 2 {
                Text("+\(waiting.count - 2)").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.amber)
            }
        }
        .padding(.leading, 14).padding(.trailing, 7)
        .frame(height: 38)
        .background(Capsule().fill(Theme.amber.opacity(0.16)))
        .fixedSize()
    }
}

/// Details for one session; appears while its lane (or the card itself) is hovered.
struct SessionCard: View {
    let session: AgentSession
    let name: String
    let context: Int?
    let fraction: Double?
    var spend: LaneSpend?
    var approval: ApprovalRequest?
    var decide: (ApprovalRequest, ApprovalDecision) -> Bool = { _, _ in false }
    var sendAnswers: (ApprovalRequest, [String: String]) -> Bool = { _, _ in false }
    var muted = false
    var toggleMute: () -> Void = {}
    enum Outcome { case allowed, always, denied, answered }
    /// The answer just given from this card, kept on screen for a moment so the click is visibly taken.
    @State private var answered: (outcome: Outcome, reached: Bool)?
    /// Picks so far for each question (by question text), before "Send".
    @State private var picks: [String: [String]] = [:]
    /// The request text's own height, so a one-line command gets a one-line box and only a long one scrolls.
    @State private var requestHeight: CGFloat = 0
    weak var actions: AppActions?

    var body: some View {
        let s = session
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle().fill(SessionText.dot(s)).frame(width: 8, height: 8)
                Text(name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
                Spacer(minLength: 4)
                if s.state.needsYou {
                    Text(SessionText.waitStatus(s))
                        .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(Color(hex: 0x1A1305))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(Theme.amber))
                        .fixedSize()
                }
            }
            if let a = answered {
                answeredBlock(a.outcome, reached: a.reached)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            } else if let r = approval, let qs = r.questions {
                questionBlock(r, qs)
            } else if let r = approval {
                approvalBlock(r)
            } else if let m = s.waitingMessage {
                row(L10n.t("Requesting"), m, mono: true)
            }
            if let p = s.promptPreview, !p.isEmpty { row(L10n.t("Prompt"), p) }
            if let recent = s.recent, !recent.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(recent.enumerated()), id: \.offset) { _, a in row(SessionText.ago(a.at), a.text) }
                }
            }
            if let f = fraction {
                HStack(spacing: 10) {
                    Text(L10n.t("Context")).font(.system(size: 11)).foregroundStyle(HorizonColor.label).frame(width: 52, alignment: .leading)
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.12))
                            Capsule().fill(Color.white.opacity(0.75)).frame(width: g.size.width * f)
                        }
                    }
                    .frame(height: 4)
                    Text("\(Int((f * 100).rounded()))%" + (context.map { " · " + TranscriptReader.short($0) } ?? ""))
                        .font(.system(size: 11).monospacedDigit()).foregroundStyle(.white.opacity(0.86)).fixedSize()
                }
                .help(L10n.t("Context %% is an estimate (200k or 1M window)."))
            }
            if let t = spend?.total {
                row(L10n.t("Tokens"), SpendText.tokens(t))
                    .help(L10n.t("At public API prices. With a subscription this is what the work would have cost, not what you paid."))
            }
            if s.provider != .task { row(L10n.t("Folder"), (s.cwd as NSString).abbreviatingWithTildeInPath) }
            HStack(spacing: 10) {
                // A script's lane has somewhere to go only if it named one.
                if s.provider != .task || s.openTarget != nil {
                    Button { actions?.jump(to: s) } label: {
                        Text(AppNames.jumpLabel(s))
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
                            .padding(.horizontal, 16).frame(height: 30)
                            .background(Capsule().fill(Color.white))
                    }
                }
                Spacer(minLength: 4)
                if s.background != true {
                    Button(action: toggleMute) {
                        Label(muted ? L10n.t("Muted") : L10n.t("Mute"), systemImage: muted ? "bell.slash.fill" : "bell.slash")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(muted ? Theme.amber : HorizonColor.label)
                    }
                    .help(muted ? L10n.t("Notifications for this session are off. Click to turn them back on.")
                                : L10n.t("No more notifications for this session. It stays on the panel."))
                }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color(hex: 0x12141B).opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 16)
            .stroke(s.state.needsYou ? Theme.amber.opacity(0.45) : Color.white.opacity(0.14), lineWidth: 1))
        .shadow(color: .black.opacity(0.5), radius: 18, y: 8)
    }

    /// The whole request, untruncated, and the only two answers on offer.
    private func approvalBlock(_ r: ApprovalRequest) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(r.tool).font(.system(size: 11, weight: .semibold)).foregroundStyle(HorizonColor.label)
            ScrollView(.vertical, showsIndicators: requestHeight > 140) {
                Text(r.full)
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .background(GeometryReader { g in Color.clear.preference(key: RequestHeightKey.self, value: g.size.height) })
            }
            .frame(height: min(max(requestHeight, 14), 140))
            .onPreferenceChange(RequestHeightKey.self) { requestHeight = $0 }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.45)))
            HStack(spacing: 8) {
                Button { answer(r, .allow) } label: {
                    Text(L10n.t("Allow once")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 14).frame(height: 28).background(Capsule().fill(Theme.amber))
                }
                Button { answer(r, .deny) } label: {
                    Text(L10n.t("Deny")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .padding(.horizontal, 14).frame(height: 28).background(Capsule().stroke(Color.white.opacity(0.5)))
                }
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(L10n.f("Terminal asks in %d s", max(0, Int(r.expires.timeIntervalSince(PanelClock.film ?? ctx.date).rounded()))))
                        .font(.system(size: 10.5).monospacedDigit()).foregroundStyle(HorizonColor.label)
                }
            }
            .buttonStyle(.plain)
            if let rule = r.alwaysRule {
                // Only the rule the agent itself offered, named in full, so "always" never means more than it says.
                Button { answer(r, .always) } label: {
                    HStack(spacing: 6) {
                        Text(L10n.t("Always allow")).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.amber)
                        Text(rule).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.8))
                            .lineLimit(1).truncationMode(.middle).help(rule)
                    }
                    .padding(.horizontal, 12).frame(height: 26)
                    .overlay(Capsule().stroke(Theme.amber.opacity(0.6), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help(L10n.f("Allows this now and adds the rule %@ to Claude Code's permissions, as its own prompt would.", rule))
            }
        }
    }

    private func answer(_ r: ApprovalRequest, _ d: ApprovalDecision) {
        let reached = decide(r, d)
        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { answered = (d == .allow ? .allowed : d == .always ? .always : .denied, reached) }
    }

    /// Claude's question with its options; one pick per question (several for multi-select), then Send.
    private func questionBlock(_ r: ApprovalRequest, _ qs: [ApprovalRequest.Question]) -> some View {
        let complete = qs.allSatisfy { !(picks[$0.question] ?? []).isEmpty }
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(qs, id: \.question) { q in
                VStack(alignment: .leading, spacing: 6) {
                    Text(q.question).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                        .fixedSize(horizontal: false, vertical: true)
                    FlowOptions(options: q.options.map(\.label), help: q.options.map { $0.description ?? "" },
                                selected: Set(picks[q.question] ?? [])) { label in
                        var list = picks[q.question] ?? []
                        if q.multiSelect {
                            if let i = list.firstIndex(of: label) { list.remove(at: i) } else { list.append(label) }
                        } else {
                            list = [label]
                        }
                        picks[q.question] = list
                    }
                }
            }
            HStack(spacing: 8) {
                Button {
                    var out: [String: String] = [:]
                    for q in qs { out[q.question] = (picks[q.question] ?? []).joined(separator: ", ") }
                    let reached = sendAnswers(r, out)
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { answered = (.answered, reached) }
                } label: {
                    Text(L10n.t("Send answer")).font(.system(size: 12, weight: .semibold)).foregroundStyle(.black)
                        .padding(.horizontal, 14).frame(height: 28)
                        .background(Capsule().fill(complete ? Theme.amber : Theme.amber.opacity(0.35)))
                }
                .disabled(!complete)
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(L10n.f("Terminal asks in %d s", max(0, Int(r.expires.timeIntervalSince(PanelClock.film ?? ctx.date).rounded()))))
                        .font(.system(size: 10.5).monospacedDigit()).foregroundStyle(HorizonColor.label)
                }
            }
            .buttonStyle(.plain)
        }
    }

    /// "Allowed: Claude carries on" / "Denied" / "Too late: answer in the terminal".
    private func answeredBlock(_ o: Outcome, reached: Bool) -> some View {
        let agent = session.provider.displayName
        let green = Color(red: 0.30, green: 0.80, blue: 0.45)
        let (icon, color, text): (String, Color, String) =
            !reached ? ("exclamationmark.circle.fill", Theme.amber, L10n.t("Too late: the terminal is already asking. Answer it there."))
            : o == .allowed ? ("checkmark.circle.fill", green, L10n.f("Allowed. %@ carries on.", agent))
            : o == .always ? ("checkmark.circle.fill", green, L10n.f("Allowed, and from now on without asking. %@ carries on.", agent))
            : o == .answered ? ("checkmark.circle.fill", green, L10n.f("Answered. %@ carries on.", agent))
            : ("xmark.circle.fill", Color.white.opacity(0.7), L10n.f("Denied. %@ was told no.", agent))
        return HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(color)
            Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
        }
        .padding(.horizontal, 12).frame(height: 36)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 8).fill(color.opacity(0.16)))
    }

    private func row(_ key: String, _ value: String, mono: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(key).font(.system(size: 11)).foregroundStyle(HorizonColor.label).frame(width: 52, alignment: .leading)
            Text(value).font(mono ? .system(size: 11, design: .monospaced) : .system(size: 11))
                .foregroundStyle(.white.opacity(0.86)).lineLimit(2)
        }
    }
}

/// Option chips that wrap onto as many lines as they need.
struct FlowOptions: View {
    let options: [String]
    let help: [String]
    let selected: Set<String>
    let pick: (String) -> Void

    var body: some View {
        WrapLayout(spacing: 6) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, label in
                let on = selected.contains(label)
                Button { pick(label) } label: {
                    Text(label).font(.system(size: 11.5, weight: on ? .semibold : .regular))
                        .foregroundStyle(on ? .black : .white)
                        .padding(.horizontal, 10).frame(height: 24)
                        .background(Capsule().fill(on ? Theme.amber : Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .help(help[i])
            }
        }
    }
}

/// Left-to-right layout that starts a new line when the next item does not fit.
struct WrapLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += row + spacing; row = 0 }
            x += s.width + spacing
            row = max(row, s.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: min(widest, width), height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x > bounds.minX, x + s.width > bounds.maxX { x = bounds.minX; y += row + spacing; row = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            row = max(row, s.height)
        }
    }
}

// MARK: - Corner text

/// The conclusion first, then the numbers behind it.
struct HorizonHeadlineView: View {
    let inputs: HorizonInputs
    @ObservedObject var store: UsageStore
    /// The window so far at API prices.
    var windowCost: Double?

    var body: some View {
        let h = HorizonHeadline(provider: inputs.main, window: inputs.window, prediction: inputs.prediction)
        let status = store.status[inputs.main] ?? .idle
        let color: Color = switch h.tone {
        case .warning: Theme.amber
        case .fine: HorizonColor.bright(inputs.main)
        case .unknown: .white.opacity(0.9)
        }
        // A number that could not be refreshed for a while promises nothing: no "lasts until", no "runs out at".
        // What it was, greyed with a question mark like the number on the right, and under it why it is old.
        if store.stale.contains(inputs.main), let w = inputs.window {
            VStack(alignment: .leading, spacing: 3) {
                Text(inputs.main.displayName + " " + HorizonHeadline.windowName(w) + " " + Formatting.percent(w.usedPercent) + "?")
                    .font(.system(size: 24, weight: .bold).monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.45))
                Text(L10n.t("old number") + (status.message ?? status.note).map { " · " + $0 }.orEmpty)
                    .font(.system(size: 11.5)).lineLimit(2)
                    .foregroundStyle(status.message == nil ? HorizonColor.label : Theme.amber)
                    .frame(maxWidth: 420, alignment: .leading)
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(h.title)
                    .contentTransition(.numericText())
                    .animation(.snappy, value: h.title)
                    .font(.system(size: h.tone == .warning ? 32 : 24, weight: .bold).monospacedDigit())
                    .foregroundStyle(color)
                if let sub = h.subtitle {
                    // The numbers line carries the window's API-price value; it is the subtitle when all is fine.
                    Text(sub + (h.detail == nil ? costSuffix : "")).font(.system(size: 12.5).monospacedDigit()).foregroundStyle(.white.opacity(0.86))
                }
                if let d = h.detail {
                    Text(d + costSuffix).font(.system(size: 11.5).monospacedDigit()).foregroundStyle(HorizonColor.label)
                        .help(windowCost == nil ? "" : L10n.t("At public API prices. With a subscription this is what the work would have cost, not what you paid."))
                }
                if inputs.window == nil || status.message != nil || status.note != nil {
                    Text(placeholder(status)).font(.system(size: 11))
                        .foregroundStyle(status.message == nil ? HorizonColor.label : Theme.amber).lineLimit(2)
                }
            }
            .lineLimit(1)
        }
    }

    /// " · ≈$22 at API prices", or nothing.
    private var costSuffix: String {
        guard let c = windowCost, c >= 0.01 else { return "" }
        return " · " + L10n.f("≈%@ at API prices", Pricing.short(c))
    }

    private func placeholder(_ status: ProviderStatus) -> String {
        switch status {
        case .idle, .loading: return L10n.t("Loading…")
        case .ok: return L10n.t("No windows reported")
        case .rateLimited: return L10n.t("Rate limited")
        case .signedOut(let m), .error(let m), .expired(let m): return m
        }
    }
}

/// Top right: the other provider as one number, plus the main provider's weekly window.
struct SideNumber: View {
    let inputs: HorizonInputs
    @ObservedObject var store: UsageStore

    var body: some View {
        VStack(alignment: .trailing, spacing: 3) {
            if let side = inputs.side, let w = store.snapshots[side]?.primary {
                let h = HorizonHeadline(provider: side, window: w, prediction: store.predictions[side])
                // A number that could not be refreshed for a while is grey with a question mark: old, not current.
                let stale = store.stale.contains(side)
                Text(Formatting.percent(w.usedPercent) + (stale ? "?" : ""))
                    .contentTransition(.numericText(value: w.usedPercent))
                    .animation(.snappy, value: Int(w.usedPercent.rounded()))
                    .font(.system(size: 26, weight: .bold).monospacedDigit())
                    .foregroundStyle(stale ? Color.white.opacity(0.45)
                                     : h.tone == .warning ? Theme.amber : HorizonColor.bright(side))
                if stale, let why = store.status[side]?.note ?? store.status[side]?.message {
                    // "Lasts until Friday" is not something an old number can promise: say why it is old instead.
                    Text(why).font(.system(size: 11)).multilineTextAlignment(.trailing).lineLimit(2)
                        .foregroundStyle(store.status[side]?.message == nil ? HorizonColor.label : Theme.amber)
                        .frame(maxWidth: 340, alignment: .trailing)
                } else {
                    HStack(spacing: 5) {
                        ProviderMark(provider: side, size: 7)
                        Text(side.displayName + " " + HorizonHeadline.windowName(w) + " · " + h.title)
                            .font(.system(size: 11.5).monospacedDigit()).foregroundStyle(h.tone == .warning ? Theme.amber : .white.opacity(0.78))
                    }
                }
            } else if let side = inputs.side {
                Text(side.displayName + " —").font(.system(size: 11.5)).foregroundStyle(HorizonColor.label)
            }
            if let snap = store.snapshots[inputs.main], let spend = Formatting.spend(snap) {
                Text(spend).font(.system(size: 11.5).monospacedDigit()).foregroundStyle(Theme.amber)
                    .help(L10n.t("Paid usage beyond your plan, as Claude reports it."))
            }
            ForEach(weeklyLines, id: \.text) { line in
                HStack(spacing: 5) {
                    ProviderMark(provider: inputs.main, size: 7)
                    Text(line.text).font(.system(size: 11.5).monospacedDigit())
                        .foregroundStyle(line.warning ? Theme.amber : HorizonColor.label)
                }
            }
            ForEach(inputs.others, id: \.self) { id in otherLine(id) }
        }
        .lineLimit(1)
    }

    /// A provider beyond the two: its main window in one line, the way the main provider's weekly is shown.
    /// Its colour is a dot in front, so the line reads as another provider and not another Claude window.
    @ViewBuilder
    private func otherLine(_ id: ProviderID) -> some View {
        let status = store.status[id]
        let why = status?.message ?? status?.note
        HStack(spacing: 5) {
            ProviderMark(provider: id, size: 7)
            if let w = store.snapshots[id]?.primary {
                let line = HorizonHeadline.weeklyLine(provider: id, window: w,
                                                      prediction: store.weeklyForecasts[id]?[w.key] ?? store.predictions[id])
                let stale = store.stale.contains(id)
                Text(line.text + (stale ? "?" : ""))
                    .foregroundStyle(stale ? Color.white.opacity(0.45) : line.warning ? Theme.amber : HorizonColor.label)
            } else {
                Text(id.displayName + " —").foregroundStyle(status?.message == nil ? HorizonColor.label : Theme.amber)
            }
        }
        .font(.system(size: 11.5).monospacedDigit())
        .help(why ?? "")
    }

    /// The main provider's weekly windows other than the one on the horizon: the general weekly always,
    /// per-model weeklies only when they would run out before their reset.
    private var weeklyLines: [(text: String, warning: Bool)] {
        guard let snap = store.snapshots[inputs.main] else { return [] }
        let forecasts = store.weeklyForecasts[inputs.main] ?? [:]
        return snap.windows.compactMap { w in
            guard w.key != inputs.window?.key, (w.duration ?? 0) >= Predictor.longWindow, !w.isSpend else { return nil }
            let line = HorizonHeadline.weeklyLine(provider: inputs.main, window: w, prediction: forecasts[w.key])
            guard w.kind == .sevenDay || line.warning else { return nil }
            return line
        }
    }
}

private extension Optional where Wrapped == String {
    var orEmpty: String { self ?? "" }
}

private struct RequestHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}
