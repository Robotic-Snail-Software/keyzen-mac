import Foundation
import Testing
@testable import KeyzenKit

@Suite struct EditingTests {
    static let file = #"{"version":"2.0.3","profiles":[{"id":"x","name":"N","future":1,"inputs":[{"id":1,"pinOne":2,"types":["1","16","11"],"keyValues":["KeyA","0","0","0"],"longMacro":{"steps":[{"k":1}]},"keyValuesLong":["9","0","0","0"],"label":"Jump"},{"id":1,"types":["6"]},{"id":24,"types":["4","11","11"],"analogSettings":{"angle":5,"extra":true}}],"profileSettings":{"isSensorOn":true,"ledSettings":{"ledBrightness":10}}}]}"#

    static func document() throws -> ProfileDocument { try #require(AzeronFile.read(Data(file.utf8)).first) }
    static func bind(_ press: ButtonBind.Press, _ action: ButtonAction) -> ButtonBind {
        ButtonBind(profile: 0, button: 1, press: press, pinOne: 2, pinTwo: 255, action: action)
    }

    @Test func editingOneActionKeepsEverythingElse() throws {
        let before = try Self.document()
        let after = try #require(try before.applying([Self.bind(.single, ButtonAction(type: 1, keys: [0xF005]))]))
        let input = try #require(after.json["inputs"]?.array?.first)
        #expect(input["keyValues"]?.array?.first == .string("KeyB"))
        #expect(input["types"] == .array([.string("1"), .string("16"), .string("11")]))
        for key in ["longMacro", "keyValuesLong", "label", "pinOne"] { #expect(input[key] == before.json["inputs"]?.array?.first?[key]) }
        #expect(after.json["future"] == .int(1))
        #expect(after.json["inputs"]?.array?.count == 3)
    }

    @Test func editsStickAndLightingInPlace() throws {
        let before = try Self.document()
        var profile = AzeronFile.profile(from: before)
        guard case .stick(var s)? = profile.inputs.first(where: { $0.id == 24 })?.body else { Issue.record("no stick"); return }
        s.invertX = true
        var light = LightingEdit(profile: 0, settings: try #require(profile.settings))
        light.brightness = 77
        let after = try #require(try before.applying([StickOptionsEdit(profile: 0, settings: s), light]))
        let analog = after.json["inputs"]?.array?[2]["analogSettings"]
        #expect(analog?["extra"] == .bool(true) && analog?["invertXAxis"] == .bool(true) && analog?["angle"] == .int(5))
        #expect(after.json["profileSettings"]?["isSensorOn"] == .bool(true))
        #expect(after.json["profileSettings"]?["ledSettings"]?["ledBrightness"] == .int(77))
        profile = AzeronFile.profile(from: after)
        #expect(profile.settings?.ledBrightness == 77)
    }

    @Test func repeatedIDsDoNotBreakTheView() throws {
        #expect(AzeronFile.profile(from: try Self.document()).inputs.map(\.id) == [1, 24])
    }

    @Test func missingButtonIsRefused() throws {
        var bind = Self.bind(.single, ButtonAction(type: 1, keys: [0xF005]))
        bind.button = 99
        #expect(try Self.document().applying([bind]) == nil)
    }

    @Test func blankMatchesTheKeypad() throws {
        let blank = Profile.blank(name: "New")
        let real = try ProfileTests.profiles(ProfileTests.packets())[0]
        #expect(blank.inputs.map(\.id) == real.inputs.map(\.id))
        for (a, b) in zip(blank.inputs, real.inputs) { #expect(a.pinOne == b.pinOne && a.pinTwo == b.pinTwo, "input \(a.id)") }
        #expect(CopyPlan(from: blank, onto: real).cleared.isEmpty)
        #expect(SoftwareEngine(profile: blank).unsupported.isEmpty)
        _ = try AzeronFile.document(from: blank)
    }

    @Test func names() {
        #expect(ProfileDocument.validName("  Café ") == "Café")
        for bad in ["", "   ", "日本", "a\u{0}b", String(repeating: "x", count: 31)] { #expect(ProfileDocument.validName(bad) == nil) }
    }
}
