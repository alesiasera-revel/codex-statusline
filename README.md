# codex-statusline

A custom status line for the [OpenAI Codex CLI](https://github.com/openai/codex) that turns the footer into a small always-on dashboard: tracked git repos, context window usage and rate limits.

Port of [claude-code-statusline](https://github.com/madalolito22/claude-code-statusline), showing the same information. Single Python file, no dependencies, works on Windows, Linux and macOS.

```
[repo-one:main]
[repo-two:fix/some-long-branch-name*]
[repo-three:main ^2]
[gpt-5.5-codex high] Ctx: 32640/272000 (12%) [#---------] | 5h:18% (resets 4h16m) wk:4% (resets 137h46m)
```

## Features

- **Context window usage**: tokens used / window size, percentage, and a visual bar.
- **Per-repo git status** for a fixed list of repos you configure: branch name, a `*` if the working tree is dirty, and `^N` / `vN` if you're ahead of or behind the upstream branch. The counts come from your last local fetch, so nothing goes over the network.
- **Rate limit usage**: the 5-hour and weekly percentages of your ChatGPT plan, each with the time until reset. Omitted if Codex doesn't report them (for example, with API-key auth).
- **Color thresholds**: green (<50%), yellow (50-80%), red (≥80%) on context usage and both rate limits.
- **Compact warning**: from 70% context usage, the bar is replaced by a blinking `COMPACT RECOMMENDED!` so you notice when to run `/compact`.
- Multi-line output: one line per tracked repo, plus a final line for model/context/rate limits.

## How it differs from the Claude Code version

Claude Code runs a `statusLine` command on every render and prints its stdout. Codex works differently:

| | Claude Code | Codex |
|---|---|---|
| Mechanism | Command run per render, JSON on stdin, text on stdout | Long-lived **MCP stdio server** exposing a `statusline` UI resource |
| Refresh | On events (new message, `/compact`) | Polled **every second** |
| Output | Plain text with ANSI escapes | JSON UI tree (`col`, `text`, colors as props). ANSI escapes are stripped |
| Time budget | None in practice | **1 second per read**: a timeout or error stops polling until you reselect the provider in `/statusline` |

Consequences for this port:

- Git status is refreshed in a background thread every 5 seconds and served from a cache, so every read answers in under a millisecond.
- Because Codex has no ANSI blink, the compact warning blinks by switching style on every one-second poll.
- Reset countdowns tick live, since the footer is re-read every second rather than only after each turn.

The snapshot fields used (`thread.model`, `thread.usage.context`, `account.rate_limits`) come from Codex's statusline protocol; see the `create-statusline` sample skill in the Codex repo (`codex-rs/skills/src/assets/samples/create-statusline`).

## Setup

Requires Python 3.8+ and `git` on `PATH`, and a Codex version with the **Custom status line** experimental feature.

1. Clone or download this repo.
2. Edit the `REPOS` list at the top of `statusline.py` with the absolute paths you want tracked:
   ```python
   REPOS = [
       r"C:\path\to\repo-one",
       r"C:\path\to\repo-two",
       r"C:\path\to\repo-three",
   ]
   ```
   Or leave it and set `CODEX_STATUSLINE_REPOS` instead (paths separated by `;` on Windows, `:` on Linux/macOS).
3. Register the provider as an MCP server:
   ```bash
   # Windows
   codex mcp add codex-statusline -- python -u C:\path\to\statusline.py
   # Linux / macOS
   codex mcp add codex-statusline -- python3 -u /path/to/statusline.py
   ```
   To pass the repo list through the environment, add `--env CODEX_STATUSLINE_REPOS=...` before the `--`.
4. In Codex, open `/experimental`, enable **Custom status line**, and restart Codex.
5. Start a new conversation, open `/statusline`, choose **Choose a status line provider**, and select **Context, repos & rate limits**.

Alternatively, merge `config.example.toml` into `~/.codex/config.toml` to do steps 3 to 5 by hand.

After editing `statusline.py`, restart Codex so the MCP server process reloads it.

## Notes / limitations

- If a read fails or times out, Codex stops polling and the footer points you to `/statusline`. Reselect the provider there to restart it.
- Ahead/behind counts reflect your last `git fetch`. The script never fetches.
- Git status can lag up to `GIT_REFRESH_SECONDS` (5 s by default) behind the working tree.
- If you only need one repo, Codex's built-in footer (`/statusline`, or `tui.status_line` in `config.toml`) already offers `git-branch`, `context-used`, `five-hour-limit` and `weekly-limit` without this script. This project adds the multi-repo view, the bar and the compact warning.

## License

MIT
