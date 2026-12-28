import Foundation

func selfTest() -> Bool {
    var ok = true
    func check(_ name: String, _ pass: Bool) { print(pass ? "PASS" : "FAIL", name); if !pass { ok = false } }
    // Packets captured from the official app (OpenRGB issue 5166)
    check("solid red packet", Wire.packets(.solid(RGB(255, 0, 0))) == [[0x13, 0x88, 1, 0, 0x23, 0xff] + [UInt8](repeating: 0, count: 13) + [0xbe]])
    check("one key packet", Wire.packets(.keys(RGB(0, 0, 0x8b), [0x2c])) == [[0x13, 0x88, 1, 0, 0x15, 0, 0, 0x8b, 1, 0x2c] + [UInt8](repeating: 0, count: 9) + [0x69]])
    check("model query", Wire.modelQuery == [0x13, 5, 1] + [UInt8](repeating: 0, count: 16) + [0x19])
    let all = Wire.packets(.keys(RGB(1, 2, 3), Wire.leds))
    check("full board splits into \(all.count) valid packets", all.allSatisfy { $0.count == 20 && $0[19] == $0[..<19].reduce(0, &+) } &&
          all.flatMap { $0[5..<(5 + Int($0[4] & 0xf))] } == [1, 2, 3, UInt8(Wire.leds.count)] + Wire.leds)
    check("LED map: \(Wire.leds.count) unique keys", Set(Wire.leds).count == Wire.leds.count && Wire.leds.allSatisfy { $0 < 90 })

    func tone(_ hz: Float, _ amp: Float = 0.3) -> [Float] { (0..<Analyzer.size).map { amp * sin(2 * .pi * hz * Float($0) / 48000) } }
    func run(_ x: [Float]) -> Levels { let a = Analyzer(); var l = Levels(); for _ in 0..<5 { l = a.process(x, rate: 48000, dt: 0.033, gain: 1) }; return l }
    let lo = run(tone(80)), mi = run(tone(800)), hi = run(tone(6000)), quiet = run(tone(80, 0.01))
    check("80 Hz is bass", lo.bass > 0.8 && lo.mid < 0.1 && lo.treble < 0.1)
    check("800 Hz is mid", mi.mid > 0.8 && mi.bass < 0.1 && mi.treble < 0.1)
    check("6 kHz is treble", hi.treble > 0.8 && hi.bass < 0.1 && hi.mid < 0.1)
    check("quiet music still fills the range", quiet.bass > 0.8 && !quiet.silent)
    check("silence is silent", run([Float](repeating: 0, count: Analyzer.size)).silent)
    let a = Analyzer(); var beats = 0
    for i in 0..<240 { if a.process(tone(70, i % 15 < 3 ? 0.5 : 0.03), rate: 48000, dt: 1 / 30, gain: 1).beat { beats += 1 } }
    check("120 bpm for 8 s gives ~16 beats (got \(beats))", (14...17).contains(beats))
    for e in Effect.allCases {
        let r = Renderer()
        let n = [Levels(), lo, mi, hi].map { Wire.packets(r.frame(e, $0, dt: 0.033, fixedHue: nil)).count }
        check("\(e.rawValue) packets per frame \(n)", [.pulse, .blend, .beat].contains(e) ? n == [1, 1, 1, 1] : n.allSatisfy { $0 <= 8 })
    }
    let wired = Wire.cablePacket(.groups([KeyGroup(color: RGB(1, 2, 3), ids: [0]), KeyGroup(color: RGB(4, 5, 6), ids: [89])]))
    check("cable color packet", wired.count == 520 && Array(wired[0..<11]) == [6, 8, 0, 0, 1, 0, 0x7A, 1, 1, 2, 3] && Array(wired[275..<278]) == [4, 5, 6] && wired.reduce(0) { $0 + Int($1) } == 6 + 8 + 1 + 0x7A + 1 + 21)
    check("cable model query", Wire.cableModelQuery.count == 520 && Array(Wire.cableModelQuery[0..<8]) == [6, 0x82, 1, 0, 1, 0, 6, 0])
    for e in Effect.allCases {
        let r = Renderer()      // half a second in: Falling Blocks starts with an empty board
        let f = (0..<30).map { _ in r.frame(e, lo, dt: 0.016, fixedHue: nil, rich: true) }.last!
        check("\(e.rawValue) lights keys over the cable", Wire.cablePacket(f)[8...].contains { $0 > 50 })
    }
    check("every key has a position", Set(Layout.keys.keys).union([84]) == Set(Wire.leds))     // 84 is the volume wheel
    check("keys don't overlap", (0..<6).allSatisfy { y in
        let r = Layout.keys.values.filter { Int($0.minY) == y }.sorted { $0.minX < $1.minX }
        return zip(r, r.dropFirst()).allSatisfy { $0.maxX <= $1.minX + 0.001 } && r.last!.maxX <= Layout.width
    })
    let at = Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: 22, minute: 48))!
    for onLeft in [true, false] {
        let digits = (0...9).map { EdgeText.keys(Character("\($0)"), onLeft: onLeft) }
        check("ten different digits on the \(onLeft ? "left" : "right")", Set(digits.map { $0.sorted() }).count == 10 && digits.allSatisfy { Set($0).count == $0.count && Set($0).isSubset(of: Set(Layout.keys.keys)) })
    }
    check("the two digits never share a key", Set(EdgeText.keys("8", onLeft: true)).isDisjoint(with: EdgeText.keys("8", onLeft: false)))
    check("labels stay clear of the digits", Set(EdgeText.pair("88")).isDisjoint(with: [KeyLabels.t, KeyLabels.b, KeyLabels.c]))
    let edge = [EdgeText.time(at), EdgeText.labeled(KeyLabels.t, -5, RGB(0, 0, 255)), EdgeText.labeled(KeyLabels.b, 100, RGB(0, 255, 0)), EdgeText.labeled(KeyLabels.c, 88, RGB(0, 255, 0))]
    check("big digits packets \(edge.map { Wire.packets($0).count })", edge.allSatisfy { Wire.packets($0).count <= 4 })
    func lit(_ f: Frame) -> [String] { guard case .groups(let g) = f else { return [] }; return g.flatMap(\.ids).map { Layout.labels[$0] ?? "?" } }
    check("number keys 22:48", lit(KeyLabels.time(at)) == ["F10", "4", "8"])
    check("number keys -5", lit(KeyLabels.labeled(KeyLabels.t, -5)) == ["T", "-", "5"])
    check("number keys 100", lit(KeyLabels.labeled(KeyLabels.b, 100)) == ["B", "0", "1"])
    check("number keys 77 and 9", lit(KeyLabels.labeled(KeyLabels.c, 77)) == ["C", "7"] && lit(KeyLabels.labeled(KeyLabels.c, 9)) == ["C", "9"])
    if case .groups(let g) = Renderer().frame(.rainbow, Levels(), dt: 0.03, fixedHue: nil) {
        check("rainbow bars: \(g.count) colors on the bottom row, no key twice", Set(g.map { "\($0.color)" }).count == g.count && Set(g.flatMap(\.ids)) == Set(Layout.row(5).map(\.led)))
    } else { check("rainbow bars", false) }
    var game = JumpGame(), heights = Set<Int>(), crash = false, coins = 0, most = 0
    let column = (0...4).compactMap { JumpGame.key($0, JumpGame.playerX) }
    for _ in 0..<400 {
        let f = game.frame(dt: 0.03)
        guard case .groups(let g) = f else { continue }
        let me = g.first { $0.color == JumpGame.player }!.ids
        heights.insert(4 - me.map { Int(Layout.keys[$0]!.minY) }.max()!)
        if me.count != 2 || !Set(me).isSubset(of: Set(column)) || Set(g.flatMap(\.ids)).count != g.flatMap(\.ids).count { crash = true }
        if let p = g.first(where: { $0.color == JumpGame.pipe }), let foot = JumpGame.key(4, JumpGame.playerX), p.ids.contains(foot), me.contains(where: { Layout.keys[$0]!.minY == 4 }) { crash = true }
        if g.contains(where: { $0.color == JumpGame.coin }) { coins += 1 }
        most = max(most, Wire.packets(f).count)
    }
    check("jump game: clears every pipe, heights \(heights.sorted()), coins, \(most) packets", !crash && heights == [0, 1, 2] && coins > 0 && most <= 4)
    var sea = Waves(), jump = 0, changed = 0, steps = 0, packets = 0
    var lastFull = [RGB](), lastStep: Frame?, share: Float = 0, topDry = true
    let top = Layout.row(0).map(\.led)
    for i in 0..<1200 {
        sea.advance(1 / 60)
        if case .full(let c) = sea.smooth() {
            for (a, b) in zip(c, lastFull) { jump = max(jump, abs(Int(a.r) - Int(b.r)), abs(Int(a.g) - Int(b.g)), abs(Int(a.b) - Int(b.b))) }
            lastFull = c
            if top.contains(where: { c[Int($0)] != RGB(0, 0, 0) }) { topDry = false }
        }
        if i % 8 == 0 {     // Bluetooth pace
            let f = sea.stepped(); packets = max(packets, Wire.packets(f).count)
            if let l = lastStep { changed += Layout.keys.keys.filter { l.color($0) != f.color($0) }.count; steps += 1 }
            lastStep = f; share += Float(Layout.keys.keys.filter { f.color($0) != nil }.count) / 80 / 150
        }
    }
    check("waves: biggest color step \(jump)/255 on cable; \(changed / steps) of 80 keys change per Bluetooth update, \(packets) packets", jump <= 14 && changed / steps <= 16 && packets <= 6)
    check("waves fill about half the board (\(Int(share * 100))% of keys), F-row stays dark", (0.38...0.58).contains(share) && topDry)
    for e in Effect.allCases {
        guard let kind = e.animation else { continue }
        for rich in [false, true] {
            var a = kind.init(), valid = true, most = 0, sent = 0, dark = 0, looks = Set<String>()
            for i in 0..<1800 {
                let f = a.frame(dt: rich ? 1 / 60 : 0.1, rich: rich)
                if i % 7 == 0 { looks.insert("\(f)") }
                guard case .groups(let g) = f else { continue }
                let ids = g.flatMap(\.ids), n = Wire.packets(f).count
                if Set(ids).count != ids.count { valid = false }
                if ids.isEmpty { dark += 1 }
                most = max(most, n); sent += n
            }
            check("\(e.rawValue) keeps moving " + (rich ? "over the cable" : "over Bluetooth: \(sent / 1800) packets on average, \(most) at most"), valid && looks.count > 15 && dark < 150 && sent / 1800 <= 5)
        }
    }
    check("the 14 x 4 grid is 56 real keys", Set(Grid4.leds.flatMap { $0 }).count == 56 && Set(Grid4.leds.flatMap { $0 }).isSubset(of: Set(Layout.keys.keys)))
    var snake = Snake(), clean = true
    for _ in 0..<3000 {
        let old = snake.body; _ = snake.frame(dt: 0.1, rich: false); let new = snake.body
        if Set(new).count != new.count || new.contains(snake.food) { clean = false }
        if new != old, new.count > 3, abs(old[0].c - new[0].c) + abs(old[0].r - new[0].r) != 1 { clean = false }
    }
    check("snake never hits itself, ate \(snake.eaten)", clean && snake.eaten > 100)
    var duel = BrickDuel(), rebuilt = false, before = 12
    for _ in 0..<3000 { _ = duel.frame(dt: 0.1, rich: false); if duel.bricks.count > before { rebuilt = true }; before = duel.bricks.count }
    check("both paddles keep returning the ball \(duel.hits), the wall comes back", abs(duel.hits.left - duel.hits.right) <= 1 && duel.hits.left > 50 && rebuilt)
    var blocks = FallingBlocks(), space = SpaceBattle(), storm = Thunderstorm()
    for _ in 0..<3000 { _ = blocks.frame(dt: 0.1, rich: false); _ = space.frame(dt: 0.1, rich: false); _ = storm.frame(dt: 0.1, rich: false) }
    check("falling blocks clears rows (\(blocks.cleared))", blocks.cleared > 10 && blocks.stack.keys.allSatisfy { Grid4.led($0) != nil })
    check("space battle hits aliens (\(space.downed))", space.downed > 60)
    check("thunderstorm strikes \(storm.strikes) times in 5 minutes", (60...170).contains(storm.strikes))
    check("no items shows nothing", Info().frame(InfoSettings(when: .always, items: [])) == nil)
    return ok
}

/// Shows each kind of info on a real keyboard for 5 s.
func infoTest(city: String) {
    let engine = Engine()
    engine.settings = Settings(info: InfoSettings(when: .always, items: Set(InfoItem.allCases), city: city)); engine.start()
    for _ in 0..<22 { Thread.sleep(forTimeInterval: 1); if case .groups(let g)? = engine.frame { print(engine.status, "|", engine.link?.rawValue ?? "-", "| frames", engine.framesSent, "| keys", g.reduce(0) { $0 + $1.ids.count }) } else { print(engine.status) } }
    engine.stop(); print("slowest frame ms:", Int(engine.slowest * 1000))
}

/// Runs the real engine for 6 s and prints what happened.
func liveTest(_ e: Effect) {
    let engine = Engine(); engine.settings = Settings(on: true, effect: e); engine.start()
    for _ in 0..<6 { Thread.sleep(forTimeInterval: 1); print(engine.status, "|", engine.link?.rawValue ?? "-", "| frames", engine.framesSent) }
    engine.stop()
    print(e.rawValue, "heard sound:", engine.heardSound, "slowest frame ms:", Int(engine.slowest * 1000))
}
