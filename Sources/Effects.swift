import Foundation

enum Effect: String, CaseIterable {
    case pulse = "Bass Pulse", blend = "Color Blend", beat = "Beat Switch", rainbow = "Rainbow Bars", bars = "Spectrum Bars", burst = "Center Burst", jump = "Jump Game", waves = "Water Waves"
    case snake = "Snake", duel = "Brick Duel", blocks = "Falling Blocks", space = "Space Battle", muncher = "Dot Muncher"
    case aquarium = "Aquarium", heart = "Heart Monitor", rocket = "Rocket Launch", campfire = "Campfire", storm = "Thunderstorm"
    /// The effects in Animations.swift. They play by themselves and pick their own colors.
    var animation: (any Animation.Type)? {
        switch self {
        case .snake: return Snake.self
        case .duel: return BrickDuel.self
        case .blocks: return FallingBlocks.self
        case .space: return SpaceBattle.self
        case .muncher: return DotMuncher.self
        case .aquarium: return Aquarium.self
        case .heart: return HeartMonitor.self
        case .rocket: return RocketLaunch.self
        case .campfire: return Campfire.self
        case .storm: return Thunderstorm.self
        default: return nil
        }
    }
    var needsMusic: Bool { self != .jump && self != .waves && animation == nil }
    var usesColor: Bool { ![.blend, .rainbow, .jump, .waves].contains(self) && animation == nil }
}

final class Renderer {
    private var hue: Float = 0, flash: Float = 0, game = JumpGame(), waves = Waves()
    private var animation: (effect: Effect, state: any Animation)?

    /// fixedHue nil = colors drift with the music. rich = a color per key, for the cable.
    func frame(_ e: Effect, _ l: Levels, dt: Float, fixedHue: Float?, rich: Bool = false) -> Frame {
        flash = l.beat ? 1 : flash * exp(-dt / 0.18)
        hue += dt * 0.04
        if l.beat { hue += e == .beat ? 0.29 : 0.05 }
        hue -= floor(hue)
        let h = fixedHue ?? hue
        if let kind = e.animation {
            var a = animation?.effect == e ? animation!.state : kind.init()     // choosing another effect starts it fresh
            defer { animation = (e, a) }
            return a.frame(dt: dt, rich: rich)
        }
        switch e {
        case .pulse:
            return .solid(RGB(h: h, s: 1, v: 0.06 + 0.94 * l.bass))
        case .blend:    // bass = red, mids = green, treble = blue
            func c(_ x: Float) -> UInt8 { UInt8(min(255, 8 + 247 * x)) }
            return .solid(RGB(c(l.bass), c(l.mid * 0.8), c(l.treble)))
        case .beat:
            return .solid(RGB(h: h, s: 1 - 0.5 * flash, v: 0.25 + 0.75 * flash))
        case .waves:
            waves.advance(dt)
            return rich ? waves.smooth() : waves.stepped()
        case .jump:
            return game.frame(dt: dt)
        case .rainbow where rich:
            return full { x, y in
                let fill = y == 5 ? 1 : min(max(band(l, x) * 5.4 - Float(4 - y), 0), 1)
                return RGB(h: Float(x / Layout.width) * 0.83, s: 1, v: fill)
            }
        case .rainbow:  // eight bars, each its own color; the bottom row always shows them all
            let count = 8
            var ids = [[UInt8]](repeating: [], count: count)
            for (led, k) in Layout.keys {
                let bar = min(Int(k.midX / Layout.width * CGFloat(count)), count - 1)
                let level = max(l.bands[bar * 15 / count], l.bands[min(bar * 15 / count + 1, 14)])
                if 5 - Int(k.minY) <= Int((level * 5).rounded()) { ids[bar].append(led) }
            }
            return .groups((0..<count).filter { !ids[$0].isEmpty }.map { KeyGroup(color: RGB(h: Float($0) / Float(count) * 0.95, s: 1, v: 1), ids: ids[$0].sorted()) })
        case .bars where rich:      // a rainbow across, brighter towards each bar's tip
            return full { x, y in
                let fill = min(max(band(l, x) * 6 - Float(5 - y), y == 5 ? 0.25 : 0), 1), up = Float(5 - y) / 5
                return RGB(h: fixedHue.map { $0 + up * 0.08 } ?? hue + Float(x) / 20, s: 1, v: fill * (0.55 + 0.45 * up))
            }
        case .burst where rich:     // a soft glow that spreads from the middle
            return full { x, y in
                let dx = Float(x) - 8, dy = (Float(y) - 2.5) * 1.6, distance = sqrt(dx * dx + dy * dy)
                return RGB(h: h + (fixedHue == nil ? distance * 0.035 : 0), s: 1, v: min(max((l.bass * 9 + 1.5 - distance) / 3, 0.03), 1))
            }
        case .snake, .duel, .blocks, .space, .muncher, .aquarium, .heart, .rocket, .campfire, .storm:
            return .groups([])      // handled above
        case .bars:     // the bottom row always stays lit, so a frame is never empty
            return .keys(RGB(h: h, s: 1, v: 1), Layout.keys.filter { 5 - Int($1.minY) <= Int((band(l, $1.midX) * 5).rounded()) }.map(\.key).sorted())
        case .burst:
            return .keys(RGB(h: h, s: 1, v: 1), Layout.keys.filter { abs(Float($1.midX) - 8) <= 0.7 + l.bass * 7.3 }.map(\.key).sorted())
        }
    }

    private func band(_ l: Levels, _ x: CGFloat) -> Float { l.bands[min(Int(x / Layout.width * CGFloat(l.bands.count)), l.bands.count - 1)] }
    /// A color for each key from its real position: x in key widths, y as the row.
    private func full(_ f: (CGFloat, Int) -> RGB) -> Frame {
        .full((0..<90).map { i in Layout.keys[UInt8(i)].map { f($0.midX, Int($0.minY)) } ?? RGB(0, 0, 0) })
    }
}
