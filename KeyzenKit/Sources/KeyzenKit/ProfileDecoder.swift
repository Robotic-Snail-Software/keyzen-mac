public enum ProfileError: Error, Equatable {
    case truncated, unsupportedVersion(UInt8), recordOutsideProfile, unknownRecord(UInt8), incomplete, missingPage, badLength(UInt8, Int), inconsistent
}

struct ByteReader {
    let bytes: [UInt8]
    var offset = 0
    init(_ bytes: [UInt8], at offset: Int = 0) { self.bytes = bytes; self.offset = offset }
    mutating func u8() throws -> UInt8 {
        guard offset < bytes.count else { throw ProfileError.truncated }
        defer { offset += 1 }
        return bytes[offset]
    }
    mutating func flag() throws -> Bool { try u8() == 1 }
    mutating func u16() throws -> UInt16 { UInt16(try u8()) | UInt16(try u8()) << 8 }
    mutating func int() throws -> Int { Int(try u16()) }
    mutating func signed() throws -> Int { Int(Int16(bitPattern: try u16())) }
    mutating func u16s(_ n: Int) throws -> [UInt16] { try (0..<n).map { _ in try u16() } }
    mutating func groups(_ n: Int, of size: Int) throws -> [[UInt16]] { try (0..<n).map { _ in try u16s(size) } }
}

/// Joins profile pieces into records. Each piece starts with `[input, record, isLast, xor]`.
public struct ProfileAssembler {
    public static let supportedVersion: UInt8 = 12
    private var profiles: [Profile] = []
    private var pending: [UInt8] = []
    private var pendingRecord: UInt8?
    private var lastEcho: UInt8?
    private var lastPage: UInt8?
    public private(set) var isComplete = false

    public init() {}

    /// Returns true when the piece is valid and should be acknowledged.
    public mutating func add(_ packet: Packet) throws -> Bool {
        let p = packet.payload
        guard p.count >= 4, p[0] ^ p[1] ^ p[2] == p[3] else { return false }
        guard !isComplete, packet.echo != lastEcho else { return true }
        lastEcho = packet.echo
        if packet.page == 0, lastPage ?? 0 != 0 {
            // The device started the stream over.
            self = ProfileAssembler()
            lastEcho = packet.echo
        }
        let expected = lastPage.map { pendingRecord == nil ? Int($0) + 1 : Int($0) } ?? 0
        guard Int(packet.page) == expected else { throw ProfileError.missingPage }
        lastPage = packet.page
        // A piece from another record means the end of the previous one was lost.
        guard pendingRecord == nil || pendingRecord == p[0] else { throw ProfileError.incomplete }
        pendingRecord = p[0]
        pending += p[4...]
        if p[2] == 1 {
            let record = pending
            pending = []
            pendingRecord = nil
            try decode(p[1], record)
            isComplete = packet.page == packet.totalPages
        }
        return true
    }

    public func finish() throws -> [Profile] {
        guard isComplete, let first = profiles.first else { throw ProfileError.incomplete }
        let ids = Set(first.inputs.map(\.id))
        guard Set(profiles.map(\.index)).count == profiles.count,
              profiles.allSatisfy({ $0.settings != nil && $0.inputs.count == ids.count && Set($0.inputs.map(\.id)) == ids })
        else { throw ProfileError.inconsistent }
        return profiles
    }

    private mutating func decode(_ kind: UInt8, _ record: [UInt8]) throws {
        switch kind {
        case 0:
            var r = ByteReader(record, at: 1)
            let version = try r.u8(), index = try r.u8(), length = Int(try r.u8())
            guard version == Self.supportedVersion else { throw ProfileError.unsupportedVersion(version) }
            guard record.count >= 4 + length else { throw ProfileError.truncated }
            let name = String(decoding: record[4..<(4 + length)], as: UTF8.self)
            profiles.append(Profile(index: index, name: name.trimmingPadding(), payloadVersion: version))
        case 1:
            guard !profiles.isEmpty else { throw ProfileError.recordOutsideProfile }
            profiles[profiles.count - 1].settings = try Self.settings(record)
        case 2:
            guard !profiles.isEmpty else { throw ProfileError.recordOutsideProfile }
            profiles[profiles.count - 1].inputs.append(try Self.input(record))
        default:
            throw ProfileError.unknownRecord(kind)
        }
    }

