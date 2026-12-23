---
name: nerdflair
description: Configure or install the nerdflair statusline. Use when user asks to set up, setup, install, configure, toggle, or change the statusline layout, mode, terminal-bell, chimes, color theme, color-palette, spinner-verbs, width, or MCP server names shown.
allowed-tools:
  - Bash
  - Read
  - Write
  - Edit
  - AskUserQuestion
disable-model-invocation: true
---

Configure the nerdflair statusline. This skill handles both first-time install and ongoing configuration.

Base directory for this skill: $CLAUDE_PLUGIN_ROOT

## First: check what the user asked for

If the user provided arguments (e.g., `/nerdflair install`, `/nerdflair layout full`), handle that request directly using the **Install** or **Configure** sections below.

If the user invoked `/nerdflair` with NO arguments, first run `info` to get the current state, then display a complete command reference showing current settings and all available commands. Format it like a CLI help page:

1. Show current settings from `info` output as a formatted summary
2. List ALL available commands alphabetically with their current values and what they do:

```
nerdflair

Current settings:
  layout: full   width: auto
  terminal-bell: on   chimes: on (BalladPiano)   theme: default   background: auto (dark)   footer-style: default   footer-align: left
  mcp-list: compact

Commands:
  /nerdflair background [auto|dark|light]  Which themes random picks from
  /nerdflair chime-context [1-100|off]  Chime once when context nears auto-compact (default 80)
  /nerdflair chime-events       Show/toggle which events play chimes
  /nerdflair chime-long-turn [seconds|off]  Chime on Stop only after long turns (default 30; off = every turn)
  /nerdflair chime-session [style] Set chime for this session only (plays preview)
  /nerdflair chime-style [style]   Set or cycle global chime style (random, BalladPiano, ...)
  /nerdflair chime-volume [0-100]  Set chime volume (0 = muted)
  /nerdflair footer-align [left|center|right]  Where the turn footer's stats sit (default left)
  /nerdflair footer-style [style]  List the turn footer's styles, or set one (default, ..., disabled)
  /nerdflair info                Show current settings without changing anything
  /nerdflair install             Install or upgrade (font check, settings.json; preserves settings)
  /nerdflair layout [mode]      Set or cycle layout (full, compact, minimal)
  /nerdflair mcp-alias [name display]  List MCP overrides, or show a server under another name
  /nerdflair mcp-hide <name>    Leave an MCP server out of the statusline list
  /nerdflair mcp-list [style]   Toggle or set the MCP list (compact, or grouped by source)
  /nerdflair mcp-show <name>    Remove an alias or hide for an MCP server
  /nerdflair spinner-verbs      Toggle custom spinner verbs on/off (or: enable | disable)
  /nerdflair terminal-bell      Toggle terminal bell on/off (tab indicator)
  /nerdflair theme [name|random]  List the color themes, or set one (random: one per session)
  /nerdflair theme-session <name>  Set the theme for this session only
  /nerdflair uninstall           Remove nerdflair from settings and clean up data
  /nerdflair width [auto|50-150]   Set layout width
```

Stop after displaying the help. Do NOT prompt the user or use AskUserQuestion — just print the settings and commands, then wait for the user to run a command themselves.

## Install

### Step 0: Check jq

`jq` is **required** -- the statusline and configurator parse JSON with it, and the install script exits immediately if it's missing.

```bash
command -v jq >/dev/null 2>&1 && echo "jq found" || echo "jq MISSING"
```

**If found:** Continue to Step 1.

**If missing:** Use AskUserQuestion with header "jq":

**Question:** "nerdflair requires jq to run. How would you like to install it?"

**Options:**
1. **Homebrew (recommended)** - "Install jq via brew (macOS)"
2. **apt** - "Install jq via apt (Debian/Ubuntu)"
3. **Skip for now** - "I'll install jq later (the statusline won't run without it)"

