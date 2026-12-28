import SwiftUI

let colorChoices: [(name: String, hue: Float?)] = [("Changes with Music", nil), ("Red", 0), ("Orange", 0.07), ("Green", 0.33), ("Cyan", 0.5), ("Blue", 0.64), ("Purple", 0.77), ("Pink", 0.9)]
let gainChoices: [(name: String, gain: Float)] = [("Low", 0.8), ("Medium", 1), ("High", 1.35)]

/// Choices shared by the window and the menu bar, saved between launches.
final class Model: ObservableObject {
    let engine: Engine
    private let store = UserDefaults.standard
    @Published var on: Bool { didSet { store.set(on, forKey: "on"); apply() } }
    @Published var effect: Effect { didSet { store.set(effect.rawValue, forKey: "effect"); apply() } }
    @Published var color: Int { didSet { store.set(color, forKey: "color"); apply() } }
    @Published var gain: Int { didSet { store.set(gain, forKey: "gain"); apply() } }
    @Published var status = "Starting…"
    @Published var frame: Frame?

    init(engine: Engine) {
        self.engine = engine
        store.register(defaults: ["on": true, "color": 0, "gain": 1])
        on = store.bool(forKey: "on")
        effect = Effect(rawValue: store.string(forKey: "effect") ?? "") ?? .pulse
        color = min(max(store.integer(forKey: "color"), 0), colorChoices.count - 1)
        gain = min(max(store.integer(forKey: "gain"), 0), gainChoices.count - 1)
        apply()
    }
    private func apply() { engine.settings = Settings(on: on, effect: effect, hue: colorChoices[color].hue, gain: gainChoices[gain].gain) }
    func refresh() {
        let s = engine.status, f = engine.frame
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
                Circle().fill(model.status == "Syncing to music" ? .green : model.on ? .orange : .gray).frame(width: 8, height: 8)
                Text(model.status)
                Spacer()
                Toggle("Music Sync", isOn: $model.on).toggleStyle(.switch)
            }
            KeyboardView(frame: model.frame)
            Picker("Effect", selection: $model.effect) {
                ForEach(Effect.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).labelsHidden()
            HStack(spacing: 24) {
                Picker("Color", selection: $model.color) {
                    ForEach(colorChoices.indices, id: \.self) { Text(colorChoices[$0].name).tag($0) }
                }.disabled(model.effect == .blend)
                Picker("Sensitivity", selection: $model.gain) {
                    ForEach(gainChoices.indices, id: \.self) { Text(gainChoices[$0].name).tag($0) }
                }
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
            let w = size.width / 15, h = size.height / 6
            for led in Wire.leds {
                let r = CGRect(x: CGFloat(led / 6) * w, y: CGFloat(led % 6) * h, width: w, height: h).insetBy(dx: 3, dy: 3)
                g.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(color(led)))
            }
        }
        .frame(height: 220).padding(12)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityLabel("Live keyboard colors")
    }
    private func color(_ led: UInt8) -> Color {
        let c: RGB
        switch frame {
        case .solid(let x): c = x
        case .keys(let x, let ids) where ids.contains(led): c = x
        default: return Color(white: 0.13)
        }
        return Color(red: max(0.1, Double(c.r) / 255), green: max(0.1, Double(c.g) / 255), blue: max(0.1, Double(c.b) / 255))
    }
}
