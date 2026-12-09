import AppKit

// MARK: - Pane (one fake terminal)

final class Pane {
    let scenario: ScenarioBase
    let theme: Theme
    var lines: [Line] = []
    var proc = "-zsh"
    var frame = CGRect.zero
    var cols = 80
    var rows = 24
    var dirty = true

    private var queue: [Act] = []
    private var qi = 0
    private var timer = 0.0
    private(set) var simNow = Date()
    private var attrCache: [UInt32: [NSAttributedString.Key: Any]] = [:]

    init(scenario: ScenarioBase, theme: Theme) {
        self.scenario = scenario
        self.theme = theme
    }

    var title: String { "..Hub/\(scenario.proj) (\(proc))" }

    func resetAttrs() { attrCache.removeAll() }

    func attrs(_ s: Style, font: NSFont, bold: NSFont) -> [NSAttributedString.Key: Any] {
        let key = UInt32(s.fg) | (s.bold ? 1 << 8 : 0) | (s.dim ? 1 << 9 : 0)
        if let a = attrCache[key] { return a }
        var c = theme.color(s.fg)
        if s.dim { c = c.withAlphaComponent(0.6) }
        let a: [NSAttributedString.Key: Any] = [.font: s.bold ? bold : font, .foregroundColor: c]
        attrCache[key] = a
        return a
    }

    /// Runs the script forward without drawing, so panes start out already busy.
    func warmUp(_ seconds: Double) {
        simNow = Date().addingTimeInterval(-seconds)
        var t = 0.0
        while t < seconds { tick(0.05); t += 0.05 }
    }

    func tick(_ dt: Double) {
        simNow = simNow.addingTimeInterval(dt)
        timer -= dt
        var guardN = 0
        while timer <= 0, guardN < 500 {
            if qi >= queue.count {
                scenario.cols = min(cols, 110)
                queue = scenario.next(at: simNow)
                qi = 0
                if queue.isEmpty { timer = 0.5; break }
            }
            let a = queue[qi]
            qi += 1
            apply(a.op)
            timer += a.wait
            guardN += 1
        }
    }

    private func apply(_ op: Op) {
        switch op {
        case .add(let l):
            lines.append(l)
            if lines.count > 400 { lines.removeFirst(100) }
        case .key(let ch):
            if lines.isEmpty { lines.append([]) }
            let last = lines.count - 1
            if let r = lines[last].last, r.s == Style() {
                lines[last][lines[last].count - 1].t.append(ch)
            } else {
                lines[last].append(Run(t: String(ch), s: Style()))
            }
        case .back:
            guard let last = lines.indices.last, var r = lines[last].last else { return }
            r.t.removeLast()
            if r.t.isEmpty { lines[last].removeLast() } else { lines[last][lines[last].count - 1] = r }
        case .replace(let l):
            if lines.isEmpty { lines.append(l) } else { lines[lines.count - 1] = l }
        case .pop:
            if !lines.isEmpty { lines.removeLast() }
        case .clear:
            lines.removeAll()
        case .title(let t):
            proc = t
        case .nop:
            return
        }
        dirty = true
    }
}

// MARK: - Layout helpers

private func cellWidth(_ ch: Character) -> Int {
    guard let s = ch.unicodeScalars.first else { return 1 }
    if s.value < 0x2E80 { return s.properties.isEmojiPresentation ? 2 : 1 }
    return (s.properties.isEmojiPresentation || (s.value >= 0x3000 && s.value <= 0xFF60)) ? 2 : 1
}

struct Seg {
    let text: String
    let col: Int
    let cells: Int
    let style: Style
}

private func wrap(_ line: Line, cols: Int) -> [[Seg]] {
    var result: [[Seg]] = []
    var cur: [Seg] = []
    var col = 0
    for run in line {
        var buf = ""
        var start = col
        func flush() {
            if !buf.isEmpty { cur.append(Seg(text: buf, col: start, cells: col - start, style: run.s)); buf = "" }
        }
        for ch in run.t {
            let w = cellWidth(ch)
            if col + w > cols {
                flush()
                result.append(cur); cur = []; col = 0; start = 0
            }
            if w == 2 {
                flush()
                cur.append(Seg(text: String(ch), col: col, cells: 2, style: run.s))
                col += 2; start = col
            } else {
                if buf.isEmpty { start = col }
                buf.append(ch); col += 1
            }
        }
        flush()
    }
    result.append(cur)
    return result
}

// MARK: - Engine

