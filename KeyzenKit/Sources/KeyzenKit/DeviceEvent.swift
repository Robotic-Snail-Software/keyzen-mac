/// Input activity the keypad reports on its configuration channel.
///
/// Firmware 112 sends text such as `BP_14` (pressed) and `BR_14` (released). A binary form also exists.
public enum DeviceEvent: Equatable, Sendable {
    case button(UInt8, isPressed: Bool)
    /// Coordinates from 0 through 1024.
    case stick(x: Int, y: Int)
    case releasedAll

    public init?(_ packet: Packet) {
        var r = ByteReader(packet.payload)
        switch packet.messageType {
        case .buttonPosition:
            guard let id = try? r.u8(), let state = try? r.u8(), state <= 1 else { return nil }
            self = .button(id, isPressed: state == 1)
        case .joystickPosition:
            guard let x = try? r.signed(), let y = try? r.signed(), (0...1024).contains(x), (0...1024).contains(y) else { return nil }
            self = .stick(x: x, y: y)
        case .releasedAllButtons:
            self = .releasedAll
        default:
            return nil
        }
    }

    /// Parses a raw report that holds a text event. Binary packets never match: their third byte is a small message type.
    public init?(textReport report: [UInt8]) {
        let end = report.firstIndex { $0 == 0 || $0 == 13 || $0 == 10 } ?? report.endIndex
        let text = String(decoding: report[..<end], as: UTF8.self)
        func numbers(_ prefix: String) -> [Int]? {
            guard text.hasPrefix(prefix) else { return nil }
            return text.dropFirst(prefix.count).split { !$0.isASCII || !$0.isNumber }.compactMap { Int($0) }
        }
        if let n = numbers("BP_"), n.count == 1, let id = UInt8(exactly: n[0]) {
            self = .button(id, isPressed: true)
        } else if let n = numbers("BR_"), n.count == 1, let id = UInt8(exactly: n[0]) {
            self = .button(id, isPressed: false)
        } else if let n = numbers("JOY_"), n.count == 3, n[1...].allSatisfy((0...1024).contains) {
            // JOY_<input id>_<x>_<y>
            self = .stick(x: n[1], y: n[2])
        } else {
            return nil
        }
    }
}
