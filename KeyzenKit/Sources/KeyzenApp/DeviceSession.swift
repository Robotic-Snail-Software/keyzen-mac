import Foundation
import KeyzenKit

/// Keeps the keypad open on one thread, runs work on it, and reports live input.
final class DeviceSession: @unchecked Sendable {
    typealias Job = @Sendable (Result<KeyzenDevice, any Error>) -> Void

    let events: AsyncStream<DeviceEvent>
    private let continuation: AsyncStream<DeviceEvent>.Continuation
    private let lock = NSLock()
    // Guarded by lock.
    private var jobs: [Job] = []
    private var isStopped = false
    private var endError: (any Error)?
    private let finished = DispatchSemaphore(value: 0)
    // Used only on the device thread.
    private var engine: SoftwareEngine?

    private static let pingInterval: TimeInterval = 3

    init() {
        (events, continuation) = AsyncStream.makeStream()
    }

    func start() {
        let thread = Thread { [self] in run() }
        thread.name = "Keyzen"
        thread.start()
    }

    func stop() { lock.withLock { isStopped = true } }

    /// Stops and waits until the keypad is back in onboard mode, or the timeout passes.
    func stopAndWait(_ timeout: TimeInterval) {
        stop()
        _ = finished.wait(timeout: .now() + timeout)
    }

    /// Enters software mode with this profile, or returns to the onboard profiles with nil.
    func use(_ profile: Profile?) async throws {
        try await perform { [self] device in
            if engine != nil || profile == nil { leaveSoftwareMode(device) }
            guard let profile else { return }
            // From here the keypad may be in software mode, so any error must bring it back.
            do {
                for message in SoftwareEngine.enter { try device.send(message.type, payload: message.payload) }
                guard device.waitForReply(to: .modeSwitch, timeout: 1) else { throw SessionError.noReply }
                let new = SoftwareEngine(profile: profile)
                if let stick = new.stick {
                    try device.send(stick.type, payload: stick.payload)
                    device.waitForReply(to: stick.type, timeout: 1)
                }
                engine = new
            } catch {
                leaveSoftwareMode(device)
                throw error
            }
        }
    }

    enum SessionError: Error { case noReply }

    private func leaveSoftwareMode(_ device: KeyzenDevice) {
        engine = nil
        for message in SoftwareEngine.leave {
            try? device.send(message.type, payload: message.payload)
            device.waitForReply(to: message.type, timeout: 0.3)
        }
    }

    var hasEnded: Bool { lock.withLock { endError != nil } }

    func perform<T: Sendable>(_ work: @escaping @Sendable (KeyzenDevice) throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { reply in
            let job: Job = { device in reply.resume(with: device.flatMap { d in Result { try work(d) } }) }
            let ended: (any Error)? = lock.withLock {
                if endError == nil { jobs.append(job) }
                return endError
            }
            if let ended { job(.failure(ended)) }
        }
    }

    private func run() {
        do {
            try autoreleasepool { try serve(KeyzenDevice()) }
            end(KeyzenDevice.DeviceError.notFound)
        } catch {
            end(error)
        }
    }

    private func serve(_ device: KeyzenDevice) throws {
        var stick: DeviceEvent?
        var sentStick: DeviceEvent?
        var presses: [DeviceEvent] = []
        // Runs on every way out, including a send error.
        defer { if engine != nil, !device.isRemoved { leaveSoftwareMode(device) } }
        device.onEvent = { [continuation] event in
            if case .stick = event {
                stick = event
            } else {
                continuation.yield(event)
                presses.append(event)
            }
        }
        var lastPing = Date.distantPast
        while !device.isRemoved, !lock.withLock({ isStopped }) {
            let pending: [Job] = lock.withLock { defer { jobs = [] }; return jobs }
            for job in pending { job(.success(device)) }
            if Date().timeIntervalSince(lastPing) >= Self.pingInterval {
                try device.send(.pingDevice)
                lastPing = Date()
            }
            // Shorter while typing, to keep the delay low.
            device.poll(engine == nil ? 0.02 : 0.002)
            // Sent here rather than in the input callback.
            let pressed = presses
            presses = []
            let now = ProcessInfo.processInfo.systemUptime
            var messages: [SoftwareEngine.Message] = []
            for event in pressed { messages += engine?.handle(event, at: now) ?? [] }
            messages += engine?.tick(at: now) ?? []
            for message in messages { try device.send(message.type, payload: message.payload) }
            // Stick reports arrive faster than the screen updates, so only the latest one is passed on.
            if let stick, stick != sentStick {
                continuation.yield(stick)
                sentStick = stick
            }
        }
    }

    private func end(_ error: any Error) {
        let pending: [Job] = lock.withLock {
            endError = error
            defer { jobs = [] }
            return jobs
        }
        for job in pending { job(.failure(error)) }
        continuation.finish()
        finished.signal()
    }
}
