/// Message identifiers carried in byte 2 of every packet.
public enum MessageType: UInt8, CaseIterable, Sendable {
    case keypadStatus = 1
    case keypadDetails = 2
    case keypadDetailsSave = 3
    case profilePayload = 4
    case firmwareVersion = 5
    case modeSwitch = 6
    case ledState = 7
    case setThrottleType = 8
    case setLEDBrightness = 9
    case buttonBind = 10
    case onboardCopy = 11
    case reset = 12
    case dfu = 13
    case hardwareProfileIndex = 14
    case pureAnalog = 15
    case profileName = 16
    case legacyModeSwitch = 17
    case pingDevice = 18
    case getAllGlobalMouseSettings = 19
    case setGlobalMouseSensorState = 20
    case setGlobalMouseSensorSensitivity = 21
    case setGlobalMouseSensorAngle = 22
    case setMouseSensorSensitivitySettings = 23
    case setMouseSensorStateSettings = 24
    case setMouseSensorAngleSettings = 25
    case switchProfile = 26
    case addProfile = 27
    case deleteProfile = 28
    case checkProfile = 29
    case requestProfile = 30
    case profileLimit = 31
    case softwareButton = 32
    case rightAnalog = 33
    case setThrottleValue = 34
    case analogCalibrationData = 35
    case switchButtonState = 36
    case dpiButtonState = 37
    case softwareAnalogSettings = 38
    case softwareButtonWheel = 39
    case onboardProfileSettingsCopy = 40
    case updateDeviceID = 41
    case releaseSoftwareButtons = 42
    case profileInputPiece = 43
    case ledEffect = 44
    case analogBind = 45
    case profilePayloadV2 = 46
    case rgbLEDState = 47
    case setAnalogThrottle = 48
    case setGlobalAngle = 49
    case advancedAnalogBind = 50
    case toggleAnalogPosition = 51
    case releasedAllButtons = 52
    case deviceDiagnostics = 53
    case defaultLEDColor = 54
    case joystickPosition = 55
    case pureJoystickPosition = 56
    case buttonPosition = 57
    case setLEDSleepBehavior = 58
    case checkDevice = 59
    case softwareMouseWheelSettings = 60

    /// Messages that restart the keypad or put it into its bootloader.
    public var isDisruptive: Bool { self == .reset || self == .dfu }
}