Handle each response:
- **Homebrew:** Run `brew install jq`, then continue to Step 1.
- **apt:** Run `sudo apt install jq`, then continue to Step 1.
- **Skip for now:** Warn that the statusline will not render until jq is installed, then stop (do not run the install script -- it will fail).

### Step 1: Check Nerd Font

A Nerd Font is **required** -- the progress bar, icons, and Powerline caps all use Nerd Font glyphs. Without one, the statusline renders as broken boxes.

```bash
find ~/Library/Fonts /Library/Fonts ~/.local/share/fonts ~/.fonts /usr/share/fonts -maxdepth 2 -iname '*nerd*' 2>/dev/null | head -5
```

**If fonts are found:** Tell the user and continue to Step 2.

**If no fonts found:** Use AskUserQuestion with header "Nerd Font":

**Question:** "nerdflair requires a Nerd Font for icons and the progress bar. How would you like to install one?"

**Options:**
1. **Homebrew (recommended)** - "Install JetBrains Mono Nerd Font via brew"
2. **I already have one** - "My terminal is already configured with a Nerd Font"
3. **Skip for now** - "I'll install a font later (statusline will look broken)"

Handle each response:
- **Homebrew:** Run `brew install --cask font-jetbrains-mono-nerd-font`, then continue to Step 1b.
- **I already have one:** Continue to Step 1b.
- **Skip for now:** Warn that icons will render as boxes, then skip to Step 2.

### Step 1b: Configure the terminal font

Installing a font only puts the files on disk -- the user must also select it in their terminal app. Use AskUserQuestion with header "Terminal Font Setup":

**Question:** "Which terminal are you using? I'll give you the exact steps to activate the Nerd Font."

**Options:**
1. **iTerm2**
2. **Terminal.app**
3. **Warp**
4. **Ghostty**
5. **VS Code integrated terminal**
6. **Other / I'll figure it out**

Give terminal-specific instructions based on their selection:

