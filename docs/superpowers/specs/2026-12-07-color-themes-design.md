# Color themes

## Intent

Give each user a color look that fits their taste. Today nerdflair has three
palettes (vibrant, muted, mono), all tuned for dark terminals. Themes widen
that into a family of predefined looks, light terminals included, chosen with
one command. A `random` option gives each new session its own theme, kept for
the life of the session, the way random chimes already work.

Themes are colors only. They are independent of chime styles.

## Goals

- A set of predefined themes, each marked dark or light, modeled on popular
  open-source terminal color schemes, plus nerdflair's own vibrant, muted and
  mono (tweaked where needed to sit well in the family).
- A theme may recolor every part of the status line: row 1 (folder, branch,
  model, output style, edits, diff), the context bar (fill, track, label), the
  minimal layout's context pill, row 3 (MCP, time, cost, chime label) and the
  turn footer (tokens, time, cost).
- `random`: each new session picks a theme matching the user's background,
  avoiding recently used ones, and keeps it.
- A per-session override, as `chime-session` does for chimes.
- One source of truth for theme colors, shared by the bash status line and the
  TypeScript footer.

## Non-goals

- User-defined themes. The file format makes them possible later; this work
  does not document, validate or support them.
- Changing the terminal's own background. nerdflair only sets text colors and
  the context bar's fills.
- Detecting the terminal background color directly (OSC 11 queries need a TTY
  the status line does not have).

## Anti-goals

- A theme that is unreadable on the background it is offered for.
- `random` handing a light-terminal user a dark theme, or the reverse.
- Theme colors drifting between the status line and the footer.
- A noticeably slower render.

## Constraints

- Bash 3.2 (macOS `/bin/bash`): no associative arrays, no `${var,,}`.
- `jq` is already a hard dependency and already runs several times per render.
- Existing users keep their current look after upgrading: a stored
  `"color": "muted"` must render as the muted theme.
- Truecolor escapes, as today.
- Theme names that are scheme names (Dracula, Nord, ...) refer to open-source
  color schemes; nerdflair borrows their palettes, not any branding.

## Approaches

Decided with the user before this document. For light terminals:

1. **Each theme is either dark or light (chosen).** Random picks only themes
   matching the background. Schemes with official light and dark versions
   appear as two themes (Solarized Dark, Solarized Light). Faithful to the
   real schemes, half the upkeep of option 2.
2. Every theme in a dark and a light version, the background picking one.
   Rejected: doubles the color work and means inventing light versions for
   schemes that have none (Dracula, Nord).

For where theme colors live:

- **A.** Bash `themes.sh` plus a matching TypeScript table. Rejected: every
  theme in two places, bound to drift.
- **B. One JSON file per theme in `assets/themes/` (chosen).** The status line
  loads it with one `jq` call; the footer reads the same file. Adding a theme
  is dropping in a file. Costs a one-time refactor of the renderer's color
  names into roles.
- **C.** Bash table with a build step generating TypeScript. Rejected: the
  project has no build step and should not gain one for this.

## Design

### Theme files

`assets/themes/<id>.json`, where `<id>` is the command-line name
(`catppuccin-mocha`). Each file:

```json
{
  "name": "Catppuccin Mocha",
  "background": "dark",
  "colors": {
    "folder": "#89b4fa",
    "branch": "#cba6f7",
    "model": "#94e2d5",
    "style": "#a6e3a1",
    "edits": "#f9e2af",
    "diff_plus": "#a6e3a1",
    "diff_minus": "#f38ba8",
    "diff_bracket": "#45475a",
    "mcp": "#f5c2e7",
    "mcp_auth": "#6c7086",
    "time": "#b4befe",
    "cost": "#a6e3a1",
    "tokens": "#89dceb",
    "dim": "#585b70",
    "bar_low": "#313244",
    "bar_mid": "#a6e3a1",
    "bar_high": "#fab387",
    "bar_peak": "#f38ba8",
    "bar_track": "#1e1e2e",
    "bar_beyond": "#11111b",
    "bar_text": "#6c7086",
    "bar_text_covered": "#11111b",
    "logo": "#cba6f7",
    "pill_text": "#11111b"
  }
}
```

