import CoreAudio
import Foundation

/// Listens to everything the Mac is playing (not the microphone).
final class AudioTap {
    private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
    private var proc: AudioDeviceIOProcID?
    private let lock = NSLock()
    private var ring = [Float](repeating: 0, count: Analyzer.size), pos = 0
    private var lastCallback = Date.distantPast
    private(set) var rate: Float = 48000

    struct Failure: Error { let step: String, code: OSStatus }
    private func check(_ s: OSStatus, _ step: String) throws { if s != noErr { throw Failure(step: step, code: s) } }

    var stalled: Bool { lock.withLock { Date().timeIntervalSince(lastCallback) > 2 } }

    func start() throws {
        stop()
        do {
            let d = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
            d.name = "F75 Sync"; d.isPrivate = true; d.muteBehavior = .unmuted
            try check(AudioHardwareCreateProcessTap(d, &tap), "create tap")
            var fmt = AudioStreamBasicDescription(), size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
            var addr = AudioObjectPropertyAddress(mSelector: kAudioTapPropertyFormat, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            try check(AudioObjectGetPropertyData(tap, &addr, 0, nil, &size, &fmt), "read format")
            if fmt.mSampleRate > 0 { rate = Float(fmt.mSampleRate) }
            let config: [String: Any] = [
                kAudioAggregateDeviceNameKey: "F75 Sync",
                kAudioAggregateDeviceUIDKey: UUID().uuidString,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: d.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
            ]
            try check(AudioHardwareCreateAggregateDevice(config as CFDictionary, &device), "create device")
            try check(AudioDeviceCreateIOProcIDWithBlock(&proc, device, nil) { [weak self] _, input, _, _, _ in self?.receive(input) }, "create reader")
            lock.withLock { lastCallback = Date() }
            try check(AudioDeviceStart(device, proc), "start")
        } catch { stop(); throw error }
    }

    func stop() {
        if device != kAudioObjectUnknown {
            if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc) }
            AudioHardwareDestroyAggregateDevice(device)
        }
        if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap) }
        proc = nil; device = AudioObjectID(kAudioObjectUnknown); tap = AudioObjectID(kAudioObjectUnknown)
        lock.withLock { for i in ring.indices { ring[i] = 0 } }
    }

    private func receive(_ list: UnsafePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: list))
        lock.lock(); defer { lock.unlock() }
        lastCallback = Date()
        guard let first = buffers.first, let data = first.mData?.assumingMemoryBound(to: Float.self) else { return }
        let ch = max(1, Int(first.mNumberChannels)), frames = Int(first.mDataByteSize) / 4 / ch
        let second = ch == 1 && buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
        for i in 0..<frames {
            let left = data[i * ch], right = ch > 1 ? data[i * ch + 1] : (second?[i] ?? left)
            ring[pos] = (left + right) / 2
            pos = (pos + 1) % ring.count
        }
    }

    func latest() -> [Float] { lock.withLock { Array(ring[pos...] + ring[..<pos]) } }
}
