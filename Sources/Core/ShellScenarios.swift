import Foundation

/// Everyday zsh session: git, ls, grep, tests, installs...
class ShellScenario: ScenarioBase {
    lazy var sh = Shell(pick([.zsh, .zsh, .zsh, .starship]), proj: proj)

    override func next(at: Date) -> [Act] {
        var b = B(at)
        for _ in 0..<ri(2...4) { story(&b) }
        return b.acts
    }

    private func begin(_ b: inout B, _ c: String) {
        b.prompt(sh.lines())
        b.title("-zsh")
        b.cmd(c)
    }

    func story(_ b: inout B) {
        switch ri(0...13) {
        case 0, 1: gitStatus(&b)
        case 2: edit(&b)
        case 3: commit(&b)
        case 4: push(&b)
        case 5: log(&b)
        case 6: diffStat(&b)
        case 7: ls(&b)
        case 8, 9: vitest(&b)
        case 10: grep(&b)
        case 11: pnpmInstall(&b)
        case 12: curlJSON(&b)
        default: navigate(&b)
        }
    }

    private func gitStatus(_ b: inout B) {
        begin(&b, "git status")
        var o = ["On branch \(sh.branch)", "Your branch is up to date with 'origin/\(sh.branch)'.", ""]
        if sh.dirty {
            o += ["Changes not staged for commit:",
                  "  (use \"git add <file>...\" to update what will be committed)",
                  "  (use \"git restore <file>...\" to discard changes in working directory)"]
            o += Pool.files.shuffled().prefix(ri(1...4)).map { "\t\(red("modified:   \($0)"))" }
            o += ["", "no changes added to commit (use \"git add\" and/or \"git commit -a\")"]
        } else {
            o += ["nothing to commit, working tree clean"]
        }
        b.out(o)
    }

    private func edit(_ b: inout B) {
        begin(&b, pick(["sed -i '' 's/localhost/127.0.0.1/g' .env.local", "echo \"LOG_LEVEL=debug\" >> .env.local",
                        "touch src/lib/featureFlags.ts", "npx prettier --write src"]))
        b.wait(0.3)
        sh.dirty = true
    }

    private func commit(_ b: inout B) {
        if !sh.dirty { edit(&b) }
        let msg = pick(Pool.commits)
        begin(&b, "git add -A && git commit -m \"\(msg)\"")
        b.wait(0.5)
        b.add("[\(sh.branch) \(hex(7))] \(msg)")
        b.add(" \(ri(1...9)) files changed, \(ri(5...120)) insertions(+), \(ri(0...40)) deletions(-)")
        sh.dirty = false
    }

    private func push(_ b: inout B) {
        begin(&b, "git push")
        let n = ri(6...24)
        b.wait(0.4)
        b.out(["Enumerating objects: \(n + 5), done.", "Counting objects: 100% (\(n + 5)/\(n + 5)), done.",
               "Delta compression using up to 10 threads", "Compressing objects: 100% (\(n / 2)/\(n / 2)), done."], gap: 0.05...0.2)
        b.add("Writing objects: 100% (\(n)/\(n)), \(ri(1...9)).\(ri(10...99)) KiB | \(ri(1...9)).\(ri(10...99)) MiB/s, done.", 0.2)
        b.out(["Total \(n) (delta \(n / 2)), reused 0 (delta 0), pack-reused 0",
               "remote: Resolving deltas: 100% (\(n / 2)/\(n / 2)), completed with \(ri(2...6)) local objects.",
               "To github.com:acme/\(sh.proj).git",
               "   \(hex(7))..\(hex(7))  \(sh.branch) -> \(sh.branch)"], gap: 0.05...0.25)
    }

    private func log(_ b: inout B) {
        begin(&b, "git log --oneline -\(ri(6...12))")
        var rows: [String] = []
        for i in 0..<ri(6...12) {
            let deco = i == 0 ? " \(byel("("))\(bcyn("HEAD -> "))\(bgrn(sh.branch))\(byel(", "))\(bred("origin/\(sh.branch)"))\(byel(")"))" : ""
            rows.append("\(yel(hex(7)))\(deco) \(pick(Pool.commits))")
        }
        b.out(rows, gap: 0.01...0.05)
    }

