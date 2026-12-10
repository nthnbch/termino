import AppKit
import IOKit.pwr_mgt

// MARK: - View

final class TerminoView: NSView {
    let engine: TerminoEngine
    private var timer: Timer?
    private var last = CACurrentMediaTime()

    init(count: Int) {
        engine = TerminoEngine(count: count)
        super.init(frame: NSRect(x: 0, y: 0, width: 1280, height: 800))
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        layer?.isOpaque = true
        layer?.contentsFormat = .RGBA8Uint
        layer?.drawsAsynchronously = false
    }
    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        engine.layout(bounds)
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    override func viewDidMoveToWindow() {
        timer?.invalidate()
        guard window != nil else { return }
        last = CACurrentMediaTime()
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in self?.step() }
        t.tolerance = 0.01
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func step() {
        let now = CACurrentMediaTime()
        let dt = min(now - last, 0.1)
        last = now
        guard window?.occlusionState.contains(.visible) == true else { return }
        for r in engine.tick(dt) { setNeedsDisplay(r) }
    }

    override func draw(_ dirtyRect: NSRect) { engine.draw(dirtyRect) }

    // MARK: Mouse: drag dividers to resize, click "⋯" or right-click to pick a color

    private var dragging: TerminoEngine.Divider?

    override func resetCursorRects() {
        for d in engine.dividers() { addCursorRect(d.rect, cursor: d.vertical ? .resizeLeftRight : .resizeUpDown) }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        if let d = engine.divider(at: p) {
            dragging = d
            if event.clickCount == 2 { engine.resetSizes(); needsDisplay = true; window?.invalidateCursorRects(for: self) }
        } else if let i = engine.menuButton(at: p) {
            showColorMenu(i, event)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let d = dragging else { return }
        engine.drag(d, to: convert(event.locationInWindow, from: nil))
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        dragging = nil
        window?.invalidateCursorRects(for: self)
    }

    override func rightMouseDown(with event: NSEvent) {
        if let i = engine.paneIndex(at: convert(event.locationInWindow, from: nil)) { showColorMenu(i, event) }
    }

    private func showColorMenu(_ pane: Int, _ event: NSEvent) {
        let m = NSMenu()
        let h = NSMenuItem(title: L("termColor"), action: nil, keyEquivalent: "")
        h.isEnabled = false
        m.addItem(h)
        let current = engine.panes[pane].theme.name
        for (i, t) in Theme.all.enumerated() {
            let it = NSMenuItem(title: t.name, action: #selector(pickColor(_:)), keyEquivalent: "")
            it.target = self
            it.tag = pane * 100 + i
            it.state = t.name == current ? .on : .off
            let img = NSImage(size: NSSize(width: 14, height: 14))
            img.lockFocus()
            t.bg.setFill(); NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: 14, height: 14), xRadius: 3, yRadius: 3).fill()
            t.fg.setFill(); NSBezierPath.fill(NSRect(x: 3, y: 5, width: 8, height: 2))
            img.unlockFocus()
            it.image = img
            m.addItem(it)
        }
        NSMenu.popUpContextMenu(m, with: event, for: self)
    }

    @objc private func pickColor(_ item: NSMenuItem) {
        engine.setTheme(item.tag / 100, Theme.all[item.tag % 100])
    }

    func setCount(_ n: Int) {
        engine.setCount(n)
        window?.invalidateCursorRects(for: self)
        UserDefaults.standard.set(n, forKey: "panes")
        needsDisplay = true
    }

    func shuffle() {
        engine.shuffle()
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
    }

    override func keyDown(with event: NSEvent) {
        switch event.charactersIgnoringModifiers ?? "" {
        case "1", "2", "3", "4", "5", "6": setCount(Int(event.charactersIgnoringModifiers!)!)
        case "r": shuffle()
        case "f": window?.toggleFullScreen(nil)
        case "\u{1B}": if window?.styleMask.contains(.fullScreen) == true { window?.toggleFullScreen(nil) }
        default: super.keyDown(with: event)
        }
    }
}

