import CoreGraphics
import Foundation

/// An animation that plays by itself. rich = the cable, where every key can have its own shade.
protocol Animation {
    init()
    mutating func frame(dt: Float, rich: Bool) -> Frame
}

/// Colors for some keys; the rest stay dark.
struct Paint {
    private(set) var colors: [UInt8: RGB] = [:]
    mutating func set(_ led: UInt8?, _ c: RGB) { if let led { colors[led] = c } }
    mutating func set(row: Int, x: CGFloat, _ c: RGB) { set(Layout.key(row, x), c) }
    /// Every key in a row whose middle is between two points.
    mutating func set(row: Int, from: CGFloat, to: CGFloat, _ c: RGB) {
        for (led, k) in Layout.keys where Int(k.minY) == row && k.midX >= from && k.midX < to { colors[led] = c }
    }
    func frame(rich: Bool) -> Frame {
        if rich { return .full((0..<90).map { colors[UInt8($0)] ?? RGB(0, 0, 0) }) }
        var groups: [KeyGroup] = []
        for (led, c) in colors.sorted(by: { $0.key < $1.key }) {
            if let i = groups.firstIndex(where: { $0.color == c }) { groups[i].ids.append(led) } else { groups.append(KeyGroup(color: c, ids: [led])) }
        }
        return .groups(groups)
    }
}

/// Bluetooth gets three brightness steps so updates stay small; the cable gets them all.
private func shade(_ v: Float, _ rich: Bool) -> Float {
    let v = min(max(v, 0), 1)
    return rich ? v : (v * 3).rounded() / 3
}
private func scaled(_ c: RGB, _ v: Float) -> RGB { RGB(UInt8(Float(c.r) * v), UInt8(Float(c.g) * v), UInt8(Float(c.b) * v)) }
private let white = RGB(255, 255, 255)

struct Cell: Hashable { var c: Int, r: Int }
/// 14 x 4 squares on the four rows that have no gaps.
enum Grid4 {
    static let columns = 14, rows = 4
    static let leds: [[UInt8]] = [
        [7] + (0...10).map { UInt8(13 + $0 * 6) } + [79, 85], [2] + (0...10).map { UInt8(8 + $0 * 6) } + [74, 86],
        [3] + (0...10).map { UInt8(9 + $0 * 6) } + [81, 87], [4] + (0...9).map { UInt8(10 + $0 * 6) } + [70, 82, 88],
    ]
    static func led(_ p: Cell) -> UInt8? { (0..<rows).contains(p.r) && (0..<columns).contains(p.c) ? leds[p.r][p.c] : nil }
}

// MARK: Games

/// A snake that finds its own way to the food.
struct Snake: Animation {
    private(set) var body = [Cell(c: 3, r: 1), Cell(c: 2, r: 1), Cell(c: 1, r: 1)], food = Cell(c: 9, r: 2), eaten = 0
    private var clock: Float = 0, flash: Float = 0
    init() {}

    private static func next(_ p: Cell) -> [Cell] {
        [Cell(c: p.c + 1, r: p.r), Cell(c: p.c, r: p.r + 1), Cell(c: p.c - 1, r: p.r), Cell(c: p.c, r: p.r - 1)].filter { Grid4.led($0) != nil }
    }
    /// First step of the shortest way to the food, or towards the most open space.
    private func step() -> Cell? {
        let walls = Set(body.dropLast()), head = body[0]
        var from = [head: head], queue = [head], i = 0
        while i < queue.count {
            let p = queue[i]; i += 1
            if p == food {
                var q = p
                while from[q]! != head { q = from[q]! }
                return q
            }
            for n in Self.next(p) where from[n] == nil && !walls.contains(n) { from[n] = p; queue.append(n) }
        }
        return Self.next(head).filter { !walls.contains($0) }.max { room($0, walls) < room($1, walls) }
    }
    private func room(_ start: Cell, _ walls: Set<Cell>) -> Int {
        var seen: Set<Cell> = [start], queue = [start]
        while let p = queue.popLast() { for n in Self.next(p) where !walls.contains(n) && seen.insert(n).inserted { queue.append(n) } }
        return seen.count
    }
    private mutating func move() {
        guard body.count < 18, let n = step() else { flash = 1.2; return }      // full or stuck: flash, then start again
        body.insert(n, at: 0)
        if n == food {
            eaten += 1
            food = (0..<56).map { Cell(c: $0 % 14, r: $0 / 14) }.filter { !body.contains($0) }.randomElement()!
        } else { body.removeLast() }
    }
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        var p = Paint()
        if flash > 0 {
            flash -= dt
            if Int(flash * 5) % 2 == 0 { for b in body { p.set(Grid4.led(b), white) } }
            if flash <= 0 { let e = eaten; self = Snake(); eaten = e }
            return p.frame(rich: rich)
        }
        clock += dt
        if clock >= 0.15 { clock = min(clock - 0.15, 0.15); move() }
        p.set(Grid4.led(food), RGB(255, 0, 0))
        for (i, b) in body.enumerated().reversed() {
            p.set(Grid4.led(b), i == 0 ? RGB(230, 255, 60) : scaled(RGB(0, 220, 20), rich ? 1 - 0.75 * Float(i) / Float(body.count) : 1))
        }
        return p.frame(rich: rich)
    }
}