    private func diffStat(_ b: inout B) {
        begin(&b, "git diff --stat")
        let fs = Pool.files.shuffled().prefix(ri(2...5))
        var ins = 0, del = 0
        var rows: [String] = []
        for f in fs {
            let a = ri(1...30), d = ri(0...9)
            ins += a; del += d
            rows.append(" \(pad(f, 36)) | \(rjust("\(a + d)", 3)) \(grn(String(repeating: "+", count: min(a, 20))))\(red(String(repeating: "-", count: min(d, 8))))")
        }
        rows.append(" \(fs.count) files changed, \(ins) insertions(+), \(del) deletions(-)")
        b.out(rows, gap: 0.01...0.04)
    }

    private func ls(_ b: inout B) {
        begin(&b, pick(["ls -la", "ls -lah", "ll"]))
        let d = "\(user())  staff"
        var rows = ["total \(ri(40...200))"]
        let names: [(String, Bool)] = [(".git", true), ("node_modules", true), ("src", true), ("test", true), ("scripts", true),
                                        ("package.json", false), ("pnpm-lock.yaml", false), ("tsconfig.json", false),
                                        ("README.md", false), (".env.local", false), ("vite.config.ts", false)]
        for (n, isDir) in names.shuffled().prefix(ri(6...9)) {
            let perm = isDir ? "drwxr-xr-x" : "-rw-r--r--"
            let size = isDir ? "\(ri(3...30) * 32)" : "\(ri(300...90000))"
            rows.append("\(perm)  \(ri(1...12)) \(d) \(rjust(size, 7)) \(pick(["Dec  8 21:14", "Dec  9 09:41", "Nov 30 17:02", "Dec  2 11:26"])) \(isDir ? bblu(n) : n)")
        }
        b.out(rows, gap: 0.005...0.02)
    }

    private func user() -> String { sh.user }

    private func vitest(_ b: inout B) {
        begin(&b, pick(["pnpm test", "pnpm vitest run", "npm test"]))
        b.title("node")
        b.wait(rd(0.6...1.3))
        let ok = chance(0.7)
        let tests = ["src/lib/format.test.ts", "src/lib/cache.test.ts", "src/middleware/auth.test.ts",
                     "test/orders.test.ts", "src/hooks/useSession.test.ts"].shuffled()
        b.add("")
        b.add(" \(sgr("46;30", " RUN ")) \(blu("v2.0.5")) \(gry("/Users/\(sh.user)/Documents/GitHub/\(sh.proj)"))")
        b.add("")
        var failed = false
        var total = 0
        for (i, t) in tests.enumerated() {
            let n = ri(4...14)
            total += n
            if !ok && i == 3 {
                failed = true
                b.add(" \(red("❯")) \(t) \(gry("(\(n) tests | \(red("1 failed")))")) \(ri(40...120))ms", rd(0.1...0.4))
                b.add("   \(red("×")) orders > refunds partially captured payment", 0.05)
            } else {
                b.add(" \(grn("✓")) \(t) \(gry("(\(n) tests)")) \(yel("\(ri(2...90))ms"))", rd(0.1...0.5))
            }
        }
        if failed {
            b.add("")
            b.add("\(bgRed(" FAIL ")) test/orders.test.ts > orders > refunds partially captured payment")
            b.add(red("AssertionError: expected 'pending' to be 'refunded' // Object.is equality"))
            b.add("")
            b.add(grn("- Expected"))
            b.add(red("+ Received"))
            b.add("")
            b.add(grn("- refunded"))
            b.add(red("+ pending"))
            b.add("")
            b.add(" \(gry("❯")) test/orders.test.ts:\(ri(40...120)):\(ri(20...40))")
            sh.dirty = true
        }
        b.add("")
        b.add(" \(bld("Test Files"))  \(failed ? "\(bred("1 failed")) | " : "")\(bgrn("\(tests.count - (failed ? 1 : 0)) passed")) \(gry("(\(tests.count))"))")
        b.add("      \(bld("Tests"))  \(failed ? "\(bred("1 failed")) | " : "")\(bgrn("\(total - (failed ? 1 : 0)) passed")) \(gry("(\(total))"))")
        b.add("   \(bld("Duration"))  \(ri(1...4)).\(ri(10...99))s")
    }

