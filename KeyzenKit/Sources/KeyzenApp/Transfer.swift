import KeyzenKit
import SwiftUI
import UniformTypeIdentifiers

struct ProfileFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

enum ProfileSelection: Hashable {
    case onboard(UInt8), software(String)
}

enum TransferText {
    static func describe(_ error: any Error) -> String {
        switch error {
        case AzeronFile.FileError.notAProfileFile: String(localized: "This isn't an Azeron profile file.")
        case AzeronFile.FileError.noProfiles: String(localized: "The file contains no profiles.")
        case AzeronFile.FileError.legacyFormat: String(localized: "This file uses an old format. Open it in the Windows or Linux app and export it again.")
        case AzeronFile.FileError.tooLarge: String(localized: "The file is too large.")
        case AzeronFile.FileError.unsupportedBinding(let button, _):
            String(localized: "Button \(Int(button)) uses a binding that can't be exported yet, so nothing was exported.")
        default: error.localizedDescription
        }
    }

    /// Same characters the other app replaces in file names.
    static func fileName(_ name: String) -> String {
        let safe = String(name.map { "<>:\"/\\|?* ".contains($0) ? "_" : $0 }).trimmingCharacters(in: .whitespaces)
        return safe.isEmpty || safe.allSatisfy({ $0 == "." }) ? "azeron-profiles" : safe
    }
}