/// Two paddles keep a ball going from side to side, chipping away at the wall between them.
struct BrickDuel: Animation {
    static let brickX: [CGFloat] = [7, 8, 9], rowColors = [RGB(255, 0, 0), RGB(255, 130, 0), RGB(0, 90, 255), RGB(220, 0, 255)]
    private var x: CGFloat = 4, y: CGFloat = 2.5, vx: CGFloat = 8, vy: CGFloat = 2, left: CGFloat = 3, right: CGFloat = 3
    private var brokeThisPass = false, rally = 0
    private(set) var bricks = Set(0..<12), hits = (left: 0, right: 0), broken = 0
    init() {}

    private static func top(_ p: CGFloat) -> Int { min(max(Int((p - 1).rounded()), 1), 3) }
    private var row: Int { min(max(Int(y), 1), 4) }

    private mutating func advance(_ dt: CGFloat) {
        x += vx * dt; y += vy * dt
        if y < 1.05 { y = 1.05; vy = abs(vy) } else if y > 4.95 { y = 4.95; vy = -abs(vy) }
        let target = y
        func follow(_ p: CGFloat, _ active: Bool) -> CGFloat { p + min(max((active ? target : 3) - p, -7 * dt), 7 * dt) }
        left = follow(left, vx < 0); right = follow(right, vx > 0)
        // One brick per pass, so the wall lasts and the ball always gets across.
        if !brokeThisPass, let c = Self.brickX.firstIndex(where: { abs($0 - x) < 0.5 }), bricks.remove((row - 1) * 3 + c) != nil { brokeThisPass = true; broken += 1 }
        let wall = Layout.keys[Layout.key(row, 0.5)!]!.maxX + 0.4
        if vx < 0, x < wall { x = wall; bounce(); left = cover(left); hits.left += 1 }
        else if vx > 0, x > 14.6 { x = 14.6; bounce(); right = cover(right); hits.right += 1 }
    }
    private mutating func bounce() {
        vx = -vx; brokeThisPass = false
        vy = CGFloat.random(in: 1.2...4) * (Bool.random() ? 1 : -1)
        if bricks.isEmpty { rally += 1; if rally > 4 { rally = 0; bricks = Set(0..<12) } }
    }
    private func cover(_ p: CGFloat) -> CGFloat { let t = Self.top(p); return row == t || row == t + 1 ? p : y }

    mutating func frame(dt: Float, rich: Bool) -> Frame {
        for _ in 0..<8 { advance(CGFloat(dt) / 8) }
        var p = Paint()
        for b in bricks { p.set(row: b / 3 + 1, x: Self.brickX[b % 3], Self.rowColors[b / 3]) }
        for r in [0, 1] {
            p.set(row: Self.top(left) + r, x: 0.5, RGB(0, 255, 90))
            p.set(row: Self.top(right) + r, x: 15.5, RGB(0, 255, 90))
        }
        p.set(row: row, x: x, white)
        return p.frame(rich: rich)
    }
}

