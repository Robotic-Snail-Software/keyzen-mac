import Foundation
import KeyzenKit
import Observation

/// Software profiles stored on this Mac, one file each, in the Windows and Linux app's format.
@MainActor @Observable
final class ProfileLibrary {
    struct Entry: Identifiable, Equatable {
        let document: ProfileDocument
        let profile: Profile
        let url: URL
        var id: String { document.id }
    }

    private(set) var entries: [Entry] = []
    @ObservationIgnored private let folder: URL

    init(folder: URL = .applicationSupportDirectory.appending(path: "Keyzen/Software Profiles", directoryHint: .isDirectory)) {
        self.folder = folder
    }

    func load() {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        entries = files.filter { $0.pathExtension == "json" }.compactMap { url in
            guard let data = try? Data(contentsOf: url), let document = try? AzeronFile.read(data).first else { return nil }
            return Entry(document: document, profile: AzeronFile.profile(from: document), url: url)
        }
        sort()
    }

    /// Adds profiles and returns how many were new. An identical copy is skipped. A different profile with the same id gets a new id.
    @discardableResult
    func add(_ documents: [ProfileDocument]) throws -> Int {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var added = 0
        for var document in documents {
            if let existing = entries.first(where: { $0.id == document.id }) {
                if existing.document == document { continue }
                document.id = UUID().uuidString.lowercased()
                document.json["id"] = .string(document.id)
            }
            // Never built from the file's contents, which are not trusted.
            let url = folder.appending(path: UUID().uuidString + ".json")
            try AzeronFile.write([document]).write(to: url, options: .atomic)
            entries.append(Entry(document: document, profile: AzeronFile.profile(from: document), url: url))
            added += 1
        }
        sort()
        return added
    }

    func remove(_ id: String) throws {
        guard let entry = entries.first(where: { $0.id == id }) else { return }
        try FileManager.default.trashItem(at: entry.url, resultingItemURL: nil)
        entries.removeAll { $0.id == id }
    }

    private func sort() {
        entries.sort { $0.document.name.localizedStandardCompare($1.document.name) == .orderedAscending }
    }
}
