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
    private(set) var saveState = KeyzenModel.SaveState.idle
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

    /// Replaces a stored profile. The old file stays until the new one is written.
    func update(_ document: ProfileDocument) throws {
        guard let i = entries.firstIndex(where: { $0.id == document.id }) else { return }
        try AzeronFile.write([document]).write(to: entries[i].url, options: .atomic)
        entries[i] = Entry(document: document, profile: AzeronFile.profile(from: document), url: entries[i].url)
        sort()
    }

    func clearSaveState() { saveState = .idle }

    /// Applies edits to a stored profile. Returns the new version when it was saved.
    func save(_ edits: [any OnboardEdit], to id: String) -> Entry? {
        do {
            guard let entry = entries.first(where: { $0.id == id }), let changed = try entry.document.applying(edits) else {
                saveState = .failed(String(localized: "This change can't be saved in this profile."))
                return nil
            }
            try update(changed)
            saveState = .saved
            return entries.first { $0.id == id }
        } catch {
            saveState = .failed(TransferText.describe(error))
            return nil
        }
    }

    /// Creates an empty profile and returns its id.
    func create() throws -> String {
        let document = try AzeronFile.document(from: .blank(name: unusedName(String(localized: "New Profile"))))
        try add([document])
        return document.id
    }

    func duplicate(_ id: String) throws -> String? {
        guard let entry = entries.first(where: { $0.id == id }) else { return nil }
        let copy = entry.document.duplicated(name: unusedName(entry.document.name))
        try add([copy])
        return copy.id
    }

    func unusedName(_ base: String) -> String {
        let used = Set(entries.map(\.document.name))
        guard used.contains(base) else { return base }
        for n in 2... {
            let suffix = " \(n)"
            let name = String(base.prefix(ProfileDocument.maximumNameLength - suffix.count)) + suffix
            if !used.contains(name) { return name }
        }
        return base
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
