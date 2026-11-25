import Foundation
import Testing
@testable import KeyzenApp
@testable import KeyzenKit

@Suite struct SoftwareEngineTests {
    static func profile() throws -> Profile { try ProfileTests.profiles(ProfileTests.packets())[0] }

    @Test func pressMatchesTheTestedPayload() {
        let payload = SoftwareEngine.press(1, ButtonAction(type: 1, keys: [0xF068, 0, 0, 0], metas: [0, 0, 0]))
        #expect(payload == [1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0xF0, 0x68] + [UInt8](repeating: 0, count: 12))
    }

    @Test func pressAndRelease() throws {
        var engine = SoftwareEngine(profile: try Self.profile())
        #expect(engine.handle(.button(2, isPressed: true), at: 0).map(\.payload).first?[12...17] == [0xE0, 1, 0xE0, 2, 0xF0, 0x1E])
        #expect(engine.handle(.button(2, isPressed: true), at: 0).isEmpty)
        #expect(engine.handle(.button(2, isPressed: false), at: 0).map(\.payload) == [[0, 1, 0, 2, 0, 0]])
        #expect(engine.handle(.button(2, isPressed: false), at: 0).isEmpty)
        #expect(engine.handle(.button(21, isPressed: true), at: 0).isEmpty)
        #expect(engine.handle(.button(99, isPressed: true), at: 0).isEmpty)
    }

    @Test func releasedAllForgetsHeldButtons() throws {
        var engine = SoftwareEngine(profile: try Self.profile())
        _ = engine.handle(.button(1, isPressed: true), at: 0)
        _ = engine.handle(.releasedAll, at: 0)
        #expect(engine.handle(.button(1, isPressed: false), at: 0).isEmpty)
        #expect(engine.handle(.button(1, isPressed: true), at: 0).count == 1)
    }

    /// Button 1 with the given actions, 500 ms long delay and 150 ms double delay.
    static func engine(_ single: ButtonAction?, long: ButtonAction? = nil, double: ButtonAction? = nil) throws -> SoftwareEngine {
        var p = try profile()
        p.inputs[0].body = .button([single, long, double].map { $0 ?? ButtonAction(type: 11) }, featureDelay: 500, doubleDelay: 150)
        return SoftwareEngine(profile: p)
    }
    static let a = ButtonAction(type: 1, keys: [0xF004]), b = ButtonAction(type: 1, keys: [0xF005]), c = ButtonAction(type: 1, keys: [0xF006])

    /// Short form: "+a0" is a press of the key with trigger 0, "-" is a release.
    static func text(_ messages: [SoftwareEngine.Message]) -> String {
        messages.map { m in
            m.payload[0] == 1 ? "+" + (KeyCode.name(UInt16(m.payload[12]) << 8 | UInt16(m.payload[13])) ?? "?") + "\(m.payload[11])" : "-"
        }.joined(separator: " ")
    }
    /// Runs presses and releases of button 1 with a tick every 5 ms.
    static func run(_ engine: SoftwareEngine, _ script: [(Double, Bool)], until end: Double = 2) -> [String] {
        var engine = engine, out: [String] = [], script = script
        var t = 0.0
        while t <= end {
            var m: [SoftwareEngine.Message] = []
            while let next = script.first, next.0 <= t { m += engine.handle(.button(1, isPressed: next.1), at: t); script.removeFirst() }
            m += engine.tick(at: t)
            if !m.isEmpty { out.append(text(m)) }
            t += 0.005
        }
        return out
    }

    @Test func longPress() throws {
        let e = try Self.engine(Self.a, long: Self.b)
        #expect(Self.run(e, [(0.1, true), (0.3, false)]) == ["+A0", "-"])
        #expect(Self.run(e, [(0.1, true), (1.0, false)]) == ["+B1", "-"])
    }

    @Test func doublePress() throws {
        let e = try Self.engine(Self.a, double: Self.c)
        #expect(Self.run(e, [(0.1, true), (0.15, false)]) == ["+A0", "-"])
        #expect(Self.run(e, [(0.1, true), (0.15, false), (0.2, true), (0.6, false)]) == ["+C2", "-"])
        #expect(Self.run(e, [(0.1, true), (0.6, false)]) == ["+A0", "-"])
        #expect(Self.run(e, [(0.1, true), (0.15, false), (0.5, true), (0.55, false)]) == ["+A0", "-", "+A0", "-"])
    }

    @Test func allThree() throws {
        let e = try Self.engine(Self.a, long: Self.b, double: Self.c)
        #expect(Self.run(e, [(0.1, true), (0.2, false)]) == ["+A0", "-"])
        #expect(Self.run(e, [(0.1, true), (0.9, false)]) == ["+B1", "-"])
        #expect(Self.run(e, [(0.1, true), (0.2, false), (0.3, true), (0.4, false)]) == ["+C2", "-"])
    }

