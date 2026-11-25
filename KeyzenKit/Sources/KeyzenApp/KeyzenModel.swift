import Foundation
import KeyzenKit
import Observation

@MainActor @Observable
final class KeyzenModel {
    enum Phase: Equatable { case idle, reading, ready, failed(String) }
    enum SaveState: Equatable { case idle, saving, saved, failed(String) }

    private(set) var phase = Phase.idle
    private(set) var profiles: [Profile] = []
    private(set) var firmware: UInt8?
    private(set) var saveState = SaveState.idle
    let live = LiveState()
    /// The software profile in use, if any.
    private(set) var activeSoftwareID: String?
    @ObservationIgnored private var session: DeviceSession?

    func profile(_ index: UInt8?) -> Profile? { profiles.first { $0.index == index } }

    func reload() async {
        guard phase != .reading, saveState != .saving else { return }
        // Reading asks for the firmware version, which would leave software mode anyway.
        await useOnboardProfiles()
        saveState = .idle
        phase = .reading
        do {
            let result = try await openSession().perform(Self.read)
            profiles = result.profiles
            firmware = result.firmware
            phase = .ready
        } catch {
            profiles = []
            firmware = nil
            phase = .failed(Self.describe(error))
        }
    }

    /// Returns a message when the profile can't be used.
    func use(_ profile: Profile, id: String) async -> String? {
        guard phase == .ready, saveState != .saving, let session else { return String(localized: "The Keyzen isn't connected.") }
        do {
            try await session.use(profile)
            activeSoftwareID = id
            return nil
        } catch {
            activeSoftwareID = nil
            return String(localized: "The Keyzen did not switch to software mode. It was returned to its onboard profiles.")
        }
    }

    func useOnboardProfiles() async {
        guard activeSoftwareID != nil, let session else { return }
        activeSoftwareID = nil
        try? await session.use(nil)
        live.clear()
    }

    /// Called when the app quits. Blocks briefly so no key stays down.
    func shutDown() {
        activeSoftwareID = nil
        session?.stopAndWait(2)
    }

    func clearSaveState() {
        if saveState != .saving { saveState = .idle }
    }

    /// Writes edits, then reads everything back to confirm it.
    func save(_ edits: [any OnboardEdit]) async {
        guard phase == .ready, saveState != .saving, !edits.isEmpty, let session else { return }
        await useOnboardProfiles()
        saveState = .saving
        let before = profiles
        do {
            try Self.backUp(before)
            switch try await session.perform({ try EditSession.run(edits, expecting: before, on: $0) }) {
            case .verified(let after):
                profiles = after
                saveState = .saved
            case .restored(let after):
                profiles = after
                saveState = .failed(String(localized: "The Keyzen did not store the change as expected, so the old settings were put back."))
            case .failed(let after):
                profiles = after
                saveState = .failed(String(localized: "The Keyzen did not store the change as expected, and the old settings could not be put back. A backup was saved."))
            }
        } catch {
            saveState = .failed(Self.describe(error))
        }
    }

    private func openSession() -> DeviceSession {
        if let session, !session.hasEnded { return session }
        let new = DeviceSession()
        session = new
        live.clear()
        Task { [weak self] in
            for await event in new.events { self?.live.apply(event) }
            self?.sessionEnded(new)
        }
        new.start()
        return new
    }

    private func sessionEnded(_ ended: DeviceSession) {
        guard session === ended else { return }
        session = nil
        activeSoftwareID = nil
        live.clear()
        if phase == .ready {
            profiles = []
            firmware = nil
            phase = .failed(String(localized: "The Keyzen was disconnected. Reconnect it, then reload."))
        }
    }

    /// Raw input records, one file per save.
    private static func backUp(_ profiles: [Profile]) throws {
        let folder = URL.applicationSupportDirectory.appending(path: "Keyzen/Backups", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let text = profiles.flatMap { p in
            ["# \(p.index) \(p.name)"] + p.inputs.map { $0.bytes.map { String(format: "%02x", $0) }.joined() }
        }.joined(separator: "\n")
        let name = Date.now.formatted(.iso8601.timeSeparator(.omitted)) + ".txt"
        try text.write(to: folder.appending(path: name), atomically: true, encoding: .utf8)
    }

    nonisolated private static func read(_ device: KeyzenDevice) throws -> (profiles: [Profile], firmware: UInt8?) {
        try device.send(.firmwareVersion)
        let info = device.collect(for: 0.8).lazy.compactMap(FirmwareInfo.init).first
        return (try device.readProfiles(), info?.version)
    }

    private static func describe(_ error: any Error) -> String {
        switch error {
        case KeyzenDevice.DeviceError.notFound:
            String(localized: "No Keyzen found. Check the cable, and that a virtual machine isn't using it.")
        case KeyzenDevice.DeviceError.openFailed:
            String(localized: "macOS would not open the Keyzen. Another app may be using it.")
        case EditSession.SessionError.deviceChanged:
            String(localized: "The Keyzen changed since it was last read. Reload and try again.")
        case ProfileError.unsupportedVersion(let v):
            String(localized: "This firmware uses profile format \(Int(v)), which is not supported yet.")
        case is ProfileError:
            String(localized: "The profile data was incomplete. Close other Azeron software and try again.")
        default:
            String(localized: "Reading failed: \(String(describing: error))")
        }
    }
}
