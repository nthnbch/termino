import Foundation

/// docker compose logs, kubectl.
final class DockerScenario: ScenarioBase {
    lazy var sh = Shell(.zsh, proj: proj)
    let ns = pick(["prod", "staging", "default"])

    private func compose(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd(pick(["docker compose up", "docker compose up --build"]))
        b.title("docker")
        b.wait(0.8)
        let p = proj.replacingOccurrences(of: "-", with: "_")
        let svcs = [("db", cyn), ("redis", red), ("api", grn), ("worker", mag)] as [(String, (String) -> String)]
        b.add(" \(grn("[+]")) Running 5/5", 0.2)
        b.add(" \(grn("✔")) Network \(p)_default     \(grn("Created"))      \(gry("0.1s"))", 0.2)
        for (s, _) in svcs { b.add(" \(grn("✔")) Container \(p)-\(s)-1  \(grn("Started"))      \(gry("\(Double(ri(2...20)) / 10)s"))", rd(0.2...0.6)) }
        b.add("Attaching to api-1, db-1, redis-1, worker-1", 0.5)
        func pre(_ i: Int) -> String { svcs[i].1(pad(svcs[i].0 + "-1", 9) + "|") }
        b.add("\(pre(0)) \(b.f("yyyy-MM-dd HH:mm:ss.SSS")) UTC [1] LOG:  database system is ready to accept connections", 0.2)
        b.add("\(pre(1)) 1:M \(b.f("dd MMM yyyy HH:mm:ss.SSS")) * Ready to accept connections tcp", 0.2)
        b.add("\(pre(2)) {\"level\":\"info\",\"ts\":\"\(b.f("HH:mm:ss"))\",\"msg\":\"listening\",\"port\":3000}", 0.5)
        for _ in 0..<ri(18...40) {
            switch ri(0...5) {
            case 0, 1, 2:
                b.add("\(pre(2)) {\"level\":\"info\",\"ts\":\"\(b.f("HH:mm:ss"))\",\"msg\":\"GET /api/items 200\",\"ms\":\(ri(2...90)),\"id\":\"\(hex(8))\"}", rd(0.2...2))
            case 3: b.add("\(pre(3)) [job] processed \(pick(["email:send", "report:build", "invoice:sync"])) id=\(hex(6)) in \(ri(20...900))ms", rd(0.5...3))
            case 4: b.add("\(pre(0)) \(b.f("yyyy-MM-dd HH:mm:ss.SSS")) UTC [\(ri(30...90))] LOG:  checkpoint starting: time", rd(0.5...3))
            default: b.add("\(pre(1)) 1:M \(b.f("dd MMM yyyy HH:mm:ss.SSS")) * \(ri(1...3)) changes in 60 seconds. Saving...", rd(0.5...3))
            }
        }
        b.wait(1)
        b.ctrlC()
        b.add(yel("Gracefully stopping... (press Ctrl+C again to force)"), 0.3)
        for (s, _) in svcs { b.add(" \(grn("✔")) Container \(p)-\(s)-1  \(grn("Stopped"))      \(gry("0.\(ri(1...9))s"))", 0.3) }
    }

    private func kubectl(_ b: inout B) {
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd("kubectl get pods -n \(ns)")
        b.title("kubectl")
        b.wait(0.8)
        b.add(pad("NAME", 34) + pad("READY", 8) + pad("STATUS", 18) + pad("RESTARTS", 10) + "AGE", 0.05)
        let names = ["api", "worker", "web", "scheduler", "ingress-nginx"]
        for n in names {
            let st = chance(0.12) ? red("CrashLoopBackOff") : "Running"
            let rs = st == "Running" ? "0" : "\(ri(3...12))"
            let pn = "\(n)-\(hex(9))-\(hex(5))"
            b.add(pad(pn, 34) + pad(st == "Running" ? "1/1" : "0/1", 8) + st + String(repeating: " ", count: 18 - (st == "Running" ? 7 : 16)) + pad(rs, 10) + "\(ri(2...29))d", 0.06)
        }
        b.title("-zsh")
        b.prompt(sh.lines())
        b.cmd("kubectl logs -f deploy/api -n \(ns) --tail=5")
        b.title("kubectl")
        b.wait(0.8)
        for _ in 0..<ri(12...30) {
            let m = pick(["GET /healthz 200", "POST /v1/orders 201", "GET /v1/orders/\(ri(100...999)) 200", "GET /v1/users/me 200"])
            b.add("\(gry(b.f("yyyy-MM-dd'T'HH:mm:ss'Z'"))) \(grn("INFO")) \(m) \(gry("\(ri(1...120))ms"))", rd(0.3...2.5))
            if chance(0.08) { b.add("\(gry(b.f("yyyy-MM-dd'T'HH:mm:ss'Z'"))) \(red("ERROR")) upstream timed out after 5000ms (payments)", 0.4) }
        }
        b.ctrlC()
        b.add("")
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        chance(0.6) ? compose(&b) : kubectl(&b)
        return b.acts
    }
}