    @Test func longOnlyDoesNothingWhenShort() throws {
        let e = try Self.engine(nil, long: Self.b)
        #expect(Self.run(e, [(0.1, true), (0.2, false)]).isEmpty)
        #expect(Self.run(e, [(0.1, true), (0.8, false)]) == ["+B1", "-"])
    }

    @Test func holdModeIsNotReleasedByTheHost() throws {
        var hold = Self.a
        hold.isHold = true
        hold.holdTime = 300
        #expect(Self.run(try Self.engine(hold), [(0.1, true), (0.2, false), (0.5, true), (0.6, false)]) == ["+A0", "+A0"])
    }

    @Test func modifiersGoFirst() {
        let p = SoftwareEngine.press(1, ButtonAction(type: 1, keys: [0xF01E, 0, 0, 0], metas: [0xE020, 0, 0]))
        #expect(p[12...15] == [0xE0, 0x20, 0xF0, 0x1E])
    }

    /// Random input must never leave a key down once everything is up and time has passed.
    @Test(arguments: 0..<60) func everyPressIsReleased(seed: Int) throws {
        var x = UInt64(seed) &* 6364136223846793005 &+ 1442695040888963407
        func next(_ n: UInt64) -> UInt64 { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return x % n }
        let e = try Self.engine(seed % 4 == 0 ? nil : Self.a, long: seed % 2 == 0 ? Self.b : nil, double: seed % 3 == 0 ? Self.c : nil)
        var script: [(Double, Bool)] = [], t = 0.0, down = false
        for _ in 0..<40 { t += Double(next(700)) / 1000; down.toggle(); script.append((t, down)) }
        let all = Self.run(e, script, until: t + 2).joined(separator: " ").split(separator: " ")
        #expect(all.filter { $0 == "-" }.count == all.filter { $0 != "-" }.count)
        var depth = 0
        for m in all { depth += m == "-" ? -1 : 1; #expect((0...1).contains(depth)) }
    }

    @Test func leavingReleasesFirstThenReturnsOnboard() {
        #expect(SoftwareEngine.leave.map(\.type) == [.releaseSoftwareButtons, .modeSwitch])
        #expect(SoftwareEngine.leave.last?.payload == [1])
    }

    @Test func stickMessageLayout() throws {
        let stick = try #require(SoftwareEngine(profile: try Self.profile()).stick)
        #expect(stick.type == .softwareAnalogSettings)
        #expect(stick.payload.count == 2 + 8 + 25 + 96)
        #expect(stick.payload[0...1] == [4, 0])
        #expect(stick.payload[10...12] == [45, 45, 0])
        #expect(stick.payload[35...36] == [0xF0, 0x1A])
    }

    @Test func reportsWhatItCannotRun() throws {
        var p = try Self.profile()
        p.inputs[0].body = .button([ButtonAction(type: 16), ButtonAction(type: 11), ButtonAction(type: 11)], featureDelay: 0, doubleDelay: 0)
        let engine = SoftwareEngine(profile: p)
        #expect(engine.unsupported == [1])
    }
}

@Suite struct UpdateTests {
    static func outcome(_ tag: String, _ current: String, url: String = "https://github.com/Robotic-Snail-Software/keyzen-mac/releases/tag/x", extra: String = "") -> UpdateChecker.Outcome {
        UpdateChecker.interpret(Data(#"{"tag_name":"\#(tag)","html_url":"\#(url)"\#(extra)}"#.utf8), status: 200, current: current)
    }

    @Test func comparesVersions() {
        #expect(Self.outcome("v1.0", "1.0.0") == .upToDate)
        #expect(Self.outcome("v1.0", "1.2") == .upToDate)
        guard case .available(let u) = Self.outcome("v1.10.0", "1.9.9") else { Issue.record("expected update"); return }
        #expect(u.version == "1.10.0")
    }

    @Test func ignoresDraftsBadTagsAndErrors() {
        #expect(Self.outcome("v9.0", "1.0", extra: #","prerelease":true"#) == .upToDate)
        for tag in ["latest", "", "v", "1.2.3.4", "1.-2", "v1.x"] { #expect(Self.outcome(tag, "1.0") == .failed) }
        #expect(UpdateChecker.interpret(Data(), status: 404, current: "1.0") == .noReleases)
        #expect(UpdateChecker.interpret(Data("x".utf8), status: 200, current: "1.0") == .failed)
    }

    @Test(arguments: ["https://evil.example/x", "https://github.com/Robotic-Snail-Software/keyzen-mac/releases.evil.example", "javascript:alert(1)"])
    func neverOpensOtherSites(url: String) {
        guard case .available(let u) = Self.outcome("v2.0", "1.0", url: url) else { Issue.record("expected update"); return }
        #expect(u.page.absoluteString == UpdateChecker.releasesPage)
    }
}
