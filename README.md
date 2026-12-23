<p align="center">
  <img src="assets/images/nerdflair-logo.svg" alt="NerdFlair" width="450" />
</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT License" /></a>
  <img src="https://img.shields.io/badge/platform-macOS%20%7C%20Linux-lightgrey.svg" alt="macOS | Linux" />
  <img src="https://img.shields.io/badge/shell-bash-green.svg" alt="Bash" />
  <img src="https://img.shields.io/badge/dependencies-jq-orange.svg" alt="jq" />
</p>

<p align="center">
  <strong>Give Claude Code a themed status line, turn stats, sounds and spinners</strong>
</p>

![nerdflair preview](assets/images/preview-main.png)

<details>
<summary><strong>Layout variations</strong></summary>

![nerdflair variations](assets/images/preview-variations.png)

</details>


## Quick Start

NerdFlair needs [`jq`](https://jqlang.github.io/jq/) and a terminal set to a [Nerd Font](https://www.nerdfonts.com/). Install both first; [Prerequisites](#prerequisites) has the commands. The installer checks for them and tells you if one is missing.

```
/plugin marketplace add jcraigk/nerdflair
/plugin install nerdflair@nerdflair
/nerdflair install
```

Restart Claude Code after install for the changes to take effect.


## Features

- **3 layouts:** full (3 rows), compact (2 rows), minimal (1 row)
- **Context bar:** its color deepens as context fills, with a marker where auto-compaction fires. It spans the auto-compact window (400K on 1M models by default, or your own setting), or the full context with auto-compaction off
- **24 color themes:** 16 for dark terminals and 8 for light ones, or `random` for a new one each session (see [Color Themes](#color-themes))
- **Custom spinner verbs:** 150 themed thinking/working phrases
- **Turn stats:** each turn closes with its tokens in and out, generation speed, duration and cost (see [Turn Stats](#turn-stats))
- **Terminal bell:** a tab indicator on Notification, PermissionRequest and Stop events
- **Audio chimes:** 20 original styles, configurable per event, with adjustable volume. The Stop chime and bell wait for turns of 30 seconds or more, and a heads-up chime plays once as context nears auto-compact. Linux needs `paplay` (see [Prerequisites](#prerequisites))
- **Project folder display:** always shows the launch directory, not the current subdirectory or worktree Claude may have moved to
- **Git status:** branch, files edited, and lines added and removed
- **Multi-repo folders and worktrees:** launched in a folder that wraps several repos, the branch segment shows each repo that is off `main` as `repo:branch`. In a linked worktree the branch gets a tree icon
- **Model and modes:** model name, reasoning effort, extended thinking and fast mode (`xhigh~think~fast`), then the output style. `think` is left out on models that always think, such as Opus 5.6. On narrow terminals these condense to icons, then hide
- **MCP servers:** active servers in one list, with connectors waiting on authentication dimmed at the end, or grouped by source with `mcp-list grouped`
- **Session totals:** cost and API duration
- **Chime style label:** names the session's chime when the style is random, until any cost is incurred


## Color Themes

The default is **NerdFlair Default**, the look nerdflair has always had. Some themes follow popular editor schemes, each with its own context bar colors; others rework the whole look, down to a single color.

| | Dark terminals | Light terminals |
|---|---|---|
| **nerdflair originals** | `default` (NerdFlair Default), `muted`, `mono` | `paper` (grayscale) |
| **Editor schemes** | `catppuccin-mocha`, `dracula`, `gruvbox-dark`, `nord`, `one-dark`, `rose-pine`, `solarized-dark`, `tokyo-night` | `catppuccin-latte`, `gruvbox-light`, `rose-pine-dawn`, `solarized-light`, `tokyo-night-light` |
| **Single color** | `ocean` (blues), `ember` (reds and oranges), `forest` (greens) | `sepia` (browns), `arctic` (icy blues) |
| **Bold** | `synthwave` (neon pink and cyan), `high-contrast` (pure colors, white text) | |

Run `/nerdflair theme` to see the list and `/nerdflair theme <name>` to switch. With `/nerdflair theme random`, each new session picks a theme for your terminal's background and keeps it until the session ends.

Random works out your terminal's background from Claude Code's own theme setting or, failing that, from the terminal. If it hands you dark themes on a light terminal, run `/nerdflair background light` (or `dark` for the reverse).

![nerdflair themes](assets/images/preview-themes.png)


## Turn Stats

The line that closes each turn uses the status line's icons and your theme's colors. By default the stats sit at the left with no background. Set another look with `/nerdflair footer-style <style>`:

| Style | Look |
|-------|------|
| `default` | The stats with no background |
| `bar` | A full-width bar with rounded ends, like the context bar |
| `stripe` | A full-width stripe |
| `fade` | A stripe that fades out to the right |
| `pill` | One rounded pill around the stats |
| `pills` | A tinted pill for each stat |
| `solid` | A solid pill for each stat, with dark text |
| `disabled` | No NerdFlair stats: Claude Code's own turn line |

`/nerdflair footer-align` places the stats left, center or right (`fade` always draws left).

Turn stats show in the terminal only, on Claude Code builds that load plugin hooks modules.


## Prerequisites

**`jq` is required.** The statusline parses Claude Code's session JSON with [jq](https://jqlang.github.io/jq/); without it the statusline exits and renders nothing.

```bash
brew install jq        # macOS
sudo apt install jq    # Debian/Ubuntu
```

**A Nerd Font is required.** The statusline uses [Nerd Font](https://www.nerdfonts.com/) glyphs for icons and Powerline caps. Without one installed, characters render as boxes.

Install via Homebrew or download from [nerdfonts.com](https://www.nerdfonts.com/):

```bash
brew install --cask font-jetbrains-mono-nerd-font
```

**Chimes on Linux need `paplay`**, which comes with PulseAudio's tools (`sudo apt install pulseaudio-utils` on Debian/Ubuntu) and also works with PipeWire. Without it chimes stay silent; everything else works. macOS needs nothing extra.

<details>
<summary><strong>Terminal font configuration</strong></summary>

Installing only puts the font files on disk; your terminal won't use it until you select it:

| Terminal | Where to set the font |
|----------|----------------------|
| **iTerm2** | In Settings, open Profiles, then Text, and pick "JetBrainsMono Nerd Font" under Font |
| **Terminal.app** | In Settings, open Profiles, select your profile, click Change under Font, and pick "JetBrainsMono Nerd Font" |
| **Warp** | In Settings, open Appearance and set Terminal font to "JetBrainsMono Nerd Font" |
| **Ghostty** | Add `font-family = JetBrainsMono Nerd Font` to `~/.config/ghostty/config` |
| **VS Code terminal** | In Settings, search "terminal font" and set Terminal: Integrated: Font Family to `JetBrainsMono Nerd Font` |

**Prefer smaller icons?** In `JetBrainsMono Nerd Font` most icons are wider than one cell and extend into the space after them, which is the look shown above. For compact icons, use the Mono variant, `JetBrainsMono Nerd Font Mono`, which scales every icon to exactly one cell. The Homebrew cask above installs both.

</details>


## Usage

Run `/nerdflair` on its own to see your current settings and every command, or pass a command to change a setting. Settings are saved for every session.

### Examples

**Match a light terminal, with a new look each session**

```
/nerdflair background light
/nerdflair theme random
```

Each new session picks one of the 8 light themes and keeps it until it ends. To settle on one, name it: `/nerdflair theme sepia`.

**Only hear about long turns**

```
/nerdflair chime-long-turn 120
/nerdflair chime-volume 40
```

The Stop chime and terminal bell now wait for turns of two minutes or more, and chimes play at 40% volume. `/nerdflair chime-volume 0` mutes them all.

**Save space on a small screen**

```
/nerdflair layout compact
/nerdflair footer-style pills
```

The status line drops to two rows, with the cost inside the context bar. The turn stats become a row of tinted pills, from the next turn.

**Tidy the MCP list**

```
/nerdflair mcp-alias Expedia Trips
/nerdflair mcp-hide Chrome
```

The Expedia server shows as "Trips" and Chrome is left out. This changes only what the status line shows, not the servers themselves. `/nerdflair mcp-show Chrome` brings it back.

### All commands

<details>
<summary><strong>Command reference</strong></summary>

| Command | Effect |
|---------|--------|
| `/nerdflair` | Show current settings and command reference |
| `/nerdflair install` | Install or upgrade (font check, settings.json config; preserves existing settings) |
| `/nerdflair uninstall` | Remove nerdflair from settings and clean up data |
| `/nerdflair info` | Show current settings without changing anything |
| `/nerdflair background [auto\|dark\|light]` | Which themes `random` picks from (auto follows Claude Code's theme, then the terminal) |
| `/nerdflair chime-context [1-100\|off]` | Chime once when context is that far to auto-compact (default 80) |
| `/nerdflair chime-events` | Show/toggle which events play chimes |
| `/nerdflair chime-long-turn [seconds\|off]` | Chime and ring on Stop only after turns that long (default 30; off = every turn) |
| `/nerdflair chime-session [style]` | Set chime style for this session only (plays preview) |
| `/nerdflair chime-style [style]` | Set or cycle global chime style (random, BalladPiano, ...) |
| `/nerdflair chime-volume [0-100]` | Set chime volume (0 = muted) |
| `/nerdflair footer-align [left\|center\|right]` | Where the turn footer's stats sit on the row (default left; fade always draws left) |
| `/nerdflair footer-style [style]` | List the turn footer's styles, or set one: default, stripe, bar, pill, pills, solid, fade, disabled |
| `/nerdflair layout [mode]` | Set or cycle layout (full, compact, minimal) |
| `/nerdflair mcp-alias [name display]` | List MCP display overrides, or show a server under another name |
| `/nerdflair mcp-hide <name>` | Leave an MCP server out of the list |
| `/nerdflair mcp-list [compact\|grouped]` | Toggle or set the MCP list: compact (one alphabetized list, the default) or grouped by source |
| `/nerdflair mcp-show <name>` | Remove an alias or hide for an MCP server |
| `/nerdflair spinner-verbs [enable\|disable]` | Toggle custom spinner verbs on/off |
| `/nerdflair terminal-bell` | Toggle terminal bell on/off (tab indicator) |
| `/nerdflair theme [name\|random]` | List the themes, or set one; `random` gives each new session its own (`color-palette` still works) |
| `/nerdflair theme-session <name>` | Set the theme for this session only |
| `/nerdflair width [auto\|50-150]` | Set layout width |

</details>


## How It Works

Four bash scripts, two shared libraries (`scripts/lib.sh` for settings, `scripts/theme.sh` for themes), one JSON state file, a JSON file per color theme, and a hooks module for the turn stats.

![NerdFlair architecture](assets/images/architecture.svg)

- **Renderer** (`scripts/statusline.sh`) — Claude Code pipes session JSON on every refresh. Reads state, outputs ANSI-colored statusline.
- **Launcher** (`scripts/launcher.sh`, installed as `~/.claude/nerdflair/statusline.sh`) — What `statusLine` runs. Finds the current plugin version in `~/.claude/plugins/installed_plugins.json` and hands over to its renderer, so plugin updates apply without re-running install.
- **Configurator** (`scripts/nerdflair.sh`) — Handles `/nerdflair` commands. Reads and writes the state file.
- **Hook Handler** (`hooks/bell.sh`) — Fired on Claude Code events. Sends terminal bell and plays audio chimes (macOS, Linux) based on user-defined config.
- **Hooks Module** (`hooks/register.tsx`) — Loaded by Claude Code builds that support plugin hooks modules. Times each turn and its requests, and draws the turn stats on the line that closes the turn. Also saves which claude.ai connectors the session has, for the status line.

All settings persist in `~/.claude/nerdflair/state.json`. Each color theme is a JSON file in `assets/themes/`, read by both the renderer and the hooks module. Per-session data (chime style, the theme when it is random, and the names of the connector tools) is stored in `~/.claude/nerdflair/sessions/` and cleaned up automatically. Git status is cached for a few seconds in `~/.claude/nerdflair/cache/`.


## Privacy and Permissions

NerdFlair collects no data and makes no network requests. Everything it does stays on your machine:

- **Runs:** its status line on each refresh, and a hook script on session start and end, prompt submit, stop, notifications, permission requests and compaction. The hook records timing, rings the terminal bell and plays the bundled chimes.
- **Reads:** the session details Claude Code passes it (model, context, cost and folder), git status in your project, and Claude Code's own settings and MCP configuration, to name your servers and find the auto-compact point. It also asks Claude Code which tools the session has, to tell which claude.ai connectors are active. It never reads your conversation or the session transcript.
- **Changes:** the `statusLine` and `spinnerVerbs` entries in `~/.claude/settings.json`, only when you run a `/nerdflair` command. A custom set of spinner verbs is backed up first.
- **Stores:** your settings, each session's chime, theme and connector tool names, and a cache of git status, all in `~/.claude/nerdflair/`.

`/nerdflair uninstall` removes both entries, restores backed-up spinner verbs and deletes that folder. Questions or security concerns: [open an issue](https://github.com/jcraigk/nerdflair/issues).


## Troubleshooting

| Problem | What to do |
|---------|------------|
| **The status line doesn't appear** | Restart Claude Code. If it's still missing, check that `jq --version` works, then run `/nerdflair install` again; it keeps your settings |
| **Icons show as boxes or question marks** | Select a Nerd Font in your terminal's settings; installing the font isn't enough. See [Prerequisites](#prerequisites) |
| **Icons look too big or overlap** | Use the Mono variant of the font, such as `JetBrainsMono Nerd Font Mono` |
| **No chimes** | Run `/nerdflair info` and check that the volume isn't 0. The Stop chime skips turns under 30 seconds; `/nerdflair chime-long-turn off` plays it every time. Linux needs `paplay` |
| **Colors are hard to read** | Pick a theme made for your background with `/nerdflair theme`. If `random` picks the wrong kind, set `/nerdflair background light` or `dark` |
| **No turn stats** | Check that `/nerdflair footer-style` isn't `disabled`. They need a Claude Code build that loads plugin hooks modules, so update Claude Code if it's old |
| **The MCP list shows connectors you removed** | Send a message: the list corrects itself after the session's first request. On builds without hooks modules, hide them with `/nerdflair mcp-hide <name>` |

Still stuck? [Open an issue](https://github.com/jcraigk/nerdflair/issues) with your terminal, your operating system and the output of `/nerdflair info`.


## Update

```
/plugin marketplace update nerdflair
```

This fetches the latest release and updates the installed plugin. From a shell it takes two commands: `claude plugin marketplace update nerdflair`, then `claude plugin update nerdflair@nerdflair`.

Restart Claude Code after updating. The statusline picks up the new version on its own.

Coming from 1.3.0 or earlier? Run `/nerdflair install` once after updating. Those versions pointed the statusline at a specific plugin version's folder; install switches it to the launcher, which follows updates from then on. Your settings are kept.


## Uninstall

```
/nerdflair uninstall
/plugin uninstall nerdflair
```

`/nerdflair uninstall` removes nerdflair's statusline, spinner verbs, and data from `~/.claude/`. `/plugin uninstall` removes the plugin itself. Restart Claude Code after uninstalling.


## Credits

All 20 chime styles were made by [Justin Craig-Kuhn](https://github.com/jcraigk). NerdFlair, chimes included, is released under the [MIT License](LICENSE).