/// Terraform plan / apply.
final class TerraformScenario: ScenarioBase {
    lazy var sh = Shell(.zsh, proj: proj)

    override func next(at: Date) -> [Act] {
        var b = B(at)
        b.prompt(sh.lines()); b.title("-zsh")
        b.cmd("terraform plan -out=tfplan")
        b.title("terraform")
        b.wait(0.8)
        b.add("aws_vpc.main: Refreshing state... \(gry("[id=vpc-\(hex(17))]"))", 0.3)
        b.add("aws_security_group.web: Refreshing state... \(gry("[id=sg-\(hex(17))]"))", 0.8)
        b.add("")
        b.add("Terraform used the selected providers to generate the following execution plan.", 0.05)
        b.add("Resource actions are indicated with the following symbols:", 0.05)
        b.add("  \(grn("+")) create", 0.05)
        b.add("  \(yel("~")) update in-place", 0.2)
        b.add("")
        b.add("Terraform will perform the following actions:", 0.2)
        b.add("")
        let res = [("aws_instance", "web"), ("aws_s3_bucket", "assets"), ("aws_lb_target_group", "api")]
        for (t, n) in res {
            b.add("  \(bld("# \(t).\(n) will be created"))", 0.05)
            b.add("  \(grn("+")) resource \"\(t)\" \"\(n)\" {", 0.03)
            for l in ["ami                          = \"ami-\(hex(17))\"", "arn                          = (known after apply)",
                      "id                           = (known after apply)", "instance_type                = \"t3.medium\"",
                      "tags                         = { \"Name\" = \"\(proj)-\(n)\" }"] {
                b.add("      \(grn("+")) \(l)", 0.02)
            }
            b.add("    }", 0.05)
            b.add("")
        }
        b.add("\(bld("Plan:")) 3 to add, 0 to change, 0 to destroy.", 1.5)
        b.add("")
        b.prompt(sh.lines())
        b.cmd("terraform apply tfplan")
        b.wait(0.8)
        for (t, n) in res {
            b.add("\(t).\(n): Creating...", 0.4)
            let secs = Double(ri(2...5))
            b.anim(secs, step: 0.5) { i, t2 in "\(t).\(n): Still creating... [\(Int(t2 * 10))s elapsed]" }
            b.replace("\(bgrn("\(t).\(n): Creation complete after \(ri(10...40))s")) \(gry("[id=\(hex(10))]"))", 0.4)
        }
        b.add("")
        b.add(bgrn("Apply complete! Resources: 3 added, 0 changed, 0 destroyed."), 1)
        return b.acts
    }
}

/// SSH into a server: tail logs, systemctl, df, free, sudo.
final class OpsScenario: ScenarioBase {
    let host = "\(pick(["prod-web", "api", "edge", "db"]))-\(String(format: "%02d", ri(1...9)))"
    lazy var local = Shell(.zsh, proj: proj)
    lazy var remote: Shell = {
        let s = Shell(.bash, proj: proj)
        s.user = "deploy"; s.host = host; s.home = "~"
        return s
    }()
    var firstTime = true

