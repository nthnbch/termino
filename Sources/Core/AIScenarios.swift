import Foundation

struct AITask {
    let prompt: String
    let reads: [String]
    let search: String
    let file: String
    let line: Int
    let before: [String]
    let removed: [String]
    let added: [String]
    let after: [String]
    let test: String
    let pass: String
    let summary: String

    static let all: [AITask] = [
        AITask(prompt: "fix the flaky retry test in billing",
               reads: ["src/lib/retry.ts", "src/billing/billing.test.ts"], search: "retryWithBackoff",
               file: "src/lib/retry.ts", line: 41,
               before: ["  for (let attempt = 0; attempt < max; attempt++) {", "    try {"],
               removed: ["      await sleep(100);"],
               added: ["      const delay = Math.min(base * 2 ** attempt, maxDelay);", "      await sleep(jitter(delay));"],
               after: ["    } catch (err) {"],
               test: "pnpm vitest run billing", pass: "✓ 12 passed (1.4s)",
               summary: "Fixed. The retry helper used a fixed 100ms delay, so the billing test raced the mock server. It now uses exponential backoff with jitter and the suite passes consistently (12/12)."),
        AITask(prompt: "add rate limiting to the /login endpoint",
               reads: ["src/routes/auth.ts", "src/middleware/index.ts"], search: "app.post\\(.*login",
               file: "src/middleware/rateLimit.ts", line: 1,
               before: ["import { Context, Next } from 'hono';"],
               removed: [],
               added: ["const WINDOW_MS = 60_000;", "const MAX_ATTEMPTS = 5;", "const hits = new Map<string, number[]>();", "",
                       "export async function rateLimit(c: Context, next: Next) {", "  const ip = c.req.header('x-forwarded-for') ?? 'local';",
                       "  const now = Date.now();", "  const recent = (hits.get(ip) ?? []).filter(t => now - t < WINDOW_MS);",
                       "  if (recent.length >= MAX_ATTEMPTS) return c.json({ error: 'too_many_requests' }, 429);"],
               after: [],
               test: "pnpm test auth", pass: "✓ 18 passed (0.9s)",
               summary: "Added a sliding-window limiter (5 attempts per minute per IP) in rateLimit.ts and mounted it on POST /login. Added tests for the 429 path."),
        AITask(prompt: "why does the dashboard re-render on every keystroke?",
               reads: ["src/pages/Dashboard.tsx", "src/hooks/useSession.ts", "src/components/DataTable.tsx"], search: "useSession\\(",
               file: "src/pages/Dashboard.tsx", line: 27,
               before: ["export function Dashboard() {", "  const session = useSession();"],
               removed: ["  const columns = buildColumns(session.user);"],
               added: ["  const columns = useMemo(() => buildColumns(session.user), [session.user.id]);"],
               after: ["  return <DataTable columns={columns} rows={rows} />;"],
               test: "pnpm tsc --noEmit", pass: "No errors found",
               summary: "The columns array was rebuilt on every render, which invalidated DataTable's memo. Wrapping it in useMemo keyed on the user id removes the extra renders."),
        AITask(prompt: "migrate the user model to zod validation",
               reads: ["src/models/user.ts", "src/routes/users.ts"], search: "interface User",
               file: "src/models/user.ts", line: 3,
               before: ["import { z } from 'zod';"],
               removed: ["export interface User { id: string; email: string; role: string }"],
               added: ["export const UserSchema = z.object({", "  id: z.string().uuid(),", "  email: z.string().email(),",
                       "  role: z.enum(['admin', 'member', 'viewer']),", "});", "export type User = z.infer<typeof UserSchema>;"],
               after: [],
               test: "pnpm test users", pass: "✓ 9 passed (0.7s)",
               summary: "User is now defined by a zod schema and the type is inferred from it. The /users routes validate request bodies with UserSchema.parse and return a 400 with details on failure."),
        AITask(prompt: "add a dark mode toggle to the settings page",
               reads: ["src/pages/Settings.tsx", "src/styles/theme.css"], search: "prefers-color-scheme",
               file: "src/pages/Settings.tsx", line: 58,
               before: ["      <section>", "        <h2>Appearance</h2>"],
               removed: [],
               added: ["        <label className=\"toggle\">", "          <input type=\"checkbox\" checked={dark} onChange={() => setDark(!dark)} />",
                       "          Dark mode", "        </label>"],
               after: ["      </section>"],
               test: "pnpm lint && pnpm build", pass: "✓ built in 2.31s",
               summary: "Added a dark mode toggle to Settings. The choice is stored in localStorage and applied via a data-theme attribute on <html>, defaulting to the system preference."),
        AITask(prompt: "update dependencies and fix the type errors",
               reads: ["package.json", "tsconfig.json"], search: "from '@tanstack/react-query'",
               file: "src/lib/queryClient.ts", line: 12,
               before: ["export const queryClient = new QueryClient({", "  defaultOptions: { queries: {"],
               removed: ["    cacheTime: 5 * 60_000,"],
               added: ["    gcTime: 5 * 60_000,"],
               after: ["  } },", "});"],
               test: "pnpm tsc --noEmit", pass: "No errors found",
               summary: "Bumped 14 packages. The only breaking change was react-query v5 renaming cacheTime to gcTime; type-check and tests are green."),
    ]
}

