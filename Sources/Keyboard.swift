import Foundation
import IOKit.hid

/// Bluetooth link to the keyboard. Use from one thread only.
final class Keyboard {
    enum State: Equatable { case searching, needsPermission, noReply, wrongModel, ready }
    private(set) var state = State.searching
    private let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    private var device: IOHIDDevice?
    private let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 64)
    private var model: UInt8?
    private let mode = CFRunLoopMode.defaultMode.rawValue

    init() {
        IOHIDManagerSetDeviceMatching(manager, [kIOHIDVendorIDKey: 0x3554, kIOHIDProductIDKey: 0xFA07] as CFDictionary)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetCurrent(), mode)
    }

    /// Finds the keyboard and confirms it is an F75 before any color is sent.
    func connect() {
        disconnect()
        CFRunLoopRunInMode(.defaultMode, 0.05, false)
        let all = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        guard let d = all.first(where: { (IOHIDDeviceGetProperty($0, kIOHIDMaxOutputReportSizeKey as CFString) as? Int ?? 0) >= 20 })
        else { state = .searching; return }
        guard IOHIDDeviceOpen(d, 0) == kIOReturnSuccess else {
            state = IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted ? .searching : .needsPermission
            return
        }
        device = d; model = nil
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(d, buffer, 64, { ctx, _, _, _, id, p, n in
            guard id == 0x13, n >= 11, p[1] == 0x05, let ctx else { return }   // never looks at keystrokes
            Unmanaged<Keyboard>.fromOpaque(ctx).takeUnretainedValue().model = p[10]
        }, me)
        IOHIDDeviceScheduleWithRunLoop(d, CFRunLoopGetCurrent(), mode)
        for _ in 0..<3 where model == nil {
            _ = write(Wire.modelQuery)
            let end = Date().addingTimeInterval(0.6)
            while model == nil, Date() < end { CFRunLoopRunInMode(.defaultMode, 0.05, true) }
        }
        // Stop receiving input: only the model reply was needed.
        IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetCurrent(), mode)
        switch model {
        case Wire.modelF75: state = .ready
        case nil: disconnect(); state = .noReply
        default: disconnect(); state = .wrongModel
        }
    }

    func disconnect() {
        if let d = device { IOHIDDeviceUnscheduleFromRunLoop(d, CFRunLoopGetCurrent(), mode); IOHIDDeviceClose(d, 0) }
        device = nil; state = .searching
    }

    func send(_ f: Frame) -> Bool {
        for p in Wire.packets(f) where !write(p) { disconnect(); return false }
        return true
    }

    private func write(_ p: [UInt8]) -> Bool {
        guard let device else { return false }
        return IOHIDDeviceSetReport(device, kIOHIDReportTypeOutput, CFIndex(Wire.reportID), p, p.count) == kIOReturnSuccess
    }
}
