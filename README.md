<p align="center">
  <img src="assets/images/nerdflair-logo.png" alt="NerdFlair logo" width="450" />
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

```
/plugin marketplace add jcraigk/nerdflair
/plugin install nerdflair@nerdflair
/nerdflair install
```

Restart Claude Code after install for the changes to take effect.


## Features

- **3 layout modes:** full (3 rows), compact (2 rows), minimal (1 row)
- **Context bar:** its color deepens as context fills, from green to orange in the default theme. The bar spans the auto-compact window (400K on 1M models by default, or whatever `/autocompact`, `autoCompactWindow` or `CLAUDE_CODE_AUTO_COMPACT_WINDOW` set), with a marker where compaction fires; with auto-compaction off it spans the full context and the marker hides
- **24 color themes:** 16 for dark terminals and 8 for light ones, each coloring the whole status line and the turn stats, or `random` for a new one each session (see [Color Themes](#color-themes))
- **Custom spinner verbs:** 150 themed thinking/working phrases
- **Turn stats:** the line that closes each turn shows its tokens in and out, generation speed, how long it ran and its cost, with the status line's icons, in the theme's colors, on Claude Code's own prompt background. By default the stats sit at the left with no background; six more footer styles (a bar, a stripe, a fade, one pill, a pill per stat, or solid pills), left, center or right alignment, and `disabled` (Claude Code's own turn line instead) change that (terminal only, on Claude Code builds that load plugin hooks modules)
- **Terminal bell**: (tab indicator) on Notification, PermissionRequest, and Stop events
- **Audio chimes (macOS, Linux)**: 20 styles, configurable per-event, adjustable volume. The Stop chime and bell wait for turns of 30 seconds or more, and a heads-up chime plays once as context nears auto-compact
- **Project folder display:** always shows the launch directory, not the current subdirectory or worktree Claude may have moved to
- Git branch, files edited, and lines added/removed
- **Multi-repo folders and worktrees:** launched in a folder that wraps several repos, the branch segment shows each repo that is off `main` as `repo:branch` (collapsing to "N branches", or "N repos" when all are on `main`); in a linked worktree the branch gets a tree icon
- Model name, followed by reasoning effort, extended thinking and fast mode (`xhigh~think~fast`) and the output style behind a speech bubble icon (`Explain`), which condense to icons and then hide on narrow terminals
- Active MCP servers in one list, with connectors waiting on authentication dimmed at the end, or grouped by source with a glyph each (local, plugin, claude.ai connector, built-in) via `mcp-list grouped`
- Session cost and API duration
- Chime style label (shown for the random style before any cost is incurred)


## Color Themes

The default is **NerdFlair Default**, the look nerdflair has always had. Some themes follow popular editor schemes, each with its own context bar colors; others rework the whole look, down to a single color.

| | Dark terminals | Light terminals |
|---|---|---|
| **nerdflair originals** | `default` (NerdFlair Default), `muted`, `mono` | `paper` (grayscale) |
| **Editor schemes** | `catppuccin-mocha`, `dracula`, `gruvbox-dark`, `nord`, `one-dark`, `rose-pine`, `solarized-dark`, `tokyo-night` | `catppuccin-latte`, `gruvbox-light`, `rose-pine-dawn`, `solarized-light`, `tokyo-night-light` |
| **Single color** | `ocean` (blues), `ember` (reds and oranges), `forest` (greens) | `sepia` (browns), `arctic` (icy blues) |
| **Bold** | `synthwave` (neon pink and cyan), `high-contrast` (pure colors, white text) | |

Set one with `/nerdflair theme <name>`. With `/nerdflair theme random`, each new session picks a theme for your terminal's background and keeps it until the session ends.

![nerdflair themes](assets/images/preview-themes.png)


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

Use the `/nerdflair` command to configure the statusline:

Try `/nerdflair theme` to see the color themes, then `/nerdflair theme nord` (or any other) to switch, `/nerdflair theme default` to go back, or `/nerdflair theme random` for a different one each session. Random picks themes for your terminal's background, working it out from Claude Code's own theme setting or, failing that, from the terminal; if it hands you dark themes on a light terminal, run `/nerdflair background light` (or `dark` for the reverse).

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
- **Hooks Module** (`hooks/register.tsx`) — Loaded by Claude Code builds that support plugin hooks modules. Times each turn and its requests, and draws the turn stats on the line that closes the turn.

All settings persist in `~/.claude/nerdflair/state.json`. Each color theme is a JSON file in `assets/themes/`, read by both the renderer and the hooks module. Per-session data (chime style, and the theme when it is random) is stored as JSON in `~/.claude/nerdflair/sessions/` and cleaned up automatically. Git status is cached for a few seconds in `~/.claude/nerdflair/cache/`.


## Update

```
/plugin update nerdflair
```

Restart Claude Code after updating. The statusline picks up the new version on its own.

Coming from 1.3.0 or earlier? Run `/nerdflair install` once after updating. Those versions pointed the statusline at a specific plugin version's folder; install switches it to the launcher, which follows updates from then on. Your settings are kept.


## Uninstall

```
/nerdflair uninstall
/plugin uninstall nerdflair
```

`/nerdflair uninstall` removes nerdflair's statusline, spinner verbs, and data from `~/.claude/`. `/plugin uninstall` removes the plugin itself. Restart Claude Code after uninstalling.
