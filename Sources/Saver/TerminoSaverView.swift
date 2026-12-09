import AppKit
import ScreenSaver

@objc(TerminoSaverView)
public final class TerminoSaverView: ScreenSaverView {
    private var engine: TerminoEngine?
    private var last = CACurrentMediaTime()
    private var sheet: NSWindow?
    private var popup: NSPopUpButton?

    private var defaults: UserDefaults {
        ScreenSaverDefaults(forModuleWithName: Bundle(for: TerminoSaverView.self).bundleIdentifier ?? "dev.termino.saver")
            ?? UserDefaults.standard
    }

    public override init?(frame: NSRect, isPreview: Bool) {
        super.init(frame: frame, isPreview: isPreview)
        animationTimeInterval = 1.0 / 30.0
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        animationTimeInterval = 1.0 / 30.0
    }

    public override var isFlipped: Bool { true }

    private func ensureEngine() -> TerminoEngine {
        if let e = engine { return e }
        defaults.register(defaults: ["panes": 6])
        var n = defaults.integer(forKey: "panes")
        if isPreview { n = min(n, 3) }
        let e = TerminoEngine(count: n)
        e.layout(bounds)
        engine = e
        return e
    }

    public override func startAnimation() {
        super.startAnimation()
        _ = ensureEngine()
        last = CACurrentMediaTime()
    }

    public override func stopAnimation() {
        super.stopAnimation()
    }

    public override func animateOneFrame() {
        let e = ensureEngine()
        if e.bounds.size != bounds.size { e.layout(bounds); needsDisplay = true }
        let now = CACurrentMediaTime()
        let dt = min(now - last, 0.1)
        last = now
        for r in e.tick(dt) { setNeedsDisplay(r) }
    }

    public override func draw(_ rect: NSRect) {
        NSColor.black.setFill()
        rect.fill()
        ensureEngine().draw(rect)
    }

    // MARK: Options

    public override var hasConfigureSheet: Bool { true }

    public override var configureSheet: NSWindow? {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 130),
                         styleMask: [.titled], backing: .buffered, defer: false)
        let label = NSTextField(labelWithString: "Number of terminals:")
        label.frame = NSRect(x: 20, y: 78, width: 160, height: 20)
        let pop = NSPopUpButton(frame: NSRect(x: 190, y: 74, width: 110, height: 26), pullsDown: false)
        pop.addItems(withTitles: (1...6).map { "\($0)" })
        defaults.register(defaults: ["panes": 6])
        pop.selectItem(withTitle: "\(defaults.integer(forKey: "panes"))")
        let ok = NSButton(title: "OK", target: self, action: #selector(closeSheet))
        ok.frame = NSRect(x: 220, y: 20, width: 80, height: 30)
        ok.keyEquivalent = "\r"
        w.contentView?.addSubview(label)
        w.contentView?.addSubview(pop)
        w.contentView?.addSubview(ok)
        popup = pop
        sheet = w
        return w
    }

    @objc private func closeSheet() {
        if let n = popup.flatMap({ Int($0.titleOfSelectedItem ?? "") }) {
            defaults.set(n, forKey: "panes")
            defaults.synchronize()
            engine?.setCount(n)
        }
        if let s = sheet {
            if let parent = s.sheetParent { parent.endSheet(s) } else { NSApp.endSheet(s) }
            s.orderOut(nil)
        }
    }
}
