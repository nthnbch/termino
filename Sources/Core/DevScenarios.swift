import Foundation

/// Python: model training with tqdm bars, pytest runs, pip installs.
final class PythonScenario: ScenarioBase {
    lazy var sh: Shell = {
        let s = Shell(.bash, proj: proj)
        s.venv = ".venv"
        return s
    }()

    private func tqdm(_ b: inout B, _ label: String, total: Int, secs: Double, extra: @escaping (Double) -> String) {
        let w = max(10, min(30, cols - 62))
        let step = 0.2
        let n = max(2, Int(secs / step))
        for i in 0...n {
            let f = Double(i) / Double(n)
            let done = Int(Double(total) * f)
            let el = Int(secs * f), left = Int(secs * (1 - f))
            let s = "\(label): \(rjust("\(Int(f * 100))", 3))%|\(bar(f, w, full: "█", empty: " "))| \(done)/\(total) [\(String(format: "%02d:%02d", el / 60, el % 60))<\(String(format: "%02d:%02d", left / 60, left % 60)), \(String(format: "%.1f", Double(total) / secs))it/s\(extra(f))]"
            if i == 0 { b.add(s, step) } else { b.replace(s, step) }
        }
    }

    private func train(_ b: inout B) {
        b.prompt(sh.lines()); b.title("bash")
        let epochs = ri(4...8)
        b.cmd("python train.py --config configs/\(pick(["resnet18", "vit_small", "unet"])).yaml --epochs \(epochs)")
        b.title("python3.12")
        b.wait(0.8)
        b.out(["\(gry("[\(b.f("yyyy-MM-dd HH:mm:ss"))]")) \(grn("INFO"))  Loading dataset from ./data/cifar10",
               "\(gry("[\(b.f("yyyy-MM-dd HH:mm:ss"))]")) \(grn("INFO"))  train=50000 val=10000 classes=10",
               "\(gry("[\(b.f("yyyy-MM-dd HH:mm:ss"))]")) \(grn("INFO"))  device=mps  params=11.2M"], gap: 0.2...0.8)
        if chance(0.5) {
            b.add(yel("/usr/lib/python3.12/site-packages/torch/utils/data/dataloader.py:617: UserWarning: This DataLoader will create 8 worker processes"), 0.1)
            b.add(yel("  warnings.warn(_create_warning_msg("), 0.5)
        }
        var loss = rd(1.6...2.2), acc = rd(0.2...0.4)
        for e in 1...epochs {
            loss *= rd(0.62...0.85); acc = min(0.97, acc + rd(0.04...0.14))
            let l = loss, a = acc
            tqdm(&b, "Epoch \(e)/\(epochs)", total: 625, secs: rd(2.5...5)) { f in
                ", loss=\(String(format: "%.3f", l * (1.4 - 0.4 * f))), acc=\(String(format: "%.2f", a * f))"
            }
            b.add("\(gry("[\(b.f("yyyy-MM-dd HH:mm:ss"))]")) \(grn("INFO"))  val_loss=\(String(format: "%.4f", l * 1.08))  val_acc=\(bgrn(String(format: "%.4f", a * 0.97)))", 0.3)
        }
        b.add("\(gry("[\(b.f("yyyy-MM-dd HH:mm:ss"))]")) \(grn("INFO"))  saved checkpoints/best.pt (val_acc=\(String(format: "%.4f", acc * 0.97)))", 1.0)
    }

