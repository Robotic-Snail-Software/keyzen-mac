/// Decides what the keypad should type for each press while it is in software mode.
///
/// Handles single presses of keyboard, mouse and gamepad bindings. Long press, double press and macros need timing on
/// the host and are not supported.
public struct SoftwareEngine: Sendable {
    public typealias Message = (type: MessageType, payload: [UInt8])

    private let actions: [UInt8: ButtonAction]
    /// Buttons whose press is being held, with the binding type to release.
    private var held: [UInt8: UInt8] = [:]
    /// Buttons with a binding this engine does not run.
    public let unsupported: [UInt8]

    public init(profile: Profile) {
        var actions: [UInt8: ButtonAction] = [:], unsupported: [UInt8] = []
        var stick: Message?
        for input in profile.inputs where input.id != 21 {
            if case .stick(let settings) = input.body {
                stick = Self.stickMessage(type: input.types[0], settings)
                continue
            }
            guard case .button(let all, _, _) = input.body, let single = all.first else {
                unsupported.append(input.id)
                continue
            }
            if CopyPlan.isSupported(single) { actions[input.id] = single }
            let rest = all.dropFirst().contains { !CopyPlan.isEmpty($0) }
            if rest || (!CopyPlan.isSupported(single) && !CopyPlan.isEmpty(single)) { unsupported.append(input.id) }
        }
        self.actions = actions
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

    public mutating func handle(_ event: DeviceEvent) -> [Message] {
        switch event {
        case .button(let id, true):
            guard held[id] == nil, let action = actions[id] else { return [] }
            held[id] = action.type
            return [(.softwareButton, Self.press(id, action))]
        case .button(let id, false):
            guard let type = held.removeValue(forKey: id) else { return [] }
            return [(.softwareButton, [0, type, 0, id, 0, 0])]
        case .releasedAll:
            held = [:]
            return []
        case .stick:
            return []
        }
    }

    static func press(_ id: UInt8, _ action: ButtonAction) -> [UInt8] {
        var codes = (action.keys + action.metas).filter { $0 != 0 }.prefix(7).map { Int($0) }
        codes += Array(repeating: 0, count: 7 - codes.count)
        var p: [UInt8] = [1, action.type, 0, id, 0, action.isHold ? 1 : 0] + bigEndian(action.holdTime)
        p += [action.isTurbo ? 1 : 0] + bigEndian(action.turboInterval) + [0]
        return p + codes.flatMap(bigEndian)
    }
}
