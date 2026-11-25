import Foundation
import Testing
@testable import KeyzenKit

/// Uses a capture from a Keyzen on firmware 112 with profile names and most bindings replaced.
@Suite struct ProfileTests {
    static func packets() throws -> [Packet] {
        let url = try #require(Bundle.module.url(forResource: "onboard", withExtension: "hex", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8).split(separator: "\n").filter { $0.count == 128 }.map { line in
            let c = Array(line)
            return try Packet(deviceReport: stride(from: 0, to: 128, by: 2).map { try #require(UInt8(String(c[$0...($0 + 1)]), radix: 16)) })
        }.filter { $0.messageType == .profilePayloadV2 }
    }
    static func profiles(_ packets: [Packet]) throws -> [Profile] {
        var a = ProfileAssembler()
        for p in packets { #expect(try a.add(p)) }
        return try a.finish()
    }

    @Test func decodesThreeProfiles() throws {
        let p = try Self.profiles(Self.packets())
        #expect(p.count == 3)
        #expect(p.map(\.index) == [0, 1, 2])
        #expect(p.map(\.name) == ["Profile #1", "Profile #2", "Profile #3"])
        #expect(p.allSatisfy { $0.inputs.count == 34 && $0.settings != nil })
        #expect(p.allSatisfy { Set($0.inputs.map(\.id)).count == 34 })
    }

    @Test func settings() throws {
        let s = try #require(try Self.profiles(Self.packets())[0].settings)
        #expect(s.sensitivities == [20, 80, 150, 200, 300])
        #expect(s.sensitivityIndex == 1 && s.sensorOn && s.sensorAngle == 0)
        #expect(s.ledColors == [RGB](repeating: RGB(r: 55, g: 173, b: 173), count: 3))
        #expect(s.ledsOn == [true, true, true] && s.ledBrightness == 50)
    }

    @Test func buttons() throws {
        let inputs = try Self.profiles(Self.packets())[0].inputs
        guard case .button(let one, _, _) = inputs[0].body, case .button(let two, _, _) = inputs[1].body else {
            Issue.record("expected buttons"); return
        }
        #expect(one[0].inputType == .keyboardKey)
        #expect(one[0].keys.compactMap(KeyCode.name) == ["2"])
        #expect(two[0].keys.compactMap(KeyCode.name) == ["Control", "Shift", "1"])
    }

    @Test func stick() throws {
        let input = try #require(try Self.profiles(Self.packets())[0].inputs.first { $0.id == 24 })
        guard case .stick(let s) = input.body else { Issue.record("expected stick"); return }
        #expect(s.leftKeys.map { $0.compactMap(KeyCode.name) } == [["W"], ["D"], ["S"], ["A"]])
        #expect(s.verticalCone == 45 && s.horizontalCone == 45)
        #expect(s.triggerMagnitude == 4 && s.combinedMagnitude == 6 && s.holdMagnitude == 9)
        #expect(s.lockZoneAngle == 70 && s.lockZoneSize == 30)
    }

    @Test func ignoresDuplicates() throws {
        let packets = try Self.packets()
        #expect(try Self.profiles(packets.flatMap { [$0, $0] }) == Self.profiles(packets))
    }

    @Test func detectsLossOfAnySinglePacket() throws {
        let packets = try Self.packets()
        for i in packets.indices {
            var short = packets
            short.remove(at: i)
            #expect(throws: ProfileError.self, "packet \(i)") { try Self.profiles(short) }
        }
    }

    @Test(arguments: [1, 2, 3, 50, 100, 212]) func restartsCleanly(cut: Int) throws {
        let packets = try Self.packets()
        #expect(try Self.profiles(Array(packets.prefix(cut)) + packets) == Self.profiles(packets))
    }

    @Test func ignoresASecondStream() throws {
        let packets = try Self.packets()
        #expect(try Self.profiles(packets + packets) == Self.profiles(packets))
    }

    @Test func rejectsCorruptPieces() throws {
        var packet = try Self.packets()[0]
        packet.payload[3] ^= 0xFF
        var a = ProfileAssembler()
        #expect(try a.add(packet) == false)
    }
}
