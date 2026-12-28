import CoreGraphics
import Foundation

/// Blue water filling the lower half of the board, with waves rolling along the surface.
struct Waves {
    private var t: Float = 0

    mutating func advance(_ dt: Float) { t += dt }

    /// Height of the water at x, in rows from the bottom. Averages 3 of the 6 rows.
    /// Two waves cross at different speeds so it doesn't look like a loop.
    func surface(_ x: CGFloat) -> Float {
        let x = Float(x)
        return 3 + 0.8 * sin(x * 0.7 - t * 1.6) + 0.35 * sin(x * 0.38 + t * 0.9 + 1)
    }

    /// How much of a key is under water, 0...1, and how deep it is below the surface in rows.
    private func water(_ k: CGRect) -> (fill: Float, depth: Float) {
        let depth = surface(k.midX) - Float(5 - k.minY)
        return (min(max(depth, 0), 1), max(depth, 0))
    }

    /// Cable: every key has its own shade, and keys at the surface fade in and out.
    func smooth() -> Frame {
        .full((0..<90).map { i in
            guard let k = Layout.keys[UInt8(i)] else { return RGB(0, 0, 0) }
            let (fill, depth) = water(k), deep = min(depth / 3.2, 1)
            let glint = 0.88 + 0.12 * sin(Float(k.midX) * 0.9 + Float(k.minY) * 1.7 - t * 1.1)
            func c(_ top: Float, _ bottom: Float) -> UInt8 { UInt8(min(max((top + (bottom - top) * deep) * fill * glint, 0), 255)) }
            return RGB(c(70, 0), c(230, 15), c(255, 150))
        })
    }

    /// Bluetooth: three shades by depth, to keep each update small.
    func stepped() -> Frame {
        let shades = [RGB(70, 215, 255), RGB(0, 80, 255), RGB(0, 20, 140)]
        var ids = [[UInt8]](repeating: [], count: shades.count)
        for (led, k) in Layout.keys {
            let (fill, depth) = water(k)
            if fill >= 0.5 { ids[depth < 1.5 ? 0 : depth < 2.5 ? 1 : 2].append(led) }
        }
        return .groups(shades.indices.filter { !ids[$0].isEmpty }.map { KeyGroup(color: shades[$0], ids: ids[$0].sorted()) })
    }
}
