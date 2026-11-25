import Foundation

/// A change to one onboard profile that can be checked by reading the profiles back.
public protocol OnboardEdit: Sendable {
    /// The onboard profile this changes.
    var profile: UInt8 { get }
    var message: (type: MessageType, payload: [UInt8]) { get }
    /// Makes the same change to a decoded profile. Returns false if it does not apply.
    func apply(to profile: inout Profile) -> Bool
}

extension OnboardEdit {
    /// True when `after` differs from `before` by exactly this edit.
    public func explains(before: [Profile], after: [Profile]) -> Bool {
        guard let expected = CopyPlan.expected(before, after: [self]) else { return false }
        return CopyPlan.matches(expected, after)
    }
}

func bigEndian(_ value: Int) -> [UInt8] { [UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)] }

public struct RenameEdit: OnboardEdit, Equatable {
    /// The keypad stores 20 bytes including a terminator.
    public static let maximumLength = 19
    public let profile: UInt8
    public let name: String

    /// Nil when the keypad can't store the name.
    public init?(profile: UInt8, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed.count <= Self.maximumLength,
              trimmed.unicodeScalars.allSatisfy({ (0x20...0x7E).contains($0.value) }) else { return nil }
        self.profile = profile
        self.name = trimmed
    }

    public var message: (type: MessageType, payload: [UInt8]) { (.profileName, [profile, UInt8(name.utf8.count)] + name.utf8) }

    public func apply(to p: inout Profile) -> Bool { p.name = name; return true }
}

public struct LightingEdit: OnboardEdit, Equatable {
    public let profile: UInt8
    /// Stored colors, as in `ProfileSettings`.
    public var colors: [RGB]
    public var isOn: [Bool]
    public var effect, brightness: UInt8

    public init(profile: UInt8, settings: ProfileSettings) {
        self.profile = profile
        colors = settings.ledColors
        isOn = settings.ledsOn
        effect = settings.ledEffect
        brightness = settings.ledBrightness
    }

    public var message: (type: MessageType, payload: [UInt8]) {
        (.rgbLEDState, [profile, effect] + colors.flatMap { [$0.r, $0.g, $0.b] } + isOn.map { $0 ? 1 : 0 } + [brightness])
    }

    public func apply(to p: inout Profile) -> Bool {
        guard p.settings != nil, colors.count == 3, isOn.count == 3 else { return false }
        p.settings?.ledColors = colors
        p.settings?.ledsOn = isOn
        p.settings?.ledEffect = effect
        p.settings?.ledBrightness = brightness
        return true
    }
}

/// Stick type, angle, limits and direction keys.
public struct StickKeysEdit: OnboardEdit, Equatable {
    public let profile, type: UInt8
    public var settings: StickSettings

    public init(profile: UInt8, type: UInt8, settings: StickSettings) {
        self.profile = profile
        self.type = type
        self.settings = settings
    }

    public var message: (type: MessageType, payload: [UInt8]) {
        let s = settings
        let limits = [s.upperLimit, s.lowerLimit, s.angle, s.sensitivity].flatMap(bigEndian)
        let keys = [s.leftKeys, s.rightKeys, s.leftDiagonals, s.rightDiagonals].flatMap { $0.flatMap { $0 } }
        return (.analogBind, [profile, type] + limits + keys.flatMap { bigEndian(Int($0)) })
    }

    public func apply(to p: inout Profile) -> Bool {
        guard let i = p.inputs.firstIndex(where: { $0.id == 24 }), case .stick(var s) = p.inputs[i].body else { return false }
        (s.upperLimit, s.lowerLimit, s.angle, s.sensitivity) = (settings.upperLimit, settings.lowerLimit, settings.angle, settings.sensitivity)
        (s.leftKeys, s.rightKeys) = (settings.leftKeys, settings.rightKeys)
        (s.leftDiagonals, s.rightDiagonals) = (settings.leftDiagonals, settings.rightDiagonals)
        p.inputs[i].types[0] = type
        p.inputs[i].body = .stick(s)
        return true
    }
}

/// Everything about the stick that `StickKeysEdit` does not cover.
public struct StickOptionsEdit: OnboardEdit, Equatable {
    public let profile: UInt8
    public var settings: StickSettings

    public init(profile: UInt8, settings: StickSettings) {
        self.profile = profile
        self.settings = settings
    }

    public var message: (type: MessageType, payload: [UInt8]) {
        let s = settings
        func flag(_ b: Bool) -> UInt8 { b ? 1 : 0 }
        var p = [profile, s.verticalCone, s.horizontalCone, flag(s.isEightDirectional), s.mouseSensitivity, s.analogThrottle]
        p += [flag(s.isSmoothing), s.triggerMagnitude, flag(s.isCombined), s.combinedMagnitude]
        p += [flag(s.isHoldTrigger), s.holdMagnitude, s.holdType] + s.holdKeys.flatMap { bigEndian(Int($0)) }
        p += [s.rotateStickButtonID, flag(s.isAngleLock), s.lockZoneAngle, s.lockZoneSize]
        p += [flag(s.isRightStick), flag(s.invertX), flag(s.invertY)]
        return (.advancedAnalogBind, p)
    }

    public func apply(to p: inout Profile) -> Bool {
        guard let i = p.inputs.firstIndex(where: { $0.id == 24 }), case .stick(let old) = p.inputs[i].body else { return false }
        var s = settings
        (s.upperLimit, s.lowerLimit, s.angle, s.sensitivity) = (old.upperLimit, old.lowerLimit, old.angle, old.sensitivity)
        (s.leftKeys, s.rightKeys) = (old.leftKeys, old.rightKeys)
        (s.leftDiagonals, s.rightDiagonals) = (old.leftDiagonals, old.rightDiagonals)
        p.inputs[i].body = .stick(s)
        return true
    }
}
