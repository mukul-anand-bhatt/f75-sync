import Foundation

struct Settings { var on = true, effect = Effect.pulse, hue: Float? = nil, gain: Float = 1, brightness: Float = 1, speed: Float = 1 }

/// Audio in, colors out, on one background thread.
final class Engine {
    private let lock = NSLock()
    private var _settings = Settings(), _status = "Starting…", _frame: Frame?, _link: Connection?, quitting = false
    private(set) var framesSent = 0, slowest = 0.0, heardSound = false
    private let finished = DispatchSemaphore(value: 0)
    var settings: Settings {
        get { lock.withLock { _settings } }
        set { lock.withLock { _settings = newValue } }
    }
    /// What the keyboard is showing now; nil when nothing is being sent.
    var frame: Frame? { lock.withLock { _frame } }
    var link: Connection? { lock.withLock { _link } }
    var status: String { lock.withLock { _status } }

    func start() { Thread.detachNewThread { self.run() } }
    func stop() { lock.withLock { quitting = true }; _ = finished.wait(timeout: .now() + 3) }

    private func run() {
        let keyboard = Keyboard(), audio = AudioTap(), analyzer = Analyzer(), renderer = Renderer()
        var audioOn = false, audioError: String?, nextConnect = Date.distantPast, nextAudio = Date.distantPast, nextCable = Date.distantPast
        var last = Date(), lastSound = Date.distantPast, lastSent = Date.distantPast, previous: Frame?
        defer { audio.stop(); keyboard.disconnect(); finished.signal() }

        while !lock.withLock({ quitting }) {
            let now = Date(), s = settings
            let dt = Float(min(now.timeIntervalSince(last), 0.25)); last = now
            guard s.on else {
                if audioOn { audio.stop(); audioOn = false }
                keyboard.disconnect(); nextConnect = .distantPast; nextAudio = .distantPast
                show(nil); lock.withLock { _link = nil }; set("Lights are off"); Thread.sleep(forTimeInterval: 0.2); continue
            }
            let game = !s.effect.needsMusic
            if game {
                if audioOn { audio.stop(); audioOn = false; nextAudio = .distantPast }
            } else if !audioOn || audio.stalled, now > nextAudio {
                nextAudio = now.addingTimeInterval(3)
                do { try audio.start(); audioOn = true; audioError = nil }
                catch let e as AudioTap.Failure { audioOn = false; audioError = "Can't listen to system audio (\(e.step), \(e.code))" }
                catch { audioOn = false; audioError = "Can't listen to system audio" }
            }
            if now > nextCable { nextCable = now.addingTimeInterval(2); if keyboard.cableAppeared() { keyboard.disconnect(); nextConnect = .distantPast } }
            if keyboard.state != .ready, now > nextConnect { keyboard.connect(); nextConnect = Date().addingTimeInterval(2) }

            let levels = analyzer.process(audio.latest(), rate: audio.rate, dt: dt, gain: s.gain)
            if !levels.silent { lastSound = now; heardSound = true }
            let playing = game || now.timeIntervalSince(lastSound) < 2
            if keyboard.state != .ready || !playing { show(nil) }
            if keyboard.state == .ready, playing {
                // With no music we stop sending, and the keyboard's own lighting returns.
                let pace = game ? min(dt * s.speed, 0.25) : dt      // music effects follow the music
                let f = renderer.frame(s.effect, levels, dt: pace, fixedHue: s.hue, rich: keyboard.link == .cable).dimmed(s.brightness)
                if f != previous || now.timeIntervalSince(lastSent) > 0.1 {
                    let began = Date()
                    if keyboard.send(f) { framesSent += 1; show(f) }
                    lastSent = now; previous = f
                    slowest = max(slowest, Date().timeIntervalSince(began))
                }
            }
            switch keyboard.state {
            case .needsPermission: set("Needs Input Monitoring permission")
            case .searching: set("Keyboard not found")
            case .noReply: set("Keyboard isn't answering, retrying")
            case .wrongModel: set("This keyboard isn't an AULA F75")
            case .ready: set(audioError ?? (game ? "Playing animation" : playing ? "Syncing to music" : "Waiting for sound"))
            }
            lock.withLock { _link = keyboard.link }
            // ~30 updates a second leaves Bluetooth room for typing. The cable can do 60.
            Thread.sleep(forTimeInterval: max(0.004, (keyboard.link == .cable ? 0.0166 : 0.033) - Date().timeIntervalSince(now)))
        }
    }
    private func show(_ f: Frame?) { lock.withLock { _frame = f } }
    private func set(_ s: String) { lock.withLock { _status = s } }
}
