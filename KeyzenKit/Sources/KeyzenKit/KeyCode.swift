/// Device key codes: 0xF000 | HID keyboard usage, or 0xE000 | modifier bit.
public enum KeyCode {
    public static func name(_ code: UInt16) -> String? {
        if code == 0 { return nil }
        switch code & 0xFF00 {
        case 0xF000: return usages[code & 0xFF] ?? "usage 0x" + String(code & 0xFF, radix: 16)
        case 0xE000: return modifiers[code & 0xFF] ?? "modifier 0x" + String(code & 0xFF, radix: 16)
        default: return "0x" + String(code, radix: 16)
        }
    }
    /// Every named non-modifier key code, in HID usage order.
    public static let keys: [UInt16] = usages.keys.sorted().map { 0xF000 | $0 }
    /// Modifier codes in the order the device stores them.
    public static let leftModifiers: [UInt16] = [0xE001, 0xE002, 0xE004, 0xE008]
    public static func isModifier(_ code: UInt16) -> Bool { code & 0xFF00 == 0xE000 }

    private static let modifiers: [UInt16: String] = [
        0x01: "Control", 0x02: "Shift", 0x04: "Option", 0x08: "Command",
        0x10: "Right Control", 0x20: "Right Shift", 0x40: "Right Option", 0x80: "Right Command",
    ]
    private static let usages: [UInt16: String] = {
        var t: [UInt16: String] = [
            0x28: "Return", 0x29: "Escape", 0x2A: "Delete", 0x2B: "Tab", 0x2C: "Space", 0x2D: "-", 0x2E: "=",
            0x2F: "[", 0x30: "]", 0x31: "\\", 0x33: ";", 0x34: "'", 0x35: "`", 0x36: ",", 0x37: ".", 0x38: "/",
            0x39: "Caps Lock", 0x49: "Insert", 0x4A: "Home", 0x4B: "Page Up", 0x4C: "Forward Delete",
            0x4D: "End", 0x4E: "Page Down", 0x4F: "Right", 0x50: "Left", 0x51: "Down", 0x52: "Up",
        ]
        for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ1234567890".enumerated() { t[UInt16(0x04 + i)] = String(c) }
        for i in 1...12 { t[UInt16(0x39 + i)] = "F\(i)" }
        for i in 13...24 { t[UInt16(0x68 + i - 13)] = "F\(i)" }
        return t
    }()
}
