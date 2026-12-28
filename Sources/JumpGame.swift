import CoreGraphics

/// A little runner: the player stays put, pipes and blocks scroll past, and it jumps by itself.
struct JumpGame {
    static let playerX: CGFloat = 5, spacing: CGFloat = 12, speed: CGFloat = 4
    private var distance: CGFloat = 0
    static let player = RGB(255, 0, 0), ground = RGB(150, 45, 0), pipe = RGB(0, 255, 0), block = RGB(255, 170, 0), coin = RGB(255, 255, 255)

    /// The key in a row closest to x; nil when x is off the board or in a gap.
    static func key(_ row: Int, _ x: CGFloat) -> UInt8? {
        guard let k = Layout.row(row).min(by: { abs($0.mid - x) < abs($1.mid - x) }), abs(k.mid - x) <= 0.8 else { return nil }
        return k.led
    }

    /// How many rows off the ground, given how far away the pipe and the block are.
    static func height(pipe: CGFloat, block: CGFloat) -> Int {
        func arc(_ d: CGFloat, _ peak: CGFloat) -> CGFloat { let u = d / 2; return abs(u) < 1 ? peak * (1 - u * u) : 0 }
        return Int(max(arc(pipe, 2.3), arc(block, 1.3)).rounded())
    }

    mutating func frame(dt: Float) -> Frame {
        distance = (distance + CGFloat(dt) * Self.speed).truncatingRemainder(dividingBy: Self.spacing)
        // Offsets from the player: pipes every 12 keys, blocks halfway between.
        let pipes = [-1, 0, 1, 2].map { CGFloat($0) * Self.spacing - distance }
        let blocks = pipes.map { $0 + Self.spacing / 2 }
        func nearest(_ a: [CGFloat]) -> CGFloat { a.min { abs($0) < abs($1) }! }
        let up = Self.height(pipe: nearest(pipes), block: nearest(blocks))

        var used = Set<UInt8>()
        func group(_ c: RGB, _ ids: [UInt8?]) -> KeyGroup { KeyGroup(color: c, ids: ids.compactMap { $0 }.filter { used.insert($0).inserted }) }
        let body = group(Self.player, [Self.key(4 - up, Self.playerX), Self.key(3 - up, Self.playerX)])
        // A bumped block pays out a coin on the F-row.
        let coins = group(Self.coin, blocks.filter { $0 < 0.5 && $0 > -2 }.map { Self.key(0, Self.playerX + $0) })
        let boxes = group(Self.block, blocks.map { Self.key(1, Self.playerX + $0) })
        let tubes = group(Self.pipe, pipes.map { Self.key(4, Self.playerX + $0) })
        let floor = group(Self.ground, Layout.row(5).map(\.led))
        return .groups([body, coins, boxes, tubes, floor].filter { !$0.ids.isEmpty })
    }
}
