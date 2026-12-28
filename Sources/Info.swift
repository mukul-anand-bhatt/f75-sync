import Foundation
import IOKit.ps

enum InfoItem: String, CaseIterable { case time = "Time", weather = "Weather", battery = "Battery", cpu = "CPU" }
enum InfoWhen: String, CaseIterable { case never = "Never", idle = "When Music Stops", always = "Always" }
struct InfoSettings: Equatable {
    var when = InfoWhen.never, items: Set<InfoItem> = [.time], city = "", fahrenheit = false
}

/// Draws short text on the keys with a 3x5 font. The board is 15 keys wide, so four characters fit.
enum KeyText {
    static let font: [Character: [String]] = [
        "0": ["###", "#.#", "#.#", "#.#", "###"], "1": [".#.", "##.", ".#.", ".#.", "###"],
        "2": ["###", "..#", "###", "#..", "###"], "3": ["###", "..#", "###", "..#", "###"],
        "4": ["#.#", "#.#", "###", "..#", "..#"], "5": ["###", "#..", "###", "..#", "###"],
        "6": ["###", "#..", "###", "#.#", "###"], "7": ["###", "..#", "..#", "..#", "..#"],
        "8": ["###", "#.#", "###", "#.#", "###"], "9": ["###", "#.#", "###", "..#", "###"],
        "C": ["###", "#..", "#..", "#..", "###"], "F": ["###", "#..", "##.", "#..", "#.."],
        "%": ["#.#", "..#", ".#.", "#..", "#.#"], "-": ["...", "...", "###", "...", "..."],
        "°": ["##", "##", "..", "..", ".."], " ": ["...", "...", "...", "...", "..."],
    ]
    static func width(_ s: String) -> Int { s.reduce(-1) { $0 + 1 + (font[$1]?[0].count ?? 0) } }

    static func draw(_ parts: [(String, RGB)]) -> Frame {
        var x = max(0, (15 - width(parts.map(\.0).joined())) / 2), groups: [KeyGroup] = []
        for (text, color) in parts {
            var ids: [UInt8] = []
            for ch in text {
                guard let glyph = font[ch] else { continue }
                for (row, line) in glyph.enumerated() {
                    for (i, dot) in line.enumerated() where dot == "#" && x + i < 15 { ids.append(UInt8((x + i) * 6 + row)) }
                }
                x += glyph[0].count + 1
            }
            ids = ids.filter(Wire.leds.contains)
            if !ids.isEmpty { groups.append(KeyGroup(color: color, ids: ids)) }
        }
        return groups.isEmpty ? .solid(RGB(0, 0, 0)) : .groups(groups)
    }

    static func time(_ date: Date, h24: Bool) -> Frame {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        let h = h24 ? c.hour! : (c.hour! + 11) % 12 + 1
        return draw([(h24 ? String(format: "%02d", h) : (h < 10 ? " \(h)" : "\(h)"), RGB(0, 200, 255)), (String(format: "%02d", c.minute!), RGB(255, 0, 160))])
    }
    static func temperature(_ celsius: Double, fahrenheit: Bool) -> Frame {
        let n = "\(Int((fahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded()))"
        let warmth = Float(min(max(celsius / 35, 0), 1)), color = RGB(h: 0.6 * (1 - warmth), s: 1, v: 1)   // blue to red
        let full = n + "°" + (fahrenheit ? "F" : "C")
        return draw([(width(full) <= 15 ? full : n + "°", color)])
    }
    static func percent(_ n: Int, prefix: String = "", goodWhenHigh: Bool) -> Frame {
        let n = min(max(n, 0), prefix.isEmpty ? 100 : 99), good = Float(goodWhenHigh ? n : 100 - n) / 100
        return draw([(prefix + "\(n)%", RGB(h: 0.33 * good, s: 1, v: 1))])
    }
}

/// Collects the numbers and picks which one to show. Used from the engine thread.
final class Info {
    private let lock = NSLock()
    private var weather: (city: String, celsius: Double, at: Date)?, nextFetch = Date.distantPast, askedCity = ""
    private var cpuTicks: (busy: UInt64, total: UInt64) = (0, 0), cpu = 0, nextCPU = Date.distantPast

    /// Changes every 5 seconds. nil when there is nothing to show.
    func frame(_ s: InfoSettings, now: Date = Date()) -> Frame? {
        sampleCPU(now)
        let city = s.city.trimmingCharacters(in: .whitespaces)
        if s.items.contains(.weather), !city.isEmpty { refreshWeather(city, now) }
        var frames: [Frame] = []
        for item in InfoItem.allCases where s.items.contains(item) {
            switch item {
            case .time:
                let h24 = !(DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
                frames.append(KeyText.time(now, h24: h24))
            case .weather:
                // Readings older than 2 hours are hidden instead of shown as current.
                if let w = lock.withLock({ weather }), w.city == city, now.timeIntervalSince(w.at) < 7200 {
                    frames.append(KeyText.temperature(w.celsius, fahrenheit: s.fahrenheit))
                }
            case .battery: if let b = Self.battery() { frames.append(KeyText.percent(b, goodWhenHigh: true)) }
            case .cpu: frames.append(KeyText.percent(cpu, prefix: "C", goodWhenHigh: false))
            }
        }
        return frames.isEmpty ? nil : frames[Int(now.timeIntervalSince1970 / 5) % frames.count]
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