    static func settings(_ record: [UInt8]) throws -> ProfileSettings {
        guard record.count == 32 else { throw ProfileError.badLength(1, record.count) }
        var r = ByteReader(record, at: 1)
        return ProfileSettings(
            sensitivityIndex: try r.int(),
            sensitivities: try (0..<5).map { _ in try r.int() },
            sensorOn: try r.flag(),
            sensorAngle: try r.signed(),
            ledColors: try (0..<3).map { _ in RGB(r: try r.u8(), g: try r.u8(), b: try r.u8()) },
            ledsOn: try (0..<3).map { _ in try r.flag() },
            ledEffect: try r.u8(),
            ledBrightness: try r.u8())
    }

    static func input(_ record: [UInt8]) throws -> Input {
        var r = ByteReader(record, at: 1)
        let id = try r.u8(), one = try r.u8(), two = try r.u8()
        let types = [try r.u8(), try r.u8(), try r.u8()]
        let first = InputType(rawValue: types[0])
        let isStick = first?.usesStickRecord == true
        // Lengths seen on firmware 112. Wheel and raw layouts have not been seen, so they are not checked.
        let isOther = first?.isWheel == true || types.contains(InputType.buttonMouseWheel.rawValue)
        guard isOther || record.count == (id == 24 ? 134 : 68) else { throw ProfileError.badLength(2, record.count) }
        guard !isStick || id == 24 else { throw ProfileError.badLength(2, record.count) }
        let body: Input.Body
        if isStick {
            body = .stick(try stick(&r))
        } else if first?.isWheel == true {
            body = .wheel(try wheel(&r))
        } else if types.contains(InputType.buttonMouseWheel.rawValue) {
            body = .raw
        } else {
            body = try button(types, &r)
        }
        return Input(id: id, pinOne: one, pinTwo: two, types: types, body: body, bytes: record)
    }

    private static func button(_ types: [UInt8], _ r: inout ByteReader) throws -> Input.Body {
        var actions = try types.map { ButtonAction(type: $0, keys: try r.u16s(4), metas: try r.u16s(3)) }
        let featureDelay = try r.int(), doubleDelay = try r.int(), holds = try r.u8()
        for i in actions.indices {
            actions[i].isHold = holds & (1 << i) != 0
            actions[i].holdTime = try r.int()
            actions[i].isTurbo = try r.flag()
            actions[i].turboInterval = Int(try r.u8())
        }
        return .button(actions, featureDelay: featureDelay, doubleDelay: doubleDelay)
    }

    private static func wheel(_ r: inout ByteReader) throws -> WheelSettings {
        WheelSettings(subType: try r.u8(), keys: try r.u16s(4), metas: try r.u16s(3),
                      scrollSpeed: try r.u8(), scrollThreshold: try r.u8(), isSmooth: try r.flag())
    }

    private static func stick(_ r: inout ByteReader) throws -> StickSettings {
        let upper = try r.int(), lower = try r.int(), angle = try r.signed(), sensitivity = try r.int()
        let vertical = try r.u8(), horizontal = try r.u8(), eight = try r.flag()
        let left = try r.groups(4, of: 3), right = try r.groups(4, of: 3)
        let leftDiagonals = try r.groups(4, of: 3), rightDiagonals = try r.groups(4, of: 3)
        let mouse = try r.u8(), throttle = try r.u8(), smoothing = try r.flag(), trigger = try r.u8(), flags = try r.u8()
        return StickSettings(
            upperLimit: upper, lowerLimit: lower, angle: angle, sensitivity: sensitivity,
            verticalCone: vertical, horizontalCone: horizontal, isEightDirectional: eight,
            leftKeys: left, rightKeys: right, leftDiagonals: leftDiagonals, rightDiagonals: rightDiagonals,
            mouseSensitivity: mouse, analogThrottle: throttle, isSmoothing: smoothing, triggerMagnitude: trigger,
            isCombined: flags & 1 != 0, isHoldTrigger: flags & 2 != 0, isAngleLock: flags & 4 != 0,
            invertX: flags & 8 != 0, invertY: flags & 16 != 0,
            combinedMagnitude: try r.u8(), holdMagnitude: try r.u8(), holdType: try r.u8(), holdKeys: try r.u16s(3),
            rotateStickButtonID: try r.u8(), lockZoneAngle: try r.u8(), lockZoneSize: try r.u8(), isRightStick: try r.flag())
    }
}

private extension String {
    func trimmingPadding() -> String {
        var s = Substring(self)
        while let c = s.last, c == " " || c == "\0" { s.removeLast() }
        return String(s)
    }
}
