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

    func profile(_ index: UInt8?) -> Profile? { profiles.first { $0.index == index } }

    func reload() async {
        guard phase != .reading, saveState != .saving else { return }
        saveState = .idle
        phase = .reading
        do {
            let result = try await Self.read()
            profiles = result.profiles
            firmware = result.firmware
            phase = .ready
        } catch {
            profiles = []
            firmware = nil
            phase = .failed(Self.describe(error))
        }
    }

    /// Replaces a button's single-press action, then reads everything back to confirm it.
    func save(_ action: ButtonAction, button: UInt8, profile index: UInt8) async {
        guard phase == .ready, saveState != .saving,
              let input = profile(index)?.inputs.first(where: { $0.id == button })
        else { return }
        saveState = .saving
        let bind = ButtonBind(profile: index, button: button, press: .single, pinOne: input.pinOne, pinTwo: input.pinTwo, action: action)
        let before = profiles
        do {
            try Self.backUp(before)
            let after = try await Self.onDeviceThread { device in
                // Refuse to write over a device that changed since it was shown.
                guard try device.readProfiles() == before else { throw SaveError.deviceChanged }
                try device.send(.buttonBind, payload: bind.payload)
                _ = device.collect(for: 0.5)
                return try device.readProfiles()
            }
            profiles = after
            saveState = bind.explains(before: before, after: after)
                ? .saved : .failed(String(localized: "The Keyzen did not store the change as expected. A backup was saved."))
        } catch {
            saveState = .failed(Self.describe(error))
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

    enum SaveError: Error { case deviceChanged }

    private static func read() async throws -> (profiles: [Profile], firmware: UInt8?) {
        try await onDeviceThread { device in
            try device.send(.firmwareVersion)
            let info = device.collect(for: 0.8).lazy.compactMap(FirmwareInfo.init).first
            return (try device.readProfiles(), info?.version)
        }
    }

    /// The device object is tied to one thread's run loop, so each session uses one thread from open to close.
    nonisolated private static func onDeviceThread<T: Sendable>(_ work: @escaping @Sendable (KeyzenDevice) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            Thread.detachNewThread {
                continuation.resume(with: Result { try work(KeyzenDevice()) })
            }
        }
    }

    private static func describe(_ error: any Error) -> String {
        switch error {
        case KeyzenDevice.DeviceError.notFound:
            String(localized: "No Keyzen found. Check the cable, and that a virtual machine isn't using it.")
        case KeyzenDevice.DeviceError.openFailed:
            String(localized: "macOS would not open the Keyzen. Another app may be using it.")
        case SaveError.deviceChanged:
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
