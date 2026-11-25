import Testing
@testable import KeyzenKit

@Suite struct PacketTests {
    // Captured from a Keyzen running firmware 112.
    @Test func parsesCapturedFirmwareReply() throws {
        let report: [UInt8] = [0x02, 0x00, 0x05, 0x01, 0x01, 0x01, 0x02, 0x70, 0x09] + [UInt8](repeating: 0, count: 55)
        let packet = try Packet(deviceReport: report)
        #expect(packet.totalSize == 2)
        let info = try #require(FirmwareInfo(packet))
        #expect(info.version == 112)
        #expect(info.deviceType == FirmwareInfo.keyzenDeviceType)
    }

    @Test func parsesCapturedDiagnostics() throws {
        let body: [UInt8] = [0x0b, 0, 0x35, 0x21, 1, 1, 0x0b, 1, 0, 0, 0, 0x0c, 0x9c, 0x3f, 0x67, 0x34, 0x98, 0x09]
        let packet = try Packet(deviceReport: body + [UInt8](repeating: 0, count: 64 - body.count))
        #expect(packet.messageType == .deviceDiagnostics)
        #expect(packet.payload.count == 11)
    }

    @Test func emptyPayloadIsOnePage() {
        let reports = Packet.encode(.firmwareVersion) { 0x21 }
        #expect(reports.count == 1)
        #expect(reports[0].count == 64)
        #expect(Array(reports[0].prefix(7)) == [0, 0, 5, 0x21, 1, 1, 0])
    }

    @Test(arguments: [(57, 1), (58, 2), (114, 2), (115, 3)])
    func paginates(count: Int, pages: Int) {
        let reports = Packet.encode(.buttonBind, payload: [UInt8](repeating: 7, count: count)) { 0 }
        #expect(reports.count == pages)
        #expect(reports.allSatisfy { $0.count == 64 && Int($0[4]) == pages })
        #expect(reports.map { Int($0[6]) }.reduce(0, +) == count)
        #expect(reports.map { Int($0[5]) } == Array(1...pages))
    }

    @Test func hostSizeIsBigEndian() {
        let report = Packet.encode(.buttonBind, payload: [UInt8](repeating: 0, count: 300)) { 0 }[0]
        #expect(report[0] == 1 && report[1] == 44)
    }

    @Test func rejectsMalformedReports() {
        #expect(throws: Packet.ParseError.tooShort) { try Packet(deviceReport: [1, 2]) }
        #expect(throws: Packet.ParseError.badPayloadLength) {
            try Packet(deviceReport: [0, 0, 5, 0, 1, 1, 60] + [UInt8](repeating: 0, count: 57))
        }
    }

    @Test func messageIDs() {
        #expect(MessageType.allCases.count == 60)
        #expect(MessageType.dfu.rawValue == 13)
        #expect(MessageType.profilePayloadV2.rawValue == 46)
        #expect(MessageType.softwareMouseWheelSettings.rawValue == 60)
        #expect(MessageType.reset.isDisruptive && MessageType.dfu.isDisruptive)
    }
}