(Colors illustrative.) Roles map onto today's variables:

| Role | Today |
|---|---|
| folder | `BLUE` |
| branch | `MAGENTA` |
| model (also effort, thinking, fast) | `CYAN` |
| style | `STATE_COLOR` |
| edits | `MUSTARD` |
| diff_plus, diff_minus, diff_bracket | `DIFF_PLUS`, `DIFF_MINUS`, `DIFF_BRACKET` |
| mcp, mcp_auth | `MCP_COLOR`, `MCP_AUTH_COLOR` |
| time (API time, chime label, footer time) | `MAUVE` |
| cost (status line and footer) | `COST_GREEN` |
| tokens (footer only) | footer's steel teal |
| dim | `DIM` |
| bar_track | `EMPTY_BG` / `EMPTY_FG`, and the peak of the empty bar's logo glow (`_lg_peak_*`) |
| bar_beyond | `_COMPACT_EMPTY_BG`, the empty zone past the auto-compact mark, and the dark centre of the logo glow (`_lg_dark_*`) |
| bar_text | `LIGHT_FG` |
| bar_text_covered | `LABEL_COVERED_FG` |
| logo | `_NF_BRAND_COLOR` |
| pill_text | `_PILL_TEXT_FG`, the minimal layout pill's label |
| bar_low, bar_mid, bar_high | the 10 `TIER_BG`/`TIER_FG` steps (bar caps and the minimal pill) |
| bar_low, bar_mid, bar_high, bar_peak | the full bar's per-cell `GRAD_BG_*` ramp |

