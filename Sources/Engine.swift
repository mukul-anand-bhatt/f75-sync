import Foundation

struct Settings { var on = true, effect = Effect.pulse, hue: Float? = nil, gain: Float = 1 }

/// Audio in, colors out, on one background thread.
final class Engine {
    private let lock = NSLock()
    private var _settings = Settings(), _status = "Starting…", _frame: Frame?, quitting = false
    private(set) var framesSent = 0, slowest = 0.0, heardSound = false
    private let finished = DispatchSemaphore(value: 0)
    var settings: Settings {
        get { lock.withLock { _settings } }
        set { lock.withLock { _settings = newValue } }
    }
    /// What the keyboard is showing now; nil when nothing is being sent.
    var frame: Frame? { lock.withLock { _frame } }
    var status: String { lock.withLock { _status } }

    func start() { Thread.detachNewThread { self.run() } }
    func stop() { lock.withLock { quitting = true }; _ = finished.wait(timeout: .now() + 3) }

    private func run() {
        let keyboard = Keyboard(), audio = AudioTap(), analyzer = Analyzer(), renderer = Renderer()
        var audioOn = false, audioError: String?, nextConnect = Date.distantPast, nextAudio = Date.distantPast
        var last = Date(), lastSound = Date.distantPast, lastSent = Date.distantPast, previous: Frame?
        defer { audio.stop(); keyboard.disconnect(); finished.signal() }

        while !lock.withLock({ quitting }) {
            let now = Date(), s = settings
            let dt = Float(min(now.timeIntervalSince(last), 0.25)); last = now
            guard s.on else {
                if audioOn { audio.stop(); audioOn = false }
                keyboard.disconnect(); nextConnect = .distantPast; nextAudio = .distantPast
                show(nil); set("Off"); Thread.sleep(forTimeInterval: 0.2); continue
            }
            if !audioOn || audio.stalled, now > nextAudio {
                nextAudio = now.addingTimeInterval(3)
                do { try audio.start(); audioOn = true; audioError = nil }
                catch let e as AudioTap.Failure { audioOn = false; audioError = "Can't listen to system audio (\(e.step), \(e.code))" }
                catch { audioOn = false; audioError = "Can't listen to system audio" }
            }
            if keyboard.state != .ready, now > nextConnect { keyboard.connect(); nextConnect = Date().addingTimeInterval(2) }

            let levels = analyzer.process(audio.latest(), rate: audio.rate, dt: dt, gain: s.gain)
            if !levels.silent { lastSound = now; heardSound = true }
            let playing = now.timeIntervalSince(lastSound) < 2
            if keyboard.state != .ready || !playing { show(nil) }
            if keyboard.state == .ready, playing {
                // After 2 s of silence we stop sending and the keyboard's own lighting returns.
                let f = renderer.frame(s.effect, levels, dt: dt, fixedHue: s.hue)
                if f != previous || now.timeIntervalSince(lastSent) > 0.1 {
                    let began = Date()
                    if keyboard.send(f) { framesSent += 1; show(f) }
                    lastSent = now; previous = f
                    slowest = max(slowest, Date().timeIntervalSince(began))
                }
            }
            switch keyboard.state {
            case .needsPermission: set("Needs Input Monitoring permission")
            case .searching: set("Keyboard not found on Bluetooth")
            case .noReply: set("Keyboard isn't answering, retrying")
            case .wrongModel: set("This keyboard isn't an AULA F75")
            case .ready: set(audioError ?? (playing ? "Syncing to music" : "Waiting for sound"))
            }
            // ~30 updates a second leaves Bluetooth room for typing.
            Thread.sleep(forTimeInterval: max(0.004, 0.033 - Date().timeIntervalSince(now)))
        }
    }
    private func show(_ f: Frame?) { lock.withLock { _frame = f } }
    private func set(_ s: String) { lock.withLock { _status = s } }
}
