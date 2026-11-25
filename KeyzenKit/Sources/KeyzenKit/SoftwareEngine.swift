/// Decides what the keypad should type for each press while it is in software mode.
///
/// Runs single, long and double presses of keyboard, mouse and gamepad bindings. Macros and layering are not supported.
/// Times are seconds on any steady clock.
public struct SoftwareEngine: Sendable {
    public typealias Message = (type: MessageType, payload: [UInt8])

    /// How long a delayed single press is held down.
    static let tapLength = 0.03

    private struct Binding: Sendable {
        /// Single, long and double. Nil where nothing runs.
        var actions: [ButtonAction?]
        var longDelay, doubleDelay: Double
        var hasLong: Bool { actions[1] != nil }
        var hasDouble: Bool { actions[2] != nil }
    }

    private enum State: Sendable {
        /// Down, and it is not yet clear which press this is.
        case waiting(since: Double)
        case active(ButtonBind.Press)
        /// Let go once, and a second press may follow.
        case betweenPresses(since: Double)
    }

    private let bindings: [UInt8: Binding]
    private var states: [UInt8: State] = [:]
    private var taps: [(id: UInt8, type: UInt8, end: Double)] = []
    /// Buttons with a binding this engine does not run.
    public let unsupported: [UInt8]

    public init(profile: Profile) {
        var bindings: [UInt8: Binding] = [:], unsupported: [UInt8] = []
        var stick: Message?
        for input in profile.inputs where input.id != 21 {
            if case .stick(let settings) = input.body {
                stick = Self.stickMessage(type: input.types[0], settings)
                continue
            }
            guard case .button(let all, let feature, let double) = input.body, all.count == 3 else {
                unsupported.append(input.id)
                continue
            }
            let actions = all.map { CopyPlan.isSupported($0) ? $0 : nil }
            if actions.contains(where: { $0 != nil }) {
                bindings[input.id] = Binding(actions: actions, longDelay: Double(feature) / 1000, doubleDelay: Double(double) / 1000)
            }
            if all.contains(where: { !CopyPlan.isSupported($0) && !CopyPlan.isEmpty($0) }) { unsupported.append(input.id) }
        }
        self.bindings = bindings
        self.unsupported = unsupported
        self.stick = stick
    }

    public static let enter: [Message] = [(.modeSwitch, [0])]
    /// Applies the profile's stick settings, or nothing when it has none. Lasts until the keypad leaves software mode.
    public let stick: Message?

    static func stickMessage(type: UInt8, _ s: StickSettings) -> Message {
        let keys = StickKeysEdit(profile: 0, type: type, settings: s).message.payload
        let options = StickOptionsEdit(profile: 0, settings: s).message.payload
        // Type, release flag, four limits, options, then keys.
        return (.softwareAnalogSettings, [type, 0] + keys[2..<10] + options[1...] + keys[10...])
    }

    /// Releases everything, then returns to the onboard profiles.
    public static let leave: [Message] = [(.releaseSoftwareButtons, []), (.modeSwitch, [1])]

    public mutating func handle(_ event: DeviceEvent, at now: Double) -> [Message] {
        switch event {
        case .button(let id, true):
            guard let binding = bindings[id] else { return [] }
            var messages: [Message] = []
            switch states[id] {
            case .waiting, .active:
                return []
            case .betweenPresses(let since):
                if now - since <= binding.doubleDelay {
                    states[id] = .active(.double)
                    return press(id, binding, .double)
                }
                messages = tap(id, binding, now)
            case nil:
                break
            }
            if binding.hasLong || binding.hasDouble {
                states[id] = .waiting(since: now)
            } else {
                states[id] = .active(.single)
                messages += press(id, binding, .single)
            }
            return messages
        case .button(let id, false):
            guard let binding = bindings[id], let state = states.removeValue(forKey: id) else { return [] }
            switch state {
            case .active(let kind):
                return release(id, binding, kind)
            case .waiting:
                if binding.hasDouble {
                    states[id] = .betweenPresses(since: now)
                    return []
                }
                return tap(id, binding, now)
            case .betweenPresses:
                states[id] = state
                return []
            }
        case .releasedAll:
            states = [:]
            taps = []
            return []
        case .stick:
            return []
        }
    }

    /// Call often. Starts long presses, finishes delayed single presses and ends taps.
    public mutating func tick(at now: Double) -> [Message] {
        var messages: [Message] = []
        for (id, state) in states {
            guard let binding = bindings[id] else { continue }
            switch state {
            case .waiting(let since) where binding.hasLong:
                guard now - since >= binding.longDelay else { continue }
                states[id] = .active(.long)
                messages += press(id, binding, .long)
            case .waiting(let since):
                // Held too long to be the first half of a double press.
                guard now - since > binding.doubleDelay else { continue }
                states[id] = .active(.single)
                messages += press(id, binding, .single)
            case .betweenPresses(let since):
                guard now - since > binding.doubleDelay else { continue }
                states[id] = nil
                messages += tap(id, binding, now)
            case .active:
                continue
            }
        }
        for tap in taps where tap.end <= now { messages.append(Self.release(tap.id, tap.type)) }
        taps.removeAll { $0.end <= now }
        return messages
    }

    private mutating func press(_ id: UInt8, _ binding: Binding, _ kind: ButtonBind.Press) -> [Message] {
        // End an earlier tap first, so its release can't land on this press.
        let early = taps.filter { $0.id == id }.map { Self.release($0.id, $0.type) }
        taps.removeAll { $0.id == id }
        guard let action = binding.actions[Int(kind.rawValue)] else { return early }
        let hasOthers = kind == .single && (binding.hasLong || binding.hasDouble)
        return early + [(.softwareButton, Self.press(id, action, kind, hasOthers: hasOthers))]
    }

    private func release(_ id: UInt8, _ binding: Binding, _ kind: ButtonBind.Press) -> [Message] {
        // In hold mode the keypad decides when to let go.
        guard let action = binding.actions[Int(kind.rawValue)], !action.isHold else { return [] }
        return [Self.release(id, action.type)]
    }

    /// A single press that could only be recognized after the button was let go.
    private mutating func tap(_ id: UInt8, _ binding: Binding, _ now: Double) -> [Message] {
        guard let action = binding.actions[0] else { return [] }
        let messages = press(id, binding, .single)
        if !action.isHold { taps.append((id, action.type, now + Self.tapLength)) }
        return messages
    }

    static func release(_ id: UInt8, _ type: UInt8) -> Message { (.softwareButton, [0, type, 0, id, 0, 0]) }

    static func press(_ id: UInt8, _ action: ButtonAction, _ kind: ButtonBind.Press = .single, hasOthers: Bool = false) -> [UInt8] {
        let used = (action.keys + action.metas).filter { $0 != 0 }
        // Modifiers go first so they are down before the key.
        let isKeyboard = action.inputType == .keyboardKey
        let ordered = isKeyboard ? used.filter(KeyCode.isModifier) + used.filter { !KeyCode.isModifier($0) } : used
        var codes = ordered.prefix(7).map { Int($0) }
        codes += Array(repeating: 0, count: 7 - codes.count)
        var p: [UInt8] = [1, action.type, 0, id, hasOthers ? 1 : 0, action.isHold ? 1 : 0] + bigEndian(action.holdTime)
        p += [action.isTurbo ? 1 : 0] + bigEndian(action.turboInterval) + [kind.rawValue]
        return p + codes.flatMap(bigEndian)
    }
}
