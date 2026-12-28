import Foundation
import IOKit.ps

enum InfoItem: String, CaseIterable { case time = "Time", weather = "Weather", battery = "Battery", cpu = "CPU" }
enum InfoWhen: String, CaseIterable { case never = "Never", idle = "When Music Stops", always = "Always" }
enum InfoStyle: String, CaseIterable { case numberKeys = "Number Keys", bigDigits = "Big Digits" }
struct InfoSettings: Equatable {
    var when = InfoWhen.never, style = InfoStyle.numberKeys, items: Set<InfoItem> = [.time], city = "", fahrenheit = false
}

/// Draws big characters by picking the keys that really line up, row by row.
enum KeyText {
    /// 3 columns: left stroke, middle, right stroke. One column: a single centered stroke.
    static let font: [Character: [String]] = [
        "0": ["###", "#.#", "#.#", "#.#", "###"], "1": ["#", "#", "#", "#", "#"],
        "2": ["###", "..#", "###", "#..", "###"], "3": ["###", "..#", "###", "..#", "###"],
        "4": ["#.#", "#.#", "###", "..#", "..#"], "5": ["###", "#..", "###", "..#", "###"],
        "6": ["###", "#..", "###", "#.#", "###"], "7": ["###", "..#", "..#", "..#", "..#"],
        "8": ["###", "#.#", "###", "#.#", "###"], "9": ["###", "#.#", "###", "..#", "###"],
        "C": ["###", "#..", "#..", "#..", "###"], "F": ["###", "#..", "###", "#..", "#.."],
        "P": ["###", "#.#", "###", "#..", "#.."], "-": ["...", "...", "###", "...", "..."], " ": ["...", "...", "...", "...", "..."],
    ]

    static func keys(_ text: String, x start: CGFloat, charWidth w: CGFloat, gap: CGFloat) -> [UInt8] {
        var ids: Set<UInt8> = [], x = start
        for ch in text {
            guard let glyph = font[ch] else { continue }
            for (y, line) in glyph.enumerated() {
                let row = Layout.row(y), dots = Array(line)
                func stroke(_ center: CGFloat) {
                    if let k = row.min(by: { abs($0.mid - center) < abs($1.mid - center) }), abs(k.mid - center) < 0.85 { ids.insert(k.led) }
                }
                if dots.count == 1 { stroke(x + w / 2); continue }
                if dots[0] == "#" { stroke(x + 0.5) }
                if dots[2] == "#" { stroke(x + w - 0.5) }
                if dots[1] == "#" { ids.formUnion(row.filter { $0.mid > x + 0.5 && $0.mid < x + w - 0.5 }.map(\.led)) }
            }
            x += w + gap
        }
        return ids.sorted()
    }

    /// Up to three characters across the middle of the board.
    static func page(_ text: String, _ color: RGB) -> Frame {
        let ids = text.count <= 2 ? keys(text.count == 1 ? " " + text : text, x: 2.25, charWidth: 4.5, gap: 1.5)
                                  : keys(String(text.prefix(3)), x: 1.5, charWidth: 3.5, gap: 0.75)
        return .keys(color, ids)
    }
}

/// One big digit at each end of the board, where the outer keys form a straight line.
/// Uses the five rows below the F-keys, so the F-row stays free for the hour.
enum EdgeText {
    private struct Side { let left: [[UInt8]], middle: [[UInt8]], right: [[UInt8]], one: [[UInt8]] }
    private static let leftSide = Side(left: [[1], [2], [3], [4], [5]],                 // ` Tab Caps Shift Ctrl
                                       middle: [[7, 13], [], [9], [], [11]],
                                       right: [[19], [14], [15], [16], [17]],           // 3 W S X Alt
                                       one: [[1], [2], [3], [4], [5]])
    private static let rightSide = Side(left: [[73], [68], [69], [64], [59]],           // = [ ' / Ctrl
                                        middle: [[79], [], [81], [], [77, 83]],
                                        right: [[85], [86], [87], [88], [89]],          // Del PgUp PgDn End arrow
                                        one: [[85], [86], [87], [88], [89]])

