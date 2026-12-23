# Changelog

## 1.14.0 — 2026-12-23

### Added
- A plugin icon, with a matching logo in the README
- A Privacy and Permissions section in the README: what NerdFlair runs, reads, changes and stores
- Examples, troubleshooting and credits in the README

### Changed
- `/nerdflair install` no longer runs Homebrew or apt for you. If `jq` or a Nerd Font is missing, it points you to the install commands in the README
- NerdFlair no longer reads the session transcript. The list of active claude.ai connectors now comes from Claude Code itself
- `/nerdflair` can run only its own script without asking, where before it could run any shell command and edit any file

## 1.13.2 — 2026-12-22

### Changed
- The cost is drawn in the same color as the time in every theme, instead of a green close to the added lines above it
- The output style no longer shares the added lines' green in Catppuccin Mocha and Latte, Solarized Dark and Light, Gruvbox Light and Synthwave
- Faint text is darker in Catppuccin Latte, Rosé Pine Dawn and Solarized Light

### Fixed
- Starting two sessions at the same moment no longer fails with "SessionStart:startup hook failed"
- The compact layout shows the cost when auto-compact is off
- Rows line up when `LANG` names a locale that isn't installed, as is common over SSH and in containers
- The README gives the update command that works, `/plugin marketplace update nerdflair`

## 1.13.1 — 2026-12-22

### Changed
- Seven spinner verbs have funnier lines, including the eyedropper, drum and scales

### Fixed
- `think` is left out on Opus 5.6 and Sonnet 5.6, which always think, as it already was on Opus 5.5
- The compact layout no longer cuts the `$` off the cost on some terminal widths, 80 columns among them
- A fixed `width` is now the width of the whole row. Rows used to come out 2 columns wider than the number you set

## 1.13.0 — 2026-12-09

### Changed
- `width auto` follows terminals wider than 150 columns instead of stopping there

## 1.12.0 — 2026-12-09

### Added
- `/nerdflair footer-style disabled` turns off NerdFlair's turn stats line, leaving Claude Code's own

### Changed
- The footer style with no background is now called `default`, like the default color theme. A saved or typed `none`, its old name, still means it

## 1.11.0 — 2026-12-09

### Changed
- The turn stats line now defaults to no background, aligned left. A footer style or alignment already saved in your settings is kept

### Fixed
- With `width auto`, the status line's rows no longer run 4 columns too wide and get cut off with "…". They leave the 2 columns Claude Code keeps on each side, plus any `statusLine.padding`

## 1.10.0 — 2026-12-07

### Added
- `/nerdflair footer-style` sets the turn stats line on Claude Code's own prompt background, so it matches the row your prompt sits on: a rounded full-width bar like the context bar (the new default), a tinted pill per stat, one pill around them all, a full-width stripe, a stripe that fades out, solid pills, or none
- `/nerdflair footer-align` sets the turn stats left, centered (the default) or right on the row, staying put as the terminal is resized

### Changed
- The turn stats line drops the leading ✻

## 1.9.1 — 2026-12-07

### Changed
- In a worktree, the folder keeps showing the folder Claude Code was launched in, with its folder icon, and the tree icon moves to the branch. A session moved into a worktree used to show the worktree's name, which repeated the branch

## 1.9.0 — 2026-12-07

### Added
- Color themes: 24 looks for the whole status line and the turn footer, set with `/nerdflair theme <name>`. Sixteen suit dark terminals: NerdFlair Default (the look nerdflair has always had, and still the default), muted and mono; Dracula, Nord, Gruvbox Dark, Catppuccin Mocha, Tokyo Night, Rosé Pine, One Dark and Solarized Dark, each with its own context bar colors; the single-color Ocean, Ember and Forest; neon Synthwave; and High Contrast. Eight suit light ones: Solarized Light, Gruvbox Light, Catppuccin Latte, Rosé Pine Dawn, Tokyo Night Light, the grayscale Paper, and the single-color Sepia and Arctic. `/nerdflair theme` lists them
- `/nerdflair theme random` gives each new session its own theme, picked for the terminal's background and kept until the session ends. `/nerdflair theme-session <name>` sets one session's theme
- `/nerdflair background auto|dark|light` says which themes random picks from. `auto` follows Claude Code's own theme setting, then the terminal

### Changed
- `/nerdflair color-palette` is now another name for `theme`, and your palette carries over as your theme. With no name it lists the themes instead of cycling through three
- The vibrant palette is now the NerdFlair Default theme (`default`), unchanged; a saved `vibrant` setting carries over

## 1.8.1 — 2026-12-06

