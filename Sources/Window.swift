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
        } }
    @Published var color: Int { didSet { store.set(color, forKey: "color"); apply() } }
    @Published var gain: Int { didSet { store.set(gain, forKey: "gain"); apply() } }
    @Published var brightness: Double { didSet { store.set(brightness, forKey: "brightness"); apply() } }
    @Published var speed: Double { didSet { store.set(speed, forKey: "speed"); apply() } }
    @Published var status = "Starting…"
    @Published var frame: Frame?
    @Published var link: Connection?

    init(engine: Engine) {
        self.engine = engine
        store.register(defaults: ["on": true, "color": 0, "gain": 1, "brightness": 1.0, "speed": 1.0])
        on = store.bool(forKey: "on")
        effect = Effect(rawValue: store.string(forKey: "effect") ?? "") ?? .pulse
        color = min(max(store.integer(forKey: "color"), 0), colorChoices.count - 1)
        gain = min(max(store.integer(forKey: "gain"), 0), gainChoices.count - 1)
        brightness = min(max(store.double(forKey: "brightness"), 0.1), 1)
        speed = min(max(store.double(forKey: "speed"), 0.25), 2)
        apply()
    }
    private func apply() { engine.settings = Settings(on: on, effect: effect, hue: colorChoices[color].hue, gain: gainChoices[gain].gain, brightness: Float(brightness), speed: Float(speed)) }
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
                Circle().fill(["Syncing to music", "Playing animation"].contains(model.status) ? .green : model.on ? .orange : .gray).frame(width: 8, height: 8)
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
            HStack(spacing: 24) {
                LabeledSlider(name: "Brightness", value: $model.brightness, range: 0.1...1, text: "\(Int((model.brightness * 100).rounded()))%")
                LabeledSlider(name: "Speed", value: $model.speed, range: 0.25...2, text: String(format: "%.1f×", model.speed))
                    .disabled(model.effect.needsMusic).opacity(model.effect.needsMusic ? 0.4 : 1)
                    .help(model.effect.needsMusic ? "This effect follows the speed of your music" : "How fast the animation plays")
            }
            if !model.on {
                Button("Turn Lights On") { model.on = true }.buttonStyle(.borderedProminent)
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

struct LabeledSlider: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>, text: String
    var body: some View {
        HStack {
            Text(name)
            Slider(value: $value, in: range).accessibilityLabel(name).accessibilityValue(text)
            Text(text).monospacedDigit().foregroundStyle(.secondary).frame(width: 42, alignment: .trailing)
        }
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