final class TerminoEngine {
    private(set) var panes: [Pane] = []
    private(set) var count: Int
    private(set) var bounds = CGRect(x: 0, y: 0, width: 1440, height: 900)
    private var fontSize: CGFloat = 14
    private var font = NSFont.userFixedPitchFont(ofSize: 14)!
    private var boldFont = NSFont.userFixedPitchFont(ofSize: 14)!
    private var titleFont = NSFont.systemFont(ofSize: 12)
    private var charW: CGFloat = 8
    private var rowH: CGFloat = 17
    private var titleH: CGFloat = 28
    private var s: CGFloat = 1
    private var focus = 0
    private var focusTimer = rd(15...40)
    private var blinkOn = true
    private var blinkTimer = 0.0

    static let factories: [() -> ScenarioBase] = [
        { ShellScenario() }, { NodeScenario() }, { ClaudeScenario() }, { OpenCodeScenario() }, { PythonScenario() },
        { CargoScenario() }, { DockerScenario() }, { TerraformScenario() }, { GoScenario() }, { OpsScenario() },
    ]

    init(count: Int) {
        self.count = max(1, min(6, count))
        rebuild()
    }

    func setCount(_ n: Int) {
        let n = max(1, min(6, n))
        guard n != count else { return }
        count = n
        rebuild()
    }

    func shuffle() { rebuild() }

    private func rebuild() {
        let fs = Self.factories.shuffled()
        let ts = Theme.all.shuffled()
        let projs = Pool.projects.shuffled()
        panes = (0..<count).map { i in
            let sc = fs[i % fs.count]()
            sc.proj = projs[i % projs.count]
            return Pane(scenario: sc, theme: ts[i % ts.count])
        }
        focus = 0
        layout(bounds)
        for p in panes { p.warmUp(rd(40...90)) }
        panes.forEach { $0.dirty = true }
    }

    private var rowCounts: [Int] {
        switch count {
        case 1: return [1]
        case 2: return [2]
        case 3: return [3]
        case 4: return [2, 2]
        case 5: return [3, 2]
        default: return [3, 3]
        }
    }

    func layout(_ b: CGRect) {
        guard b.width > 10, b.height > 10 else { return }
        bounds = b
        let base: CGFloat = [1: 16, 2: 15, 3: 14, 4: 14, 5: 13, 6: 13][count] ?? 14
        s = max(0.3, min(1.7, b.width / 1500))
        fontSize = max(4, (base * s * 0.88).rounded())
        font = NSFont(name: "Menlo-Regular", size: fontSize) ?? NSFont.userFixedPitchFont(ofSize: fontSize)!
        boldFont = NSFont(name: "Menlo-Bold", size: fontSize) ?? font
        titleFont = NSFont.systemFont(ofSize: max(4, (fontSize * 0.85).rounded()))
        charW = ("M" as NSString).size(withAttributes: [.font: font]).width
        rowH = ceil(font.ascender - font.descender + font.leading) + max(1, (fontSize * 0.1).rounded())
        titleH = (fontSize * 2).rounded()

        let rc = rowCounts
        let rowHt = b.height / CGFloat(rc.count)
        var idx = 0
        for (r, n) in rc.enumerated() {
            let w = b.width / CGFloat(n)
            for c in 0..<n {
                let p = panes[idx]
                p.frame = CGRect(x: (b.minX + w * CGFloat(c)).rounded(), y: (b.minY + rowHt * CGFloat(r)).rounded(),
                                 width: w.rounded(), height: rowHt.rounded())
                let padX = 8 * s
                p.cols = max(10, Int((p.frame.width - padX * 2) / charW))
                p.rows = max(3, Int((p.frame.height - titleH - 8 * s) / rowH))
                p.scenario.cols = min(p.cols, 110)
                p.resetAttrs()
                p.dirty = true
                idx += 1
            }
        }
    }

    /// Advances the simulation; returns rectangles that need repainting.
    func tick(_ dt: Double) -> [CGRect] {
        blinkTimer += dt
        var rects: [CGRect] = []
        if blinkTimer > 0.55 {
            blinkTimer = 0
            blinkOn.toggle()
            if panes.indices.contains(focus) { panes[focus].dirty = true }
        }
        focusTimer -= dt
        if focusTimer <= 0, count > 1 {
            focusTimer = rd(15...45)
            let old = focus
            focus = Int.random(in: 0..<count)
            panes[old].dirty = true
            panes[focus].dirty = true
        }
        for p in panes {
            p.tick(dt)
            if p.dirty { rects.append(p.frame); p.dirty = false }
        }
        return rects
    }

    // MARK: Drawing

    func draw(_ dirty: CGRect) {
        for (i, p) in panes.enumerated() where p.frame.intersects(dirty) { drawPane(p, focused: i == focus || count == 1) }
    }