private func tokens(_ t: Double) -> String { String(format: "%.1fk", 0.4 + t * 0.35) }

/// Claude Code style session.
final class ClaudeScenario: ScenarioBase {
    lazy var sh = Shell(.zsh, proj: proj)

    private func spinner(_ b: inout B, _ secs: Double) {
        let word = pick(Pool.words)
        let glyphs = ["·", "✢", "✳", "✶", "✻", "✽"]
        b.anim(secs, step: 0.12) { i, t in
            "\(org(glyphs[i % glyphs.count])) \(org("\(word)…")) \(gry("(\(Int(t))s · ↑ \(tokens(t)) tokens · esc to interrupt)"))"
        }
        b.pop()
    }

    private func box(_ b: inout B, _ rows: [String]) {
        let w = max(24, min(cols - 2, 60))
        b.add(org("╭" + String(repeating: "─", count: w) + "╮"), 0.02)
        for r in rows {
            let inner = pad(" " + r, w - 1)
            let extra = max(0, w - 1 - visibleWidth(" " + r))
            _ = inner
            b.add("\(org("│")) \(r)\(String(repeating: " ", count: extra))\(org("│"))", 0.02)
        }
        b.add(org("╰" + String(repeating: "─", count: w) + "╯"), 0.05)
    }

    private func run(_ b: inout B, _ t: AITask) {
        b.add("", 0.1)
        b.add("\(bld(">")) ", rd(1.5...4))
        b.type(t.prompt)
        b.wait(0.4)
        b.add("")
        spinner(&b, rd(2...5))
        b.add("\(wht("⏺")) I'll start by looking at the relevant code.", 0.3)
        b.add("")
        for f in t.reads {
            b.add("\(wht("⏺")) \(bld("Read"))(\(f))", 0.2)
            b.add("  \(gry("⎿  Read \(ri(40...320)) lines (ctrl+r to expand)"))", 0.3)
            b.add("")
            spinner(&b, rd(1.2...3.5))
        }
        b.add("\(wht("⏺")) \(bld("Search"))(pattern: \"\(t.search)\", path: \"src\")", 0.2)
        b.add("  \(gry("⎿  Found \(ri(2...9)) files (ctrl+r to expand)"))", 0.3)
        b.add("")
        spinner(&b, rd(3...7))
        b.add("\(wht("⏺")) \(bld("Update"))(\(t.file))", 0.2)
        b.add("  \(gry("⎿  Updated \(t.file) with \(t.added.count) addition\(t.added.count == 1 ? "" : "s") and \(t.removed.count) removal\(t.removed.count == 1 ? "" : "s")"))", 0.1)
        var n = t.line
        let w = max(20, min(cols - 8, 78))
        for l in t.before { b.add("     \(gry("\(rjust("\(n)", 3))   \(l)"))", 0.02); n += 1 }
        for l in t.removed { b.add("     \(sgr("41;97", pad("\(rjust("\(n)", 3)) - \(l)", w)))", 0.02); n += 1 }
        for l in t.added { b.add("     \(sgr("42;97", pad("\(rjust("\(n)", 3)) + \(l)", w)))", 0.02); n += 1 }
        for l in t.after { b.add("     \(gry("\(rjust("\(n)", 3))   \(l)"))", 0.02); n += 1 }
        b.add("")
        spinner(&b, rd(2...4))
        b.add("\(wht("⏺")) \(bld("Bash"))(\(t.test))", 0.2)
        if chance(0.35) {
            b.add("  \(gry("⎿  "))\(red("✗ 1 failed")) \(gry("(see output)"))", 0.5)
            b.add("")
            spinner(&b, rd(2...4))
            b.add("\(wht("⏺")) One assertion still depends on the old behaviour. Updating the test.", 0.3)
            b.add("")
            b.add("\(wht("⏺")) \(bld("Bash"))(\(t.test))", 0.2)
        }
        b.add("  \(gry("⎿  "))\(grn(t.pass))", 0.4)
        b.add("")
        b.add("\(wht("⏺")) \(t.summary)", 0.3)
        b.wait(rd(4...10))
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        b.prompt(sh.lines())
        b.title("-zsh")
        b.cmd("claude")
        b.title("claude")
        b.wait(0.4)
        box(&b, ["\(org("✻")) Welcome to \(bld("Claude Code"))!", "", "  \(gry("/help for help, /status for your current setup"))",
                 "", "  \(gry("cwd: /Users/\(sh.user)/Documents/GitHub/\(proj)"))"])
        for t in AITask.all.shuffled().prefix(2) { run(&b, t) }
        b.add("", 0.1)
        b.add("\(bld(">")) ", rd(1.5...3))
        b.type("/exit", typos: false)
        b.wait(0.5)
        b.add("")
        b.add(gry("Resume this session with:"), 0.02)
        b.add(gry("claude --resume \(uuid())"), 0.2)
        b.title("-zsh")
        return b.acts
    }
}

