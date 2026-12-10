import Foundation

/// User-made scenarios loaded from ~/.termino/scenarios/*.txt (see docs/SCENARIOS.md).
final class CustomScenario: ScenarioBase {
    enum Item {
        case cmd(String), out(String), wait(Double), gap(ClosedRange<Double>), proc(String), clear
    }

    private var items: [Item] = []
    private var style: PStyle = .zsh
    private var branch: String?
    private var hasCmd = false
    private lazy var sh: Shell = {
        let s = Shell(style, proj: proj)
        if let b = branch { s.branch = b }
        return s
    }()

    static var folder: String {
        ProcessInfo.processInfo.environment["TERMINO_SCENARIOS"] ?? NSHomeDirectoryForUser(NSUserName())! + "/.termino/scenarios"
    }

    static let example = """
    # project: shop-api
    # shell: zsh
    # branch: main
    # Lines starting with "$ " are typed at a prompt. Everything else is output.
    # \\e[32m...\\e[0m = colors. {time} {uuid} {hex8} {n} {pid} {ms} are replaced on every run.
    $ docker compose up -d
    @gap 0.1 0.4
    [+] Running 3/3
     \\e[32m✔\\e[0m Container shop-db-1     \\e[32mStarted\\e[0m
     \\e[32m✔\\e[0m Container shop-redis-1  \\e[32mStarted\\e[0m
     \\e[32m✔\\e[0m Container shop-api-1    \\e[32mStarted\\e[0m
    @wait 2
    $ curl -s localhost:8080/health
    {"status":"ok","time":"{time}","pid":{pid}}
    @wait 3
    $ docker compose logs -f api
    @gap 0.4 2.5
    api-1  | {time} INFO  GET /v1/items 200 {ms}ms
    api-1  | {time} INFO  GET /v1/items/{n} 200 {ms}ms
    api-1  | {time} WARN  slow query ({ms}ms)
    api-1  | {time} INFO  POST /v1/orders 201 {ms}ms
    api-1  | {time} INFO  GET /healthz 200 2ms
    @wait 3
    """

    init?(url: URL) {
        super.init()
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        proj = url.deletingPathExtension().lastPathComponent
        var inHeader = true
        for raw in text.components(separatedBy: .newlines) {
            if inHeader, raw.hasPrefix("#") {
                let kv = raw.dropFirst().split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
                if kv.count == 2 {
                    switch kv[0].lowercased() {
                    case "project": proj = kv[1]
                    case "shell": style = ["bash": .bash, "starship": .starship][kv[1].lowercased()] ?? .zsh
                    case "branch": branch = kv[1]
                    default: break
                    }
                }
                continue
            }
            if raw.hasPrefix("$ ") {
                inHeader = false; hasCmd = true
                items.append(.cmd(String(raw.dropFirst(2))))
            } else if raw.hasPrefix("@") {
                inHeader = false
                let p = raw.dropFirst().split(separator: " ").map(String.init)
                switch (p.first ?? "", p.dropFirst().compactMap { Double($0) }) {
                case ("wait", let n) where n.count == 1: items.append(.wait(n[0]))
                case ("gap", let n) where n.count == 2 && n[0] <= n[1]: items.append(.gap(n[0]...n[1]))
                case ("proc", _): if p.count > 1 { items.append(.proc(p[1])) }
                case ("clear", _): items.append(.clear)
                default: break
                }
            } else {
                if inHeader && raw.trimmingCharacters(in: .whitespaces).isEmpty { continue }
                inHeader = false
                items.append(.out(raw.replacingOccurrences(of: "\\e", with: "\u{1B}")
                                    .replacingOccurrences(of: "\\033", with: "\u{1B}")
                                    .replacingOccurrences(of: "\\x1b", with: "\u{1B}")))
            }
        }
        if items.isEmpty { return nil }
        projLocked = true
    }

    private func fill(_ s: String, _ b: B) -> String {
        guard s.contains("{") else { return s }
        var r = s
        let map: [(String, () -> String)] = [("{time}", { b.clock }), ("{date}", { b.f("yyyy-MM-dd") }),
                                             ("{iso}", { b.f("yyyy-MM-dd'T'HH:mm:ss'Z'") }), ("{uuid}", { uuid() }),
                                             ("{hex8}", { hex(8) }), ("{n}", { "\(ri(1...999))" }),
                                             ("{pid}", { "\(ri(1000...99999))" }), ("{ms}", { "\(ri(1...250))" })]
        for (k, v) in map {
            while let range = r.range(of: k) { r.replaceSubrange(range, with: v()) }
        }
        return r
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        var gap = hasCmd ? 0.02...0.12 : 0.1...0.8
        for it in items {
            switch it {
            case .cmd(let c):
                b.prompt(sh.lines())
                b.title("-zsh")
                b.cmd(fill(c, b))
                b.title(String(c.split(separator: " ").first ?? "-zsh"))
            case .out(let s): b.add(fill(s, b), rd(gap))
            case .wait(let t): b.wait(t)
            case .gap(let g): gap = g
            case .proc(let p): b.title(p)
            case .clear: b.clear()
            }
        }
        if hasCmd {
            b.title("-zsh")
            b.prompt(sh.lines(), think: 3...8)
        }
        b.wait(rd(2...6))
        return b.acts
    }

    /// One factory per valid file in the scenarios folder.
    static func loadAll() -> [() -> ScenarioBase] {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: folder) else { return [] }
        let urls = names.sorted().filter { ["txt", "termino", "log"].contains(($0 as NSString).pathExtension.lowercased()) }
            .prefix(30).map { URL(fileURLWithPath: folder + "/" + $0) }
        return urls.compactMap { u in
            let size = (try? fm.attributesOfItem(atPath: u.path)[.size] as? Int) ?? 0
            guard size > 0, size < 400_000, CustomScenario(url: u) != nil else { return nil }
            return { CustomScenario(url: u) ?? ScenarioBase() }
        }
    }

    /// Creates the folder with an example the first time it is opened.
    static func prepareFolder() {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: folder, withIntermediateDirectories: true)
        if ((try? fm.contentsOfDirectory(atPath: folder)) ?? []).isEmpty {
            try? example.write(toFile: folder + "/example.txt", atomically: true, encoding: .utf8)
        }
    }
}