    private func access(_ b: inout B) {
        let ip = "\(ri(2...220)).\(ri(1...250)).\(ri(1...250)).\(ri(1...250))"
        let ua = pick(["Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", "curl/8.4.0", "Googlebot/2.1", "python-requests/2.32.3"])
        let st = pick([200, 200, 200, 200, 301, 304, 404, 499, 502])
        let c = st >= 500 ? red("\(st)") : (st >= 400 ? yel("\(st)") : grn("\(st)"))
        b.add("\(ip) - - [\(b.f("dd/MMM/yyyy:HH:mm:ss +0100"))] \"\(pick(["GET", "GET", "POST"])) \(pick(["/", "/api/v1/orders", "/static/app.\(hex(6)).js", "/login", "/api/v1/health", "/favicon.ico"])) HTTP/1.1\" \(c) \(ri(120...48000)) \"-\" \"\(ua)\"", rd(0.1...1.4))
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        if firstTime {
            firstTime = false
            b.prompt(local.lines()); b.title("-zsh")
            b.cmd("ssh deploy@\(host)")
            b.title("ssh")
            b.wait(1.2)
            b.out(["Welcome to Ubuntu 24.04.1 LTS (GNU/Linux 6.8.0-45-generic x86_64)", "",
                   " * Documentation:  https://help.ubuntu.com", " * Management:     https://landscape.canonical.com", "",
                   "  System load:  0.\(ri(10...90))               Processes:             \(ri(110...220))",
                   "  Usage of /:   \(ri(30...70)).\(ri(0...9))% of 98.12GB   Users logged in:       1",
                   "  Memory usage: \(ri(20...70))%                IPv4 address for eth0: 10.0.\(ri(1...9)).\(ri(10...99))", "",
                   "Last login: \(b.f("EEE MMM d HH:mm:ss yyyy")) from 10.0.0.\(ri(2...99))"], gap: 0.02...0.08)
        }
        for _ in 0..<ri(2...3) {
            b.prompt(remote.lines())
            b.title("ssh")
            switch ri(0...5) {
            case 0, 1:
                b.cmd("tail -f /var/log/nginx/access.log")
                for _ in 0..<ri(15...35) { access(&b) }
                b.ctrlC()
                b.add("")
            case 2:
                b.cmd("systemctl status \(pick(["nginx", "api", "postgresql"]))")
                b.out(["\(bgrn("●")) nginx.service - A high performance web server and a reverse proxy server",
                       "     Loaded: loaded (/usr/lib/systemd/system/nginx.service; enabled; preset: enabled)",
                       "     Active: \(bgrn("active (running)")) since Mon \(b.f("yyyy-MM-dd")) 08:12:41 UTC; \(ri(1...20)) days ago",
                       "       Docs: man:nginx(8)", "   Main PID: \(ri(800...9000)) (nginx)", "      Tasks: \(ri(3...9)) (limit: 4557)",
                       "     Memory: \(ri(8...90)).\(ri(0...9))M", "        CPU: \(ri(1...20))min \(ri(1...59)).\(ri(100...999))s",
                       "     CGroup: /system.slice/nginx.service", "             ├─\(ri(800...9000)) \"nginx: master process /usr/sbin/nginx\"",
                       "             └─\(ri(800...9000)) \"nginx: worker process\""], gap: 0.01...0.06)
            case 3:
                b.cmd("df -h")
                b.out(["Filesystem      Size  Used Avail Use% Mounted on", "tmpfs           794M  1.2M  793M   1% /run",
                       "/dev/sda1        98G   \(ri(20...60))G   \(ri(30...70))G  \(ri(30...70))% /", "tmpfs           3.9G     0  3.9G   0% /dev/shm",
                       "/dev/sdb1       200G  \(ri(40...150))G   \(ri(40...150))G  \(ri(30...80))% /var/lib/docker"], gap: 0.01...0.05)
            case 4:
                b.cmd("free -h")
                b.out(["               total        used        free      shared  buff/cache   available",
                       "Mem:           7.8Gi       \(ri(1...5)).\(ri(0...9))Gi       \(ri(1...3)).\(ri(0...9))Gi       \(ri(10...90))Mi       \(ri(1...3)).\(ri(0...9))Gi       \(ri(2...5)).\(ri(0...9))Gi",
                       "Swap:          2.0Gi          0B       2.0Gi"], gap: 0.02...0.08)
            default:
                b.cmd("sudo systemctl restart \(pick(["nginx", "api"]))")
                b.add("[sudo] password for deploy: ", 0.3)
                b.hiddenType(ri(9...14))
                b.wait(1.0)
            }
        }
        if chance(0.25) {
            b.prompt(remote.lines())
            b.cmd("exit")
            b.add("logout", 0.1)
            b.add("Connection to \(host) closed.", 0.5)
            b.title("-zsh")
            firstTime = true
        }
        return b.acts
    }
}
