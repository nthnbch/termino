import AppKit

// MARK: - Random helpers

func ri(_ r: ClosedRange<Int>) -> Int { Int.random(in: r) }
func rd(_ r: ClosedRange<Double>) -> Double { Double.random(in: r) }
func chance(_ p: Double) -> Bool { Double.random(in: 0..<1) < p }
func pick<T>(_ a: [T]) -> T { a[Int.random(in: 0..<a.count)] }
func hex(_ n: Int) -> String { String((0..<n).map { _ in "0123456789abcdef".randomElement()! }) }
func uuid() -> String { UUID().uuidString.lowercased() }

private var fmtCache: [String: DateFormatter] = [:]
func fmt(_ d: Date, _ f: String) -> String {
    let df: DateFormatter
    if let c = fmtCache[f] {
        df = c
    } else {
        df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = f
        fmtCache[f] = df
    }
    return df.string(from: d)
}

func pad(_ s: String, _ n: Int) -> String { s.count >= n ? s : s + String(repeating: " ", count: n - s.count) }
func rjust(_ s: String, _ n: Int) -> String { s.count >= n ? s : String(repeating: " ", count: n - s.count) + s }
func bar(_ f: Double, _ w: Int, full: String = "█", empty: String = " ") -> String {
    let n = max(0, min(w, Int(Double(w) * f)))
    return String(repeating: full, count: n) + String(repeating: empty, count: w - n)
}

// MARK: - ANSI string helpers (scripts are written with real escape codes)

func sgr(_ code: String, _ s: String) -> String { "\u{1B}[\(code)m\(s)\u{1B}[0m" }
func red(_ s: String) -> String { sgr("31", s) }
func grn(_ s: String) -> String { sgr("32", s) }
func yel(_ s: String) -> String { sgr("33", s) }
func blu(_ s: String) -> String { sgr("34", s) }
func mag(_ s: String) -> String { sgr("35", s) }
func cyn(_ s: String) -> String { sgr("36", s) }
func wht(_ s: String) -> String { sgr("97", s) }
func gry(_ s: String) -> String { sgr("90", s) }
func org(_ s: String) -> String { sgr("38;5;208", s) }
func pnk(_ s: String) -> String { sgr("38;5;213", s) }
func bld(_ s: String) -> String { sgr("1", s) }
func dm(_ s: String) -> String { sgr("2", s) }
func bred(_ s: String) -> String { sgr("1;31", s) }
func bgrn(_ s: String) -> String { sgr("1;32", s) }
func byel(_ s: String) -> String { sgr("1;33", s) }
func bblu(_ s: String) -> String { sgr("1;34", s) }
func bmag(_ s: String) -> String { sgr("1;35", s) }
func bcyn(_ s: String) -> String { sgr("1;36", s) }
func bgRed(_ s: String) -> String { sgr("41;97", s) }
func bgGrn(_ s: String) -> String { sgr("42;30", s) }
func bgCyn(_ s: String) -> String { sgr("46;30", s) }

// MARK: - Styled text

struct Style: Equatable {
    var fg: UInt8 = 255      // 0-15 ANSI, 16 orange, 17 pink, 255 default
    var bg: UInt8 = 255
    var bold = false
    var dim = false
}

struct Run {
    var t: String
    var s: Style
}

typealias Line = [Run]

private func map256(_ n: Int) -> UInt8 {
    switch n {
    case 0...15: return UInt8(n)
    case 208: return 16
    case 213: return 17
    default: return 255
    }
}

