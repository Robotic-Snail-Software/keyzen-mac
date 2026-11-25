import KeyzenKit

/// An editable copy of one action, limited to what has been verified on hardware.
struct BindingDraft: Equatable {
    enum Mode: Hashable { case normal, hold, turbo }

    var modifiers: Set<UInt16>
    var key: UInt16
    var mode: Mode
    var holdTime: Int
    var turboInterval: Int
    /// Milliseconds. Long and double press only.
    var delay: Int
    private let press: ButtonBind.Press
    private let original: ButtonAction

    /// Nil when the action uses something this editor can't represent.
    init?(_ action: ButtonAction, press: ButtonBind.Press, delay: Int) {
        guard !(action.isHold && action.isTurbo) else { return nil }
        let codes = (action.keys + action.metas).filter { $0 != 0 }
        switch action.inputType {
        case .some(.none), .some(.disabled):
            modifiers = []
            key = 0
        case .keyboardKey:
            let plain = codes.filter { !KeyCode.isModifier($0) }
            modifiers = Set(codes.filter(KeyCode.isModifier))
            guard plain.count == 1, KeyCode.keys.contains(plain[0]), modifiers.isSubset(of: KeyCode.leftModifiers) else { return nil }
            key = plain[0]
        default:
            return nil
        }
        mode = action.isHold ? .hold : action.isTurbo ? .turbo : .normal
        holdTime = action.holdTime
        turboInterval = action.turboInterval
        self.delay = delay
        self.press = press
        original = action
    }

    var isAssigned: Bool { key != 0 }

    var isValid: Bool {
        guard isAssigned else { return true }
        guard modifiers.count <= 3 else { return false }
        switch mode {
        case .normal: break
        case .hold: guard (1...65535).contains(holdTime) else { return false }
        case .turbo: guard (1...255).contains(turboInterval) else { return false }
        }
        return press == .single || (1...65535).contains(delay)
    }

    /// Call only when `isValid`.
    var action: ButtonAction {
        var a = original
        a.metas = []
        if isAssigned {
            a.type = InputType.keyboardKey.rawValue
            a.keys = KeyCode.leftModifiers.filter(modifiers.contains) + [key]
            a.isHold = mode == .hold
            a.isTurbo = mode == .turbo
            a.holdTime = holdTime
            a.turboInterval = turboInterval
        } else {
            a.type = (press == .single ? InputType.disabled : InputType.none).rawValue
            a.keys = []
            a.isHold = false
            a.isTurbo = false
        }
        return a
    }
}