    static func keys(_ ch: Character, onLeft: Bool) -> [UInt8] {
        guard let glyph = KeyText.font[ch] else { return [] }
        let s = onLeft ? leftSide : rightSide
        return glyph.enumerated().flatMap { y, line -> [UInt8] in
            let d = Array(line)
            if d.count == 1 { return d[0] == "#" ? s.one[y] : [] }
            return (d[0] == "#" ? s.left[y] : []) + (d[1] == "#" ? s.middle[y] : []) + (d[2] == "#" ? s.right[y] : [])
        }
    }
    static func pair(_ text: String) -> [UInt8] {
        let c = Array(text.count < 2 ? " " + text : text)
        return keys(c[0], onLeft: true) + keys(c[1], onLeft: false)
    }
    /// Hour on the F-key, minutes as the two big digits: the whole time at once.
    static func time(_ date: Date) -> Frame {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return .groups([KeyGroup(color: KeyLabels.hour, ids: [KeyLabels.fKey((c.hour! + 11) % 12 + 1)]),
                        KeyGroup(color: KeyLabels.first, ids: pair(String(format: "%02d", c.minute!)))])
    }
    /// A letter key in the middle says what the number is. Three characters don't fit the edges, so they go across.
    static func labeled(_ key: UInt8, _ n: Int, _ color: RGB) -> Frame {
        let text = "\(n)"
        if text.count > 2 { return KeyText.page(text, color) }
        return .groups([KeyGroup(color: KeyLabels.name, ids: [key]), KeyGroup(color: color, ids: pair(text))])
    }
}

/// Lights the keys that are printed with the answer. Works well with solid keycaps, where
/// light only shows around each key. First digit pink, second digit green, both the same = white.
enum KeyLabels {
    static let hour = RGB(0, 120, 255), first = RGB(255, 0, 120), second = RGB(0, 255, 60), both = RGB(255, 255, 255), name = RGB(255, 255, 255)
    static func digit(_ n: Int) -> UInt8 { UInt8(n == 0 ? 61 : 1 + n * 6) }     // 1...9, then 0
    static func fKey(_ n: Int) -> UInt8 { UInt8(6 + n * 6) }                    // F1...F12
    static let t: UInt8 = 32, b: UInt8 = 34, c: UInt8 = 22, minus: UInt8 = 67     // T, B, C keys

    static func number(_ n: Int, padded: Bool = false) -> [KeyGroup] {
        let n = min(abs(n), 199)
        if n < 10, !padded { return [KeyGroup(color: second, ids: [digit(n)])] }
        let tens = digit(n / 10 % 10), ones = digit(n % 10)
        var g = tens == ones ? [KeyGroup(color: both, ids: [tens])] : [KeyGroup(color: first, ids: [tens]), KeyGroup(color: second, ids: [ones])]
        if n >= 100, tens != digit(1), ones != digit(1) { g.append(KeyGroup(color: hour, ids: [digit(1)])) }
        return g
    }
    static func time(_ date: Date) -> Frame {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return .groups([KeyGroup(color: hour, ids: [fKey((c.hour! + 11) % 12 + 1)])] + number(c.minute!, padded: true))
    }
    static func labeled(_ key: UInt8, _ n: Int) -> Frame {
        .groups([KeyGroup(color: name, ids: n < 0 ? [key, minus] : [key])] + number(n))
    }
}

/// Collects the numbers and picks which one to show. Used from the engine thread.
final class Info {
    private let lock = NSLock()
    private var weather: (city: String, celsius: Double, at: Date)?, nextFetch = Date.distantPast, askedCity = ""
    private var cpuTicks: (busy: UInt64, total: UInt64) = (0, 0), cpu = 0, nextCPU = Date.distantPast