    private func grep(_ b: inout B) {
        begin(&b, pick(["rg TODO src", "grep -rn \"console.log\" src | head", "rg -n \"useEffect\" src/components"]))
        var rows: [String] = []
        for f in Pool.files.filter({ $0.hasPrefix("src") }).shuffled().prefix(ri(2...4)) {
            rows.append(mag(f))
            for _ in 0..<ri(1...3) {
                rows.append("\(grn("\(ri(8...240))")):  \(pick(["// TODO: handle retries", "// TODO(\(sh.user)): cleanup after migration", "console.log('debug', payload)", "useEffect(() => {"]))")
            }
            rows.append("")
        }
        b.out(rows, gap: 0.01...0.05)
    }

    private func pnpmInstall(_ b: inout B) {
        begin(&b, pick(["pnpm install", "pnpm i"]))
        b.title("node")
        b.wait(0.5)
        b.out(["Scope: all 5 workspace projects", "Lockfile is up to date, resolution step is skipped", "Progress: resolved 1, reused 0, downloaded 0, added 0"], gap: 0.1...0.3)
        let total = ri(180...640)
        b.anim(rd(2.5...5), step: 0.15) { i, t in
            let n = min(total, Int(Double(total) * min(1, t / 3.5)))
            return "Progress: resolved \(total), reused \(n), downloaded \(n / 9), added \(n)"
        }
        b.replace("Progress: resolved \(total), reused \(total), downloaded \(total / 9), added \(total), done", 0.2)
        b.add("")
        b.add("dependencies:")
        for p in ["react 18.3.1", "zod 3.23.8", "@tanstack/react-query 5.51.1", "hono 4.5.2"].shuffled().prefix(3) {
            b.add("\(grn("+")) \(p)", 0.05)
        }
        b.add("")
        b.add("Done in \(ri(2...9)).\(ri(1...9))s using pnpm v10.33.0")
    }

    private func curlJSON(_ b: inout B) {
        begin(&b, "curl -s localhost:3000/api/health | jq")
        b.wait(0.4)
        b.out(["{", "  \(blu("\"status\"")): \(grn("\"ok\"")),", "  \(blu("\"uptime\"")): \(ri(40...90000)),",
               "  \(blu("\"version\"")): \(grn("\"1.\(ri(2...9)).\(ri(0...9))\"")),", "  \(blu("\"db\"")): {",
               "    \(blu("\"connected\"")): \(yel("true")),", "    \(blu("\"latencyMs\"")): \(ri(1...12))", "  }", "}"], gap: 0.01...0.04)
    }

    private func navigate(_ b: inout B) {
        if sh.sub != nil {
            begin(&b, "cd ..")
            sh.sub = nil
        } else {
            let s = pick(["src", "server", "client", "scripts", "docs"])
            begin(&b, "cd \(s)")
            sh.sub = s
        }
        b.wait(0.2)
        if chance(0.25) {
            begin(&b, "clear")
            b.clear()
        }
        if chance(0.2) {
            let nb = pick(Pool.features)
            begin(&b, "git checkout -b \(nb)")
            b.add("Switched to a new branch '\(nb)'")
            sh.branch = nb
        }
    }
}

/// A terminal nobody is touching: a screenful of shell history, then a prompt and a blinking cursor, forever.
final class IdleScenario: ShellScenario {
    override func next(at: Date) -> [Act] {
        var b = B(at)
        for _ in 0..<ri(5...7) { story(&b) }
        b.title("-zsh")
        b.prompt(sh.lines(), think: 0...0)
        let history = b.acts.map { Act($0.op, 0) }
        return history + [Act(.nop, 86_400)]
    }
}

/// `pnpm dev` with interleaved server / client logs, HMR updates and the odd stack trace.
final class NodeScenario: ScenarioBase {
    lazy var sh = Shell(.zsh, proj: proj)
    var reqN = ri(40...300)
    let pid = ri(10000...90000)
    let host = "\(pick(["MacBook-Pro", "mbp", "devbox"])).local"

    private let server = mag("server dev:")
    private let client = cyn("client dev:")

    private func pino(_ b: B, _ level: Int, _ extra: String, _ msg: String) -> String {
        let ms = Int(b.now.timeIntervalSince1970 * 1000)
        return "\(server) {\"level\":\(level),\"time\":\(ms),\"pid\":\(pid),\"hostname\":\"\(host)\"\(extra),\"msg\":\"\(msg)\"}"
    }

