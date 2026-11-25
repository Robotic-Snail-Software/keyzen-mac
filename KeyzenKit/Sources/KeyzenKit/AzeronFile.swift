import Foundation

/// A profile in the Windows and Linux app's JSON format, stored without losing unknown fields.
public struct ProfileDocument: Equatable, Sendable, Identifiable {
    public var json: [String: JSONValue]
    public var id: String
    public var name: String { json["name"]?.text ?? "" }

    init?(_ value: JSONValue) {
        guard case .object(let object) = value, let inputs = object["inputs"]?.array, !inputs.isEmpty else { return nil }
        json = object
        id = object["id"]?.text.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString.lowercased()
    }
}

/// Reads and writes the `{ "version": ..., "profiles": [...] }` files exported by the Windows and Linux app.
public enum AzeronFile {
    public enum FileError: Error, Equatable {
        case notAProfileFile, noProfiles, legacyFormat, tooLarge
        case unsupportedBinding(button: UInt8, type: UInt8)
    }

    static let maximumSize = 20_000_000
    /// The app version whose format this follows.
    static let formatVersion = "2.0.3"

    /// Reads a JSON export or a ZIP archive. Images in an archive are ignored.
    public static func read(_ data: Data) throws -> [ProfileDocument] {
        guard data.count <= maximumSize else { throw FileError.tooLarge }
        if ZipReader.isZip(data) {
            let files: [(name: String, data: Data)]
            do {
                files = try ZipReader.entries(data, limit: maximumSize) {
                    $0.lowercased().hasSuffix(".json") && !$0.split(separator: "/").contains { $0.hasPrefix(".") || $0 == "__MACOSX" }
                }
            } catch ZipReader.ZipError.tooLarge {
                throw FileError.tooLarge
            } catch {
                throw FileError.notAProfileFile
            }
            let documents = files.flatMap { (try? readJSON($0.data)) ?? [] }
            guard !documents.isEmpty else { throw FileError.noProfiles }
            return documents
        }
        return try readJSON(data)
    }

    private static func readJSON(_ data: Data) throws -> [ProfileDocument] {
        guard let value = try? JSONDecoder().decode(JSONValue.self, from: data) else { throw FileError.notAProfileFile }
        if value.array != nil { throw FileError.legacyFormat }
        guard let list = value["profiles"]?.array else { throw FileError.notAProfileFile }
        let documents = list.compactMap(ProfileDocument.init)
        guard !documents.isEmpty else { throw FileError.noProfiles }
        return documents
    }