    static let pageSeconds = 4.0
    /// Steps through the pages of each chosen item. nil when there is nothing to show.
    func frame(_ s: InfoSettings, now: Date = Date()) -> Frame? {
        sampleCPU(now)
        let city = s.city.trimmingCharacters(in: .whitespaces)
        if s.items.contains(.weather), !city.isEmpty { refreshWeather(city, now) }
        var frames: [Frame] = []
        let labels = s.style == .numberKeys
        for item in InfoItem.allCases where s.items.contains(item) {
            switch item {
            case .time:
                frames.append(labels ? KeyLabels.time(now) : EdgeText.time(now))
            case .weather:
                // Readings older than 2 hours are hidden instead of shown as current.
                if let w = lock.withLock({ weather }), w.city == city, now.timeIntervalSince(w.at) < 7200 {
                    let n = Int((s.fahrenheit ? w.celsius * 9 / 5 + 32 : w.celsius).rounded())
                    let warmth = Float(min(max(w.celsius / 35, 0), 1))      // blue when cold, red when hot
                    frames.append(labels ? KeyLabels.labeled(KeyLabels.t, n) : EdgeText.labeled(KeyLabels.t, n, RGB(h: 0.6 * (1 - warmth), s: 1, v: 1)))
                }
            case .battery: if let b = Self.battery() { frames.append(labels ? KeyLabels.labeled(KeyLabels.b, b) : EdgeText.labeled(KeyLabels.b, b, RGB(h: 0.33 * Float(b) / 100, s: 1, v: 1))) }
            case .cpu: frames.append(labels ? KeyLabels.labeled(KeyLabels.c, cpu) : EdgeText.labeled(KeyLabels.c, cpu, RGB(h: 0.33 * (1 - Float(cpu) / 100), s: 1, v: 1)))
            }
        }
        return frames.isEmpty ? nil : frames[Int(now.timeIntervalSince1970 / Self.pageSeconds) % frames.count]
    }

    static func battery() -> Int? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        for s in IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef] {
            if let d = IOPSGetPowerSourceDescription(info, s)?.takeUnretainedValue() as? [String: Any],
               d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType { return d[kIOPSCurrentCapacityKey] as? Int }
        }
        return nil
    }

    private func sampleCPU(_ now: Date) {
        guard now > nextCPU else { return }
        nextCPU = now.addingTimeInterval(2)
        var load = host_cpu_load_info(), n = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / 4)
        let host = mach_host_self(); defer { mach_port_deallocate(mach_task_self_, host) }
        let ok = withUnsafeMutablePointer(to: &load) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { host_statistics(host, HOST_CPU_LOAD_INFO, $0, &n) } }
        guard ok == KERN_SUCCESS else { return }
        let t = load.cpu_ticks, busy = UInt64(t.0) + UInt64(t.1) + UInt64(t.3), total = busy + UInt64(t.2)
        if cpuTicks.total > 0, total > cpuTicks.total, busy >= cpuTicks.busy { cpu = Int((busy - cpuTicks.busy) * 100 / (total - cpuTicks.total)) }
        cpuTicks = (busy, total)
    }

    private func refreshWeather(_ city: String, _ now: Date) {
        guard now > nextFetch || city != askedCity else { return }
        askedCity = city; nextFetch = now.addingTimeInterval(900)
        Task { [weak self] in
            let c = try? await Weather.celsius(city: city)
            guard let self, let c else { return }
            self.lock.withLock { self.weather = (city, c, Date()) }
        }
    }
}

/// Open-Meteo.com: free for non-commercial use, no account. Only the typed city leaves the Mac.
enum Weather {
    private struct Places: Decodable { struct P: Decodable { let latitude, longitude: Double }; let results: [P]? }
    private struct Forecast: Decodable { struct C: Decodable { let temperature_2m: Double }; let current: C }

    static func celsius(city: String) async throws -> Double? {
        guard let p = try await get(Places.self, "https://geocoding-api.open-meteo.com/v1/search", ["name": city, "count": "1"]).results?.first else { return nil }
        return try await get(Forecast.self, "https://api.open-meteo.com/v1/forecast",
                             ["latitude": "\(p.latitude)", "longitude": "\(p.longitude)", "current": "temperature_2m"]).current.temperature_2m
    }
    private static func get<T: Decodable>(_ t: T.Type, _ url: String, _ q: [String: String]) async throws -> T {
        var c = URLComponents(string: url)!
        c.queryItems = q.map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: c.url!, timeoutInterval: 10); r.setValue("F75Sync", forHTTPHeaderField: "User-Agent")
        return try JSONDecoder().decode(t, from: try await URLSession.shared.data(for: r).0)
    }
}
