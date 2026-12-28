import Foundation
import IOKit.hid

enum Connection: String { case cable = "Cable", bluetooth = "Bluetooth" }

/// Connection to the keyboard: the cable when it answers there, otherwise Bluetooth.
/// Use from one thread only.
final class Keyboard {
    enum State: Equatable { case searching, needsPermission, noReply, wrongModel, ready }
    private(set) var state = State.searching
    private(set) var link: Connection?
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var model: UInt8?
    private var cableRefused = false        // cable is plugged in but didn't answer as an F75
    private let mode = CFRunLoopMode.defaultMode.rawValue

    init() {
        IOHIDManagerSetDeviceMatchingMultiple(manager, [
            [kIOHIDVendorIDKey: 0x258A, kIOHIDProductIDKey: 0x010C],
            [kIOHIDVendorIDKey: 0x3554, kIOHIDProductIDKey: 0xFA07],
        ] as CFArray)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), mode)
    }

    private func find(_ link: Connection) -> IOHIDDevice? {
        let all = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        return all.first { d in
            func number(_ k: String) -> Int { IOHIDDeviceGetProperty(d, k as CFString) as? Int ?? 0 }
            let usb = number(kIOHIDVendorIDKey) == 0x258A
            return link == .cable ? usb && number(kIOHIDMaxFeatureReportSizeKey) == Wire.cableSize
                                  : !usb && number(kIOHIDMaxOutputReportSizeKey) >= 20
        }
    }

    /// True when we are on Bluetooth and a cable has since been plugged in.
    func cableAppeared() -> Bool {
        CFRunLoopRunInMode(.defaultMode, 0.005, false)
        let present = find(.cable) != nil
        if !present { cableRefused = false }
        return present && link == .bluetooth && !cableRefused
    }

    /// Finds the keyboard and confirms it is an F75 before any color is sent.
    func connect() {
        disconnect()
        CFRunLoopRunInMode(.defaultMode, 0.05, false)
        var result = State.searching
        for l in [Connection.cable, .bluetooth] {
            guard let d = find(l) else { continue }
            guard IOHIDDeviceOpen(d, 0) == kIOReturnSuccess else {
                if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted { result = .needsPermission }
                continue
            }
            device = d; link = l
            let id = l == .cable ? cableModel() : bluetoothModel()
            if id == Wire.modelF75 { cableRefused = l == .bluetooth && find(.cable) != nil; state = .ready; return }
            result = id == nil ? .noReply : .wrongModel
            disconnect()
        }
        state = result
    }

    private func cableModel() -> UInt8? {
        for _ in 0..<3 {
            guard write(Wire.cableModelQuery, .cable) else { return nil }
            var reply = [UInt8](repeating: 0, count: Wire.cableSize), n = CFIndex(Wire.cableSize)
            reply[0] = Wire.cableReportID
            if IOHIDDeviceGetReport(device!, kIOHIDReportTypeFeature, CFIndex(Wire.cableReportID), &reply, &n) == kIOReturnSuccess,
               n > 13, reply[13] != 0 { return reply[13] }
            Thread.sleep(forTimeInterval: 0.05)
        }
        return nil
    }

    private func bluetoothModel() -> UInt8? {
        let d = device!
        model = nil
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { ctx, _, _, _, id, p, n in
            guard id == 0x13, n >= 11, p[1] == 0x05, let ctx else { return }   // never looks at keystrokes
            Unmanaged<Keyboard>.fromOpaque(ctx).takeUnretainedValue().model = p[10]
        }, Unmanaged.passUnretained(self).toOpaque())
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetCurrent(), mode)
        for _ in 0..<3 where model == nil {
            _ = write(Wire.modelQuery, .bluetooth)
            let end = Date().addingTimeInterval(0.6)
            while model == nil, Date() < end { CFRunLoopRunInMode(.defaultMode, 0.05, true) }
        }
        // Stop receiving input: only the model reply was needed.
        IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetCurrent(), mode)
        return model
    }

    func disconnect() {
        if let d = device { IOHIDDeviceClose(d, 0) }
        device = nil; link = nil; state = .searching
    }

    func send(_ f: Frame) -> Bool {
        guard let link else { return false }
        for p in link == .cable ? [Wire.cablePacket(f)] : Wire.packets(f) where !write(p, link) { disconnect(); return false }
        return true
    }

    private func write(_ p: [UInt8], _ l: Connection) -> Bool {
        guard let device else { return false }
        return IOHIDDeviceSetReport(device, l == .cable ? kIOHIDReportTypeFeature : kIOHIDReportTypeOutput, CFIndex(p[0]), p, p.count) == kIOReturnSuccess
    }
}
