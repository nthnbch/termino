# Termino

A tiny native macOS app that fills your screen with **1 to 6 fake iTerm2-style terminals**, each busy with something different: `git`, `pnpm dev`, Claude Code, opencode, pytest and model training, `cargo build`, `go test`, `docker compose`, `kubectl`, `terraform apply`, `ssh` + `tail -f`...

Launch it full screen and look productive. It also installs as a **screen saver**.

![Termino](docs/screenshot.png)

## Features

- 1–6 terminals at once (`⌘1`…`⌘6`), laid out like iTerm2 split panes
- 10 different scenarios (one pane is always Claude Code, and another one sits idle: shell history and a blinking cursor, as if nobody touches it), sober default themes (blacks and blues), each pane distinct
- Drag the dividers to resize panes (double-click a divider to reset); click the `⋯` button or right-click a pane to pick its color (13 themes)
- Believable output: human typing rhythm, occasional typos, spinners, progress bars, stack traces, diffs, real timestamps — no Matrix rain
- Panes start already "busy", the focus moves between panes, cursors blink
- Very light (about 5–10% of one core and ~110 MB RAM with 6 panes on Apple silicon): pure AppKit, no dependencies, ~30 fps, only repaints panes that changed, pauses when hidden
- Keeps the Mac awake while running (toggle in the View menu)
- Built-in updater: checks GitHub Releases (at most once a day, or via *Termino → Check for Updates…*), downloads the new build, replaces the app and relaunches (also refreshes the screen saver if installed). Only github.com is contacted; turn it off with *Check Automatically*
- Your own scenarios: drop text files or real logs in `~/.termino/scenarios` ([docs](docs/SCENARIOS.md))
- Interface in English, French, German, Spanish and Italian (follows the system language; the fake terminal output stays in English)
- Screen saver with a configurable number of terminals

## Build

Requires Xcode command line tools (Swift 5.9+).

```sh
make app              # build/Termino.app (universal)
make install          # copy to /Applications
make saver            # build/Termino.saver
make install-saver    # copy to ~/Library/Screen Savers
```

Then pick **Termino** in System Settings → Screen Saver. Options let you choose 1–6 terminals.
The binaries are ad-hoc signed; if macOS blocks the saver or app, right-click → Open, or run `xattr -dr com.apple.quarantine <path>`.

## Usage

| Key | Action |
| --- | --- |
| `⌘1`–`⌘6` (or `1`–`6`) | number of terminals |
| `⌘R` (or `r`) | shuffle scenarios and themes |
| `⌃⌘F` (or `f`) | full screen |
| `Esc` | leave full screen |

Launch flags: `--fullscreen`, `--panes N`. The app remembers your last setup.

## How it works

Each pane runs a *scenario*: a generator that emits timed terminal operations (type a key, add a line, rewrite the last line for spinners…). A small engine plays them, wraps text to the pane width and draws it with Core Text. The same `Sources/Core` code powers both the app and the screen saver.

Add your own scenario by subclassing `ScenarioBase` in `Sources/Core` and registering it in `TerminoEngine.factories`.

## Disclaimer

For fun and demos. Don't use it to deceive anyone who has a right to expect you're actually working.

## License

MIT
