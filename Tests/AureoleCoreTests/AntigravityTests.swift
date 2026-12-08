import XCTest
@testable import AureoleCore

final class AntigravityTests: XCTestCase {
    override func setUp() { L10n.language = .english }

    func fixture() throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "antigravity_status", withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    let now = ISO8601DateFormatter().date(from: "2026-12-08T13:00:00Z")!

    func testDecodePools() throws {
        let snap = try AntigravityStatusDecoder.decode(try fixture(), now: now)
        XCTAssertEqual(snap.provider, .antigravity)
        XCTAssertEqual(snap.planLabel, "Starter")
        // Thinking levels of one model are one pool; models without a quota are left out.
        XCTAssertEqual(snap.windows.map(\.key), ["gemini-4-hydrogen", "gemini-4-carbon", "claude-opus-5-5-thinking"])
        // The default model's pool is the main window; its reset is a week out.
        let main = try XCTUnwrap(snap.primary)
        XCTAssertEqual(main.key, "gemini-4-hydrogen")
        XCTAssertEqual(main.kind, .sevenDay)
        XCTAssertEqual(main.duration, 7 * 86400)
        XCTAssertEqual(main.usedPercent, 40, accuracy: 0.001)
        XCTAssertEqual(main.resetsAt, ISO8601DateFormatter().date(from: "2026-12-15T13:02:24Z"))
        // No fraction next to a reset time is protobuf's way of writing zero left.
        let carbon = try XCTUnwrap(snap.windows.first { $0.key == "gemini-4-carbon" })
        XCTAssertEqual(carbon.usedPercent, 100)
        XCTAssertEqual(carbon.kind, .other)
        XCTAssertEqual(carbon.label, "Gemini 4 Carbon 5h")
        XCTAssertEqual(carbon.displayLabel, "Gemini 4 Carbon 5h")
        // A label's thinking level in brackets is not part of the model's name.
        XCTAssertEqual(snap.windows.last?.label, "Claude Opus 5.5 5h")
        XCTAssertEqual(snap.windows.last?.usedPercent ?? 0, 75, accuracy: 0.001)
    }

    func testWindowKeepsItsLengthUntilItResets() throws {
        // A first reading late in a five-hour window, then the same window again an hour on.
        let first = try AntigravityStatusDecoder.decode(try fixture(), now: now)
        XCTAssertEqual(first.windows.first { $0.key == "gemini-4-carbon" }?.duration, 5 * 3600)
        // Six days on, the weekly window has under five hours left: still a week, since its reset has not moved.
        let late = ISO8601DateFormatter().date(from: "2026-12-15T10:00:00Z")!
        let again = try AntigravityStatusDecoder.decode(try fixture(), now: late, previous: first)
        XCTAssertEqual(again.primary?.kind, .sevenDay)
        XCTAssertEqual(again.primary?.duration, 7 * 86400)
        // Without the earlier reading the same numbers look like a five-hour window: the documented blind spot.
        let fresh = try AntigravityStatusDecoder.decode(try fixture(), now: late)
        XCTAssertEqual(fresh.primary?.kind, .fiveHour)
    }

    func testNoQuotaIsAnError() {
        let json = #"{"userStatus":{"cascadeModelConfigData":{"clientModelConfigs":[{"label":"X","modelId":"x-disabled","quotaInfo":{}}]}}}"#
        XCTAssertThrowsError(try AntigravityStatusDecoder.decode(Data(json.utf8), now: now))
        XCTAssertThrowsError(try AntigravityStatusDecoder.decode(Data("[]".utf8), now: now))
    }

    func testFarResetHasNoLength() throws {
        let json = #"{"userStatus":{"cascadeModelConfigData":{"clientModelConfigs":[{"label":"M","modelId":"m","quotaInfo":{"remainingFraction":0.5,"resetTime":"2027-01-08T13:00:00Z"}}]}}}"#
        let snap = try AntigravityStatusDecoder.decode(Data(json.utf8), now: now)
        XCTAssertNil(snap.windows.first?.duration)
        XCTAssertEqual(snap.windows.first?.kind, .other)
        XCTAssertEqual(snap.primary?.usedPercent, 50)
        XCTAssertNil(snap.planLabel)
    }

    func testHubFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("aureole-ag-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        XCTAssertNil(AntigravityHub.find(in: dir))
        func write(_ name: String, _ json: String, age: TimeInterval) throws {
            let url = dir.appendingPathComponent(name)
            try Data(json.utf8).write(to: url)
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-age)], ofItemAtPath: url.path)
        }
        try write("hub_1001.json", #"{"pid":11,"httpPort":1001,"csrfToken":"a","lsVersion":"2.36.0"}"#, age: 300)
        try write("hub_1002.json", #"{"pid":22,"httpPort":1002,"csrfToken":"b"}"#, age: 10)
        try write("hub_1003.json", #"{"pid":33,"httpPort":1003}"#, age: 0)
        try write("notes.json", #"{"pid":44,"httpPort":1004,"csrfToken":"d"}"#, age: 0)
        // The newest file whose server is alive; one without a token is no use.
        XCTAssertEqual(AntigravityHub.find(in: dir, isAlive: { _ in true })?.httpPort, 1002)
        // A newer file left by a server that has gone is passed over.
        let older = AntigravityHub.find(in: dir, isAlive: { $0 == 11 })
        XCTAssertEqual(older?.httpPort, 1001)
        XCTAssertEqual(older?.version, "2.36.0")
        XCTAssertEqual(older?.statusURL.absoluteString,
                       "http://127.0.0.1:1001/exa.language_server_pb.LanguageServerService/GetUserStatus")
        XCTAssertNil(AntigravityHub.find(in: dir, isAlive: { _ in false }))
    }

    func testHubParse() {
        XCTAssertNil(AntigravityHub.parse(Data(#"{"httpPort":0,"csrfToken":"x"}"#.utf8)))
        XCTAssertNil(AntigravityHub.parse(Data(#"{"httpPort":80,"csrfToken":""}"#.utf8)))
        XCTAssertEqual(AntigravityHub.parse(Data(#"{"httpPort":80,"csrfToken":"x"}"#.utf8))?.pid, 0)
    }
}
