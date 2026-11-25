public enum InputType: UInt8, Sendable {
    case keyboardKey = 1, toggle, analogJoystick, analogJoystickWithKeys, directInput, disabled
    case stickKeysUp, stickKeysRight, stickKeysDown, stickKeysLeft, none, directInputDpad
    case toggleAnalog, toggleAnalogShort, mouseButton, macro
    case stickAndKeysUp, stickAndKeysRight, stickAndKeysDown, stickAndKeysLeft
    case xinputJoystick, xinputButton, xinputTrigger, switchProfile
    case driftUp, driftRight, driftDown, driftLeft
    case mouseWheelUp, mouseWheelDown, mouseWheelTrigger, profileWheelModifier, dpiUp, dpiDown
    case buttonMouseWheel, analogWheel, inputSequence, mediaKeys, xinputJoystickAndKeys, joystickMouse, profileSwitchButton

    var isWheel: Bool { self == .mouseWheelUp || self == .mouseWheelDown || self == .mouseWheelTrigger }
    var usesStickRecord: Bool {
        switch self {
        case .analogJoystick, .xinputJoystick, .xinputJoystickAndKeys, .analogJoystickWithKeys, .analogWheel, .joystickMouse: true
        default: false
        }
    }
}

public struct RGB: Equatable, Sendable {
    public var r, g, b: UInt8
    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }
}

public struct ProfileSettings: Equatable, Sendable {
    public var sensitivityIndex: Int
    public var sensitivities: [Int]
    public var sensorOn: Bool
    public var sensorAngle: Int
    /// Colors as stored on the device, before the vendor app's inverse gamma table.
    public var ledColors: [RGB]
    public var ledsOn: [Bool]
    public var ledEffect: UInt8
    public var ledBrightness: UInt8
}

/// One of a button's three actions (press, long press, double press). Values are raw device codes.
public struct ButtonAction: Equatable, Sendable {
    public var type: UInt8
    public var keys: [UInt16] = []
    public var metas: [UInt16] = []
    public var isHold = false
    public var holdTime = 0
    public var isTurbo = false
    public var turboInterval = 0
    public var inputType: InputType? { InputType(rawValue: type) }

    public init(type: UInt8, keys: [UInt16] = [], metas: [UInt16] = []) {
        self.type = type
        self.keys = keys
        self.metas = metas
    }
}

public struct StickSettings: Equatable, Sendable {
    public var upperLimit, lowerLimit, angle, sensitivity: Int
    public var verticalCone, horizontalCone: UInt8
    public var isEightDirectional: Bool
    /// Up, right, down, left.
    public var leftKeys, rightKeys: [[UInt16]]
    /// Up-right, up-left, down-left, down-right.
    public var leftDiagonals, rightDiagonals: [[UInt16]]
    public var mouseSensitivity, analogThrottle: UInt8
    public var isSmoothing: Bool
    public var triggerMagnitude: UInt8
    public var isCombined, isHoldTrigger, isAngleLock, invertX, invertY: Bool
    public var combinedMagnitude, holdMagnitude, holdType: UInt8
    public var holdKeys: [UInt16]
    public var rotateStickButtonID, lockZoneAngle, lockZoneSize: UInt8
    public var isRightStick: Bool
}

public struct WheelSettings: Equatable, Sendable {
    public var subType: UInt8
    public var keys, metas: [UInt16]
    public var scrollSpeed, scrollThreshold: UInt8
    public var isSmooth: Bool
}

public struct Input: Equatable, Sendable {
    public enum Body: Equatable, Sendable {
        case button([ButtonAction], featureDelay: Int, doubleDelay: Int)
        case stick(StickSettings)
        case wheel(WheelSettings)
        /// A layout that has not been verified; bytes are kept untouched.
        case raw
    }
    public var id, pinOne, pinTwo: UInt8
    public var types: [UInt8]
    public var body: Body
    public var bytes: [UInt8]
}

public struct Profile: Equatable, Sendable, Identifiable {
    public var id: UInt8 { index }
    public var index: UInt8
    public var name: String
    public var payloadVersion: UInt8
    public var settings: ProfileSettings?
    public var inputs: [Input] = []
}
