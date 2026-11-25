import KeyzenKit

extension ButtonAction {
    var summary: String? {
        switch inputType {
        case .some(.none), .some(.disabled): return nil
        case .keyboardKey: return (keys + metas).keyNames
        case .some(let type): return "\(type)"
        case nil: return type == 0 ? nil : "Type \(type)"
        }
    }
}

extension [UInt16] {
    var keyNames: String {
        let text = compactMap(KeyCode.name).joined(separator: " + ")
        return text.isEmpty ? "—" : text
    }
}

struct InputRowValue: Identifiable, Equatable {
    let id: UInt8
    let press, long, double: String

    init(_ input: Input) {
        id = input.id
        switch input.body {
        case .button(let actions, _, _):
            let text = actions.map { $0.summary ?? "—" }
            (press, long, double) = (text[0], text[1], text[2])
        case .stick: (press, long, double) = ("Analog stick", "—", "—")
        case .wheel: (press, long, double) = ("Mouse wheel", "—", "—")
        case .raw: (press, long, double) = ("Not decoded yet", "—", "—")
        }
    }
}

extension Input {
    /// Short text for a key cap. Modifiers use their macOS symbols.
    var keyLabel: String {
        switch body {
        case .button(let actions, _, _):
            guard id != 21 else { return "Profile" }
            guard let first = actions.first else { return "" }
            guard first.inputType == .keyboardKey else { return first.summary ?? "" }
            let codes = first.keys + first.metas
            let symbols: [UInt16: String] = [0x01: "⌃", 0x02: "⇧", 0x04: "⌥", 0x08: "⌘", 0x10: "⌃", 0x20: "⇧", 0x40: "⌥", 0x80: "⌘"]
            return codes.map { KeyCode.isModifier($0) ? symbols[$0 & 0xFF] ?? "?" : KeyCode.name($0) ?? "" }.joined()
        case .stick(let s):
            return s.leftKeys.map { $0.compactMap(KeyCode.name).joined(separator: "+") }.joined(separator: " ")
        case .wheel: return "Wheel"
        case .raw: return "?"
        }
    }
}