- **iTerm2:** Open Settings (Cmd+,), go to Profiles, then Text, and pick "JetBrainsMono Nerd Font" under Font. If you have multiple profiles, update the one marked as Default.
- **Terminal.app:** Open Settings (Cmd+,), go to Profiles, select your active profile, click "Change..." under Font, pick "JetBrainsMono Nerd Font", set your preferred size, and click Done.
- **Warp:** Open Settings (Cmd+,), go to Appearance, and set "Terminal font" to "JetBrainsMono Nerd Font".
- **Ghostty:** Add `font-family = JetBrainsMono Nerd Font` to `~/.config/ghostty/config` (create the file if it doesn't exist), then restart Ghostty.
- **VS Code integrated terminal:** Open Settings (Cmd+,), search "terminal font", and set **Terminal: Integrated: Font Family** to `JetBrainsMono Nerd Font`. Alternatively, add `"terminal.integrated.fontFamily": "JetBrainsMono Nerd Font"` to your `settings.json`.
- **Other:** Tell the user to find their terminal's font settings and select "JetBrainsMono Nerd Font" (or whichever Nerd Font they installed).

If the user prefers smaller icons in any terminal, suggest the Mono variant `JetBrainsMono Nerd Font Mono` (installed by the same cask), which fits every icon in one cell.

After giving instructions, tell the user they can verify with `echo ""` -- if they see a box or question mark instead of an icon, the font isn't active yet.

### Step 2: Initialize state and configure statusLine

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" install
```

This is idempotent: on first install it creates state with defaults; on upgrade it preserves existing settings. It also copies `scripts/launcher.sh` to `~/.claude/nerdflair/statusline.sh` and points the `statusLine` entry in `~/.claude/settings.json` at that copy (absolute, quoted path). The launcher finds the current plugin version on every refresh, so later plugin updates apply without re-running install.

Before running, check if a **non-nerdflair** statusLine is already configured:

- If `statusLine` is **absent or already points to nerdflair** (command contains `nerdflair`): proceed.
- If `statusLine` **exists and points to something else**: warn the user that a different statusline is configured and use AskUserQuestion to ask whether to replace it. Show the current command. If they decline, skip this step.

### Step 3: Enable spinner verbs

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" spinner-verbs enable
```

This loads the custom thinking/spinner phrases from `assets/text/spinners.txt` into `~/.claude/settings.json`. If existing non-nerdflair spinner verbs are present, they are backed up first. If nerdflair verbs are already installed, they are refreshed in place (no backup needed).

### Step 4: Verify and summarize

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" info
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" chime-events
```

Display a summary table of settings from the `info` output. Format the table as follows:
- Bold the **Setting** and **Value** column headers
- Title-case the values (e.g. "Full", "NerdFlair Default", "On", "Auto", "Random (per session)") for readability
- Alphabetize the rows by setting name
- For chime events, list the actual enabled event names (from the `chime-events` output) instead of just a count
- Do NOT include a "Font" row (we only check for fonts to help install -- we can't tell which font the terminal is actually using)
- Do NOT include the statusline command path

Tell the user to restart Claude Code for the changes to take effect.

## Configure

Run the appropriate command based on what the user asked for. After running it, briefly confirm the change. The effect is visible on the next statusline render.

### Examples

Cycle to the next layout:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" layout
```

Set layout directly:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" layout full
```

Cycle chime style (random, then BalladPiano, DelicateBells, and so on):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" chime-style
```

Set chime for this session only (plays SessionStart sound):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" chime-session Vibraphone
```

List available session chime styles (no argument):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" chime-session
```
When the user runs `/nerdflair chime-session` with no argument, run the command above to get the numbered list,
then use AskUserQuestion to let them pick a style (use the numbered style names as options).
After they choose, run `chime-session <name>` or `chime-session <number>` to apply it.

Set chime volume (0 = muted, 100 = full):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" chime-volume 50
```

Chime and ring on Stop only after turns of 60 seconds or more (`off` = every turn):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" chime-long-turn 60
```

Chime once when context is 90% of the way to auto-compact (`off` = never):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" chime-context 90
```

List the color themes, dark and light, marking the current one:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" theme
```

Set a theme, or `random` for a different one each new session:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" theme nord
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" theme random
```

Set the theme for the current session only:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" theme-session dracula
```

Tell random which background to pick themes for (auto works it out):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" background light
```

List the turn footer's styles, or set one:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" footer-style
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" footer-style fade
```

Set where the turn footer's stats sit on the row:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" footer-align center
```

Toggle terminal bell on/off (tab indicator on Notification, PermissionRequest, Stop):
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" terminal-bell
```

Set width:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" width 60
```

Reset width to auto:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" width auto
```

Show current settings without changing anything:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" info
```

### Layout
- **layout**: cycles or sets the statusline mode
  - **full**: 3 rows: folder, branch, model and output style; the context bar; MCP servers, session time and cost
  - **compact**: 2 rows: the first row of full, then the context bar with the cost folded into its label
  - **minimal**: 1 row: the first row of full with a context percentage pill
- Cycle order: full, compact, minimal, then back to full

### Width
- **width**: sets the layout width (50-150, or "auto")
  - **auto** (default): the terminal width (`$COLUMNS`) less the 4 columns Claude Code keeps beside the status line (and twice any `statusLine.padding`), at least 50 and with no upper limit
  - **50-150**: fixed row width in columns, the bar's end caps included

### Terminal Bell
- **terminal-bell**: toggles the terminal bell (BEL character) on/off (default: on)
  - The BEL fires on 3 hard-coded events only: **Notification**, **PermissionRequest**, **Stop**
  - Shows a tab indicator in terminals that support BEL (Ghostty, iTerm2, Terminal.app, Kitty, WezTerm, etc.)
  - The bell events are not user-configurable (use **chime-events** to control which events play audio)

### Chimes
- **chime-volume**: sets the chime playback volume (0-100, default 60)
  - **0** = muted (no audio plays)
  - Affects all sessions (plugin-wide setting)
  - Shown in the statusline next to chime style when not the default 60%
- **chime-style**: cycles through audio styles (run `ls "$CLAUDE_PLUGIN_ROOT/assets/audio/"` to discover available styles; "random" is always an option)
  - "random" picks a style per session (locked to session_id, persists across context clears)
  - Each style has per-event sounds (Notification, PermissionRequest, Stop, etc.)
- **chime-session**: set the chime style for the current session only (does not change global setting)
  - Overrides the global `chime-style` (or the random pick) for this session
  - Plays the SessionStart sound immediately so you can hear the style
  - Resets when the session ends (session file is cleaned up)
  - No argument: lists available styles numbered (use AskUserQuestion to let user pick)
  - With argument: set directly by name or number: `chime-session Vibraphone` or `chime-session 19`
- **chime-events**: user-configurable list of events that play audio chimes (default: Notification, PermissionRequest, PreCompact, SessionEnd, SessionStart, Stop)
  - Available events: Notification, PermissionRequest, PreCompact, SessionEnd, SessionStart, Stop, UserPromptSubmit
  - Toggle individual events with `chime-events <EventName>`
- **chime-long-turn**: seconds a turn must run before Stop plays its chime and rings the terminal bell (default: 30; `off` or 0 = every turn)
  - Quick back-and-forth stays quiet; a turn you walked away from still chimes when it finishes
  - Uses the style's normal Stop sound, so there is nothing new to pick
  - Timed from the prompt submit; a turn whose start wasn't recorded chimes as before
  - Takes 0-86400 seconds, or `off`
- **chime-context**: percent of the way to auto-compact at which the session's PreCompact chime plays once as a heads-up (default: 80; `off` or 0 = never)
  - Measured like the minimal layout's pill: against the compaction marker, or the whole window when auto-compact is off
  - Plays once per crossing; compaction drops usage back under it and re-arms it
  - Silent when chime-volume is 0
- `chime_sound` (state.json only, default `Glass`): macOS system sound played when the active style has no file for an event

### Spinner Verbs
- **spinner-verbs**: toggle nerdflair's custom spinner/thinking text on or off
- The shimmering text shown while Claude is working (e.g. "Thinking...", "Reasoning...")
- When enabled, loads verbs from `$CLAUDE_PLUGIN_ROOT/assets/text/spinners.txt` (one per line) into `~/.claude/settings.json`
- When disabled, removes the `spinnerVerbs` field from settings (restores Claude Code defaults)
- Users can also edit `assets/text/spinners.txt` directly to customize the verb list
- Changes require a Claude Code restart to take effect
- **spinner-verbs** (no args): toggle on/off
- **spinner-verbs enable**: enable nerdflair verbs
- **spinner-verbs disable**: disable (restore defaults)

Examples:
```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" spinner-verbs
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" spinner-verbs enable
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" spinner-verbs disable
```

### Color Themes
- A theme colors the whole status line (folder, branch, model, style, edits, diff, context bar, MCP list, time, cost) and the turn stats line. Each is a JSON file in `assets/themes/`.
- **Dark terminals:** `default` (NerdFlair Default, the default: nerdflair's original full-color look), `muted` (the default's hues, desaturated), `mono` (grayscale), `dracula`, `nord`, `gruvbox-dark`, `catppuccin-mocha`, `tokyo-night`, `rose-pine`, `one-dark`, `solarized-dark`, `ocean` (all blues), `ember` (all reds and oranges), `forest` (all greens), `synthwave` (neon pink and cyan), `high-contrast` (pure colors, white text)
- **Light terminals:** `solarized-light`, `gruvbox-light`, `catppuccin-latte`, `rose-pine-dawn`, `tokyo-night-light`, `paper` (grayscale), `sepia` (all browns), `arctic` (all icy blues)
- **theme random**: each new session picks a theme for the terminal's background, avoiding the last few picks, and keeps it until the session ends. Setting a theme by name applies to the current session at once.
- **background**: `auto` (the default) follows Claude Code's own theme setting, then the terminal's `COLORFGBG`, then assumes dark; `dark` or `light` overrides it. Only random uses it: a theme set by name is used whatever the background.
- `color-palette` and `color` are older names for `theme`.

### Footer Styles
- How the turn stats line sits on its row: the stats in the theme's colors, on Claude Code's own prompt background (`#373737` on dark themes, `#f0f0f0` on light) so it matches the prompt row. The styles: `default` (the stats with no background), `stripe` (a full-width stripe), `bar` (a full-width bar with rounded ends, like the context bar), `pill` (one rounded pill around the stats), `pills` (a pill per stat, tinted toward its color), `solid` (a solid pill per stat with dark text), `fade` (a stripe that fades out to the right), `disabled` (no NerdFlair footer; Claude Code draws its own turn line). `none`, the default style's old name, still sets `default`.
- **footer-align**: where the stats sit on the row, `left` (the default), `center` or `right`, and they stay there as the terminal is resized. In the full-width styles they move within the background; the pill styles move across the row. `fade` always draws left, as its fade starts behind the stats.
- A new style or alignment shows from the next turn.

### MCP List
- The full layout's third row lists MCP servers in one alphabetized list behind the plug icon (compact, the default), with connectors needing re-auth dimmed at the end. With `mcp-list grouped` they are grouped by source instead: terminal for local servers, plug for plugin servers, cloud for claude.ai connectors, clicking mouse cursor for built-ins (Chrome). Connectors are taken from the session's live tool list, so removed or disconnected ones drop out; connectors needing re-auth appear dimmed at the end of the cloud group and are dropped first when space is short.
- **mcp-list**: toggles between `compact` (the default, every server in one list behind the plug icon) and `grouped` (a list per source, each with its own icon); `mcp-list compact|grouped` sets it directly
- **mcp-alias** (no args): list current overrides
- **mcp-alias <name> <display>**: show a server under another name
- **mcp-hide <name>**: leave a server out of the list (and its count)
- **mcp-show <name>**: remove the alias or hide
- `<name>` is the server's configured name or the name the statusline shows, in any case (e.g. `slack`, `Cal`, `Chrome`, `Gusto DEMO`). Quote names with spaces.
- Well-known servers declared in lowercase show their brand spelling by default (`slack` as Slack, `github` as GitHub), Google Calendar shows as Cal; an alias overrides that.

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" mcp-list grouped
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" mcp-alias Expedia Trips
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" mcp-hide "Gusto DEMO"
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" mcp-show Expedia
```

### Uninstall
- **uninstall**: removes all nerdflair traces from `~/.claude/`
  - Removes `spinnerVerbs` from `~/.claude/settings.json`
  - Removes `statusLine` from `~/.claude/settings.json` when it is nerdflair's (another tool's statusline is left alone)
  - Removes `~/.claude/nerdflair/` directory (state, sessions, caches and the launcher)
  - The plugin files themselves remain in place — disable or remove the plugin from Claude Code settings to fully remove

```bash
bash "$CLAUDE_PLUGIN_ROOT/scripts/nerdflair.sh" uninstall
```

### Legacy command aliases
Older names still work and map onto the commands above: `bell` (terminal-bell), `chimes` (toggle mute), `bell-sound` / `audio-style` (chime-style), `audio-events` (chime-events), `volume` (chime-volume), `spinner` (spinner-verbs), `color-palette` and `color` (theme), `-w` / `--width` (width), and a bare layout name such as `/nerdflair compact` (layout). Prefer the canonical names in new instructions.
