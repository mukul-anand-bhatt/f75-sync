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
        check("\(e.rawValue) packets per frame \(n)", e.perKey ? n.allSatisfy { $0 <= 7 } : n == [1, 1, 1, 1])
    }
    return ok
}

/// Runs the real engine for 6 s and prints what happened.
func liveTest(_ e: Effect) {
    let engine = Engine(); engine.settings = Settings(on: true, effect: e); engine.start()
    for _ in 0..<6 { Thread.sleep(forTimeInterval: 1); print(engine.status, "| frames", engine.framesSent) }
    engine.stop()
    print(e.rawValue, "heard sound:", engine.heardSound, "slowest frame ms:", Int(engine.slowest * 1000))
}
