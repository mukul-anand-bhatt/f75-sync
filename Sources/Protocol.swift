import Foundation

struct RGB: Equatable {
    var r: UInt8, g: UInt8, b: UInt8
    init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { self.r = r; self.g = g; self.b = b }
    /// h, s, v in 0...1
    init(h: Float, s: Float, v: Float) {
        let h6 = (h - floor(h)) * 6, i = Int(h6) % 6, f = h6 - floor(h6)
        let v = min(max(v, 0), 1), p = v * (1 - s), q = v * (1 - s * f), t = v * (1 - s * (1 - f))
        let (r, g, b) = [(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)][i]
        self.init(UInt8(r * 255), UInt8(g * 255), UInt8(b * 255))
    }
}

struct KeyGroup: Equatable { var color: RGB, ids: [UInt8] }

enum Frame: Equatable {
    case solid(RGB)
    case keys(RGB, [UInt8])     // one color, listed LEDs lit, the rest off
    case groups([KeyGroup])     // several colors
    case full([RGB])            // a color for each LED number; cable only

    /// The same picture with every color turned down; level is 0...1.
    func dimmed(_ level: Float) -> Frame {
        guard level < 1 else { return self }
        func dim(_ c: RGB) -> RGB { RGB(UInt8(Float(c.r) * level), UInt8(Float(c.g) * level), UInt8(Float(c.b) * level)) }
        switch self {
        case .solid(let c): return .solid(dim(c))
        case .keys(let c, let ids): return .keys(dim(c), ids)
        case .groups(let g): return .groups(g.map { KeyGroup(color: dim($0.color), ids: $0.ids) })
        case .full(let all): return .full(all.map(dim))
        }
    }

    func color(_ led: UInt8) -> RGB? {
        switch self {
        case .solid(let c): return c
        case .keys(let c, let ids): return ids.contains(led) ? c : nil
        case .groups(let gs): return gs.first { $0.ids.contains(led) }?.color
        case .full(let all): return Int(led) < all.count ? all[Int(led)] : nil
        }
    }
}

/// Only two commands exist here on purpose, "which model are you?" and "temporary live
/// color", each in a Bluetooth and a cable form. Nothing that writes settings or firmware.
enum Wire {
    static let reportID: UInt8 = 0x13
    static let modelF75: UInt8 = 0xCD
    /// LED numbers from the vendor's F75 layout; number = column * 6 + row.
    static let leds: [UInt8] = [0,1,2,3,4,5,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,24,25,26,27,28,30,31,32,33,34,35,36,37,38,39,40,42,43,44,45,46,48,49,50,51,52,53,54,55,56,57,58,59,60,61,62,63,64,66,67,68,69,70,72,73,74,77,78,79,80,81,82,83,84,85,86,87,88,89]

    static func packet(_ head: [UInt8], _ payload: [UInt8] = []) -> [UInt8] {
        var p = [reportID] + head + payload
        p += [UInt8](repeating: 0, count: 19 - p.count)
        return p + [p.reduce(0, &+)]
    }
    static let modelQuery = packet([0x05, 1, 0, 0])

    // Cable: one big feature report with a color for every LED.
    static let cableReportID: UInt8 = 0x06, cableSize = 520
    static let cableModelQuery: [UInt8] = [0x06, 0x82, 1, 0, 1, 0, 6] + [UInt8](repeating: 0, count: cableSize - 7)
    static func cablePacket(_ f: Frame) -> [UInt8] {
        var p = [UInt8](repeating: 0, count: cableSize)
        p.replaceSubrange(0..<8, with: [0x06, 0x08, 0, 0, 1, 0, 0x7A, 1])
        for led in leds {
            guard let c = f.color(led) else { continue }
            let i = 8 + Int(led) * 3
            p[i] = c.r; p[i + 1] = c.g; p[i + 2] = c.b
        }
        return p
    }

    static func packets(_ f: Frame) -> [[UInt8]] {
        switch f {
        case .full:     // never sent over Bluetooth: it would be far too slow
            return packets(.solid(RGB(0, 0, 0)))
        case .solid(let c):
            return [packet([0x88, 1, 0, 0x23], [c.r, c.g, c.b])]
        case .keys(let c, let ids):
            return packets(.groups([KeyGroup(color: c, ids: ids)]))
        case .groups(let groups):
            let data = groups.filter { !$0.ids.isEmpty }.flatMap { [$0.color.r, $0.color.g, $0.color.b, UInt8($0.ids.count)] + $0.ids }
            if data.isEmpty { return packets(.solid(RGB(0, 0, 0))) }
            let n = (data.count + 13) / 14
            return (0..<n).map { i in
                let part = Array(data[(i * 14)..<min(data.count, (i + 1) * 14)])
                return packet([0x88, UInt8(n), UInt8(i), 0x10 + UInt8(part.count)], part)
            }
        }
    }
}
