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
        device.onEvent = { [continuation] event in
            if case .stick = event { stick = event } else { continuation.yield(event) }
        }
        var lastPing = Date.distantPast
        while !device.isRemoved, !lock.withLock({ isStopped }) {
            let pending: [Job] = lock.withLock { defer { jobs = [] }; return jobs }
            for job in pending { job(.success(device)) }
            if Date().timeIntervalSince(lastPing) >= Self.pingInterval {
                try device.send(.pingDevice)
                lastPing = Date()
            }
            device.poll(0.02)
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
    }
}
