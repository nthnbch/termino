import AppKit

// MARK: - Pane (one fake terminal)

final class Pane {
    let scenario: ScenarioBase
    var theme: Theme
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
            if lines.count > 250 { lines.removeFirst(100) }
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
    private var rowFr: [CGFloat] = []
    private var colFr: [[CGFloat]] = []
    private var focusTimer = rd(15...40)
    private var blinkOn = true
    private var blinkTimer = 0.0
    /// Simulation speed multiplier (1 = normal). Scales how fast the fake terminals "live".
    var speed = 1.0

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
        // Claude Code is always on screen, and (from 2 panes up) one terminal sits idle.
        let special = count >= 2 ? 2 : 1
        let free = count - special
        let customs = CustomScenario.loadAll().shuffled()
        let nCustom = customs.isEmpty ? 0 : min(customs.count, max(1, (free + 1) / 2), free)
        let builtin = Self.factories.enumerated().filter { $0.offset != 2 }.map { $0.element }.shuffled()
        var fs = Array(customs.prefix(nCustom)) + Array(builtin.prefix(free - nCustom))
        fs.shuffle()
        fs.insert(Self.factories[2], at: Int.random(in: 0...fs.count))
        if count >= 2 { fs.insert({ IdleScenario() }, at: Int.random(in: 0...fs.count)) }
        let ts = Theme.defaults.shuffled()
        let projs = Pool.projects.shuffled()
        panes = (0..<count).map { i in
            let sc = fs[i % fs.count]()
            if !sc.projLocked { sc.proj = projs[i % projs.count] }
            return Pane(scenario: sc, theme: ts[i % ts.count])
        }
        focus = 0
        rowFr = Array(repeating: 1.0 / CGFloat(rowCounts.count), count: rowCounts.count)
        colFr = rowCounts.map { Array(repeating: 1.0 / CGFloat($0), count: $0) }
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
        var idx = 0
        var y = b.minY
        for (r, n) in rc.enumerated() {
            let h = r == rc.count - 1 ? b.maxY - y : (b.height * rowFr[r]).rounded()
            var x = b.minX
            for c in 0..<n {
                let w = c == n - 1 ? b.maxX - x : (b.width * colFr[r][c]).rounded()
                let p = panes[idx]
                p.frame = CGRect(x: x, y: y, width: w, height: h)
                x += w
                let padX = 8 * s
                p.cols = max(10, Int((p.frame.width - padX * 2) / charW))
                p.rows = max(3, Int((p.frame.height - titleH - 8 * s) / rowH))
                p.scenario.cols = min(p.cols, 110)
                p.resetAttrs()
                p.dirty = true
                idx += 1
            }
            y += h
        }
    }

    // MARK: Interaction (resize dividers, per-pane colors)

    enum Divider { case row(Int), col(Int, Int) }

    func dividers() -> [(rect: CGRect, divider: Divider, vertical: Bool)] {
        var out: [(CGRect, Divider, Bool)] = []
        let rc = rowCounts
        var idx = 0
        for (r, n) in rc.enumerated() {
            for c in 0..<n {
                let f = panes[idx].frame
                if c < n - 1 { out.append((CGRect(x: f.maxX - 4, y: f.minY, width: 8, height: f.height), .col(r, c), true)) }
                if c == 0, r < rc.count - 1 { out.append((CGRect(x: bounds.minX, y: f.maxY - 4, width: bounds.width, height: 8), .row(r), false)) }
                idx += 1
            }
        }
        return out
    }

    func divider(at p: CGPoint) -> Divider? {
        // column dividers win at crossings
        let all = dividers()
        return (all.first { $0.vertical && $0.rect.contains(p) } ?? all.first { $0.rect.contains(p) })?.divider
    }

    func drag(_ d: Divider, to p: CGPoint) {
        let minF: CGFloat = 0.12
        switch d {
        case .row(let i):
            let start = rowFr[0..<i].reduce(0, +)
            let total = rowFr[i] + rowFr[i + 1]
            let v = max(minF, min(total - minF, (p.y - bounds.minY) / bounds.height - start))
            rowFr[i] = v; rowFr[i + 1] = total - v
        case .col(let r, let i):
            let start = colFr[r][0..<i].reduce(0, +)
            let total = colFr[r][i] + colFr[r][i + 1]
            let v = max(minF, min(total - minF, (p.x - bounds.minX) / bounds.width - start))
            colFr[r][i] = v; colFr[r][i + 1] = total - v
        }
        layout(bounds)
    }

    func resetSizes() {
        rowFr = Array(repeating: 1.0 / CGFloat(rowCounts.count), count: rowCounts.count)
        colFr = rowCounts.map { Array(repeating: 1.0 / CGFloat($0), count: $0) }
        layout(bounds)
    }

    func paneIndex(at p: CGPoint) -> Int? { panes.firstIndex { $0.frame.contains(p) } }

    /// Index of the pane whose "⋯" button is under the point.
    func menuButton(at p: CGPoint) -> Int? {
        panes.firstIndex { pane in
            let f = pane.frame
            return CGRect(x: f.maxX - 36 * s, y: f.minY, width: 36 * s, height: titleH).contains(p)
        }
    }

    func setTheme(_ i: Int, _ t: Theme) {
        guard panes.indices.contains(i) else { return }
        panes[i].theme = t
        panes[i].resetAttrs()
        panes[i].dirty = true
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
            p.tick(dt * speed)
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