// MARK: - App

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuItemValidation {
    var window: NSWindow!
    var view: TerminoView!
    var assertion: IOPMAssertionID = 0
    let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ n: Notification) {
        defaults.register(defaults: ["panes": 6, "keepAwake": true, "speed": 1.0])
        var count = defaults.integer(forKey: "panes")
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--panes"), i + 1 < args.count, let c = Int(args[i + 1]) { count = c }
        view = TerminoView(count: count)
        view.engine.speed = defaults.double(forKey: "speed")

        window = NSWindow(contentRect: view.frame, styleMask: [.titled, .closable, .miniaturizable, .resizable],
                          backing: .buffered, defer: false)
        window.title = "Termino"
        window.contentView = view
        window.backgroundColor = .black
        window.colorSpace = .sRGB
        window.isOpaque = true
        window.collectionBehavior = [.fullScreenPrimary]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.setFrameAutosaveName("TerminoMain")
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(view)

        buildMenu()
        defaults.register(defaults: ["autoUpdate": true])
        if args.contains("--auto-update") {
            checkForUpdates(userInitiated: false, autoInstall: true)
        } else if defaults.bool(forKey: "autoUpdate"),
                  Date().timeIntervalSince(defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast) > 86_400 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { self.checkForUpdates(userInitiated: false) }
        }
        setAwake(defaults.bool(forKey: "keepAwake"))
        NSApp.activate(ignoringOtherApps: true)

        if args.contains("--fullscreen") || defaults.bool(forKey: "fullscreen") {
            DispatchQueue.main.async { self.window.toggleFullScreen(nil) }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
    func applicationWillTerminate(_ n: Notification) { setAwake(false) }

    func windowDidEnterFullScreen(_ n: Notification) {
        defaults.set(true, forKey: "fullscreen")
        NSCursor.setHiddenUntilMouseMoves(true)
    }
    func windowDidExitFullScreen(_ n: Notification) { defaults.set(false, forKey: "fullscreen") }

    // MARK: Actions

    @objc func chooseCount(_ sender: NSMenuItem) { view.setCount(sender.tag) }
    @objc func shuffle(_ sender: Any?) { view.shuffle() }
    @objc func chooseSpeed(_ sender: NSMenuItem) {
        let v = Double(sender.tag) / 100
        view.engine.speed = v
        defaults.set(v, forKey: "speed")
    }
    @objc func showAbout(_ sender: Any?) {
        let url = "https://github.com/\(Updater.repo)"
        let credits = NSMutableAttributedString(string: L("repo"), attributes: [
            .link: URL(string: url)!, .font: NSFont.systemFont(ofSize: 12),
        ])
        credits.addAttribute(.paragraphStyle, value: { let p = NSMutableParagraphStyle(); p.alignment = .center; return p }(),
                             range: NSRange(location: 0, length: credits.length))
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
    @objc func checkNow(_ sender: Any?) { checkForUpdates(userInitiated: true) }
    @objc func toggleAutoUpdate(_ sender: NSMenuItem) {
        defaults.set(!defaults.bool(forKey: "autoUpdate"), forKey: "autoUpdate")
    }

    func checkForUpdates(userInitiated: Bool, autoInstall: Bool = false) {
        defaults.set(Date(), forKey: "lastUpdateCheck")
        Updater.fetchLatest { result in
            DispatchQueue.main.async {
                switch result {
                case .failure(let e):
                    if userInitiated { self.alert(L("checkFailed"), e.localizedDescription) }
                case .success(nil):
                    if userInitiated { self.alert(L("upToDateT"), L("upToDateM", Updater.currentVersion)) }
                case .success(let r?):
                    if autoInstall { self.install(r); return }
                    let a = NSAlert()
                    a.messageText = L("available", r.version)
                    a.informativeText = L("youHave", Updater.currentVersion) + "\n\n" + String(r.notes.prefix(400))
                    a.addButton(withTitle: L("updateRestart"))
                    a.addButton(withTitle: L("later"))
                    a.addButton(withTitle: L("releasePage"))
                    switch a.runModal() {
                    case .alertFirstButtonReturn: self.install(r)
                    case .alertThirdButtonReturn: NSWorkspace.shared.open(r.page)
                    default: break
                    }
                }
            }
        }
    }

    private func install(_ r: ReleaseInfo) {
        window.title = L("updating", r.version)
        Updater.install(r) { err in
            DispatchQueue.main.async {
                if let err = err {
                    self.window.title = "Termino"
                    self.alert(L("updateFailed"), err.localizedDescription)
                } else {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private func alert(_ title: String, _ text: String) {
        let a = NSAlert()
        a.messageText = title
        a.informativeText = text
        a.runModal()
    }

    @objc func openScenarios(_ sender: Any?) {
        CustomScenario.prepareFolder()
        NSWorkspace.shared.open(URL(fileURLWithPath: CustomScenario.folder))
    }

    @objc func toggleAwake(_ sender: NSMenuItem) {
        let on = assertion == 0
        setAwake(on)
        defaults.set(on, forKey: "keepAwake")
    }

    func setAwake(_ on: Bool) {
        if on, assertion == 0 {
            IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
                                        IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                        "Termino is running" as CFString, &assertion)
        } else if !on, assertion != 0 {
            IOPMAssertionRelease(assertion)
            assertion = 0
        }
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(chooseSpeed(_:)) { item.state = item.tag == Int((view.engine.speed * 100).rounded()) ? .on : .off }
        if item.action == #selector(chooseCount(_:)) { item.state = item.tag == view.engine.count ? .on : .off }
        if item.action == #selector(toggleAutoUpdate(_:)) { item.state = defaults.bool(forKey: "autoUpdate") ? .on : .off }
        if item.action == #selector(toggleAwake(_:)) { item.state = assertion != 0 ? .on : .off }
        return true
    }

    // MARK: Menu

    func buildMenu() {
        let main = NSMenu()
        func submenu(_ title: String) -> NSMenu {
            let item = NSMenuItem(); main.addItem(item)
            let m = NSMenu(title: title); item.submenu = m
            return m
        }
        let app = submenu("Termino")
        let ab = NSMenuItem(title: L("about"), action: #selector(showAbout(_:)), keyEquivalent: "")
        ab.target = self; app.addItem(ab)
        let up = NSMenuItem(title: L("checkUpdates"), action: #selector(checkNow(_:)), keyEquivalent: "")
        up.target = self; app.addItem(up)
        let au = NSMenuItem(title: L("checkAuto"), action: #selector(toggleAutoUpdate(_:)), keyEquivalent: "")
        au.target = self; app.addItem(au)
        app.addItem(.separator())
        app.addItem(withTitle: L("hide"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: L("quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")

        let v = submenu(L("view"))
        for n in 1...6 {
            let it = NSMenuItem(title: n == 1 ? L("oneTerm") : L("nTerms", n), action: #selector(chooseCount(_:)), keyEquivalent: "\(n)")
            it.tag = n; it.target = self
            v.addItem(it)
        }
        v.addItem(.separator())
        let sp = NSMenuItem(title: L("speed"), action: nil, keyEquivalent: "")
        let spm = NSMenu(title: L("speed")); sp.submenu = spm
        for (k, t) in [("speedVerySlow", 25), ("speedSlow", 50), ("speedNormal", 100), ("speedFast", 200)] {
            let it = NSMenuItem(title: L(k), action: #selector(chooseSpeed(_:)), keyEquivalent: "")
            it.tag = t; it.target = self; spm.addItem(it)
        }
        v.addItem(sp)
        let sh = NSMenuItem(title: L("shuffle"), action: #selector(shuffle(_:)), keyEquivalent: "r")
        sh.target = self; v.addItem(sh)
        let os = NSMenuItem(title: L("openScenarios"), action: #selector(openScenarios(_:)), keyEquivalent: "")
        os.target = self; v.addItem(os)
        let aw = NSMenuItem(title: L("awake"), action: #selector(toggleAwake(_:)), keyEquivalent: "")
        aw.target = self; v.addItem(aw)
        v.addItem(.separator())
        let fs = NSMenuItem(title: L("fullscreen"), action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fs.keyEquivalentModifierMask = [.control, .command]
        v.addItem(fs)
        NSApp.mainMenu = main
    }
}

// MARK: - Entry point

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    // termino --snapshot out.png [panes] [width height]
    let n = args.count > i + 2 ? Int(args[i + 2]) ?? 6 : 6
    let w = args.count > i + 3 ? Int(args[i + 3]) ?? 1600 : 1600
    let h = args.count > i + 4 ? Int(args[i + 4]) ?? 900 : 900
    _ = NSApplication.shared
    TerminoEngine(count: n).snapshot(width: w, height: h, to: args[i + 1])
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
