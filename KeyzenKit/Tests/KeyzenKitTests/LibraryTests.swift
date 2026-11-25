import Foundation
import Testing
@testable import KeyzenApp
@testable import KeyzenKit

@Suite @MainActor struct LibraryTests {
    static func folder() -> URL { .temporaryDirectory.appending(path: "keyzen-test-" + UUID().uuidString, directoryHint: .isDirectory) }
    static func documents(_ id: String, _ name: String) throws -> [ProfileDocument] {
        try AzeronFile.read(Data(#"{"version":"2.0.3","profiles":[{"id":"\#(id)","name":"\#(name)","inputs":[{"id":1}]}]}"#.utf8))
    }

    @Test func addsReloadsAndSkipsDuplicates() throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = ProfileLibrary(folder: folder)
        #expect(try library.add(Self.documents("a", "B")) == 1)
        #expect(try library.add(Self.documents("a", "B")) == 0)
        #expect(try library.add(Self.documents("a", "A")) == 1)
        #expect(library.entries.map(\.document.name) == ["A", "B"])
        #expect(Set(library.entries.map(\.id)).count == 2)
        let again = ProfileLibrary(folder: folder)
        again.load()
        #expect(again.entries.map(\.document) == library.entries.map(\.document))
    }

    @Test func hostileIDsStayInTheFolder() throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = ProfileLibrary(folder: folder)
        try library.add(Self.documents("../../evil", "../x"))
        #expect(library.entries.allSatisfy { $0.url.standardizedFileURL.deletingLastPathComponent().path == folder.standardizedFileURL.path })
        #expect(!TransferText.fileName("../x").contains("/"))
        #expect(TransferText.fileName("..") == "azeron-profiles")
    }

    @Test func createEditDuplicateAndReload() throws {
        let folder = Self.folder()
        defer { try? FileManager.default.removeItem(at: folder) }
        let library = ProfileLibrary(folder: folder)
        let id = try library.create()
        #expect(try library.create() != id)
        #expect(Set(library.entries.map(\.document.name)) == ["New Profile", "New Profile 2"])
        let bind = ButtonBind(profile: 0, button: 1, press: .long, pinOne: 2, pinTwo: 255, action: ButtonAction(type: 1, keys: [0xE002, 0xF01E]))
        let saved = try #require(library.save([bind], to: id))
        guard case .button(let a, _, _) = saved.profile.inputs[0].body else { Issue.record("not a button"); return }
        #expect(a[1].keys == [0xE002, 0xF01E, 0, 0] && a[0].inputType == InputType.none)
        let copy = try #require(try library.duplicate(id))
        #expect(copy != id)
        let again = ProfileLibrary(folder: folder)
        again.load()
        #expect(again.entries.count == 3)
        #expect(again.entries.first { $0.id == id }?.document == saved.document)
    }
}
