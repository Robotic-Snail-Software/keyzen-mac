/// Payload of BUTTON_BIND (10): replaces one action of one onboard button. Values are big-endian.
public struct ButtonBind: Equatable, Sendable {
    public enum Press: UInt8, Sendable { case single = 0, long, double }

    public var profile, button: UInt8
    public var press: Press
    public var pinOne, pinTwo: UInt8
    public var action: ButtonAction
    /// Used for long press only.
    public var featureDelay = 500
    /// Used for double press only.
    public var doubleDelay = 150

    public init(profile: UInt8, button: UInt8, press: Press, pinOne: UInt8, pinTwo: UInt8, action: ButtonAction) {
        self.profile = profile
        self.button = button
        self.press = press
        self.pinOne = pinOne
        self.pinTwo = pinTwo
        self.action = action
    }

    public var payload: [UInt8] {
        precondition(action.keys.count <= 4 && action.metas.count <= 3, "too many keys")
        precondition(action.inputType?.isWheel != true, "wheel bindings use a different layout")
        func pair(_ v: Int) -> [UInt8] { [UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF)] }
        func padded(_ codes: [UInt16], _ n: Int) -> [UInt8] {
            (codes + [UInt16](repeating: 0, count: n - codes.count)).flatMap { pair(Int($0)) }
        }
        var p = [profile, button, press.rawValue, action.type, pinOne, pinTwo]
        p += padded(action.keys, 4) + padded(action.metas, 3)
        p += [action.isHold ? 1 : 0] + pair(action.holdTime)
        p += [action.isTurbo ? 1 : 0, UInt8(clamping: action.turboInterval)]
        if press == .long { p += pair(featureDelay) }
        if press == .double { p += pair(doubleDelay) }
        return p
    }

    /// The input as it should read back after this bind, or nil if the input is not a plain button.
    public func applied(to input: Input) -> Input.Body? {
        guard case .button(var actions, var feature, var double) = input.body, actions.count == 3 else { return nil }
        var new = action
        new.keys += [UInt16](repeating: 0, count: 4 - new.keys.count)
        new.metas += [UInt16](repeating: 0, count: 3 - new.metas.count)
        actions[Int(press.rawValue)] = new
        if press == .long { feature = featureDelay }
        if press == .double { double = doubleDelay }
        return .button(actions, featureDelay: feature, doubleDelay: double)
    }

    /// True when `after` differs from `before` by exactly this bind.
    public func explains(before: [Profile], after: [Profile]) -> Bool {
        guard before.count == after.count else { return false }
        var found = false
        for (b, a) in zip(before, after) {
            guard b.index == a.index, b.name == a.name, b.settings == a.settings, b.payloadVersion == a.payloadVersion,
                  b.inputs.count == a.inputs.count else { return false }
            for (x, y) in zip(b.inputs, a.inputs) {
                if a.index == profile, x.id == button, y.id == button {
                    found = true
                    var types = x.types
                    types[Int(press.rawValue)] = action.type
                    guard y.body == applied(to: x), y.types == types, x.pinOne == y.pinOne, x.pinTwo == y.pinTwo else { return false }
                } else if x != y {
                    return false
                }
            }
        }
        return found
    }
}