/// Shapes drop and stack; full rows flash and clear.
struct FallingBlocks: Animation {
    private static let shapes: [(cells: [Cell], color: RGB)] = [
        ([Cell(c: 0, r: 0), Cell(c: 1, r: 0), Cell(c: 2, r: 0), Cell(c: 3, r: 0)], RGB(0, 220, 255)),
        ([Cell(c: 0, r: 0), Cell(c: 1, r: 0), Cell(c: 0, r: 1), Cell(c: 1, r: 1)], RGB(255, 200, 0)),
        ([Cell(c: 0, r: 0), Cell(c: 0, r: 1), Cell(c: 1, r: 1), Cell(c: 2, r: 1)], RGB(255, 60, 0)),
        ([Cell(c: 1, r: 0), Cell(c: 0, r: 1), Cell(c: 1, r: 1), Cell(c: 2, r: 1)], RGB(200, 0, 255)),
        ([Cell(c: 0, r: 0), Cell(c: 1, r: 0), Cell(c: 1, r: 1), Cell(c: 2, r: 1)], RGB(0, 255, 40)),
    ]
    private(set) var stack: [Cell: RGB] = [:], cleared = 0
    private var shape = 0, column = 0, row = -2, clock: Float = 0, full: [Int] = [], flash: Float = 0
    init() { pick() }

    private func cells(_ s: Int, _ c: Int, _ r: Int) -> [Cell] { Self.shapes[s].cells.map { Cell(c: $0.c + c, r: $0.r + r) } }
    private func fits(_ a: [Cell]) -> Bool { a.allSatisfy { (0..<14).contains($0.c) && $0.r < 4 && stack[$0] == nil } }
    /// A random shape, put where it leaves the fewest holes and stays lowest.
    private mutating func pick() {
        shape = Int.random(in: 0..<Self.shapes.count); row = -2
        var best = Int.max
        for c in (0..<14).shuffled() where fits(cells(shape, c, -2)) {
            var r = -2
            while fits(cells(shape, c, r + 1)) { r += 1 }
            let landed = cells(shape, c, r), taken = Set(landed)
            let holes = landed.filter { let below = Cell(c: $0.c, r: $0.r + 1); return below.r < 4 && stack[below] == nil && !taken.contains(below) }.count
            let gaps = landed.filter { let l = Cell(c: $0.c - 1, r: $0.r); return l.c >= 0 && stack[l] == nil && !taken.contains(l) }.count
            let cost = holes * 20 - landed.map(\.r).reduce(0, +) * 4 + gaps + (landed.contains { $0.r < 0 } ? 500 : 0)
            if cost < best { best = cost; column = c }
        }
    }
    private mutating func step() {
        let down = cells(shape, column, row + 1)
        if fits(down) { row += 1; return }
        let landed = cells(shape, column, row)
        if landed.contains(where: { $0.r < 0 }) { full = [0, 1, 2, 3]; flash = 0.8; return }     // topped out: clear everything
        for c in landed { stack[c] = Self.shapes[shape].color }
        full = (0..<4).filter { r in (0..<14).allSatisfy { stack[Cell(c: $0, r: r)] != nil } }
        if full.isEmpty { pick() } else { flash = 0.45; cleared += full.count }
    }
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        var p = Paint()
        if flash > 0 {
            flash -= dt
            for (c, color) in stack { p.set(Grid4.led(c), full.contains(c.r) ? white : color) }
            if flash <= 0 {
                var next: [Cell: RGB] = [:]
                for (c, color) in stack where !full.contains(c.r) { next[Cell(c: c.c, r: c.r + full.filter { $0 > c.r }.count)] = color }
                stack = next; full = []; pick()
            }
            return p.frame(rich: rich)
        }
        clock += dt
        if clock >= 0.16 { clock = min(clock - 0.16, 0.16); step() }
        for (c, color) in stack { p.set(Grid4.led(c), color) }
        if flash <= 0 { for c in cells(shape, column, row) { p.set(Grid4.led(c), Self.shapes[shape].color) } }
        return p.frame(rich: rich)
    }
}

/// A ship slides along the bottom and shoots down two rows of aliens.
struct SpaceBattle: Animation {
    private var t: Float = 0, ship: Float = 8, reload: Float = 0, wave = 0, pause: Float = 0
    private var shots: [(x: Float, y: Float)] = [], bangs: [(x: Float, row: Int, age: Float)] = []
    private(set) var aliens = Set(0..<10), downed = 0
    init() {}
    private func alienX(_ i: Int) -> Float { 4 + Float(i % 5) * 2 + 2 * sin(t * 0.9) + (i >= 5 ? 0.5 : 0) }

