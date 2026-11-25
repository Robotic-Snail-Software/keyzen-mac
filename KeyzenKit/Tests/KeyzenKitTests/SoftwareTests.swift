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
        #expect(engine.handle(.button(2, isPressed: true)).map(\.payload).first?[12...17] == [0xE0, 1, 0xE0, 2, 0xF0, 0x1E])
        #expect(engine.handle(.button(2, isPressed: true)).isEmpty)
        #expect(engine.handle(.button(2, isPressed: false)).map(\.payload) == [[0, 1, 0, 2, 0, 0]])
        #expect(engine.handle(.button(2, isPressed: false)).isEmpty)
        #expect(engine.handle(.button(21, isPressed: true)).isEmpty)
        #expect(engine.handle(.button(99, isPressed: true)).isEmpty)
    }

    @Test func releasedAllForgetsHeldButtons() throws {
        var engine = SoftwareEngine(profile: try Self.profile())
        _ = engine.handle(.button(1, isPressed: true))
        _ = engine.handle(.releasedAll)
        #expect(engine.handle(.button(1, isPressed: false)).isEmpty)
        #expect(engine.handle(.button(1, isPressed: true)).count == 1)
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
