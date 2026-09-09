# claude-code-statusline

A PowerShell `statusLine` script for [Claude Code](https://claude.com/claude-code) (Windows) that turns the single-line status bar into a small always-on dashboard, updated automatically on every turn — no need to run `/context` manually.

```
[repo-one:main]
[repo-two:fix/some-long-branch-name*]
[repo-three:main ^2]
[Sonnet 5] Ctx: 90000/200000 (45%) [####------] | 5h:60% (resets 2h14m) wk:20% (resets 6d3h)
```

(colors render as green/amber/red in a real terminal based on thresholds)

## Features

- **Context window usage** — tokens used / limit, percentage, and a visual bar.
- **Per-repo git status** for a fixed list of repos you configure — branch name, a `*` if the working tree is dirty, and `^N` / `vN` if you're ahead/behind the upstream branch (computed from the last local fetch, no network calls on every render).
- **Rate limit usage** — the 5-hour and weekly usage percentages exposed by Claude Code for Pro/Max plans, each with time-until-reset (e.g. `resets 2h14m`). Silently omitted if your plan doesn't expose this field.
- **Color thresholds** — green (<50%), amber (50-80%), red (≥80%) applied to context usage and both rate limits, so you can tell at a glance when you're getting close to a limit.
- Multi-line output: one line per tracked repo, plus a final line for model/context/rate limits.

## Why

Claude Code's `statusLine` feature runs an arbitrary command and feeds it a JSON payload on stdin on every render (after each assistant turn, after `/compact`, etc.). This script parses that JSON and layers on local `git` calls for the repos you care about, so you get an always-current view of both your Claude usage and your working-tree state across multiple projects, without needing to switch terminals or run manual commands.

## Setup

1. Clone or download this repo.
2. Open `statusline.ps1` and edit the `$Repos` array at the top with the absolute paths to the repos you want tracked:
   ```powershell
   $Repos = @(
       "C:\path\to\repo-one",
       "C:\path\to\repo-two",
       "C:\path\to\repo-three"
   )
   ```
3. In your Claude Code `settings.json` (global: `%USERPROFILE%\.claude\settings.json`, or project-level `.claude/settings.json`), add:
   ```json
   {
     "statusLine": {
       "type": "command",
       "command": "powershell -NoProfile -ExecutionPolicy Bypass -File \"C:\\path\\to\\statusline.ps1\""
     }
   }
   ```
   See `settings.example.json` for a minimal example.
4. Restart Claude Code (exit and relaunch `claude`) — `statusLine` is read at session startup.

## Notes / limitations

- This targets **Windows + PowerShell**. The logic is straightforward to port to bash/Python for macOS/Linux if you need that (contributions welcome).
- Rate limit fields (`rate_limits.five_hour` / `rate_limits.seven_day`) are only present in the statusLine JSON for Pro/Max subscriptions, and only after the first API response in a session — the script handles their absence gracefully.
- Updates happen on **events** (new assistant message, `/compact`, etc.), not on a fixed timer, so it's not a live per-second ticker.
- Ahead/behind counts reflect the last time you ran `git fetch` locally — the script never fetches over the network itself, to keep it fast and side-effect free.

## License

MIT