    mutating func frame(dt: Float, rich: Bool) -> Frame {
        t += dt; reload -= dt
        if aliens.isEmpty { pause += dt; if pause > 1 { pause = 0; wave += 1; aliens = Set(0..<10) } }
        if let target = aliens.min(by: { abs(alienX($0) - ship) < abs(alienX($1) - ship) }) {
            let d = alienX(target) - ship
            ship += min(max(d, -7 * dt), 7 * dt)
            if abs(d) < 0.5, reload <= 0 { shots.append((ship, 3.9)); reload = 0.45 }
        }
        let steps = max(1, Int((dt / 0.02).rounded(.up)))       // small steps so a shot can't skip a row
        for _ in 0..<steps {
            for i in shots.indices { shots[i].y -= 11 * dt / Float(steps) }
            for i in shots.indices.reversed() {
                let row = Int(shots[i].y.rounded(.down))
                if let hit = aliens.first(where: { ($0 >= 5 ? 2 : 1) == row && abs(alienX($0) - shots[i].x) < 0.75 }) {
                    aliens.remove(hit); downed += 1; bangs.append((alienX(hit), row, 0)); shots.remove(at: i)
                } else if shots[i].y < 0 { shots.remove(at: i) }
            }
        }
        for i in bangs.indices { bangs[i].age += dt }
        bangs.removeAll { $0.age > 0.3 }

        var p = Paint()
        for a in aliens { p.set(row: a >= 5 ? 2 : 1, x: CGFloat(alienX(a)), RGB(h: Float(wave) * 0.17 + (a >= 5 ? 0.33 : 0.83), s: 1, v: 1)) }
        for b in bangs { p.set(row: b.row, from: CGFloat(b.x) - 0.9, to: CGFloat(b.x) + 0.9, RGB(255, 200, 0)) }
        for s in shots { p.set(row: Int(s.y), x: CGFloat(s.x), white) }
        p.set(row: 4, x: CGFloat(ship), RGB(0, 200, 255))
        return p.frame(rich: rich)
    }
}

/// Runs a winding path eating dots with a ghost behind; on the way back it chases the ghost.
struct DotMuncher: Animation {
    static let path: [Cell] = (0..<4).flatMap { r in (0..<14).map { Cell(c: r % 2 == 0 ? $0 : 13 - $0, r: r) } }
    private var pos: Float = 0, back = false, caught: Float = 0
    init() {}
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        let last = Self.path.count - 1
        var p = Paint()
        if caught > 0 {
            caught -= dt
            p.set(Grid4.led(Self.path[0]), caught > 0.4 ? white : RGB(255, 220, 0))
            return p.frame(rich: rich)
        }
        pos += dt * 8 * (back ? -1 : 1)
        if !back, pos >= Float(last) { pos = Float(last); back = true }
        if back, pos <= 0 { pos = 0; back = false; caught = 0.8 }
        let me = Int(pos.rounded()), ghost = me - 4                   // behind on the way out, ahead on the way back
        for i in Self.path.indices where i % 2 == (back ? 1 : 0) && (back ? i < me : i > me) { p.set(Grid4.led(Self.path[i]), RGB(110, 80, 50)) }
        if ghost >= 0 { p.set(Grid4.led(Self.path[ghost]), back ? RGB(0, 40, 255) : RGB(255, 0, 60)) }
        p.set(Grid4.led(Self.path[me]), RGB(255, 220, 0))
        return p.frame(rich: rich)
    }
}

// MARK: Scenes

