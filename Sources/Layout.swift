import CoreGraphics

/// Where each key really sits, in key widths from the top left. Rows are staggered,
/// so LED numbers alone don't say what lines up with what.
enum Layout {
    static let width: CGFloat = 16, height: CGFloat = 6
    static let keys: [UInt8: CGRect] = {
        var k: [UInt8: CGRect] = [:]
        func row(_ y: CGFloat, _ list: [(led: Int, x: CGFloat, w: CGFloat)]) { for i in list { k[UInt8(i.led)] = CGRect(x: i.x, y: y, width: i.w, height: 1) } }
        func run(_ first: Int, _ n: Int, _ x: CGFloat) -> [(led: Int, x: CGFloat, w: CGFloat)] { (0..<n).map { (first + $0 * 6, x + CGFloat($0), 1) } }
        row(0, [(0, 0, 1)] + run(12, 4, 2) + run(36, 4, 6.2) + run(60, 4, 10.6))
        row(1, run(1, 13, 0) + [(79, 13, 2), (85, 15, 1)])
        row(2, [(2, 0, 1.5)] + run(8, 12, 1.5) + [(80, 13.5, 1.5), (86, 15, 1)])
        row(3, [(3, 0, 1.75)] + run(9, 11, 1.75) + [(81, 12.75, 2.25), (87, 15, 1)])
        row(4, [(4, 0, 2.25)] + run(10, 10, 2.25) + [(70, 12.25, 1.75), (82, 14, 1), (88, 15, 1)])
        row(5, [(5, 0, 1.25), (11, 1.25, 1.25), (17, 2.5, 1.25), (35, 3.75, 6.25), (53, 10, 1.25), (59, 11.25, 1.25), (77, 13, 1), (83, 14, 1), (89, 15, 1)])
        return k
    }()
    static let labels: [UInt8: String] = {
        var l: [UInt8: String] = [0: "Esc", 79: "⌫", 85: "Del", 2: "Tab", 86: "PgUp", 3: "Caps", 81: "Enter", 87: "PgDn", 4: "Shift", 70: "Shift", 82: "↑", 88: "End",
                                  5: "Ctrl", 11: "Win", 17: "Alt", 53: "Fn", 59: "Ctrl", 77: "←", 83: "↓", 89: "→"]
        for i in 1...12 { l[UInt8(6 + i * 6)] = "F\(i)" }
        for (first, text) in [(1, "`1234567890-="), (8, "QWERTYUIOP[]\\"), (9, "ASDFGHJKL;'"), (10, "ZXCVBNM,./")] {
            for (i, ch) in text.enumerated() { l[UInt8(first + i * 6)] = String(ch) }
        }
        return l
    }()
    /// The key in a row that covers x; nil in a gap or off the board.
    static func key(_ row: Int, _ x: CGFloat) -> UInt8? {
        keys.first { Int($0.value.minY) == row && $0.value.minX <= x && x < $0.value.maxX }?.key
    }
    static func row(_ y: Int) -> [(led: UInt8, mid: CGFloat)] {
        keys.filter { Int($0.value.minY) == y }.map { ($0.key, $0.value.midX) }.sorted { $0.mid < $1.mid }
    }
}