/// Parses a string containing SGR escape sequences into styled runs.
func ansi(_ str: String) -> Line {
    var line: Line = []
    var st = Style()
    var buf = ""
    let u = Array(str.unicodeScalars)
    var i = 0
    func flush() {
        if !buf.isEmpty { line.append(Run(t: buf, s: st)); buf = "" }
    }
    while i < u.count {
        let c = u[i]
        if c == "\u{1B}", i + 1 < u.count, u[i + 1] == "[" {
            var j = i + 2
            var num = ""
            var params: [Int] = []
            while j < u.count, u[j] != "m" {
                if u[j] == ";" { params.append(Int(num) ?? 0); num = "" } else { num.unicodeScalars.append(u[j]) }
                j += 1
            }
            params.append(Int(num) ?? 0)
            flush()
            var k = 0
            while k < params.count {
                let p = params[k]
                switch p {
                case 0: st = Style()
                case 1: st.bold = true
                case 2: st.dim = true
                case 22: st.bold = false; st.dim = false
                case 30...37: st.fg = UInt8(p - 30)
                case 90...97: st.fg = UInt8(p - 90 + 8)
                case 39: st.fg = 255
                case 40...47: st.bg = UInt8(p - 40)
                case 100...107: st.bg = UInt8(p - 100 + 8)
                case 49: st.bg = 255
                case 38:
                    if k + 2 < params.count, params[k + 1] == 5 { st.fg = map256(params[k + 2]); k += 2 }
                default: break
                }
                k += 1
            }
            i = j + 1
            continue
        }
        if c == "\t" { buf += "        " } else { buf.unicodeScalars.append(c) }
        i += 1
    }
    flush()
    return line
}

func visibleWidth(_ s: String) -> Int { ansi(s).reduce(0) { $0 + $1.t.count } }

// MARK: - Themes

func rgb(_ h: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255,
            blue: CGFloat(h & 255) / 255, alpha: a)
}

struct Theme {
    let name: String
    let bg: NSColor
    let fg: NSColor
    let light: Bool
    let ansi: [NSColor]
    let titleBg: NSColor
    let titleFg: NSColor

    private static let darkAnsi: [UInt32] = [
        0x1c1c1c, 0xe5604f, 0x5fc95f, 0xe5c34f, 0x5f8fe5, 0xc678dd, 0x4fc9d6, 0xd0d0d0,
        0x7a7a7a, 0xff7b6b, 0x7fe07f, 0xffdc6b, 0x7fa8ff, 0xde8cf5, 0x6fe0ec, 0xffffff,
    ]
    private static let lightAnsi: [UInt32] = [
        0x073642, 0xdc322f, 0x5f8a00, 0xb58900, 0x268bd2, 0xd33682, 0x2aa198, 0x93a1a1,
        0x586e75, 0xcb4b16, 0x4a7a00, 0x9a7300, 0x1f6fb0, 0x6c71c4, 0x1e8a82, 0x002b36,
    ]

    init(_ name: String, bg: UInt32, fg: UInt32, light: Bool = false) {
        self.name = name
        self.bg = rgb(bg)
        self.fg = rgb(fg)
        self.light = light
        self.ansi = (light ? Theme.lightAnsi : Theme.darkAnsi).map { rgb($0) }
        self.titleBg = rgb(bg).blended(withFraction: light ? 0.07 : 0.22, of: .black) ?? rgb(bg)
        self.titleFg = rgb(fg, 0.78)
    }

    func color(_ i: UInt8) -> NSColor {
        switch i {
        case 255: return fg
        case 16: return rgb(0xd97757)
        case 17: return rgb(light ? 0xc2358f : 0xf58ad8)
        default: return ansi[Int(i)]
        }
    }

    /// Sober themes used by default (black and blue-ish).
    static let defaults: [Theme] = [
        Theme("Pro", bg: 0x000000, fg: 0xd0d0d0),
        Theme("Midnight", bg: 0x0e1117, fg: 0xc9d1d9),
        Theme("Charcoal", bg: 0x3a3b3f, fg: 0xe2e2e2),
        Theme("Slate", bg: 0x4a5f85, fg: 0xe8ecf4),
        Theme("Cobalt", bg: 0x2c4f8f, fg: 0xf0f4ff),
        Theme("Navy", bg: 0x14213d, fg: 0xdbe4f5),
        Theme("Nord", bg: 0x2e3440, fg: 0xd8dee9),
    ]

    /// Everything available from the per-terminal color menu.
    static let all: [Theme] = defaults + [
        Theme("Dracula", bg: 0x282a36, fg: 0xf8f8f2),
        Theme("Gruvbox", bg: 0x282828, fg: 0xebdbb2),
        Theme("Solarized", bg: 0x002b36, fg: 0x93a1a1),
        Theme("Forest", bg: 0x12261c, fg: 0xcfe8d5),
        Theme("Plum", bg: 0x2b1e3a, fg: 0xe6dcf2),
        Theme("Amber", bg: 0x2b1d12, fg: 0xf0d9b5),
    ]
}