### Changed
- The turn footer groups its figures the way the status line's third row does, with its icons in place of words and dots: coins on tokens sent and written, marked with small up and down triangles, followed by tokens per second (`61/s`), a stopwatch on the turn's length and the dollar on its cost. Tokens, time and cost are colored to match the status line in the palette set with `/nerdflair color-palette`
- The status line's API time uses a stopwatch icon in place of the clock, to match the turn footer's duration

## 1.8.0 — 2026-12-04

### Added
- The line that closes each turn adds the turn's cost, tokens in and out, and output tokens per second: `Worked for 1m 4s til 11:46pm · $0.38 · 85k in · 4.2k out · 61 tok/s`. Tokens in counts everything sent to the model over the turn's requests, cached context included. Speed is measured over the turn's API time, not the time spent running tools, and is left out for replies under 100 tokens, where the wait for the first token swamps it. The cost is Claude Code's estimate and is left out under a cent (#8, #9)
- nerdflair's first function hooks (`hooks/register.tsx`). Claude Code builds that don't load plugin hooks modules keep the default footer

## 1.7.0 — 2026-12-03

### Added
- A heads-up chime when context reaches 80% of the way to auto-compact, using the session's PreCompact sound. It plays once, and again only after compaction brings usage back down. Change the point with `/nerdflair chime-context <1-100>` or turn it off with `chime-context off` (#13)

### Changed
- The Stop chime and terminal bell stay quiet for turns under 30 seconds, so only turns long enough to walk away from announce themselves. Change the threshold with `/nerdflair chime-long-turn <seconds>`, or run `chime-long-turn off` to chime after every turn as before (#12)

## 1.6.0 — 2026-12-03

### Changed
- The session time on row 3 leads with a clock icon, like the other segments, and the cost has its dollar icon back (1.5.0 switched it to a plain `$`)
- The layout message describes each layout as it is now (minimal shows the first row with a context pill, not just a progress bar)

### Fixed
- `uninstall` removed any `statusLine` from settings.json, even another tool's; it now removes only nerdflair's

## 1.5.0 — 2026-12-03

### Changed
- The compact MCP list is alphabetized (ignoring case) instead of following the grouped list's source order, with servers waiting on re-authentication still dimmed at the end
- Gmail shows as "Gmail" instead of "Mail". An `mcp-alias` or `mcp-hide` set on "Mail" needs to be set again on "Gmail"
- The cost on row 3 uses a plain `$` instead of the Nerd Font dollar icon, matching the compact layout

### Removed
- The tokens-per-second speedometer on row 3. It averaged the whole session's output over its API time, so it barely moved, and it mostly reflected how many tool calls a session made rather than how fast the model was generating

## 1.4.0 — 2026-12-01

### Changed
- No more bullets between segments: row 1 (folder, branch, model, output style) and row 3 (speed, time, cost) use two spaces, since each segment already starts with an icon or reads clearly on its own. A folder wrapping several repos lists them with commas (`api:main, web:fix`)
- The compact MCP list leads with a solid plug icon instead of the widgets icon

### Fixed
- The minimal layout's percentage pill colored itself against a fixed 80% compaction point, so it turned orange early now that the bar spans the auto-compact window; it uses the real marker, like the bar

## 1.3.1 — 2026-12-01

### Fixed
- Plugin updates now reach the statusline without re-running `/nerdflair install`. `statusLine` used to point at one plugin version's folder, so after an update it kept running the old renderer (for example, `mcp-list compact` saved by the new version but a grouped list still shown). Install now points it at a launcher in `~/.claude/nerdflair/` that finds the current version on every refresh. Run `/nerdflair install` once after updating to switch over

## 1.3.0 — 2026-12-01

### Added
- `mcp-list` command switches the MCP list between `compact` and `grouped` (a list per source, each with its own icon, as in 1.2.0)

### Changed
- The MCP list is compact by default again: every server in one list behind the widgets icon, with connectors needing re-auth dimmed at the end. Run `mcp-list grouped` for the per-source groups
- The output style segment gets a speech bubble icon, like the other segments, and its name is titleized (`Concise`, `Explain`). On a tight row the bubble drops first, then the style shortens to its circled initial
- The context bar spans the auto-compact window instead of the model's full context, so on 1M models (which compact near 367K by default) it no longer leaves most of the bar unreachable. The window follows `/autocompact`, `autoCompactWindow` (user, project, local and managed settings), `CLAUDE_CODE_AUTO_COMPACT_WINDOW` and `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE`, including `env` blocks in settings
- The compaction marker moved from a fixed 80% to where compaction fires (about 33K short of the window, or the `CLAUDE_AUTOCOMPACT_PCT_OVERRIDE` point), and hides when auto-compaction is off. If usage ever passes the worked-out window (say, from a `--autocompact` launch flag the statusline can't see), the bar falls back to the full context with no marker
- MCP server names use a softer color, and servers waiting on re-authentication show in a grayer shade of the same hue instead of the generic dim gray
- The context label counts tokens exactly from `current_usage` (`91k`, not `90k` rounded from the whole percentage)

### Fixed
- The speedometer read near 0: Claude Code's `total_output_tokens` is only the last API call's output, so the session's output is now summed from the transcript (cached by transcript size). It hides when there is no transcript

## 1.2.1 — 2026-11-30

### Changed
- `onelayer` and `runlayer` show as "OneLayer" and "Runlayer", and the `claude_security` connector as "Security"

## 1.2.0 — 2026-11-30

### Added
- `mcp-alias`, `mcp-hide` and `mcp-show` commands rename or hide servers in the MCP list, keyed by the name it shows by default

### Changed
- Default chime volume lowered from 100% to 60%; the statusline shows a percentage only when it differs from the default, and unmuting restores the default. Existing settings keep their saved volume
- Effort, thinking and fast mode show as words right after the model name, in its color (`Opus 4.8 xhigh~think~fast`); `think` is left out on models that always think (Opus 5.5, Fable, Mythos). The output style gets a segment of its own (`explain`, `learn`, `concise`, `proactive`, or a custom style's name)
- When row 1 is tight these segments condense to icons (thinking "···", fast lightning bolt, style initial in a circle, outlined for custom styles), then hide, before the model name truncates
- MCP servers are grouped by source, each group with its own glyph (local, plugin, claude.ai connector, built-in). When the row is tight each group keeps at least one name and shows its own hidden count (`Calendar, Docs +4`), so every source stays visible
- claude.ai connectors come from the session transcript's tool list when available, so connectors removed from claude.ai or disconnected mid-session drop out (the `~/.claude.json` list never forgets one)
- claude.ai connectors waiting on re-authentication are shown dimmed at the end of the connector group, and dropped first (not counted) when the row is tight
- Connector names drop their "Google " / "Claude " prefix (Google Calendar shows as "Cal", Gmail as "Mail"), Claude in Chrome shows as "Chrome", and well-known servers declared in lowercase get their brand spelling (`slack` as "Slack", `github` as "GitHub")

### Fixed
- Numbers over 999 (lines added/removed, cost, dirty files) now show thousands separators regardless of locale
- Statusline caches moved from `/tmp` to `~/.claude/nerdflair/cache` and validated before use
- `chime-style` and `chime-session` no longer crash on macOS `/bin/bash` 3.2; `layout` rejects invalid names instead of corrupting state
- MCP servers from a project `.mcp.json` were listed twice; they now also honour Claude Code approval
- The MCP segment now also lists servers from plugins (installed and org-synced), connected claude.ai connectors, and Claude in Chrome
- Fractional `used_percentage`, escape bytes in server/folder names, and a missing `LANG` no longer break rendering or width
- Auto width rows are exactly `$COLUMNS` wide; the worktree icon survives a repo without `origin`
- State fields are read with a delimiter that preserves empty values; state writes are locked and atomic
- Post-compaction `SessionStart` is detected from the hook `source` field instead of a global marker
- Linux TTY detection, `chime-volume 08`, and non-English locales no longer misbehave

### Removed
- The Cursor / VS Code chimes extension; NerdFlair now targets Claude Code only
- Clickable OSC 8 hyperlinks (removed earlier; the changelog still listed them)
- Dead code: `flair` state field, wind gradient, unused colors and helpers

## 1.1.0 — 2026-03-19

### Added
- Linux audio support via `paplay` (PulseAudio/PipeWire) — chimes now work on Linux
- Token speed display (`t/s`) on row 3 in full mode
- Clickable OSC 8 hyperlinks on folder name (links to GitHub repo) and branch (links to branch)
- Git data caching (3-second TTL) to reduce git subprocess overhead per render
- Auto terminal width detection (`$COLUMNS`) for `width: auto` instead of hardcoded 80
- Worktree branch display when running with `--worktree`
- `PreCompact` and `UserPromptSubmit` hook events registered in hooks.json
- `PreCompact` added to default chime events
- `install` command (idempotent: initializes defaults on first run, preserves existing settings on upgrade)
- This changelog

### Changed
- Audio playback abstracted to shared `_nf_play_audio` helper in lib.sh

## 1.0.0 — 2026-03-09

Initial release.

- 3 layout modes: full, compact, minimal
- Context bar with color gradient, compaction threshold marker, and randomizable textures
- 3 color palettes: vibrant, muted, mono
- 20 audio chime styles with per-event configuration (macOS)
- 150 custom spinner verbs
- Terminal bell on Notification, PermissionRequest, Stop
- Git branch, dirty file count, lines added/removed
- Model name with output style indicator
- MCP server display with smart truncation
- Session cost and API duration
- Per-session random chime style and bar texture
- `/nerdflair` skill for configuration via natural language