/// opencode style session.
final class OpenCodeScenario: ScenarioBase {
    lazy var sh = Shell(.starship, proj: proj)
    let model = pick(["claude-sonnet-5-5", "gpt-5", "gemini-2.5-pro", "qwen3-coder"])

    private func working(_ b: inout B, _ secs: Double) {
        b.anim(secs, step: 0.09) { i, _ in
            var cells = Array(repeating: "⬝", count: 8)
            let p = i % 14
            let pos = p < 8 ? p : 14 - p
            for k in 0..<3 where pos + k < 8 { cells[pos + k] = "■" }
            return "  \(cyn(cells.joined())) \(gry("working…"))"
        }
        b.pop()
    }

    private func run(_ b: inout B, _ t: AITask) {
        b.add("", 0.1)
        b.add("  \(cyn("┃"))", 0.1)
        b.add("  \(cyn("┃"))  ", rd(1.5...4))
        b.type(t.prompt)
        b.wait(0.4)
        b.add("  \(cyn("┃"))")
        b.add("")
        working(&b, rd(2...4))
        b.add("  I'll look at the existing code first.", 0.3)
        b.add("")
        b.add("  \(pnk("◇")) \(bld("glob"))  \(gry("src/**/*.{ts,tsx}"))  \(gry("(\(ri(20...140)) matches)"))", 0.3)
        working(&b, rd(1...2.5))
        for f in t.reads {
            b.add("  \(pnk("◇")) \(bld("read"))  \(f)", 0.3)
            working(&b, rd(1...3))
        }
        b.add("  \(pnk("◇")) \(bld("grep"))  \(gry("\"\(t.search)\""))  \(gry("(\(ri(2...9)) matches)"))", 0.3)
        working(&b, rd(2...5))
        let a = t.added.count, r = t.removed.count
        b.add("  \(org("◆")) \(bld("edit"))  \(t.file)  \(grn("+\(a)")) \(red("-\(r)"))", 0.2)
        var n = t.line
        for l in t.removed { b.add("    \(red("\(rjust("\(n)", 3)) - \(l)"))", 0.02); n += 1 }
        for l in t.added { b.add("    \(grn("\(rjust("\(n)", 3)) + \(l)"))", 0.02); n += 1 }
        b.add("")
        working(&b, rd(1.5...3))
        b.add("  \(org("◆")) \(bld("bash"))  \(t.test)", 0.4)
        b.add("    \(grn(t.pass))", 0.4)
        b.add("")
        b.add("  \(t.summary)", 0.3)
        b.add("")
        b.add("  \(gry("▣  Build · \(model) · \(ri(8...40)).\(ri(0...9))s"))", 0.2)
        b.wait(rd(4...10))
    }

    override func next(at: Date) -> [Act] {
        var b = B(at)
        b.prompt(sh.lines())
        b.title("-zsh")
        b.cmd("opencode")
        b.title("opencode")
        b.clear()
        b.add("")
        b.add("  \(bcyn("▄▀▀▄")) \(bld("opencode"))  \(gry("v0.\(ri(9...24)).\(ri(0...9))"))", 0.05)
        b.add("  \(gry("~/Documents/GitHub/\(proj) · \(sh.branch)"))", 0.05)
        for t in AITask.all.shuffled().prefix(2) { run(&b, t) }
        b.add("", 0.1)
        b.add("  \(cyn("┃"))  ", rd(1.5...3))
        b.type("/exit", typos: false)
        b.wait(0.6)
        b.title("-zsh")
        return b.acts
    }
}