struct Aquarium: Animation {
    private struct Fish { var x: Float, row: Int, speed: Float, color: RGB }
    private static let colors = [RGB(255, 90, 0), RGB(255, 220, 0), RGB(255, 0, 130), RGB(0, 255, 120)]
    private var fish = (0..<4).map { Fish(x: Float($0) * 4 + 1, row: $0 + 1, speed: ($0 % 2 == 0 ? 1 : -1) * Float.random(in: 1.5...3), color: colors[$0]) }
    private var bubbles = (0..<3).map { (x: Float($0) * 5 + 3, y: Float($0) * 1.6) }
    private var t: Float = 0
    init() {}
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        t += dt
        var p = Paint()
        if rich {       // moving light in deep water
            for (led, k) in Layout.keys { p.set(led, RGB(0, UInt8(18 + 10 * sin(Float(k.midX) * 0.8 + t)), UInt8(60 + 25 * sin(Float(k.midX) * 0.5 - Float(k.minY) * 0.7 + t * 0.8)))) }
        }
        p.set(row: 5, from: 0, to: 16, RGB(120, 80, 10))
        for i in bubbles.indices {
            bubbles[i].y -= dt * 1.8
            if bubbles[i].y < 0 { bubbles[i] = (.random(in: 1...15), 4.9) }     // never the bottom row: the spacebar is one big light
            p.set(row: Int(bubbles[i].y), x: CGFloat(bubbles[i].x + 0.4 * sin(t * 3 + Float(i))), RGB(150, 220, 255))
        }
        for i in fish.indices {
            fish[i].x += fish[i].speed * dt
            if fish[i].x > 18 || fish[i].x < -2 {
                let right = Bool.random()
                fish[i].x = right ? -1.9 : 17.9; fish[i].speed = Float.random(in: 1.5...3.2) * (right ? 1 : -1)
            }
            let f = fish[i], x = CGFloat(f.x)
            p.set(row: f.row, from: x - 1.25, to: x + 1.25, f.color)
        }
        return p.frame(rich: rich)
    }
}

/// A pulse line sweeping across, like a hospital screen.
struct HeartMonitor: Animation {
    /// Height in rows above the resting line, over one beat 8 keys wide.
    private static let beat: [(x: Float, up: Float)] = [(0, 0), (1.6, 0), (2.2, 1), (2.8, 0), (3.2, 0), (3.9, 3), (4.7, -1), (5.2, 0), (5.8, 0), (6.4, 1), (7, 0), (8, 0)]
    static func height(_ x: Float) -> Float {
        let u = x.truncatingRemainder(dividingBy: 8), i = beat.firstIndex { $0.x > u } ?? beat.count - 1
        let a = beat[i - 1], b = beat[i]
        return a.up + (b.up - a.up) * (u - a.x) / (b.x - a.x)
    }
    private var head: Float = 0
    init() {}
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        head = (head + dt * 8).truncatingRemainder(dividingBy: 18)      // a short pause off the right edge
        var glow: [UInt8: Float] = [:]
        for i in 0..<64 {
            let x = Float(i) * 0.25 + 0.05, age = head >= x ? head - x : head + 18 - x
            let v = shade(1.15 - age / 13, rich)
            guard v > 0 else { continue }
            let a = 3 - Self.height(x), b = 3 - Self.height(x + 0.25)
            for row in Int(min(a, b).rounded())...Int(max(a, b).rounded()) { if let led = Layout.key(row, CGFloat(x)) { glow[led] = max(glow[led] ?? 0, v) } }
        }
        var p = Paint()
        for (led, v) in glow { p.set(led, scaled(RGB(0, 255, 60), v)) }
        if head < 16 { p.set(row: Int((3 - Self.height(head)).rounded()), x: CGFloat(head), white) }
        return p.frame(rich: rich)
    }
}

/// 3, 2, 1 on the number keys, then liftoff.
struct RocketLaunch: Animation {
    private var t: Float = 0
    init() {}
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        t += dt
        if t > 7 { t = 0 }
        var p = Paint()
        let climb = t < 3.8 ? 0 : 1.6 * (t - 3.8) * (t - 3.8) + 0.6 * (t - 3.8)      // rows
        let top = 2 - Int(climb.rounded()), x: CGFloat = 8
        if t < 3 { p.set([19, 13, 7][Int(t)], white) }                            // the 3, 2 and 1 keys
        if t >= 3 {     // flames, then smoke rolling out along the bottom
            let smoke = CGFloat(min((t - 3) * 3, 8)), fade = shade(1 - (t - 4.2) / 1.6, rich)
            if fade > 0 { p.set(row: 5, from: x - smoke, to: x + smoke, scaled(t < 3.8 ? RGB(255, 90, 0) : RGB(150, 150, 170), fade)) }
            let flicker = Int(t * 10) % 2
            for r in 0..<(climb < 1 ? 1 : 3) where top + 2 + r < 5 && top + 2 + r >= 0 {
                p.set(row: top + 2 + r, x: x, r == 0 ? RGB(255, 220, 0) : r == 1 ? RGB(255, 110, 0) : flicker == 0 ? RGB(255, 40, 0) : RGB(120, 20, 0))
                if climb >= 1, r == 1 { p.set(row: top + 3, from: x - 1.4, to: x + 1.4, RGB(255, 110, 0)) }
            }
        } else { p.set(row: 4, x: x, RGB(90, 90, 110)) }
        if top >= 0 { p.set(row: top, x: x, RGB(255, 0, 0)) }
        if top + 1 >= 0 { p.set(row: top + 1, from: x - 0.9, to: x + 0.9, RGB(0, 200, 255)) }
        if t > 5.4 {    // it made it: stars come out
            let v = shade(sin((t - 5.4) / 1.6 * .pi) * 1.2, rich)
            if v > 0 { for s in [(0, 2.5), (1, 5.5), (0, 8.7), (2, 3.0), (1, 11.5), (2, 9.0), (0, 13.0), (3, 6.0), (3, 13.0)] as [(Int, CGFloat)] { p.set(row: s.0, x: s.1, scaled(RGB(200, 220, 255), v)) } }
        }
        return p.frame(rich: rich)
    }
}

