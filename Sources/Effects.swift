import Foundation

enum Effect: String, CaseIterable {
    case pulse = "Bass Pulse", blend = "Color Blend", beat = "Beat Switch", bars = "Spectrum Bars", burst = "Center Burst"
    var perKey: Bool { self == .bars || self == .burst }
}

final class Renderer {
    private var hue: Float = 0, flash: Float = 0

    /// fixedHue nil = colors drift with the music.
    func frame(_ e: Effect, _ l: Levels, dt: Float, fixedHue: Float?) -> Frame {
        flash = l.beat ? 1 : flash * exp(-dt / 0.18)
        hue += dt * 0.04
        if l.beat { hue += e == .beat ? 0.29 : 0.05 }
        hue -= floor(hue)
        let h = fixedHue ?? hue
        switch e {
        case .pulse:
            return .solid(RGB(h: h, s: 1, v: 0.06 + 0.94 * l.bass))
        case .blend:    // bass = red, mids = green, treble = blue
            func c(_ x: Float) -> UInt8 { UInt8(min(255, 8 + 247 * x)) }
            return .solid(RGB(c(l.bass), c(l.mid * 0.8), c(l.treble)))
        case .beat:
            return .solid(RGB(h: h, s: 1 - 0.5 * flash, v: 0.25 + 0.75 * flash))
        case .bars:     // the bottom row always stays lit, so a frame is never empty
            return .keys(RGB(h: h, s: 1, v: 1), Wire.leds.filter {
                let height = Int((l.bands[min(Int($0) / 6, l.bands.count - 1)] * 5).rounded())
                return 5 - Int($0) % 6 <= height
            })
        case .burst:
            return .keys(RGB(h: h, s: 1, v: 1), Wire.leds.filter { abs(Float($0 / 6) - 7) <= 0.5 + l.bass * 7 })
        }
    }
}