The 10 hand-tuned tiers become a blend: tiers 0 to 5 run from `bar_low` to
`bar_mid`, tiers 6 to 9 from `bar_mid` to `bar_high`, in integer RGB math. The
full bar's per-cell ramp is built the same way over its 10 steps, except that
its last step is `bar_peak`, so vibrant keeps its red at the compaction mark
(today's (200,55,50)). `bar_low` sits close to `bar_track` so a nearly empty
bar barely shows, as today. On light themes `bar_beyond` is a shade darker
than the light track, so the zone past compaction still reads as "beyond".
vibrant, muted and mono are re-expressed this way; small shifts from today's
hand-tuned steps are acceptable as long as each keeps its character
(vibrant's green to gold to orange to red, mono's gray ramp).

### Theme set

Dark (11): `vibrant` (default), `muted`, `mono`, `dracula`, `nord`,
`gruvbox-dark`, `catppuccin-mocha`, `tokyo-night`, `rose-pine`, `one-dark`,
`solarized-dark`.

Light (6): `solarized-light`, `gruvbox-light`, `catppuccin-latte`,
`rose-pine-dawn`, `tokyo-night-day`, `paper` (nerdflair's own grayscale light
theme, the light counterpart of mono).

Each scheme's roles are drawn from that scheme's published palette: its blue
for folder, purple or magenta for branch, cyan or teal for model, its green
and red for the diff, and so on, so a user of that scheme recognizes it. Light
themes need darker, more saturated text colors and a light `bar_track`; the
bar fill stops stay readable against the label text.

### Settings

State file (`~/.claude/nerdflair/state.json`):

- `theme`: a theme id or `random`. Default `vibrant`. Migration: when `theme`
  is absent, take it from the legacy `color` field (`vibrant`, `muted`,
  `mono`; legacy `default` already maps to `vibrant`). `color` is no longer
  written.
- `background`: `auto`, `dark` or `light`. Default `auto`.
- `theme_recent`: the last few random picks, like `chime_recent_styles`.

`auto` resolves in order:

1. Claude Code's own `theme` setting in `~/.claude.json`: `light`,
   `light-daltonized` and `light-ansi` mean light; `dark`, `dark-daltonized`
   and `dark-ansi` mean dark.
2. Otherwise (Claude Code's `auto`, a custom theme, or no setting), the
   `COLORFGBG` environment variable when the terminal sets it: a background
   field of 7 or 15 means light, any other value dark.
3. Otherwise dark.

macOS's system appearance is deliberately not used: many people run a dark
terminal on a light desktop or the reverse. Users whose background `auto`
gets wrong set `background light` or `background dark`; the README says so.

### Commands

- `/nerdflair theme`: lists the themes, grouped dark and light, marking the
  current one.
- `/nerdflair theme <id|random>`: sets it, and takes effect in the current
  session at once: it clears the current session's `theme` key (the session
  `nerdflair.sh` already knows as `last_session`, as `chime-session` uses), so
  the new setting shows on the next render. With `random`, the current session
  draws a fresh pick on its next render. Other open sessions keep their
  themes until they restart.
- `/nerdflair theme-session <id>`: this session only, as `chime-session`.
- `/nerdflair background <auto|dark|light>`: sets the background used by
  `random`.
- `color-palette` stays as an alias of `theme` so existing muscle memory and
  docs links work; `info` and help show `theme`.
- `info` shows the theme (and the resolved one when `random`) and background.

An explicitly chosen theme is used whatever the background; only `random`
filters by it.

### Random and per-session themes

`hooks/bell.sh` already picks a random chime at SessionStart and writes
`sessions/<id>` as `{"chime": "..."}`. It also picks the theme there when
`theme` is `random`: candidates are themes whose `background` matches the
resolved background, minus `theme_recent` (falling back to all matching
themes), and writes `{"chime": "...", "theme": "..."}`. `theme-session`
writes the same key.

A `theme-session` override and a random pick are both stored as the session's
`theme` key; nothing needs to tell them apart, because `theme <id>` simply
replaces the current session's key either way.

The status line resolves the theme in order: the session file's `theme`, then
the state file's `theme` (when not `random`), then `vibrant`. A session that
started before random was chosen, or whose file has no theme yet, renders
with a theme picked on the spot by the same rule and saved to its session
file, so it stays put.

### Status line loading

`statusline.sh` resolves the theme id, validates it against
`^[a-z0-9-]+$` (it becomes a path), and loads
`assets/themes/<id>.json` with one `jq` call that emits the role colors as
`R;G;B` triples; bash builds the escapes. A missing or malformed file falls
back to `vibrant`. The palette `if/elif` blocks at lines ~503, ~1785, ~1854
and the `case` at ~1930 go away.

### Footer

`hooks/register.tsx` resolves the session's theme the same way: the session
file (`$.session.id()`), then the state file, then `vibrant`; reads
`${$.plugin.root}/assets/themes/<id>.json`; and colors tokens, time and cost
with its `tokens`, `time` and `cost` roles. The hard-coded `PALETTES` table in
`footer-format.ts` goes away. Read failures fall back to vibrant's colors,
embedded as the only constant.

### Previews and docs

- `scripts/screenshot.sh` gains a theme gallery for a new
  `assets/images/preview-themes.png` (each theme's three rows, labelled, dark
  themes on black and light themes on white). `preview-variations.png` keeps
  showing layouts.
- README: Features lists themes; the command table gains `theme`,
  `theme-session`, `background`; a collapsible section shows the theme
  gallery.
- `SKILL.md` and CHANGELOG updated.

### Tests

- Bash: every theme file parses and defines every role with a valid hex
  color; migration from `color`; `theme`, `theme-session`, `background`
  commands; random picks only matching-background themes and avoids recent
  ones; the session file's theme wins; an invalid or missing theme falls back
  to vibrant; the rendered row 1 uses the theme's folder color.
- Plugin: the footer uses the session theme's colors, then the state file's,
  then vibrant's.

## Left to the builder

- Exact colors for each theme from its published palette, and readability
  tuning for light themes.
- Whether the theme gallery screenshot also shows the minimal pill.
- The blend math and how closely vibrant, muted and mono match their current
  hand-tuned steps.
- How many recent picks `theme_recent` keeps.
- Light-background rendering for the theme gallery screenshot.