/// Logs on the bottom row with flames in the middle of the board.
struct Campfire: Animation {
    private var t: Float = 0, sparks: [(x: Float, y: Float)] = [(7, 3), (9, 1)]
    init() {}
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        t += dt
        var p = Paint()
        for (led, k) in Layout.keys where k.minY < 5 {
            let x = Float(k.midX), up = Float(4 - k.minY)
            let flicker = 0.9 * sin(x * 1.5 + t * 4.1) + 0.7 * sin(x * 3.1 - t * 6.3) + 0.4 * sin(t * 2.3)
            let heat = shade((4.6 - abs(x - 8) * 0.75 + flicker - up) / 3.2, rich)
            if heat > 0 { p.set(led, RGB(h: 0.13 * heat, s: 1, v: 0.3 + 0.7 * heat)) }
        }
        for i in sparks.indices {
            sparks[i].y -= dt * 3.5; sparks[i].x += dt * sin(t * 5 + Float(i) * 2)
            if sparks[i].y < 0 { sparks[i] = (.random(in: 5.5...10.5), 3.5) }
            p.set(row: Int(sparks[i].y), x: CGFloat(sparks[i].x), RGB(255, 230, 120))
        }
        p.set(row: 5, from: 2, to: 13.2, RGB(110, 35, 0))
        return p.frame(rich: rich)
    }
}

/// Drifting clouds, rain, and a jagged bolt every few seconds.
struct Thunderstorm: Animation {
    private var t: Float = 0, wait: Float = 1.2, bolt: [CGFloat] = [], age: Float = 9
    private var drops = (0..<7).map { (x: Float($0) * 2.2 + 1, y: Float.random(in: 2..<5)) }
    private(set) var strikes = 0
    init() {}
    mutating func frame(dt: Float, rich: Bool) -> Frame {
        t += dt; wait -= dt; age += dt
        if wait <= 0 {
            wait = .random(in: 1.8...4.5); age = 0; strikes += 1
            var x = CGFloat.random(in: 3.5...12.5)
            bolt = (1...5).map { _ in x = min(max(x + .random(in: 0.5...1.4) * (Bool.random() ? 1 : -1), 0.5), 15.5); return x }
        }
        let lit = age < 0.35
        var p = Paint()
        for i in drops.indices {
            drops[i].y += dt * 9
            if drops[i].y >= 5 { drops[i] = (.random(in: 0.5...15.5), 2) }
            p.set(row: Int(drops[i].y), x: CGFloat(drops[i].x), RGB(0, 70, 200))
        }
        for (led, k) in Layout.keys where k.minY < 2 {
            let x = Float(k.midX), thick = 0.55 + 0.3 * sin(x * 0.7 + t * 0.5) + 0.25 * sin(x * 1.6 - t * 0.35 + Float(k.minY) * 1.3)
            let v = shade(thick, rich)
            if v > 0 { p.set(led, scaled(lit ? RGB(190, 190, 255) : RGB(60, 50, 110), v)) }
        }
        if lit || age < 0.6 && rich {
            let v = lit ? 1 : 1 - (age - 0.35) / 0.25
            for (i, x) in bolt.enumerated() where i > 0 || lit { p.set(row: i + 1, x: x, scaled(RGB(255, 255, 170), v)) }
        }
        return p.frame(rich: rich)
    }
}
