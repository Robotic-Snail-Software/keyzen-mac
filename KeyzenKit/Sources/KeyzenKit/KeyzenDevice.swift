import Foundation
import IOKit
import IOKit.hid

/// Synchronous access to the Keyzen's vendor collection.
///
/// Only the vendor collection is opened, so Input Monitoring permission is not needed.
public final class KeyzenDevice {
    public static let vendorID = 0x16D0
    public static let productID = 0x13EA
    static let usagePage = 0xFF01
    static let usage = 0x101

    public enum DeviceError: Error, Equatable {
        case notFound, openFailed(IOReturn), sendFailed(IOReturn), refused(MessageType)
    }

    private let device: IOHIDDevice
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: Packet.reportSize)
    private var received: [Packet] = []
    /// Called for live input, on the thread that runs the device's run loop.
    public var onEvent: ((DeviceEvent) -> Void)?
    public private(set) var isRemoved = false
    private var echoCounter = UInt8.random(in: 0..<255)

    public init() throws {
        guard let device = Self.find() else { throw DeviceError.notFound }
        self.device = device
        // Exclusive: a second reader acknowledging the same stream corrupts it.
        let status = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        guard status == kIOReturnSuccess else { throw DeviceError.openFailed(status) }
        IOHIDDeviceRegisterInputReportCallback(device, buffer, Packet.reportSize, { context, _, _, _, _, bytes, count in
            guard let context else { return }
            let this = Unmanaged<KeyzenDevice>.fromOpaque(context).takeUnretainedValue()
            let report = Array(UnsafeBufferPointer(start: bytes, count: count))
            if let event = DeviceEvent(textReport: report) {
                this.onEvent?(event)
            } else if let packet = try? Packet(deviceReport: report) {
                this.received.append(packet)
                if let event = DeviceEvent(packet) { this.onEvent?(event) }
            }
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceRegisterRemovalCallback(device, { context, _, _ in
            guard let context else { return }
            Unmanaged<KeyzenDevice>.fromOpaque(context).takeUnretainedValue().isRemoved = true
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    }

    deinit {
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        buffer.deallocate()
    }

    public func send(_ type: MessageType, payload: [UInt8] = []) throws {
        guard !type.isDisruptive else { throw DeviceError.refused(type) }
        let reports = Packet.encode(type, payload: payload) {
            echoCounter = UInt8((Int(echoCounter) + 1) % 255)
            return echoCounter
        }
        for report in reports {
            let status = IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, 0, report, report.count)
            guard status == kIOReturnSuccess else { throw DeviceError.sendFailed(status) }
        }
    }

    /// Runs the run loop briefly, delivering live input and discarding everything else.
    public func poll(_ seconds: TimeInterval) {
        // With nothing left to run, for example after removal, the run loop returns at once.
        if CFRunLoopRunInMode(.defaultMode, seconds, false) == .finished { Thread.sleep(forTimeInterval: seconds) }
        received.removeAll()
    }

    /// Runs the current run loop for `seconds` and returns everything received.
    public func collect(for seconds: TimeInterval) -> [Packet] {
        received.removeAll()
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { CFRunLoopRunInMode(.defaultMode, 0.05, false) }
        return received
    }

    /// Runs the run loop until a reply of this type arrives. Returns false after the timeout.
    @discardableResult
    public func waitForReply(to type: MessageType, timeout: TimeInterval) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            CFRunLoopRunInMode(.defaultMode, 0.01, false)
            let found = received.contains { $0.messageType == type }
            received.removeAll()
            if found { return true }
        }
        return false
    }

    /// Reads every onboard profile. Sends only profile requests and per-piece acknowledgements.
    /// A read that fails validation is retried.
    public func readProfiles(attempts: Int = 3) throws -> [Profile] {
        var failure: any Error = ProfileError.incomplete
        for _ in 0..<attempts {
            drain(untilQuietFor: 0.5)
            do { return try readOnce() } catch let error as ProfileError { failure = error }
        }
        throw failure
    }

    private func readOnce(timeout: TimeInterval = 30, idle: TimeInterval = 2.5) throws -> [Profile] {
        var assembler = ProfileAssembler()
        received.removeAll()
        try send(.profilePayloadV2)
        let end = Date().addingTimeInterval(timeout)
        var last = Date()
        while !assembler.isComplete, Date() < end, Date().timeIntervalSince(last) < idle {
            CFRunLoopRunInMode(.defaultMode, 0.02, false)
            let batch = received
            received.removeAll()
            for packet in batch where packet.messageType == .profilePayloadV2 {
                last = Date()
                if try assembler.add(packet) { try send(.profileInputPiece) }
            }
        }
        return try assembler.finish()
    }

    /// Acknowledges leftovers of an abandoned stream until the device stops sending.
    private func drain(untilQuietFor quiet: TimeInterval, limit: TimeInterval = 30) {
        let end = Date().addingTimeInterval(limit)
        var last = Date()
        while Date() < end, Date().timeIntervalSince(last) < quiet {
            CFRunLoopRunInMode(.defaultMode, 0.02, false)
            for packet in received where packet.messageType == .profilePayloadV2 {
                last = Date()
                try? send(.profileInputPiece)
            }
            received.removeAll()
        }
    }

    private static func find() -> IOHIDDevice? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOHIDDeviceKey), &iterator) == kIOReturnSuccess
        else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func number(_ key: String) -> Int? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int
            }
            if number(kIOHIDVendorIDKey) == vendorID, number(kIOHIDProductIDKey) == productID,
               number(kIOHIDPrimaryUsagePageKey) == usagePage, number(kIOHIDPrimaryUsageKey) == usage {
                return IOHIDDeviceCreate(kCFAllocatorDefault, service)
            }
        }
        return nil
    }
}
