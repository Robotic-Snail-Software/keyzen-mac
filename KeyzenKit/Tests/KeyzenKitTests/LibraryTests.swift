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
}
