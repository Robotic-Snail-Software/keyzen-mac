import Testing
@testable import KeyzenKit

@Suite struct ButtonBindTests {
    static func bind(_ press: ButtonBind.Press) -> ButtonBind {
        ButtonBind(profile: 2, button: 1, press: press, pinOne: 2, pinTwo: 255, action: ButtonAction(type: 1, keys: [0xF068]))
    }
    @Test func singlePress() {
        #expect(Self.bind(.single).payload == [2, 1, 0, 1, 2, 255, 0xF0, 0x68] + [UInt8](repeating: 0, count: 17))
    }
    @Test func delays() {
        #expect(Self.bind(.long).payload.suffix(2) == [1, 0xF4])
        #expect(Self.bind(.double).payload.suffix(2) == [0, 150])
    }
    @Test func holdAndTurbo() {
        var b = Self.bind(.single)
        b.action.isHold = true; b.action.holdTime = 0x1234; b.action.isTurbo = true; b.action.turboInterval = 9
        #expect(b.payload.suffix(5) == [1, 0x12, 0x34, 1, 9])
    }

    @Test func renamePayload() throws {
        #expect(try #require(RenameEdit(profile: 2, name: " Ab ")).message.payload == [2, 2, 65, 98])
        #expect(RenameEdit(profile: 2, name: "  ") == nil)
        #expect(RenameEdit(profile: 2, name: "é") == nil)
        #expect(RenameEdit(profile: 2, name: String(repeating: "x", count: 20)) == nil)
    }

    @Test func lightingAndStickPayloadSizes() throws {
        let p = try ProfileTests.profiles(ProfileTests.packets())[2]
        var light = LightingEdit(profile: 2, settings: try #require(p.settings))
        light.colors = [RGB(r: 1, g: 2, b: 3), RGB(r: 4, g: 5, b: 6), RGB(r: 7, g: 8, b: 9)]
        light.isOn = [true, false, true]
        light.effect = 12
        light.brightness = 33
        #expect(light.message.payload == [2, 12, 1, 2, 3, 4, 5, 6, 7, 8, 9, 1, 0, 1, 33])
        guard case .stick(let s)? = p.inputs.first(where: { $0.id == 24 })?.body else { Issue.record("no stick"); return }
        let keys = StickKeysEdit(profile: 2, type: 4, settings: s).message.payload
        #expect(keys.count == 106)
        #expect(keys[10...11] == [0xF0, 0x1A])
        #expect(Packet.encode(.analogBind, payload: keys) { 0 }.count == 2)
        #expect(StickOptionsEdit(profile: 2, settings: s).message.payload.count == 26)
    }
}