    private func pytest(_ b: inout B) {
        b.prompt(sh.lines()); b.title("bash")
        b.cmd(pick(["pytest -x -q", "pytest tests/ -q --maxfail=2", "python -m pytest -q"]))
        b.title("pytest")
        b.wait(0.9)
        let total = ri(40...120)
        let failAt = chance(0.35) ? ri(10...(total - 1)) : -1
        var s = ""
        for i in 0..<(failAt >= 0 ? failAt + 1 : total) {
            s += (i == failAt) ? red("F") : grn(".")
            if i % 6 == 0 || i == failAt { b.replace("\(s)", rd(0.05...0.4)) }
            if i == 0 { b.add(s, 0.3) }
        }
        b.add("")
        if failAt >= 0 {
            b.add(red("=================================== FAILURES ==================================="), 0.05)
            b.add(red("______________________ test_refund_partial_capture ______________________"), 0.05)
            b.add("")
            b.out(["    def test_refund_partial_capture(client, order):", "        resp = client.post(f\"/orders/{order.id}/refund\", json={\"amount\": 500})",
                   ">       assert resp.json()[\"status\"] == \"refunded\"", "\(red("E       AssertionError: assert 'pending' == 'refunded'")))",
                   "\(red("E         - refunded"))", "\(red("E         + pending"))", "", "tests/test_orders.py:\(ri(40...120)): AssertionError"])
            b.add("\(red("=========================== short test summary info ==========================="))", 0.05)
            b.add("\(red("FAILED")) tests/test_orders.py::test_refund_partial_capture - AssertionError: assert 'pending' == 'refunded'", 0.05)
            b.add(red("!!!!!!!!!!!!!!!!!!!!!!!!!! stopping after 1 failures !!!!!!!!!!!!!!!!!!!!!!!!!!!"), 0.05)
            b.add(red("1 failed, \(failAt) passed in \(ri(1...6)).\(ri(10...99))s"))
        } else {
            b.add(grn("\(total) passed in \(ri(1...8)).\(ri(10...99))s"))
        }
    }

    private func pip(_ b: inout B) {
        b.prompt(sh.lines()); b.title("bash")
        b.cmd("pip install -r requirements.txt")
        b.title("pip")
        b.wait(0.8)
        let pk = [("numpy", "2.1.0", 13.3), ("pandas", "2.2.2", 12.7), ("scikit-learn", "1.5.1", 13.4), ("torch", "2.4.0", 62.1), ("httpx", "0.27.0", 0.1)]
        for (n, v, mb) in pk.shuffled().prefix(3) {
            b.add("Collecting \(n)==\(v)", 0.2)
            b.add("  Downloading \(n)-\(v)-cp312-cp312-macosx_11_0_arm64.whl (\(mb) MB)", 0.15)
            let w = max(10, min(40, cols - 40))
            b.anim(rd(1...2.5), step: 0.12) { i, t in
                let f = min(1, t / 1.5)
                return "     \(mag(String(repeating: "━", count: Int(Double(w) * f))))\(gry(String(repeating: "━", count: w - Int(Double(w) * f)))) \(String(format: "%.1f", mb * f))/\(mb) MB \(cyn("\(ri(12...48)).\(ri(0...9)) MB/s")) eta \(grn("0:00:0\(max(0, 2 - Int(t))))"))"
            }
            b.add("  Installing collected packages: \(n)", 0.2)
        }
        b.add("Successfully installed \(pk.prefix(3).map { "\($0.0)-\($0.1)" }.joined(separator: " "))", 0.5)
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        switch ri(0...3) {
        case 0, 1: train(&b)
        case 2: pytest(&b)
        default: pip(&b)
        }
        return b.acts
    }
}

/// Rust: cargo build/test/run.
final class CargoScenario: ScenarioBase {
    lazy var sh = Shell(.starship, proj: proj)
    let crates = ["serde", "tokio", "hyper", "tracing", "regex", "clap", "bytes", "futures-util", "once_cell", "anyhow", "thiserror",
                  "axum", "tower", "sqlx", "uuid", "chrono", "rand", "mio", "socket2", "pin-project-lite", "http", "itoa", "memchr"]

    private func v(_ verb: String, _ rest: String, _ f: (String) -> String = { bgrn($0) }) -> String { "\(f(rjust(verb, 12))) \(rest)" }

