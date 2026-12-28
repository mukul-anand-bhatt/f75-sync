import IOKit.hid
import SwiftUI

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let model = Model(engine: Engine())
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength), menu = NSMenu()
    var window: NSWindow!, timer: Timer?

    func applicationDidFinishLaunching(_ n: Notification) {
        item.button?.image = NSImage(systemSymbolName: "waveform", accessibilityDescription: "F75 Sync")
        menu.delegate = self; item.menu = menu
        buildMainMenu()
        window = NSWindow(contentViewController: NSHostingController(rootView: MainView(model: model)))
        window.title = "F75 Sync"; window.styleMask = [.titled, .closable, .miniaturizable]
        window.isReleasedWhenClosed = false; window.center()
        showWindow()
        if IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) != kIOHIDAccessTypeGranted { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
        model.engine.start()
        timer = Timer(timeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            guard let self, self.window.occlusionState.contains(.visible) else { return }
            self.model.refresh()
        }
        RunLoop.main.add(timer!, forMode: .common)
    }
    func applicationWillTerminate(_ n: Notification) { model.engine.stop() }
    /// Clicking the Dock icon, or opening the app again, brings the window back.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool { showWindow(); return false }

    @objc func showWindow() { window.makeKeyAndOrderFront(nil); NSApp.activate(ignoringOtherApps: true) }

    func buildMainMenu() {
        let bar = NSMenu(), app = NSMenu(), win = NSMenu(title: "Window")
        app.addItem(withTitle: "Quit F75 Sync", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        win.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        win.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        for m in [app, win] { let i = NSMenuItem(title: m.title, action: nil, keyEquivalent: ""); i.submenu = m; bar.addItem(i) }
        NSApp.mainMenu = bar
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        m.removeAllItems()
        m.addItem(withTitle: model.engine.status, action: nil, keyEquivalent: "")
        add(m, "Open F75 Sync", #selector(showWindow))
        m.addItem(.separator())
        add(m, "Lighting", #selector(toggle), on: model.on)
        m.addItem(.separator())
        for e in Effect.allCases { add(m, e.rawValue, #selector(pickEffect(_:)), on: e == model.effect).representedObject = e.rawValue }
        m.addItem(.separator())
        m.addItem(withTitle: "Quit F75 Sync", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    }
    @discardableResult func add(_ m: NSMenu, _ t: String, _ a: Selector, on: Bool = false) -> NSMenuItem {
        let i = NSMenuItem(title: t, action: a, keyEquivalent: ""); i.target = self; i.state = on ? .on : .off; m.addItem(i); return i
    }
    @objc func toggle() { model.on.toggle() }
    @objc func pickEffect(_ i: NSMenuItem) { if let e = Effect(rawValue: i.representedObject as? String ?? "") { model.effect = e } }
}

setbuf(stdout, nil)
let args = CommandLine.arguments
if args.contains("--selftest") { exit(selfTest() ? 0 : 1) }
if let i = args.firstIndex(of: "--effect-test"), args.count > i + 1 { liveTest(Effect(rawValue: args[i + 1]) ?? .pulse); exit(0) }
if let i = args.firstIndex(of: "--info-test") { infoTest(city: args.count > i + 1 ? args[i + 1] : ""); exit(0) }
let app = NSApplication.shared, delegate = App()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
