import AppKit
import IOKit.hid

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let engine = Engine(), item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength), menu = NSMenu()
    let store = UserDefaults.standard
    let colors: [(String, Float?)] = [("Changes with Music", nil), ("Red", 0), ("Orange", 0.07), ("Green", 0.33), ("Cyan", 0.5), ("Blue", 0.64), ("Purple", 0.77), ("Pink", 0.9)]
    let gains: [(String, Float)] = [("Low", 0.8), ("Medium", 1), ("High", 1.35)]
    var timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        store.register(defaults: ["on": true, "color": 0, "gain": 1])
        item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "F75 Sync")
        menu.delegate = self; item.menu = menu
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
        apply(); engine.start()
    }
    func applicationWillTerminate(_ n: Notification) { engine.stop() }

    func apply() {
        let color = min(max(store.integer(forKey: "color"), 0), colors.count - 1), gain = min(max(store.integer(forKey: "gain"), 0), gains.count - 1)
        engine.settings = Settings(on: store.bool(forKey: "on"), effect: Effect(rawValue: store.string(forKey: "effect") ?? "") ?? .pulse,
                                   hue: colors[color].1, gain: gains[gain].1)
    }

    func menuWillOpen(_ m: NSMenu) {
        timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in self?.menu.items.first?.title = self?.engine.status ?? "" }
        RunLoop.main.add(timer!, forMode: .common)
    }
    func menuDidClose(_ m: NSMenu) { timer?.invalidate() }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        let s = engine.settings, status = engine.status
        m.addItem(withTitle: status, action: nil, keyEquivalent: "")
        if status.contains("Input Monitoring") { add(m, "Open Input Monitoring Settings…", #selector(openInput)) }
        if status == "Waiting for sound" { add(m, "Music playing? Check Audio Permission…", #selector(openAudio)) }
        m.addItem(.separator())
        add(m, "Music Sync", #selector(toggle), on: s.on)
        m.addItem(.separator())
        for e in Effect.allCases { add(m, e.rawValue, #selector(pickEffect(_:)), on: e == s.effect).representedObject = e.rawValue }
        m.addItem(.separator())
        let c = submenu(m, "Color"), g = submenu(m, "Sensitivity")
        for (i, x) in colors.enumerated() { add(c, x.0, #selector(pickColor(_:)), on: i == store.integer(forKey: "color")).tag = i }
        for (i, x) in gains.enumerated() { add(g, x.0, #selector(pickGain(_:)), on: i == store.integer(forKey: "gain")).tag = i }
        m.addItem(.separator())
        m.addItem(withTitle: "Quit F75 Sync", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    @discardableResult func add(_ m: NSMenu, _ t: String, _ a: Selector, on: Bool = false) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: a, keyEquivalent: ""); i.target = self; i.state = on ? .on : .off; m.addItem(i); return i
    }
    func submenu(_ m: NSMenu, _ t: String) -> NSMenu {
        let i = NSMenuItem(title: t, action: nil, keyEquivalent: ""), s = NSMenu(); i.submenu = s; m.addItem(i); return s
    }
    @objc func toggle() { store.set(!store.bool(forKey: "on"), forKey: "on"); apply() }
    @objc func pickEffect(_ i: NSMenuItem) { store.set(i.representedObject, forKey: "effect"); apply() }
    @objc func pickColor(_ i: NSMenuItem) { store.set(i.tag, forKey: "color"); apply() }
    @objc func pickGain(_ i: NSMenuItem) { store.set(i.tag, forKey: "gain"); apply() }
    @objc func openInput() { open("Privacy_ListenEvent") }
    @objc func openAudio() { open("Privacy_ScreenCapture") }
    func open(_ pane: String) { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!) }
}

setbuf(stdout, nil)
if CommandLine.arguments.contains("--selftest") { exit(selfTest() ? 0 : 1) }
if let i = CommandLine.arguments.firstIndex(of: "--effect-test"), CommandLine.arguments.count > i + 1 {
    liveTest(Effect(rawValue: CommandLine.arguments[i + 1]) ?? .pulse); exit(0)
}
let app = NSApplication.shared, delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