    private func build(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd(pick(["cargo build --release", "cargo build", "cargo check"]))
        b.title("cargo")
        b.wait(0.7)
        b.add(v("Updating", "crates.io index"), 0.6)
        let list = crates.shuffled().prefix(ri(10...16))
        for c in list { b.add(v("Compiling", "\(c) v\(ri(0...2)).\(ri(1...40)).\(ri(0...9))"), rd(0.04...0.35)) }
        let total = list.count + 4
        b.anim(rd(3...6), step: 0.2) { i, t in
            let f = min(1, t / 4)
            let n = Int(Double(total) * f)
            let w = max(10, min(24, cols - 40))
            return "\(bcyn(rjust("Building", 12))) [\(bar(f, w, full: "=", empty: " "))] \(n)/\(total): \(pick(["tokio", "hyper", proj]))"
        }
        b.pop()
        if chance(0.5) {
            b.add(v("Compiling", proj, { byel($0) }) + " v0.\(ri(1...9)).\(ri(0...9)) (/Users/\(sh.user)/Documents/GitHub/\(proj))", 1.2)
            b.add("\(byel("warning")): unused variable: \(bld("`conn`"))", 0.05)
            b.add("  \(bblu("-->")) src/db/pool.rs:\(ri(20...140)):\(ri(5...20))", 0.03)
            b.add("   \(bblu("|"))", 0.02)
            b.add("\(bblu("\(ri(20...140)) |")) let conn = pool.acquire().await?;", 0.02)
            b.add("   \(bblu("|"))         \(byel("^^^^")) help: if this is intentional, prefix it with an underscore: \(byel("`_conn`"))", 0.4)
        }
        b.add(v("Finished", "`\(pick(["release [optimized]", "dev [unoptimized + debuginfo]"]))` target(s) in \(ri(8...64)).\(ri(0...9))s"), 0.5)
    }

    private func test(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd("cargo test")
        b.title("cargo")
        b.wait(0.8)
        b.add(v("Finished", "`test` profile [unoptimized + debuginfo] target(s) in 0.\(ri(20...90))s"), 0.1)
        b.add(v("Running", "unittests src/lib.rs (target/debug/deps/\(proj.replacingOccurrences(of: "-", with: "_"))-\(hex(16)))"), 0.4)
        let ts = ["config::tests::parses_defaults", "db::pool::tests::acquires_connection", "http::router::tests::routes_health", "auth::jwt::tests::rejects_expired",
                  "auth::jwt::tests::roundtrip", "queue::tests::retries_with_backoff", "util::tests::slugify_unicode", "cache::tests::evicts_lru"]
        b.add("")
        b.add("running \(ts.count) tests", 0.1)
        for t in ts.shuffled() { b.add("test \(t) ... \(grn("ok"))", rd(0.05...0.5)) }
        b.add("")
        b.add("test result: \(grn("ok")). \(ts.count) passed; 0 failed; 0 ignored; 0 measured; 0 filtered out; finished in 0.\(ri(10...99))s", 0.3)
    }

    private func run(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd("cargo run")
        b.title("cargo")
        b.wait(1.0)
        b.add(v("Finished", "`dev` profile [unoptimized + debuginfo] target(s) in 0.\(ri(20...90))s"), 0.1)
        b.add(v("Running", "`target/debug/\(proj)`"), 0.6)
        let mod = proj.replacingOccurrences(of: "-", with: "_")
        func line(_ b: B, _ lvl: String, _ msg: String) -> String { "\(gry(b.f("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")))  \(lvl) \(gry("\(mod):")) \(msg)" }
        b.add(line(b, grn("INFO"), "listening on 0.0.0.0:8080"), 0.6)
        for _ in 0..<ri(10...25) {
            let p = pick(["/health", "/v1/items", "/v1/items/\(ri(1...900))", "/metrics"])
            b.add(line(b, grn("INFO"), "\(gry("request{")) method=GET path=\(p)\(gry("}")) status=\(pick([200, 200, 200, 404])) latency=\(ri(1...40)).\(ri(0...9))ms"), rd(0.4...3))
            if chance(0.1) { b.add(line(b, yel("WARN"), "slow query: \(ri(200...900))ms (threshold 200ms)"), 0.3) }
        }
        b.ctrlC()
        b.add("")
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        switch ri(0...3) {
        case 0, 1: build(&b)
        case 2: test(&b)
        default: run(&b)
        }
        return b.acts
    }
}

