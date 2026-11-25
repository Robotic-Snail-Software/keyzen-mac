/// The edits that make an onboard profile match another profile.
public struct CopyPlan: Sendable {
    public private(set) var edits: [any OnboardEdit] = []
    /// Buttons whose bindings can't be stored by this app. They are cleared.
    public private(set) var cleared: [UInt8] = []

    /// Bindings whose layout has been checked on hardware.
    static func isSupported(_ action: ButtonAction) -> Bool {
        switch action.inputType {
        case .keyboardKey: (action.keys + action.metas).contains { $0 != 0 }
        case .mouseButton, .xinputButton, .directInput, .directInputDpad: action.keys.contains { $0 != 0 }
        default: false
        }
    }

    static func isEmpty(_ action: ButtonAction) -> Bool { action.inputType == .some(.none) || action.inputType == .disabled || action.type == 0 }

    /// `exact` also reproduces how empty actions are stored, for putting a profile back.
    public init(from source: Profile, onto target: Profile, exact: Bool = false) {
        let index = target.index
        var name = String(String.UnicodeScalarView(source.name.unicodeScalars.filter { (0x20...0x7E).contains($0.value) }))
        name = String(name.prefix(RenameEdit.maximumLength))
        if name != target.name, let edit = RenameEdit(profile: index, name: name) { edits.append(edit) }
        for input in target.inputs where input.id != 21 {
            guard let wanted = source.inputs.first(where: { $0.id == input.id }) else { continue }
            switch (input.body, wanted.body) {
            case (.button(let old, let oldFeature, let oldDouble), .button(let new, let feature, let double)) where old.count == 3 && new.count == 3:
                for (i, press) in [ButtonBind.Press.single, .long, .double].enumerated() {
                    var action = new[i]
                    if !Self.isSupported(action), !(exact && Self.isEmpty(action)) {
                        if !Self.isEmpty(action), !cleared.contains(input.id) { cleared.append(input.id) }
                        if Self.isEmpty(old[i]) { continue }
                        action = ButtonAction(type: (press == .single ? InputType.disabled : .none).rawValue)
                    }
                    var bind = ButtonBind(profile: index, button: input.id, press: press, pinOne: input.pinOne, pinTwo: input.pinTwo, action: action)
                    let isAssigned = !Self.isEmpty(action) || exact
                    bind.featureDelay = press == .long && isAssigned ? feature : oldFeature
                    bind.doubleDelay = press == .double && isAssigned ? double : oldDouble
                    var changed = target
                    if bind.apply(to: &changed), changed != target { edits.append(bind) }
                }
            case (.stick(let old), .stick(let new)):
                let keys = StickKeysEdit(profile: index, type: wanted.types[0], settings: new)
                let options = StickOptionsEdit(profile: index, settings: new)
                var changed = target
                if keys.apply(to: &changed), changed != target { edits.append(keys) }
                if !Self.sameOptions(old, new) { edits.append(options) }
            default:
                cleared.append(input.id)
            }
        }
        if let settings = source.settings, let current = target.settings {
            let light = LightingEdit(profile: index, settings: settings)
            if light != LightingEdit(profile: index, settings: current) { edits.append(light) }
        }
    }

    private static func sameOptions(_ a: StickSettings, _ b: StickSettings) -> Bool {
        var b = b
        (b.upperLimit, b.lowerLimit, b.angle, b.sensitivity) = (a.upperLimit, a.lowerLimit, a.angle, a.sensitivity)
        (b.leftKeys, b.rightKeys, b.leftDiagonals, b.rightDiagonals) = (a.leftKeys, a.rightKeys, a.leftDiagonals, a.rightDiagonals)
        return a == b
    }

    /// The state expected after every edit, or nil if one does not apply.
    public static func expected(_ before: [Profile], after edits: [any OnboardEdit]) -> [Profile]? {
        var profiles = before
        for edit in edits {
            guard let i = profiles.firstIndex(where: { $0.index == edit.profile }), edit.apply(to: &profiles[i]) else { return nil }
        }
        return profiles
    }

    /// Compares decoded contents and ignores raw bytes that were decoded.
    public static func matches(_ a: [Profile], _ b: [Profile]) -> Bool { comparable(a) == comparable(b) }

    static func comparable(_ profiles: [Profile]) -> [Profile] {
        profiles.map { p in
            var p = p
            for j in p.inputs.indices where p.inputs[j].body != .raw { p.inputs[j].bytes = [] }
            return p
        }
    }
}

/// Sends edits, checks them with one read, and puts the profiles back if the result is wrong.
public enum EditSession {
    public enum Outcome: Sendable { case verified([Profile]), restored([Profile]), failed([Profile]) }
    public enum SessionError: Error { case deviceChanged, notApplicable }

    public static func run(_ edits: [any OnboardEdit], expecting before: [Profile], on device: KeyzenDevice) throws -> Outcome {
        guard let expected = CopyPlan.expected(before, after: edits) else { throw SessionError.notApplicable }
        // Refuse to write over a device that changed since it was shown.
        guard try device.readProfiles() == before else { throw SessionError.deviceChanged }
        for edit in edits { try send(edit, device) }
        var after = try device.readProfiles()
        if CopyPlan.matches(expected, after) { return .verified(after) }
        for index in Set(edits.map(\.profile)) {
            guard let old = before.first(where: { $0.index == index }), let now = after.first(where: { $0.index == index }) else { continue }
            for edit in CopyPlan(from: old, onto: now, exact: true).edits { try send(edit, device) }
        }
        after = try device.readProfiles()
        return CopyPlan.matches(before, after) ? .restored(after) : .failed(after)
    }

    private static func send(_ edit: any OnboardEdit, _ device: KeyzenDevice) throws {
        try device.send(edit.message.type, payload: edit.message.payload)
        device.waitForReply(to: edit.message.type, timeout: 1)
    }
}
