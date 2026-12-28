import SwiftUI

let colorChoices: [(name: String, hue: Float?)] = [("Changes with Music", nil), ("Red", 0), ("Orange", 0.07), ("Green", 0.33), ("Cyan", 0.5), ("Blue", 0.64), ("Purple", 0.77), ("Pink", 0.9)]
let gainChoices: [(name: String, gain: Float)] = [("Low", 0.8), ("Medium", 1), ("High", 1.35)]

/// Choices shared by the window and the menu bar, saved between launches.
final class Model: ObservableObject {
    let engine: Engine
    private let store = UserDefaults.standard
    @Published var on: Bool { didSet { store.set(on, forKey: "on"); apply() } }
    @Published var effect: Effect { didSet { store.set(effect.rawValue, forKey: "effect"); apply()
            if !on { on = true }
            if info.when == .always { info.when = .idle }     // otherwise the info would hide the effect
         } }
    @Published var color: Int { didSet { store.set(color, forKey: "color"); apply() } }
    @Published var gain: Int { didSet { store.set(gain, forKey: "gain"); apply() } }
    @Published var info: InfoSettings {
        didSet {
            store.set(info.when.rawValue, forKey: "infoWhen"); store.set(info.items.map(\.rawValue), forKey: "infoItems")
            store.set(info.style.rawValue, forKey: "infoStyle"); store.set(info.city, forKey: "city"); store.set(info.fahrenheit, forKey: "fahrenheit"); apply()
            if !on, info.when != .never { on = true }     // choosing something to show turns the lights on
        }
    }
    @Published var status = "Starting…"
    @Published var frame: Frame?
    @Published var link: Connection?
    @Published var cityDraft = ""

    init(engine: Engine) {
        self.engine = engine
        store.register(defaults: ["on": true, "color": 0, "gain": 1])
        on = store.bool(forKey: "on")
        effect = Effect(rawValue: store.string(forKey: "effect") ?? "") ?? .pulse
        color = min(max(store.integer(forKey: "color"), 0), colorChoices.count - 1)
        gain = min(max(store.integer(forKey: "gain"), 0), gainChoices.count - 1)
        info = InfoSettings(when: InfoWhen(rawValue: store.string(forKey: "infoWhen") ?? "") ?? .never,
                            style: InfoStyle(rawValue: store.string(forKey: "infoStyle") ?? "") ?? .numberKeys,
                            items: Set((store.stringArray(forKey: "infoItems") ?? ["Time"]).compactMap(InfoItem.init)),
                            city: store.string(forKey: "city") ?? "", fahrenheit: store.bool(forKey: "fahrenheit"))
        cityDraft = info.city
        apply()
    }
    private func apply() { engine.settings = Settings(on: on, effect: effect, hue: colorChoices[color].hue, gain: gainChoices[gain].gain, info: info) }
    func refresh() {
        let s = engine.status, f = engine.frame, l = engine.link
        if l != link { link = l }
        if s != status { status = s }
        if f != frame { frame = f }
    }
    func openPrivacy(_ pane: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!) }
}

struct MainView: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Circle().fill(["Syncing to music", "Showing info", "Playing animation"].contains(model.status) ? .green : model.on ? .orange : .gray).frame(width: 8, height: 8)
                Text(model.status)
                if let link = model.link {
                    Label(link.rawValue, systemImage: link == .cable ? "cable.connector" : "dot.radiowaves.left.and.right").foregroundStyle(.secondary)
                }
                Spacer()
                Toggle("Lights", isOn: $model.on).toggleStyle(.switch)
            }
            KeyboardView(frame: model.frame)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(Effect.allCases, id: \.self) { e in
                    Button { model.effect = e } label: {
                        Text(e.rawValue).frame(maxWidth: .infinity).padding(.vertical, 6)
                            .background(model.effect == e ? Color.accentColor : Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(model.effect == e ? .white : .primary).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(model.effect == e ? .isSelected : [])
                }
            }
            HStack(spacing: 24) {
                Picker("Color", selection: $model.color) {
                    ForEach(colorChoices.indices, id: \.self) { Text(colorChoices[$0].name).tag($0) }
                }.disabled(!model.effect.usesColor)
                Picker("Sensitivity", selection: $model.gain) {
                    ForEach(gainChoices.indices, id: \.self) { Text(gainChoices[$0].name).tag($0) }
                }
            }
            Divider()
            HStack {
                Picker("Show info on keys", selection: $model.info.when) {
                    ForEach(InfoWhen.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.fixedSize()
                Spacer()
                ForEach(InfoItem.allCases, id: \.self) { item in
                    Toggle(item.rawValue, isOn: Binding(get: { model.info.items.contains(item) },
                                                        set: { if $0 { model.info.items.insert(item) } else { model.info.items.remove(item) } }))
                }
            }
            if model.info.when != .never {
                HStack {
                    Picker("Style", selection: $model.info.style) { ForEach(InfoStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented).fixedSize()
                    Text(model.info.style == .numberKeys ? "Blue = hour, pink then green = minutes, white = same digit." : "Blue F-key = hour. Left and right digits = minutes.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if model.info.items.contains(.weather) {
                HStack {
                    TextField("City, then press Return", text: $model.cityDraft).onSubmit { model.info.city = model.cityDraft }.frame(width: 200)
                    Picker("", selection: $model.info.fahrenheit) { Text("°C").tag(false); Text("°F").tag(true) }.pickerStyle(.segmented).fixedSize()
                    Spacer()
                    Link("Weather data by Open-Meteo.com", destination: URL(string: "https://open-meteo.com/")!).font(.caption)
                }
            }
            if !model.on {
                Button("Turn Lights On") { model.on = true }.buttonStyle(.borderedProminent)
            } else if model.info.when != .never, model.info.items.contains(.weather), model.info.city.isEmpty {
                Text("Type a city above and press Return to show the weather.").font(.caption).foregroundStyle(.orange)
            }
            if model.status.contains("Input Monitoring") {
                Button("Open Input Monitoring Settings…") { model.openPrivacy("Privacy_ListenEvent") }
            } else if model.status == "Waiting for sound" {
                Button("Music playing? Check Audio Permission…") { model.openPrivacy("Privacy_ScreenCapture") }
            }
        }
        .padding(22).frame(width: 640)
    }
}

/// Mirrors the colors being sent to the keyboard.
struct KeyboardView: View {
    let frame: Frame?
    var body: some View {
        Canvas { g, size in
            let w = size.width / Layout.width, h = size.height / Layout.height
            for (led, k) in Layout.keys {
                let r = CGRect(x: k.minX * w, y: k.minY * h, width: k.width * w, height: h).insetBy(dx: 2.5, dy: 2.5)
                g.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(color(led)))
                if let t = Layout.labels[led] { g.draw(Text(t).font(.system(size: 10)).foregroundStyle(.white.opacity(0.75)), at: CGPoint(x: r.midX, y: r.midY)) }
            }
        }
        .frame(height: 220).padding(12)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityLabel("Live keyboard colors")
    }
    private func color(_ led: UInt8) -> Color {
        guard let c = frame?.color(led) else { return Color(white: 0.13) }
        return Color(red: max(0.1, Double(c.r) / 255), green: max(0.1, Double(c.g) / 255), blue: max(0.1, Double(c.b) / 255))
    }
}