/// Go: tests, linter, slog server.
final class GoScenario: ScenarioBase {
    lazy var sh = Shell(.zsh, proj: proj)
    let mod = "github.com/acme/orders"

    private func tests(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        let verbose = chance(0.6)
        b.cmd(verbose ? "go test -v ./internal/..." : "go test ./... -count=1")
        b.title("go")
        b.wait(1.0)
        let pk = ["store", "handlers", "billing", "queue", "auth"].shuffled()
        for p in pk.prefix(ri(3...5)) {
            if verbose {
                for t in ["TestCreate", "TestFind", "TestUpdate_Conflict", "TestList/paginated", "TestDelete"].shuffled().prefix(ri(2...4)) {
                    b.add("=== RUN   \(t)", rd(0.02...0.1))
                    b.add("--- \(grn("PASS")): \(t) (0.\(String(format: "%02d", ri(0...40)))s)", rd(0.02...0.3))
                }
                b.add("PASS", 0.05)
            }
            b.add("\(grn("ok"))  \t\(mod)/internal/\(p)\t0.\(ri(100...900))s", rd(0.2...1.2))
        }
        b.add("?   \t\(mod)/cmd/server\t[no test files]", 0.1)
    }

    private func lint(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd("golangci-lint run")
        b.title("golangci-lint")
        b.wait(rd(2...4))
        let issues = [("internal/store/orders.go", "Error return value of `rows.Close` is not checked (errcheck)"),
                      ("internal/handlers/users.go", "ineffectual assignment to err (ineffassign)"),
                      ("internal/queue/worker.go", "SA1019: ctx.Deadline is deprecated (staticcheck)"),
                      ("cmd/server/main.go", "G114: Use of net/http serve function that has no support for setting timeouts (gosec)")]
        for (f, m) in issues.shuffled().prefix(ri(1...3)) {
            b.add("\(bld("\(f):\(ri(20...200)):\(ri(2...30)):")) \(m)", 0.1)
            b.add("    \(gry("rows, err := db.Query(ctx, q)"))", 0.05)
            b.add("    \(grn("^"))", 0.3)
        }
    }

    private func server(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd("go run ./cmd/server")
        b.title("go")
        b.wait(1.5)
        func l(_ b: B, _ lvl: String, _ msg: String) -> String { "\(b.f("yyyy/MM/dd HH:mm:ss")) \(lvl) \(msg)" }
        b.add(l(b, grn("INFO"), "connected to postgres \(gry("host=localhost db=orders"))"), 0.2)
        b.add(l(b, grn("INFO"), "server listening \(gry("addr=:8080"))"), 0.8)
        for _ in 0..<ri(10...25) {
            let st = pick([200, 200, 201, 204, 404, 500])
            let lvl = st >= 500 ? red("ERROR") : (st >= 400 ? yel("WARN") : grn("INFO"))
            b.add(l(b, lvl, "request \(gry("method=\(pick(["GET", "POST", "PUT"])) path=/v1/orders status=\(st) dur=\(ri(1...120)).\(ri(0...9))ms"))"), rd(0.3...2.5))
        }
        b.ctrlC()
        b.add(l(b, yel("WARN"), "shutting down gracefully \(gry("timeout=10s"))"), 0.4)
        b.add(l(b, grn("INFO"), "bye"), 0.2)
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        switch ri(0...3) {
        case 0, 1: tests(&b)
        case 2: lint(&b)
        default: server(&b)
        }
        return b.acts
    }
}
