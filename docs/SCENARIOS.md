# Custom scenarios

Drop `.txt`, `.termino` or `.log` files in `~/.termino/scenarios/` (menu **View → Open Scenarios Folder** creates it with an example). Termino mixes them in with the built-in scenarios on the next shuffle (`⌘R`) or launch: up to half of the free panes show your scenarios.

Set the `TERMINO_SCENARIOS` environment variable to use another folder.

## Format

```
# project: shop-api        header (optional): project name shown in the title bar
# shell: zsh               zsh (default), bash or starship
# branch: main             git branch shown in the prompt
$ npm run dev              typed at a prompt, character by character
@gap 0.2 1.5               delay between output lines, random between 0.2 and 1.5 s
GET /api/items 200 {ms}ms  anything else is output
@wait 3                    pause 3 seconds
@proc node                 foreground process name in the title bar
@clear                     clear the screen
```

- Without any `$` line, the file is replayed as a log (a real log works great). It plays in endless chunks, timestamps (`2026-12-09 10:02:11`, `10:02:11`, nginx style) are rewritten to the current time, and short logs (under 30 lines) are reshuffled on every pass so they never visibly loop.
- ANSI colors: write `\e[32mgreen\e[0m`.
- Placeholders replaced on every run: `{time}` `{date}` `{iso}` `{uuid}` `{hex8}` `{n}` `{pid}` `{ms}`.
- After the last line a prompt is shown for a few seconds, then the script starts over.
- Files must be under 400 KB; at most 30 files are loaded.

See [`examples/`](../examples).
