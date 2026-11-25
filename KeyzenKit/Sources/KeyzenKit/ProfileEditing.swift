import Foundation

extension Profile {
    /// Pins of the Keyzen's inputs.
    private static let pins: [(id: UInt8, one: UInt8, two: UInt8)] = [
        (1, 2, 255), (2, 3, 255), (3, 4, 255), (4, 5, 255), (5, 8, 255), (6, 9, 255), (7, 10, 255), (8, 11, 255), (9, 14, 255),
        (10, 15, 255), (11, 16, 255), (12, 17, 255), (13, 13, 255), (14, 23, 255), (15, 24, 255), (16, 25, 255), (17, 26, 255),
        (18, 22, 255), (19, 27, 255), (20, 19, 255), (21, 0, 0), (22, 37, 255), (23, 32, 255), (24, 31, 30), (28, 34, 255),
        (29, 35, 255), (30, 36, 255), (31, 33, 255), (36, 6, 255), (37, 1, 255), (38, 7, 255), (41, 20, 255), (42, 28, 255),
        (43, 29, 255),
    ]

    /// A profile with no button bindings, a WASD stick and default lighting.
    public static func blank(name: String) -> Profile {
        let none = InputType.none.rawValue
        func keys(_ codes: [UInt16]) -> [[UInt16]] { codes.map { [$0, 0, 0] } }
        let digits = keys([0xF01E, 0xF01F, 0xF020, 0xF021])
        let stick = StickSettings(
            upperLimit: 0, lowerLimit: 0, angle: 0, sensitivity: 0, verticalCone: 45, horizontalCone: 45, isEightDirectional: false,
            leftKeys: keys([0xF01A, 0xF007, 0xF016, 0xF004]), rightKeys: keys([0xF052, 0xF04F, 0xF051, 0xF050]),
            leftDiagonals: digits, rightDiagonals: digits, mouseSensitivity: 5, analogThrottle: 0, isSmoothing: false,
            triggerMagnitude: 4, isCombined: false, isHoldTrigger: false, isAngleLock: false, invertX: false, invertY: false,
            combinedMagnitude: 6, holdMagnitude: 9, holdType: 1, holdKeys: [0xE002, 0, 0], rotateStickButtonID: 0,
            lockZoneAngle: 70, lockZoneSize: 30, isRightStick: false)
        var profile = Profile(index: 0, name: name, payloadVersion: ProfileAssembler.supportedVersion)
        profile.inputs = pins.map { pin in
            let isStick = pin.id == 24
            let first = isStick ? InputType.analogJoystickWithKeys.rawValue : pin.id == 21 ? InputType.toggle.rawValue : none
            let types = [first, none, none]
            let actions = types.map { ButtonAction(type: $0, keys: [0, 0, 0, 0], metas: [0, 0, 0]) }
            return Input(id: pin.id, pinOne: pin.one, pinTwo: pin.two, types: types,
                         body: isStick ? .stick(stick) : .button(actions, featureDelay: 500, doubleDelay: 150), bytes: [])
        }
        let color = RGB(r: 55, g: 173, b: 173)
        profile.settings = ProfileSettings(
            sensitivityIndex: 2, sensitivities: [500, 2500, 5000, 10000, 15000], sensorOn: true, sensorAngle: 0,
            ledColors: [color, color, color], ledsOn: [true, true, true], ledEffect: 1, ledBrightness: 50)
        return profile
    }
}

extension ProfileDocument {
    public static let maximumNameLength = 30

    /// Nil when the other app would reject the name.
    public static func validName(_ text: String) -> String? {
        let name = text.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, name.count <= maximumNameLength,
              name.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value < 0x100 && !(0x7F...0x9F).contains($0.value) }) else { return nil }
        return name
    }

    public func renamed(_ name: String) -> ProfileDocument {
        var copy = self
        copy.json["name"] = .string(name)
        return copy
    }

    /// A copy with its own id.
    public func duplicated(name: String) -> ProfileDocument {
        var copy = renamed(name)
        copy.id = UUID().uuidString.lowercased()
        copy.json["id"] = .string(copy.id)
        return copy
    }

    /// Applies edits and leaves everything they do not cover as it was. Nil when an edit does not apply.
    public func applying(_ edits: [any OnboardEdit]) throws -> ProfileDocument? {
        var copy = self
        for edit in edits {
            var profile = AzeronFile.profile(from: copy)
            guard edit.apply(to: &profile) else { return nil }
            switch edit {
            case let bind as ButtonBind:
                guard try copy.merge(bind.button, from: profile, keeping: { key in
                    let suffix = ["", "Long", "Double"][Int(bind.press.rawValue)]
                    if key == "types" { return true }
                    if key == "featureDelay" { return bind.press == .long }
                    if key == "doubleDelay" { return bind.press == .double }
                    return ["keyValues", "metaValues", "isHold", "holdTime", "isTurbo", "turboInterval"].contains { key == $0 + suffix }
                }, press: Int(bind.press.rawValue)) else { return nil }
            case is StickKeysEdit, is StickOptionsEdit:
                guard try copy.merge(24, from: profile, keeping: { $0 == "types" || $0 == "analogSettings" }, press: 0) else { return nil }
            case is LightingEdit:
                guard let settings = profile.settings, case .object(let new) = AzeronFile.settingsJSON(settings) else { return nil }
                var old: [String: JSONValue] = [:]
                if case .object(let existing)? = copy.json["profileSettings"] { old = existing }
                old["ledSettings"] = new["ledSettings"]
                copy.json["profileSettings"] = .object(old)
            case let rename as RenameEdit:
                copy = copy.renamed(rename.name)
            default:
                return nil
            }
        }
        return copy
    }

    private mutating func merge(_ id: UInt8, from profile: Profile, keeping: (String) -> Bool, press: Int) throws -> Bool {
        guard var inputs = json["inputs"]?.array, let i = inputs.firstIndex(where: { $0["id"]?.int == Int(id) }),
              case .object(var object) = inputs[i], var input = profile.inputs.first(where: { $0.id == id }) else { return false }
        // Only the edited action is converted, so others may be of kinds this app can't write.
        if case .button(var actions, let feature, let double) = input.body {
            for j in actions.indices where j != press {
                actions[j] = ButtonAction(type: InputType.none.rawValue, keys: [0, 0, 0, 0], metas: [0, 0, 0])
            }
            actions[press].keys += Array(repeating: 0, count: max(0, 4 - actions[press].keys.count))
            actions[press].metas += Array(repeating: 0, count: max(0, 3 - actions[press].metas.count))
            input.body = .button(actions, featureDelay: feature, doubleDelay: double)
        }
        guard case .object(let new) = try AzeronFile.inputJSON(input) else { return false }
        for (key, value) in new where keeping(key) {
            if key == "types" {
                var types = object["types"]?.array ?? []
                while types.count < 3 { types.append(.string(String(InputType.none.rawValue))) }
                types[press] = .string(String(input.types[press]))
                object["types"] = .array(types)
            } else if key == "analogSettings", case .object(var old)? = object[key], case .object(let settings) = value {
                old.merge(settings) { $1 }
                object[key] = .object(old)
            } else {
                object[key] = value
            }
        }
        inputs[i] = .object(object)
        json["inputs"] = .array(inputs)
        return true
    }
}
