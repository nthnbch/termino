import AppKit

// MARK: - Terminal operations

enum Op {
    case add(Line)          // append a new line
    case key(Character)     // type a character at the end of the last line
    case back               // backspace
    case replace(Line)      // rewrite the last line (spinners, progress bars)
    case pop                // remove the last line
    case clear
    case title(String)      // foreground process name shown in the title bar
    case nop
}

struct Act {
    var op: Op
    var wait: Double        // seconds to wait after applying `op`
    init(_ op: Op, _ wait: Double = 0.02) { self.op = op; self.wait = wait }
}

/// Builds a timed script of terminal operations.
struct B {
    var acts: [Act] = []
    let base: Date
    var elapsed = 0.0
    init(_ base: Date) { self.base = base }

    var now: Date { base.addingTimeInterval(elapsed) }
    var clock: String { fmt(now, "HH:mm:ss") }
    func f(_ format: String) -> String { fmt(now, format) }

    mutating func push(_ op: Op, _ w: Double) { acts.append(Act(op, w)); elapsed += w }
    mutating func add(_ s: String = "", _ w: Double = 0.02) { push(.add(ansi(s)), w) }
    mutating func out(_ ss: [String], gap: ClosedRange<Double> = 0.004...0.03) {
        for s in ss { add(s, rd(gap)) }
    }
    mutating func wait(_ t: Double) { push(.nop, t) }
    mutating func title(_ t: String) { push(.title(t), 0) }
    mutating func clear() { push(.clear, 0.05) }
    mutating func pop() { push(.pop, 0.05) }
    mutating func replace(_ s: String, _ w: Double) { push(.replace(ansi(s)), w) }
    mutating func ctrlC() { push(.key("^"), 0.04); push(.key("C"), 0.25) }
    mutating func hiddenType(_ n: Int) {
        for _ in 0..<n { wait(rd(0.05...0.12)) }
        wait(0.3)
    }

    /// Prints a prompt (possibly multi-line) and waits like a human thinking.
    mutating func prompt(_ lines: [String], think: ClosedRange<Double> = 0.6...3.0) {
        for (i, l) in lines.enumerated() { add(l, i == lines.count - 1 ? rd(think) : 0) }
    }

    /// Types text the way a human does: uneven rhythm, the odd typo, pastes for long input.
    mutating func type(_ s: String, typos: Bool = true) {
        let chars = Array(s)
        let paste = chars.count > 46
        for (i, ch) in chars.enumerated() {
            if typos, !paste, i > 1, chars.count > 5, ch.isLetter, chance(0.02) {
                push(.key("qwertyuiopasdfghjklzxcvbnm".randomElement()!), rd(0.08...0.18))
                push(.back, rd(0.15...0.35))
            }
            let w = paste ? rd(0.002...0.012) : (chance(0.07) ? rd(0.18...0.45) : rd(0.04...0.13))
            push(.key(ch), w)
        }
    }

    mutating func cmd(_ s: String) {
        type(s)
        wait(rd(0.15...0.5))
    }

    /// In-place animation: first frame adds a line, following frames rewrite it.
    mutating func anim(_ secs: Double, step: Double = 0.1, _ make: (Int, Double) -> String) {
        let n = max(1, Int(secs / step))
        for i in 0..<n {
            let s = make(i, Double(i) * step)
            push(i == 0 ? .add(ansi(s)) : .replace(ansi(s)), step)
        }
    }
}

// MARK: - Scenario base

class ScenarioBase {
    var cols = 80
    var proj = pick(Pool.projects)
    var projLocked = false
    func next(at: Date) -> [Act] { [] }
}

// MARK: - Data pools

enum Pool {
    static let projects = ["api-gateway", "dashboard", "billing-service", "mobile-app", "infra", "landing-page",
                           "auth-service", "data-pipeline", "orders-api", "design-system", "analytics", "notifier",
                           "checkout", "search-indexer", "ml-platform", "edge-proxy"]
    static let files = ["src/routes/users.ts", "src/routes/orders.ts", "src/lib/db.ts", "src/middleware/auth.ts",
                        "src/services/billing.service.ts", "src/components/Sidebar.tsx", "src/hooks/useSession.ts",
                        "src/pages/Dashboard.tsx", "src/utils/format.ts", "src/config/env.ts", "src/lib/cache.ts",
                        "src/components/DataTable.tsx", "test/orders.test.ts", "src/jobs/emailQueue.ts",
                        "docs/ARCHITECTURE.md", "package.json", "src/styles/theme.css", "src/lib/logger.ts"]
    static let commits = ["fix: handle null session in auth middleware", "feat: add pagination to orders endpoint",
                          "refactor: extract billing service", "chore: bump dependencies",
                          "fix(ui): sidebar overflow on small screens", "test: cover refund edge cases",
                          "perf: memoize expensive selector", "docs: update README setup steps",
                          "feat: retry failed webhooks with backoff", "fix: race condition in cache invalidation",
                          "chore: remove dead feature flags", "feat(auth): refresh tokens on 401"]
    static let features = ["feat/auth-refresh", "fix/null-session", "chore/deps", "feat/billing-v2",
                           "fix/sidebar-overflow", "feat/webhooks", "refactor/db-layer", "fix/flaky-tests"]
    static let hosts = ["mbp", "MacBook-Pro", "devbox", "studio"]
    static let words = ["Thinking", "Pondering", "Cogitating", "Noodling", "Percolating", "Churning", "Spelunking",
                        "Reticulating", "Moseying", "Ruminating", "Brewing", "Tinkering"]
}

// MARK: - Shell prompt

enum PStyle { case zsh, bash, starship }

final class Shell {
    var user = NSUserName()
    var host = pick(Pool.hosts)
    let proj: String
    var branch = pick(["main", "main", "master", "develop"])
    var dirty = false
    var sub: String? = nil
    var venv: String? = nil
    var style: PStyle
    var home = "~/Documents/GitHub"

    init(_ style: PStyle, proj: String) {
        self.style = style
        self.proj = proj
    }

    var dir: String { sub ?? proj }

    func lines() -> [String] {
        switch style {
        case .zsh:
            let g = "\(bblu("git:("))\(bred(branch))\(bblu(")"))"
            let d = dirty ? " \(yel("✗"))" : ""
            return ["\(bgrn("➜"))  \(bcyn(dir)) \(g)\(d) "]
        case .bash:
            var p = "\(home)/\(proj)"
            if let s = sub { p += "/\(s)" }
            let v = venv.map { "(\($0)) " } ?? ""
            return ["\(v)\(bgrn("\(user)@\(host)")):\(bblu(p))$ "]
        case .starship:
            let b = "on \(bmag("⎇ \(branch)"))"
            let d = dirty ? " \(bred("[!]"))" : ""
            return ["", "\(bcyn(dir)) \(b)\(d)", "\(bgrn("❯")) "]
        }
    }
}
