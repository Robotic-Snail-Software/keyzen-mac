import Testing
@testable import KeyzenApp
@testable import KeyzenKit

@Suite struct LiveTests {
    static func event(_ type: MessageType, _ payload: [UInt8]) throws -> DeviceEvent? {
        let head: [UInt8] = [UInt8(payload.count), 0, type.rawValue, 0, 1, 1, UInt8(payload.count)]
        return DeviceEvent(try Packet(deviceReport: head + payload + [UInt8](repeating: 0, count: 57 - payload.count)))
    }

    @Test func decodesButtons() throws {
        #expect(try Self.event(.buttonPosition, [14, 1]) == .button(14, isPressed: true))
        #expect(try Self.event(.buttonPosition, [14, 0]) == .button(14, isPressed: false))
        #expect(try Self.event(.buttonPosition, [14, 2]) == nil)
        #expect(try Self.event(.buttonPosition, [14]) == nil)
        #expect(try Self.event(.releasedAllButtons, []) == .releasedAll)
    }

    @Test func decodesStickLittleEndian() throws {
        #expect(try Self.event(.joystickPosition, [0x00, 0x02, 0x04, 0x01]) == .stick(x: 512, y: 260))
        #expect(try Self.event(.joystickPosition, [0x01, 0x04, 0, 0]) == nil)
        #expect(try Self.event(.firmwareVersion, [112, 9]) == nil)
    }

    static func text(_ s: String) -> DeviceEvent? {
        DeviceEvent(textReport: Array(s.utf8) + [UInt8](repeating: 0, count: 64 - s.utf8.count))
    }

    @Test func decodesText() {
        #expect(Self.text("BP_14\r\n") == .button(14, isPressed: true))
        #expect(Self.text("BR_7\r\n") == .button(7, isPressed: false))
        #expect(Self.text("JOY_24_512_1024\r\n") == .stick(x: 512, y: 1024))
        for bad in ["BP_", "BP_999", "JOY_1", "JOY_512_512", "JOY_24_1_2000", "JOY_24_1_2_3", "", "\r\n"] { #expect(Self.text(bad) == nil) }
    }

    @Test func binaryPacketsAreNotText() throws {
        for type in MessageType.allCases {
            let report: [UInt8] = [0x42, 0, type.rawValue, 0, 1, 1, 0] + [UInt8](repeating: 0, count: 57)
            #expect(DeviceEvent(textReport: report) == nil)
        }
    }

    @Test @MainActor func tracksPressedButtons() {
        let live = LiveState()
        live.apply(.button(1, isPressed: true))
        live.apply(.button(2, isPressed: true))
        live.apply(.button(1, isPressed: false))
        #expect(live.pressed == [2])
        live.apply(.releasedAll)
        #expect(live.pressed.isEmpty)
    }
}

@Suite struct BindingDraftTests {
    @Test func everyCapturedButtonRoundTrips() throws {
        for profile in try ProfileTests.profiles(ProfileTests.packets()) {
            for input in profile.inputs where input.id != 21 {
                guard case .button(let actions, _, _) = input.body else { continue }
                for (i, press) in [ButtonBind.Press.single, .long, .double].enumerated() {
                    let draft = try #require(BindingDraft(actions[i], press: press, delay: 500))
                    #expect(draft.isValid)
                    if draft.isAssigned {
                        #expect(draft.action.keys == actions[i].keys.filter { $0 != 0 })
                        #expect(draft.action.type == actions[i].type)
                    }
                }
            }
        }
    }

    @Test func validatesLimits() throws {
        var d = try #require(BindingDraft(ButtonAction(type: 1, keys: [0xF01E]), press: .long, delay: 500))
        #expect(d.isValid)
        d.mode = .turbo; d.turboInterval = 256
        #expect(!d.isValid)
        d.turboInterval = 255
        #expect(d.isValid)
        d.mode = .hold; d.holdTime = 0
        #expect(!d.isValid)
        d.mode = .normal; d.delay = 0
        #expect(!d.isValid)
        d.delay = 1; d.modifiers = Set(KeyCode.leftModifiers)
        #expect(!d.isValid)
    }

    @Test func clearing() throws {
        var d = try #require(BindingDraft(ButtonAction(type: 1, keys: [0xF01E]), press: .single, delay: 500))
        d.key = 0
        #expect(d.action.type == InputType.disabled.rawValue)
        var l = try #require(BindingDraft(ButtonAction(type: 1, keys: [0xF01E]), press: .long, delay: 500))
        l.key = 0
        #expect(l.action.type == InputType.none.rawValue)
    }

    @Test func refusesWhatItCannotRepresent() {
        #expect(BindingDraft(ButtonAction(type: 16), press: .single, delay: 500) == nil)
        #expect(BindingDraft(ButtonAction(type: 1, keys: [0xF004, 0xF005]), press: .single, delay: 500) == nil)
        #expect(BindingDraft(ButtonAction(type: 1, keys: [0xE010, 0xF005]), press: .single, delay: 500) == nil)
        var both = ButtonAction(type: 1, keys: [0xF004]); both.isHold = true; both.isTurbo = true
        #expect(BindingDraft(both, press: .single, delay: 500) == nil)
    }
}
