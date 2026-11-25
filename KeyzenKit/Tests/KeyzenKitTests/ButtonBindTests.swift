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
}