    public static func write(_ documents: [ProfileDocument]) throws -> Data {
        let profiles = documents.map { d -> JSONValue in
            var json = d.json
            json["id"] = .string(d.id)
            // Images are not part of a JSON export.
            for key in ["profileIconId", "profileBackgroundImageId"] where json[key] != nil { json[key] = .string("") }
            return .object(json)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(JSONValue.object(["version": .string(formatVersion), "profiles": .array(profiles)]))
    }

    // MARK: Onboard profile to document

    public static func document(from profile: Profile, id: String = UUID().uuidString.lowercased(), now: Date = .now) throws -> ProfileDocument {
        let date = JSONValue.string(now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true)
            .timeZone(separator: .omitted)))
        // The importer rejects names outside Latin-1.
        let latin = String(String.UnicodeScalarView(profile.name.unicodeScalars.filter { $0.value < 256 }))
        var json: [String: JSONValue] = [
            "id": .string(id), "name": .string(latin.isEmpty ? "Profile" : latin),
            "version": .int(1), "isSoftware": .bool(true), "isFavorite": .bool(false), "profileTags": .array([]),
            "metaData": .object([
                "schemeName": .string("azeron-profile-v1"), "device": .int(Int(FirmwareInfo.keyzenDeviceType)),
                "createdAt": date, "createdBy": .string("Configurator for the Azeron Keyzen"), "changedLogs": .array([]),
            ]),
            "inputs": .array(try profile.inputs.map(inputJSON)),
        ]
        if let s = profile.settings { json["profileSettings"] = settingsJSON(s) }
        guard let document = ProfileDocument(.object(json)) else { throw FileError.noProfiles }
        return document
    }

    static func inputJSON(_ input: Input) throws -> JSONValue {
        func strings(_ n: Int) -> JSONValue { .array(Array(repeating: .string("0"), count: n)) }
        let macro = JSONValue.object(["repeat": .bool(false), "steps": .array([]), "v": .int(1)])
        var json: [String: JSONValue] = [
            "id": .int(Int(input.id)), "pinOne": .int(Int(input.pinOne)), "pinTwo": .int(Int(input.pinTwo)),
            "types": .array(input.types.map { .string(String($0 == 0 ? InputType.none.rawValue : $0)) }),
            "macro": macro, "longMacro": macro, "doubleMacro": macro,
            "sequenceTriggerSettings": .object(["isPingPongLoop": .bool(false), "sequenceSteps": .array([])]),
            "x": .int(0), "y": .int(0), "interval": .int(0), "yInterval": .int(0),
            "featureDelay": .int(500), "doubleDelay": .int(150),
        ]
        for suffix in ["", "Long", "Double"] {
            json["keyValues" + suffix] = strings(4)
            json["metaValues" + suffix] = strings(3)
            json["isHold" + suffix] = .bool(false)
            json["holdTime" + suffix] = .int(0)
            json["isTurbo" + suffix] = .bool(false)
            json["turboInterval" + suffix] = .int(0)
        }
        switch input.body {
        case .button(let actions, let feature, let double):
            json["featureDelay"] = .int(feature)
            json["doubleDelay"] = .int(double)
            for (action, suffix) in zip(actions, ["", "Long", "Double"]) {
                func value(_ code: UInt16) throws -> JSONValue {
                    switch action.inputType {
                    case .keyboardKey:
                        guard let name = AzeronKeys.name(code) else { throw FileError.unsupportedBinding(button: input.id, type: action.type) }
                        return .string(name)
                    case .some(.none), .disabled, .toggle, nil:
                        guard code == 0, action.inputType != nil || action.type == 0 else {
                            throw FileError.unsupportedBinding(button: input.id, type: action.type)
                        }
                        return .string("0")
                    case .mouseButton, .xinputButton, .directInput, .directInputDpad, .mediaKeys:
                        return .string(String(code))
                    default:
                        throw FileError.unsupportedBinding(button: input.id, type: action.type)
                    }
                }
                json["keyValues" + suffix] = .array(try action.keys.map(value))
                json["metaValues" + suffix] = .array(try action.metas.map(value))
                json["isHold" + suffix] = .bool(action.isHold)
                json["holdTime" + suffix] = .int(action.holdTime)
                json["isTurbo" + suffix] = .bool(action.isTurbo)
                json["turboInterval" + suffix] = .int(action.turboInterval)
            }
        case .stick(let s):
            json["analogSettings"] = try stickJSON(s, input)
        case .wheel, .raw:
            throw FileError.unsupportedBinding(button: input.id, type: input.types.first ?? 0)
        }
        return .object(json)
    }

    private static let directions = ["up", "right", "down", "left"]
    private static let diagonals = ["up_right", "up_left", "down_left", "down_right"]

    private static func stickJSON(_ s: StickSettings, _ input: Input) throws -> JSONValue {
        func unsupported() -> FileError { .unsupportedBinding(button: input.id, type: input.types.first ?? 0) }
        func group(_ keys: [[UInt16]], _ names: [String]) throws -> JSONValue {
            .object(Dictionary(uniqueKeysWithValues: try zip(names, keys).map { name, codes in
                (name, .array(try codes.map { code in
                    if code == 0 { return .int(0) }
                    guard let key = AzeronKeys.name(code) else { throw unsupported() }
                    return .string(key)
                }))
            }))
        }
        let hold: [JSONValue]
        if s.holdType == InputType.keyboardKey.rawValue {
            hold = try s.holdKeys.map { code in
                guard let key = AzeronKeys.name(code) else { throw unsupported() }
                return .string(key)
            }
        } else {
            guard s.holdKeys.allSatisfy({ $0 == 0 }) else { throw unsupported() }
            hold = s.holdKeys.map { _ in .string("0") }
        }
        return .object([
            "angle": .int(s.angle), "lowerLimit": .int(s.lowerLimit), "upperLimit": .int(s.upperLimit), "sensitivity": .int(s.sensitivity),
            "analogKeys": .object(["left": try group(s.leftKeys, directions), "right": try group(s.rightKeys, directions)]),
            "diagonalKeys": .object(["left": try group(s.leftDiagonals, diagonals), "right": try group(s.rightDiagonals, diagonals)]),
            "analogCones": .object(["verticalCone": .int(Int(s.verticalCone)), "horizontalCone": .int(Int(s.horizontalCone))]),
            "isEightDirectionalTrigger": .bool(s.isEightDirectional), "mouseSensitivity": .int(Int(s.mouseSensitivity)),
            "analogThrottle": .int(Int(s.analogThrottle)), "isAnalogSmoothing": .bool(s.isSmoothing),
            "triggerMagnitude": .int(Int(s.triggerMagnitude)), "isCombinedAnalog": .bool(s.isCombined),
            "combinedAnalogMagnitude": .int(Int(s.combinedMagnitude)), "isHoldTrigger": .bool(s.isHoldTrigger),
            "holdMagnitude": .int(Int(s.holdMagnitude)), "holdType": .string(String(s.holdType)), "holdKeyValues": .array(hold),
            "rotateStickButtonId": .int(Int(s.rotateStickButtonID)), "isAngleLock": .bool(s.isAngleLock),
            "lockZoneAngle": .int(Int(s.lockZoneAngle)), "lockZoneSize": .int(Int(s.lockZoneSize)),
            "isRightAnalog": .bool(s.isRightStick), "invertXAxis": .bool(s.invertX), "invertYAxis": .bool(s.invertY),
        ])
    }

    static func settingsJSON(_ s: ProfileSettings) -> JSONValue {
        .object([
            "profileSensitivitySettings": .object([
                "currentSensitivityIndex": .int(s.sensitivityIndex), "sensitivityValues": .array(s.sensitivities.map { .int($0) }),
            ]),
            "isSensorOn": .bool(s.sensorOn), "mouseSensorAngle": .int(s.sensorAngle),
            "ledSettings": .object([
                "ledState": .array(s.ledColors.map { c in
                    let d = LEDGamma.display(c)
                    return .object(["r": .int(Int(d.r)), "g": .int(Int(d.g)), "b": .int(Int(d.b))])
                }),
                "isLedsOn": .array(s.ledsOn.map { .bool($0) }),
                "ledEffect": .int(Int(s.ledEffect)), "ledBrightness": .int(Int(s.ledBrightness)),
            ]),
        ])
    }

    // MARK: Document to profile

    /// A best effort view of a document. Bindings that are not understood keep their type and have no keys.
    public static func profile(from document: ProfileDocument) -> Profile {
        var profile = Profile(index: 0, name: document.name, payloadVersion: 0)
        // Ids must be unique. A file may repeat one; the first wins.
        var seen = Set<UInt8>()
        profile.inputs = (document.json["inputs"]?.array ?? []).compactMap(input).filter { seen.insert($0.id).inserted }
        profile.settings = document.json["profileSettings"].flatMap(settings)
        return profile
    }

    private static func byte(_ v: JSONValue?, _ fallback: UInt8 = 0) -> UInt8 { v?.int.flatMap(UInt8.init(exactly:)) ?? fallback }
    private static func word(_ v: JSONValue?) -> Int { min(max(v?.int ?? 0, -32768), 65535) }

    private static func codes(_ v: JSONValue?, _ n: Int, keyboard: Bool) -> [UInt16] {
        let found = (v?.array ?? []).prefix(n).map { item -> UInt16 in
            guard let text = item.text else { return 0 }
            return (keyboard ? AzeronKeys.code(text) : UInt16(text)) ?? 0
        }
        return found + Array(repeating: 0, count: n - found.count)
    }

    private static func input(_ json: JSONValue) -> Input? {
        guard let id = json["id"]?.int.flatMap(UInt8.init(exactly:)), id != 0 else { return nil }
        var types = (json["types"]?.array ?? []).prefix(3).map { byte($0, InputType.none.rawValue) }
        types += Array(repeating: InputType.none.rawValue, count: 3 - types.count)
        let body: Input.Body
        if InputType(rawValue: types[0])?.usesStickRecord == true, let a = json["analogSettings"] {
            body = .stick(stick(a))
        } else {
            let actions = zip(types, ["", "Long", "Double"]).map { type, suffix -> ButtonAction in
                let isKey = type == InputType.keyboardKey.rawValue
                var action = ButtonAction(type: type, keys: codes(json["keyValues" + suffix], 4, keyboard: isKey),
                                          metas: codes(json["metaValues" + suffix], 3, keyboard: isKey))
                action.isHold = json["isHold" + suffix]?.bool ?? false
                action.holdTime = word(json["holdTime" + suffix])
                action.isTurbo = json["isTurbo" + suffix]?.bool ?? false
                action.turboInterval = word(json["turboInterval" + suffix])
                return action
            }
            body = .button(actions, featureDelay: word(json["featureDelay"]), doubleDelay: word(json["doubleDelay"]))
        }
        return Input(id: id, pinOne: byte(json["pinOne"], 255), pinTwo: byte(json["pinTwo"], 255), types: types, body: body, bytes: [])
    }

    private static func stick(_ a: JSONValue) -> StickSettings {
        func group(_ v: JSONValue?, _ names: [String]) -> [[UInt16]] { names.map { codes(v?[$0], 3, keyboard: true) } }
        let holdType = byte(a["holdType"], 1)
        return StickSettings(
            upperLimit: word(a["upperLimit"]), lowerLimit: word(a["lowerLimit"]), angle: word(a["angle"]), sensitivity: word(a["sensitivity"]),
            verticalCone: byte(a["analogCones"]?["verticalCone"], 45), horizontalCone: byte(a["analogCones"]?["horizontalCone"], 45),
            isEightDirectional: a["isEightDirectionalTrigger"]?.bool ?? false,
            leftKeys: group(a["analogKeys"]?["left"], directions), rightKeys: group(a["analogKeys"]?["right"], directions),
            leftDiagonals: group(a["diagonalKeys"]?["left"], diagonals), rightDiagonals: group(a["diagonalKeys"]?["right"], diagonals),
            mouseSensitivity: byte(a["mouseSensitivity"], 5), analogThrottle: byte(a["analogThrottle"]),
            isSmoothing: a["isAnalogSmoothing"]?.bool ?? false, triggerMagnitude: byte(a["triggerMagnitude"], 4),
            isCombined: a["isCombinedAnalog"]?.bool ?? false, isHoldTrigger: a["isHoldTrigger"]?.bool ?? false,
            isAngleLock: a["isAngleLock"]?.bool ?? false, invertX: a["invertXAxis"]?.bool ?? false, invertY: a["invertYAxis"]?.bool ?? false,
            combinedMagnitude: byte(a["combinedAnalogMagnitude"], 6), holdMagnitude: byte(a["holdMagnitude"], 9), holdType: holdType,
            holdKeys: codes(a["holdKeyValues"], 3, keyboard: holdType == InputType.keyboardKey.rawValue),
            rotateStickButtonID: byte(a["rotateStickButtonId"]), lockZoneAngle: byte(a["lockZoneAngle"], 70),
            lockZoneSize: byte(a["lockZoneSize"], 30), isRightStick: a["isRightAnalog"]?.bool ?? false)
    }

    private static func settings(_ json: JSONValue) -> ProfileSettings? {
        let sensitivity = json["profileSensitivitySettings"], led = json["ledSettings"]
        func padded<T>(_ values: [T], _ n: Int, _ fill: T) -> [T] { Array((values + Array(repeating: fill, count: n)).prefix(n)) }
        let colors = (led?["ledState"]?.array ?? []).map { LEDGamma.stored(RGB(r: byte($0["r"]), g: byte($0["g"]), b: byte($0["b"]))) }
        return ProfileSettings(
            sensitivityIndex: word(sensitivity?["currentSensitivityIndex"]),
            sensitivities: padded((sensitivity?["sensitivityValues"]?.array ?? []).map { word($0) }, 5, 0),
            sensorOn: json["isSensorOn"]?.bool ?? false, sensorAngle: word(json["mouseSensorAngle"]),
            ledColors: padded(colors, 3, RGB(r: 0, g: 0, b: 0)),
            ledsOn: padded((led?["isLedsOn"]?.array ?? []).map { $0.bool ?? false }, 3, false),
            ledEffect: byte(led?["ledEffect"], 1), ledBrightness: byte(led?["ledBrightness"], 50))
    }
}

/// The keypad stores LED colors corrected for its LEDs. Files and screens use uncorrected colors.
public enum LEDGamma {
    private static func table(_ exponent: Double) -> [UInt8] { (0...255).map { UInt8((pow(Double($0) / 255, exponent) * 255).rounded()) } }
    private static let toStored = [table(2.1), table(3.6), table(3)]
    private static let toDisplay = [table(1 / 2.1), table(1 / 3.6), table(1 / 3)]

    public static func stored(_ c: RGB) -> RGB { RGB(r: toStored[0][Int(c.r)], g: toStored[1][Int(c.g)], b: toStored[2][Int(c.b)]) }
    public static func display(_ c: RGB) -> RGB { RGB(r: toDisplay[0][Int(c.r)], g: toDisplay[1][Int(c.g)], b: toDisplay[2][Int(c.b)]) }
}