    private func request(_ b: inout B) {
        reqN += 1
        let id = "req-" + String(reqN, radix: 36)
        let url = pick(["/api/health", "/api/users/me", "/api/orders?page=\(ri(1...5))", "/api/notifications", "/api/session", "/api/projects/\(ri(100...900))"])
        let port = ri(50000...65000)
        let reqObj = "\"reqId\":\"\(id)\",\"req\":{\"method\":\"GET\",\"url\":\"\(url)\",\"host\":\"127.0.0.1:3000\",\"remoteAddress\":\"127.0.0.1\",\"remotePort\":\(port)}"
        b.add(pino(b, 30, "," + reqObj, "incoming request"), rd(0.02...0.15))
        let code = chance(0.9) ? 200 : pick([304, 401, 404])
        let resObj = "\"reqId\":\"\(id)\",\"res\":{\"statusCode\":\(code)},\"responseTime\":\(Double(ri(2...180)) / 7.3)"
        b.add(pino(b, 30, "," + resObj, "request completed"), rd(0.3...2.8))
    }

    private func hmr(_ b: inout B) {
        let f = pick(["/src/index.css", "/src/pages/HomePage.jsx", "/src/components/Header.jsx", "/src/App.tsx", "/src/hooks/useAuth.ts"])
        let g = chance(0.4) ? ", " + pick(["/src/pages/Settings.jsx", "/src/index.css"]) : ""
        b.add("\(client) \(b.clock) \(cyn("[vite]")) \(grn("(client) hmr update")) \(gry(f + g))", rd(0.5...3.5))
    }

    private func error(_ b: inout B) {
        b.add(pino(b, 50, ",\"err\":{\"type\":\"Error\",\"message\":\"connect ECONNREFUSED 127.0.0.1:5432\",\"code\":\"ECONNREFUSED\"}", "database connection failed, retrying"), 0.05)
        for l in ["    at TCPConnectWrap.afterConnect [as oncomplete] (node:net:1555:16)",
                  "    at Pool.connect (/app/node_modules/pg-pool/index.js:45:11)"] {
            b.add(red(l), 0.03)
        }
        b.wait(rd(1...2.5))
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        b.prompt(sh.lines())
        b.title("-zsh")
        b.cmd(pick(["pnpm -r --parallel dev", "pnpm dev", "pnpm -r dev"]))
        b.title("node")
        b.wait(0.6)
        b.out(["Scope: 2 of 3 workspace projects",
               "\(server) > @\(proj)/server@1.4.2 dev /Users/\(sh.user)/Documents/GitHub/\(proj)/server",
               "\(server) > node --watch src/index.js",
               "\(client) > @\(proj)/client@2.0.0 dev /Users/\(sh.user)/Documents/GitHub/\(proj)/client",
               "\(client) > vite --host 127.0.0.1"], gap: 0.03...0.15)
        b.wait(0.7)
        b.add("\(client)   \(bgrn("VITE v5.4.8")) ready in \(bld("\(ri(210...640)) ms"))", 0.05)
        b.add("\(client)   \(bgrn("➜"))  Local:   \(cyn("http://127.0.0.1:\(bld("5173"))/"))", 0.4)
        b.add(pino(b, 30, "", "Server listening at http://127.0.0.1:3000"), 1.0)

        for _ in 0..<ri(18...45) {
            let k = chance(0.3) ? 0 : ri(1...9)
            switch k {
            case 0: for _ in 0..<ri(3...7) { request(&b) }
            case 1, 2, 3: hmr(&b)
            case 4: error(&b)
            default: request(&b)
            }
        }
        if chance(0.7) {
            b.wait(rd(1...3))
            b.ctrlC()
            b.add("\(client) Failed", 0.05)
            b.add("\(client) /Users/\(sh.user)/Documents/GitHub/\(proj)/client:", 0.05)
            b.add("\(bgRed(" ERR_PNPM_RECURSIVE_RUN_FIRST_FAIL ")) \(red("@\(proj)/client@2.0.0 dev: `vite --host 127.0.0.1`"))", 0.05)
            b.add(red("Command failed with signal \"SIGINT\""), 0.6)
        }
        return b.acts
    }
}