    private func drawPane(_ p: Pane, focused: Bool) {
        let f = p.frame
        let th = p.theme
        th.bg.setFill()
        NSBezierPath.fill(f)

        // Title bar
        let tr = CGRect(x: f.minX, y: f.minY, width: f.width, height: titleH)
        th.titleBg.setFill()
        NSBezierPath.fill(tr)
        let ta: [NSAttributedString.Key: Any] = [.font: titleFont, .foregroundColor: th.titleFg]
        let th2 = ("Mg" as NSString).size(withAttributes: ta).height
        let ty = tr.minY + (titleH - th2) / 2
        ("✕" as NSString).draw(at: CGPoint(x: f.minX + 12 * s, y: ty), withAttributes: [.font: titleFont, .foregroundColor: th.titleFg.withAlphaComponent(0.45)])
        (p.title as NSString).draw(at: CGPoint(x: f.minX + 40 * s, y: ty), withAttributes: ta)
        let r = 8 * s
        let cx = f.maxX - 18 * s - r, cy = tr.midY
        th.titleFg.withAlphaComponent(0.6).setStroke()
        let ring = NSBezierPath(ovalIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2))
        ring.lineWidth = max(1, s)
        ring.stroke()
        th.titleFg.withAlphaComponent(0.6).setFill()
        for k in -1...1 {
            NSBezierPath.fill(CGRect(x: cx + CGFloat(k) * 4 * s - s, y: cy - s, width: 2 * s, height: 2 * s))
        }

        // Text
        let padX = 8 * s
        let top = f.minY + titleH + 4 * s
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath(rect: CGRect(x: f.minX, y: f.minY + titleH, width: f.width, height: f.height - titleH)).addClip()
        var out: [[Seg]] = []
        var i = p.lines.count - 1
        while i >= 0, out.count < p.rows {
            out.insert(contentsOf: wrap(p.lines[i], cols: p.cols), at: 0)
            i -= 1
        }
        if out.count > p.rows { out.removeFirst(out.count - p.rows) }
        let lineH = font.ascender - font.descender
        for (ri, row) in out.enumerated() {
            let y = top + CGFloat(ri) * rowH
            for seg in row {
                let x = f.minX + padX + CGFloat(seg.col) * charW
                if seg.style.bg != 255 {
                    th.color(seg.style.bg).withAlphaComponent(0.55).setFill()
                    NSBezierPath.fill(CGRect(x: x, y: y, width: CGFloat(seg.cells) * charW, height: rowH))
                }
                (seg.text as NSString).draw(at: CGPoint(x: x, y: y + (rowH - lineH) / 2),
                                            withAttributes: p.attrs(seg.style, font: font, bold: boldFont))
            }
        }
        // Cursor
        let lastRow = out.last ?? []
        let ccol = min(p.cols - 1, (lastRow.last.map { $0.col + $0.cells }) ?? 0)
        let crow = max(0, out.count - 1)
        let cr = CGRect(x: f.minX + padX + CGFloat(ccol) * charW, y: top + CGFloat(crow) * rowH, width: charW, height: rowH)
        if focused {
            if blinkOn { th.fg.withAlphaComponent(0.85).setFill(); NSBezierPath.fill(cr) }
        } else {
            th.fg.withAlphaComponent(0.7).setStroke()
            let path = NSBezierPath(rect: cr.insetBy(dx: 0.5, dy: 0.5))
            path.lineWidth = 1
            path.stroke()
        }
        NSGraphicsContext.restoreGraphicsState()

        if !focused {
            NSColor.black.withAlphaComponent(th.light ? 0.07 : 0.16).setFill()
            NSBezierPath.fill(CGRect(x: f.minX, y: f.minY + titleH, width: f.width, height: f.height - titleH))
        }
        // Dividers
        NSColor.black.withAlphaComponent(0.6).setFill()
        NSBezierPath.fill(CGRect(x: f.maxX - 1, y: f.minY, width: 1, height: f.height))
        NSBezierPath.fill(CGRect(x: f.minX, y: f.maxY - 1, width: f.width, height: 1))
    }

    /// Renders one frame to a PNG (used for docs and tests).
    func snapshot(width: Int, height: Int, scale: Int = 2, to path: String) {
        layout(CGRect(x: 0, y: 0, width: width, height: height))
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width * scale, pixelsHigh: height * scale,
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let gc = NSGraphicsContext(bitmapImageRep: rep) else { return }
        let cg = gc.cgContext
        cg.translateBy(x: 0, y: CGFloat(height * scale))
        cg.scaleBy(x: CGFloat(scale), y: -CGFloat(scale))
        let flipped = NSGraphicsContext(cgContext: cg, flipped: true)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = flipped
        draw(CGRect(x: 0, y: 0, width: width, height: height))
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
}
