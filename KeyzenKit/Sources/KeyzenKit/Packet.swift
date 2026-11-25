/// One 64-byte report on the vendor HID collection.
///
/// Layout: size (2 bytes), type, echo, total pages, page (1-based), payload length, payload.
/// The size field is big-endian from the host and little-endian from the device.
public struct Packet: Equatable, Sendable {
    public static let reportSize = 64
    public static let headerSize = 7
    public static let maxPayload = reportSize - headerSize

    public enum ParseError: Error, Equatable { case tooShort, badPayloadLength }

    public var totalSize: Int
    public var type: UInt8
    public var echo: UInt8
    public var totalPages: UInt8
    public var page: UInt8
    public var payload: [UInt8]

    public var messageType: MessageType? { MessageType(rawValue: type) }

    /// Splits a payload into as many 64-byte reports as it needs.
    public static func encode(_ type: MessageType, payload: [UInt8] = [], echo: () -> UInt8) -> [[UInt8]] {
        let pages = max(1, (payload.count + maxPayload - 1) / maxPayload)
        precondition(pages <= Int(UInt8.max), "payload too large")
        return (0..<pages).map { i in
            let chunk = payload.dropFirst(i * maxPayload).prefix(maxPayload)
            var report: [UInt8] = [
                UInt8(payload.count >> 8), UInt8(payload.count & 0xFF), type.rawValue, echo(),
                UInt8(pages), UInt8(i + 1), UInt8(chunk.count),
            ]
            report += chunk
            report += [UInt8](repeating: 0, count: reportSize - report.count)
            return report
        }
    }

    public init(deviceReport r: [UInt8]) throws {
        guard r.count >= Self.headerSize else { throw ParseError.tooShort }
        let length = Int(r[6])
        guard length <= Self.maxPayload, r.count >= Self.headerSize + length else { throw ParseError.badPayloadLength }
        totalSize = Int(r[0]) | Int(r[1]) << 8
        type = r[2]
        echo = r[3]
        totalPages = r[4]
        page = r[5]
        payload = Array(r[Self.headerSize..<(Self.headerSize + length)])
    }
}

public struct FirmwareInfo: Equatable, Sendable {
    public static let keyzenDeviceType: UInt8 = 9
    public let version: UInt8
    public let deviceType: UInt8

    public init?(_ packet: Packet) {
        guard packet.messageType == .firmwareVersion, packet.payload.count >= 2 else { return nil }
        version = packet.payload[0]
        deviceType = packet.payload[1]
    }
}
