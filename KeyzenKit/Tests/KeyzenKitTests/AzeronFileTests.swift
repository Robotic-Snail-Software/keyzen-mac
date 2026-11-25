import Foundation
import Testing
@testable import KeyzenKit

@Suite struct AzeronFileTests {
    static func onboard() throws -> [Profile] { try ProfileTests.profiles(ProfileTests.packets()) }

    @Test func onboardProfilesRoundTrip() throws {
        for profile in try Self.onboard() {
            let data = try AzeronFile.write([AzeronFile.document(from: profile)])
            let back = AzeronFile.profile(from: try #require(AzeronFile.read(data).first))
            #expect(back.name == profile.name)
            #expect(back.settings?.sensitivities == profile.settings?.sensitivities)
            #expect(back.settings?.ledBrightness == profile.settings?.ledBrightness)
            #expect(back.inputs.map(\.id) == profile.inputs.map(\.id))
            for (a, b) in zip(profile.inputs, back.inputs) where a.id != 21 {
                #expect(a.body == b.body, "input \(a.id)")
                // Unused types are written as 11, as the other app does.
                #expect(a.types.map { $0 == 0 ? 11 : $0 } == b.types && a.pinOne == b.pinOne && a.pinTwo == b.pinTwo)
            }
        }
    }

    @Test func writesWhatTheOtherAppExpects() throws {
        let data = try AzeronFile.write([AzeronFile.document(from: Self.onboard()[0], id: "abc")])
        let root = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(root["version"] as? String == "2.0.3")
        let p = try #require((root["profiles"] as? [[String: Any]])?.first)
        #expect(p["id"] as? String == "abc" && p["version"] as? Int == 1 && p["isSoftware"] as? Bool == true)
        #expect((p["metaData"] as? [String: Any])?["device"] as? Int == 9)
        let inputs = try #require(p["inputs"] as? [[String: Any]])
        #expect(inputs[0]["keyValues"] as? [String] == ["Digit2", "0", "0", "0"])
        #expect(inputs[1]["keyValues"] as? [String] == ["ControlLeft", "ShiftLeft", "Digit1", "0"])
        #expect(inputs[0]["types"] as? [String] == ["1", "11", "11"])
        let stick = try #require(inputs.first { $0["id"] as? Int == 24 }?["analogSettings"] as? [String: Any])
        let left = try #require((stick["analogKeys"] as? [String: Any])?["left"] as? [String: Any])
        #expect((left["up"] as? [Any])?.first as? String == "KeyW")
        #expect(stick["holdKeyValues"] as? [String] == ["ShiftLeft", "0", "0"])
    }

    @Test func unknownFieldsSurvive() throws {
        let file = #"{"version":"2.0.3","profiles":[{"id":"x","name":"N","future":{"a":[1,2.5,null,true,"s"]},"inputs":[{"id":1,"types":["16","11","11"],"macro":{"repeat":true,"steps":[{"k":1}],"v":1}}]}]}"#
        let first = try AzeronFile.read(Data(file.utf8))
        let second = try AzeronFile.read(AzeronFile.write(first))
        #expect(second[0].json["future"] == first[0].json["future"])
        #expect(second[0].json["inputs"] == first[0].json["inputs"])
        #expect(second[0].id == "x")
    }

    @Test func readsLegacyKeyCodes() throws {
        let file = #"{"version":"1","profiles":[{"name":"N","inputs":[{"id":1,"types":["1","11","11"],"keyValues":["83","16","0","0"]}]}]}"#
        let p = AzeronFile.profile(from: try AzeronFile.read(Data(file.utf8))[0])
        guard case .button(let a, _, _) = p.inputs[0].body else { Issue.record("not a button"); return }
        #expect(a[0].keys == [0xF016, 0xE002, 0, 0])
    }

    @Test(arguments: [
        ("nope", AzeronFile.FileError.notAProfileFile), ("{}", .notAProfileFile), ("[]", .legacyFormat),
        (#"{"profiles":[]}"#, .noProfiles), (#"{"profiles":[{"inputs":[]},5]}"#, .noProfiles),
    ]) func rejects(text: String, error: AzeronFile.FileError) {
        #expect(throws: error) { try AzeronFile.read(Data(text.utf8)) }
    }

    @Test func hostileValuesDoNotCrash() throws {
        let file = #"{"profiles":[{"name":5,"inputs":[{"id":1,"types":[99999,-1],"keyValues":[{},"zzz",1e300],"holdTime":1e18,"featureDelay":-99999999,"analogSettings":7},{"id":300},{"id":24,"types":["4"],"analogSettings":{"analogKeys":[],"angle":"x"}}],"profileSettings":{"ledSettings":{"ledState":[{"r":999}]}}}]}"#
        let p = AzeronFile.profile(from: try AzeronFile.read(Data(file.utf8))[0])
        #expect(p.inputs.map(\.id) == [1, 24])
        #expect(p.settings?.ledColors.count == 3)
    }

    @Test func refusesBindingsItCannotConvert() throws {
        var profile = try Self.onboard()[0]
        profile.inputs[0].body = .button([ButtonAction(type: 16, keys: [5, 0, 0, 0]), ButtonAction(type: 11), ButtonAction(type: 11)], featureDelay: 500, doubleDelay: 150)
        #expect(throws: AzeronFile.FileError.unsupportedBinding(button: 1, type: 16)) { try AzeronFile.document(from: profile) }
    }

    @Test func gammaIsMonotonicAndInverse() {
        #expect(LEDGamma.stored(RGB(r: 255, g: 255, b: 255)) == RGB(r: 255, g: 255, b: 255))
        #expect(LEDGamma.display(LEDGamma.stored(RGB(r: 200, g: 200, b: 200))).r == 200)
    }

    /// A deflated archive holding profiles/a.json plus an image, made with Python's zipfile.
    static let archive = Data(base64Encoded: "UEsDBBQAAAAIAAAAIVw/gU/tZAAAAIgAAAAPAAAAcHJvZmlsZXMvYS5qc29uq1YqSy0qzszPU7JSMtIz0DNW0lEqKMpPy8xJLVayiq5WykwBylQBRfMSc1OBzKjMgoLUFCA/M6+gtAShxlxHqaSyAKxJyRAobQglYnWUslMrwxJzSiFy3qmVgUAZAziOrQVBAFBLAwQUAAAAAAAAACFcXKKXBgQAAAAEAAAADAAAAGljb25zL3gud2VicFJJRkZQSwECFAMUAAAACAAAACFcP4FP7WQAAACIAAAADwAAAAAAAAAAAAAAgAEAAAAAcHJvZmlsZXMvYS5qc29uUEsBAhQDFAAAAAAAAAAhXFyilwYEAAAABAAAAAwAAAAAAAAAAAAAAIABkQAAAGljb25zL3gud2VicFBLBQYAAAAAAgACAHcAAAC/AAAAAAA=")!

    @Test func readsArchives() throws {
        let documents = try AzeronFile.read(Self.archive)
        #expect(documents.map(\.name) == ["Zipped"])
        #expect(AzeronFile.profile(from: documents[0]).inputs.map(\.id) == [7])
    }

    @Test func damagedArchivesFailCleanly() {
        for i in Self.archive.indices {
            var bad = Self.archive
            bad[i] ^= 0xFF
            _ = try? AzeronFile.read(bad)
            _ = try? AzeronFile.read(Self.archive.prefix(i))
        }
        #expect(throws: (any Error).self) { try AzeronFile.read(Self.archive.dropLast(30)) }
    }

    @Test func defaultLEDColorMatchesOtherApp() {
        #expect(LEDGamma.display(RGB(r: 55, g: 173, b: 173)) == RGB(r: 123, g: 229, b: 224))
    }

    @Test func dateFormat() throws {
        let d = try AzeronFile.document(from: Self.onboard()[0], now: Date(timeIntervalSince1970: 0.5))
        #expect(d.json["metaData"]?["createdAt"] == .string("1970-01-01T00:00:00.500Z"))
    }
}
