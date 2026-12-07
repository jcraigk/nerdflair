# Color Themes Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the three hard-coded palettes with 17 predefined color themes (dark and light), chosen by `/nerdflair theme`, with a `random` option that gives each session its own theme, shared by the status line and the turn footer.

**Architecture:** Each theme is `assets/themes/<id>.json` holding a background (`dark`/`light`) and 24 role colors. A new `scripts/theme.sh` (sourced by `statusline.sh`, `nerdflair.sh` and `bell.sh`) lists, resolves and loads themes; the renderer's color variables are filled from the loaded roles instead of `if/elif` palette blocks. The footer module reads the same file.

**Tech Stack:** bash 3.2, jq, TypeScript hooks module (`claude-code` API), `claude plugin test`.

**Spec:** `docs/superpowers/specs/2026-12-07-color-themes-design.md`

## Global Constraints

- Bash 3.2 compatible: no associative arrays, no `${var,,}`, no `mapfile`.
- Theme ids match `^[a-z0-9-]+$` before they are used in a path; anything else falls back to `vibrant`.
- vibrant, muted and mono keep today's exact text colors for every non-bar role (existing renderer tests assert those escape codes and must keep passing unchanged).
- Default theme `vibrant`; default background `auto`.
- Legacy `"color"` in state migrates to `theme`; `color` is no longer written.
- No arrow characters in copy, comments or docs. Commit messages are one line, no Co-Authored-By.
- Before every commit: `bash tests/test-nerdflair.sh` and `claude plugin test .` pass; `claude plugin validate .` reports no TS errors.
- User-facing changes go in `CHANGELOG.md` under `## Unreleased`.

## Review Focus

1. A theme file that is missing, unreadable or lacks a role: the status line renders in vibrant, never blank or with broken escapes. (Task 2 test.)
2. A session file written by an older nerdflair (`{"chime":"X"}`, no `theme`) while the theme is `random`: the session gets a pick on its first render and keeps it on the next. (Task 4 test.)
3. `random` with a light background where every light theme is in `theme_recent`: still picks a light theme, never a dark one. (Task 4 test.)
4. `/nerdflair theme <id>` mid-session after `random`: the very next render uses `<id>`. (Task 4 test.)
5. Footer when the state file or theme file is unreadable: falls back to vibrant's colors. (Task 5 test.)

---

### Task 1: Theme files for vibrant, muted, mono and the theme library

**Files:**
- Create: `assets/themes/vibrant.json`, `assets/themes/muted.json`, `assets/themes/mono.json`
- Create: `scripts/theme.sh`
- Test: `tests/test-nerdflair.sh` (new `test_theme_*` functions)

**Interfaces:**
- Produces (in `scripts/theme.sh`, sourced after `lib.sh`; needs `NF_THEME_DIR` set by the caller to the plugin's `assets/themes`):
  - `NF_THEME_ROLES`: space-separated list, in this order: `folder branch model style edits diff_plus diff_minus diff_bracket mcp mcp_auth time cost tokens dim bar_low bar_mid bar_high bar_peak bar_track bar_beyond bar_text bar_text_covered logo pill_text`
  - `_nf_theme_valid_id <id>`: exit 0 when `<id>` matches `^[a-z0-9-]+$` and `$NF_THEME_DIR/<id>.json` exists.
  - `_nf_theme_ids [dark|light]`: prints theme ids one per line, sorted; with an argument, only themes whose `background` matches.
  - `_nf_theme_background <id>`: prints `dark` or `light`.
  - `_nf_load_theme <id>`: sets `NF_T_<ROLE>` (upper-cased role, e.g. `NF_T_FOLDER`, `NF_T_BAR_TEXT_COVERED`) to `R;G;B` strings, with one jq call. Falls back to `vibrant` when the id is invalid, the file is unparsable, or any role is missing or not `#rrggbb`. Sets `NF_T_ID` to the theme actually loaded.

Role values for the three files, taken from today's `statusline.sh` (vibrant / muted / mono, as `R;G;B`):

| Role | vibrant | muted | mono |
|---|---|---|---|
| folder | 95;179;255 | 140;170;210 | 190;190;190 |
| branch | 198;120;221 | 170;145;185 | 170;170;170 |
| model | 86;182;194 | 130;165;170 | 180;180;180 |
| style | 72;200;170 | 95;175;150 | 150;150;150 |
| edits | 180;155;95 | 185;170;115 | 185;185;185 |
| diff_plus | 130;190;110 | 115;135;110 | 160;160;160 |
| diff_minus | 235;100;90 | 175;125;118 | 160;160;160 |
| diff_bracket | 72;78;74 | 72;78;74 | 72;78;74 |
| mcp | 175;135;142 | 160;135;139 | 160;160;160 |
| mcp_auth | 118;103;107 | 110;100;103 | 100;100;100 |
| time | 145;130;155 | 140;135;150 | 140;140;140 |
| cost | 90;120;82 | 120;135;118 | 150;150;150 |
| tokens | 95;140;150 | 122;140;144 | 145;145;145 |
| dim | 85;90;100 | 95;95;105 | 90;90;90 |
| bar_low | 42;48;46 | 68;82;66 | 60;60;60 |
| bar_mid | 76;100;56 | 85;96;65 | 120;120;120 |
| bar_high | 170;130;62 | 178;132;68 | 190;190;190 |
| bar_peak | 200;55;50 | 168;68;56 | 185;185;185 |
| bar_track | 35;38;45 | 38;40;45 | 38;38;38 |
| bar_beyond | 18;20;25 | 18;20;25 | 22;22;22 |
| bar_text | 85;90;100 | 95;95;105 | 90;90;90 |
| bar_text_covered | 18;20;25 | 18;20;25 | 22;22;22 |
| logo | 145;130;155 | 140;135;150 | 140;140;140 |
| pill_text | 18;20;25 | 18;20;25 | 22;22;22 |

Check each muted and mono value against `statusline.sh` (the mono/muted override blocks around lines 503 to 535 and 1785 to 1865) before writing; where the file differs from this table, the file wins. Files store `#rrggbb`. All three have `"background": "dark"` and `name` `Vibrant`, `Muted`, `Mono`.

- [ ] **Step 1: Write the failing tests**

```bash
test_theme_files_define_every_role() {
  # every assets/themes/*.json has name, background dark|light, and every role in NF_THEME_ROLES as #rrggbb
}
test_theme_ids_filter_by_background() {
  # _nf_theme_ids dark contains vibrant, muted, mono; _nf_theme_ids light is empty for now
}
test_theme_load_sets_role_colors() {
  # _nf_load_theme vibrant; assert_equals "$NF_T_FOLDER" "95;179;255"; assert_equals "$NF_T_ID" "vibrant"
}
test_theme_load_falls_back_to_vibrant() {
  # ids "nope", "../etc", and a temp theme file missing "folder" all leave NF_T_ID=vibrant and NF_T_FOLDER=95;179;255
}
```

Source `scripts/lib.sh` and `scripts/theme.sh` in a subshell with `NF_THEME_DIR` pointed at the repo's `assets/themes` (or a temp copy for the broken-file case).

- [ ] **Step 2: Run `bash tests/test-nerdflair.sh` and confirm the four new tests fail** (theme.sh missing).
- [ ] **Step 3: Write the three JSON files and `scripts/theme.sh`.** `_nf_load_theme` uses one jq call that checks every role is present and `#rrggbb`, and emits the 24 `R;G;B` values joined by `\u001f`, read with `IFS=$'\x1f' read -r` (as `_nf_read_state` does).
- [ ] **Step 4: Run both suites; all pass.**
- [ ] **Step 5: Commit** `git commit -m "Add theme files for vibrant, muted and mono and a library to list and load themes"`

---

### Task 2: Render from the loaded theme

**Files:**
- Modify: `scripts/statusline.sh` (color block ~478-535, bar tiers ~1740-1865, pill ~1880, logo gradient ~1925-1975, compaction zone ~2018)
- Test: `tests/test-nerdflair.sh`

**Interfaces:**
- Consumes: `_nf_load_theme`, `NF_T_*`, `NF_THEME_DIR` from Task 1.
- Produces: `_SL_THEME` (the theme id the renderer resolved; Task 4 changes how it is resolved). For this task, `_SL_THEME` is `$NF_CUR_COLOR` (the legacy field) so behavior is unchanged.
- Produces: `_nf_blend <from R;G;B> <to R;G;B> <num> <den>`: prints the integer blend `from + (to - from) * num / den` per channel as `R;G;B`.

Mapping: `BLUE=folder`, `MAGENTA=branch`, `CYAN=model`, `STATE_COLOR=style`, `MUSTARD=edits`, `DIFF_PLUS/DIFF_MINUS=diff_plus/diff_minus`, `DIFF_BRACKET` = bold + `diff_bracket`, `MCP_COLOR/MCP_AUTH_COLOR=mcp/mcp_auth`, `MAUVE=time`, `COST_GREEN=cost`, `DIM=dim`, `EMPTY_BG/EMPTY_FG=bar_track`, `LIGHT_FG=bar_text`, `LABEL_COVERED_FG=bar_text_covered`, `_PILL_TEXT_FG=pill_text`, `_NF_BRAND_COLOR=logo`, `_COMPACT_EMPTY_BG=bar_beyond`, logo glow centre `_lg_dark_*=bar_beyond`, logo glow peak `_lg_peak_*=bar_track`.

Bar blends:
- `TIER_BG/TIER_FG[i]`, i = 0..9: i <= 5 blends `bar_low` to `bar_mid` with num=i, den=5; i >= 6 blends `bar_mid` to `bar_high` with num=i-5, den=4.
- `GRAD_BG_R/G/B[j]`, j = 0..9: j <= 5 blends `bar_low` to `bar_mid` (num=j, den=5); j = 6..8 blends `bar_mid` to `bar_high` (num=j-5, den=3); j = 9 is `bar_peak`.

Delete every `_SL_COLOR_MODE` branch.

- [ ] **Step 1: Write the failing tests**

```bash
test_renderer_uses_theme_folder_color() {
  # copy assets/themes into the fake plugin, add a theme "testtheme" identical to vibrant but folder #010203,
  # render with "color": "testtheme"; row 1 contains $'\033[38;2;1;2;3m'
}
test_renderer_missing_theme_renders_vibrant() {
  # "color": "nope" renders row 1 with vibrant's folder escape 95;179;255 and three rows
}
test_blend_endpoints() {
  # _nf_blend "0;0;0" "100;50;10" 0 5 = "0;0;0"; ... 5 5 = "100;50;10"; ... 1 2 = "50;25;5"
}
```

Check how `_setup` lays out `RENDERER`; the renderer must find `assets/themes` relative to its own script dir (`$SCRIPT_DIR/../assets/themes`). If tests run the repo's script in place, put `testtheme.json` in a temp theme dir and point the renderer at it through `NF_THEME_DIR` when already set in the environment (honor an existing `NF_THEME_DIR`, default to `$SCRIPT_DIR/../assets/themes`).

- [ ] **Step 2: Run; the new tests fail.**
- [ ] **Step 3: Implement** the mapping and blends in `statusline.sh`, `_nf_blend` in `theme.sh`.
- [ ] **Step 4: Run both suites.** All existing renderer tests pass unchanged. Run `bash scripts/screenshot.sh` in a 98-column terminal and compare the vibrant, muted and mono rows to `assets/images/preview-variations.png` by eye: same character, bar may shift slightly.
- [ ] **Step 5: Commit** `git commit -m "Draw the status line from the loaded theme's roles instead of palette branches"`

---

### Task 3: Theme and background settings and commands

**Files:**
- Modify: `scripts/lib.sh` (`_nf_read_state`, `_nf_write_state_unlocked`, defaults)
- Modify: `scripts/theme.sh` (background resolution)
- Modify: `scripts/nerdflair.sh` (commands, `info`, help text)
- Modify: `scripts/statusline.sh` (`_SL_THEME` from `NF_CUR_THEME`)
- Test: `tests/test-nerdflair.sh`

**Interfaces:**
- Produces in `lib.sh`: `NF_DEFAULT_THEME="vibrant"`, `NF_DEFAULT_BACKGROUND="auto"`, state vars `NF_CUR_THEME`, `NF_CUR_BACKGROUND`, read from `.theme` and `.background`; migration: empty `.theme` takes `.color` (with `default` mapping to `vibrant`). `_nf_write_state_unlocked` writes `theme` and `background`, drops `color`, and keeps `theme_recent` as stored.
- Produces in `theme.sh`: `_nf_resolve_background`: prints `dark` or `light`. `NF_CUR_BACKGROUND` `dark`/`light` win. For `auto`: `jq -r '.theme // ""' "$HOME/.claude.json"`; `light`, `light-daltonized`, `light-ansi` mean light; `dark`, `dark-daltonized`, `dark-ansi` mean dark; otherwise `COLORFGBG`'s last `;`-field `7` or `15` means light, any other value dark; otherwise dark.
- Produces in `nerdflair.sh`:
  - `theme` (no argument): prints dark themes, then light themes, by `name` with id, marking the current one; exit 0.
  - `theme <id|random>`: sets `theme`. Unknown id: error listing valid ids, exit 1, state unchanged.
  - `theme-session <id>`: writes `.theme` into the current session file (`last_session`, as `chime-session`); `random` not allowed; unknown id errors.
  - `background <auto|dark|light>`: sets it; other values error.
  - `color-palette` and `color`: aliases of `theme` with the same arguments. The old no-argument cycle is dropped; with no argument they list, like `theme`.
  - `info` shows `theme: <id>` (with `(this session: <id>)` when `random` and the session has one) and `background: <setting> (<resolved>)`.
  - Help text and the command list name `theme`, `theme-session`, `background`.

- [ ] **Step 1: Write the failing tests**

```bash
test_state_migrates_color_to_theme()       # state {"color":"mono"}; _configure info contains "theme: mono"
test_configure_theme_sets_theme()          # _configure theme muted; _state_field theme = muted; no "color" key left
test_configure_theme_rejects_unknown()     # _configure theme nope exits 1; theme unchanged
test_configure_theme_lists_themes()        # _configure theme output contains "Vibrant" and "vibrant"
test_configure_color_palette_alias()       # _configure color-palette mono; _state_field theme = mono
test_configure_background()                # background light then dark then auto stored; background purple exits 1
test_configure_theme_session()             # with last_session set and a session file, theme-session mono writes .theme=mono there; global unchanged
test_background_auto_reads_claude_theme()  # ~/.claude.json {"theme":"light-ansi"} gives light; {"theme":"dark"} dark; {"theme":"auto"} with COLORFGBG="0;15" light; nothing set gives dark
```

- [ ] **Step 2: Run; new tests fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run both suites; all pass.** Existing tests that set `"color"` keep working through the migration.
- [ ] **Step 5: Commit** `git commit -m "Add theme, theme-session and background settings, with color-palette kept as an alias"`

---

### Task 4: Random themes per session

**Files:**
- Modify: `hooks/bell.sh` (SessionStart pick, session file write)
- Modify: `scripts/theme.sh` (picker)
- Modify: `scripts/statusline.sh` (theme resolution)
- Modify: `scripts/nerdflair.sh` (`theme <id|random>` clears the current session's `.theme`)
- Test: `tests/test-nerdflair.sh`

**Interfaces:**
- Consumes: `_nf_resolve_background`, `_nf_theme_ids`, `NF_CUR_THEME` (Task 3).
- Produces in `theme.sh`: `_nf_pick_random_theme`: prints one id from `_nf_theme_ids <resolved background>` minus the state's `theme_recent`, falling back to all matching ids when none remain; appends the pick to `theme_recent` (keep the last 5) in the state file under the existing state lock helpers.
- Produces in `statusline.sh`: `_SL_THEME` resolved as: session file `.theme` if a valid id; else `NF_CUR_THEME` if not `random` and valid; else, when `random`, `_nf_pick_random_theme`, written into the session file's `.theme` (merging with existing keys via jq); else `vibrant`.
- `bell.sh` SessionStart: when `NF_CUR_THEME` is `random`, the session file is written as `{chime, theme}` with a fresh pick; otherwise `{chime}` as today. Other events never touch `.theme`.

- [ ] **Step 1: Write the failing tests**

```bash
test_bell_session_start_picks_random_theme()       # theme random, background dark: session file .theme is one of _nf_theme_ids dark
test_random_theme_respects_light_background()       # add temp light theme "lighttest"; background light; all picks are lighttest, even with theme_recent ["lighttest"]
test_random_theme_avoids_recent()                   # background dark, theme_recent [muted, mono]: pick is vibrant
test_renderer_session_theme_wins()                  # theme vibrant globally, session file .theme=testtheme: row 1 uses testtheme's folder
test_renderer_old_session_file_gets_a_theme()       # theme random, session file {"chime":"X"}: first render writes .theme, second render same .theme
test_configure_theme_applies_to_current_session()   # session .theme=muted, _configure theme mono: session file has no .theme; next render uses mono
```

- [ ] **Step 2: Run; new tests fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run both suites; all pass.**
- [ ] **Step 5: Commit** `git commit -m "Give each session its own theme when the theme is random"`

---

### Task 5: Footer colors from the session's theme

**Files:**
- Create: `hooks/theme.ts`
- Modify: `hooks/register.tsx`, `hooks/footer-format.ts`
- Test: `tests/footer.test.ts`

**Interfaces:**
- Produces in `hooks/theme.ts` (pure, no `$`):
  - `export type FooterColors = { time: string; cost: string; tokens: string }`
  - `export const VIBRANT_FOOTER: FooterColors = { time: '#91829b', cost: '#5a7852', tokens: '#5f8c96' }`
  - `export const themeIdFrom = (session: unknown, state: unknown): string`: session `.theme` when it matches `^[a-z0-9-]+$`, else state `.theme` when valid and not `random`, else legacy state `.color` when valid, else `'vibrant'`.
  - `export const footerColorsFrom = (theme: unknown): FooterColors`: the theme's `colors.time/cost/tokens` when each is `#rrggbb`, else `VIBRANT_FOOTER`.
- In `register.tsx`: replace `palette($)` with `footerColors($)`: reads `${home}/.claude/nerdflair/sessions/${await $.session.id()}` and `state.json` (each read in its own try, unreadable meaning `undefined`), then `${$.plugin.root}/assets/themes/${id}.json`; any failure yields `VIBRANT_FOOTER`. `TurnStats.palette: Palette` becomes `colors: FooterColors`.
- In `footer-format.ts`: delete `Palette`, `PALETTES`, `toPalette`; keep `Tone`, `FooterPart`, `footerParts`, `PART_GAP`, `ICONS`.

- [ ] **Step 1: Write the failing tests** (replace the existing palette test)

```ts
test("the footer takes the session theme's colors", ...)   // fs.read stand-in: session file {"theme":"t"}, theme file t.json colors time #111111 cost #222222 tokens #333333; drawn colors are exactly those three
test("without a session theme, the footer takes the state's theme", ...) // session file unreadable, state {"theme":"t"}
test("an unreadable theme falls back to vibrant's colors", ...) // fs.read rejects for the theme file; colors are #91829b #5a7852 #5f8c96
test('themeIdFrom prefers the session, skips random, and rejects unsafe ids', ...) // unit cases incl. {"theme":"../x"} giving 'vibrant' and state {"theme":"random","color":"mono"} giving 'mono'
```

Stand-ins: `on('session.id', () => ({ value: 's1' }))` (check the event name in the claude-code types: grep for `id: () => Promise<string>` under `session`), `env.get`, and `fs.read` keyed on the path.

- [ ] **Step 2: Run `claude plugin test .`; new tests fail.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run `claude plugin test .`, `claude plugin validate .` and the bash suite; all pass.**
- [ ] **Step 5: Commit** `git commit -m "Color the turn footer from the session's theme file"`

---

### Task 6: The other 14 themes

**Files:**
- Create in `assets/themes/`: `dracula.json`, `nord.json`, `gruvbox-dark.json`, `catppuccin-mocha.json`, `tokyo-night.json`, `rose-pine.json`, `one-dark.json`, `solarized-dark.json` (all `"background": "dark"`); `solarized-light.json`, `gruvbox-light.json`, `catppuccin-latte.json`, `rose-pine-dawn.json`, `tokyo-night-day.json`, `paper.json` (all `"background": "light"`)
- Test: `tests/test-nerdflair.sh`

**Interfaces:**
- Consumes: the file format and `NF_THEME_ROLES` (Task 1).

Color rules: take every role from the scheme's published palette (its blue for folder, purple/magenta for branch, cyan/teal for model, green/red for diff, yellow for edits, a muted foreground for dim and bar_text). `bar_track` is the scheme's surface or "current line" color, `bar_beyond` one step further from the text color than `bar_track`, `bar_low` near `bar_track`, `bar_mid` its green, `bar_high` its orange or yellow, `bar_peak` its red. Light themes: text roles dark enough to read on the scheme's background, `bar_text_covered` and `pill_text` dark, track light. `paper` is grayscale, the light counterpart of mono. `name` is the scheme's display name (`"Rosé Pine Dawn"`).

- [ ] **Step 1: Write the failing test**

```bash
test_theme_set_is_complete() {
  # _nf_theme_ids dark has exactly 11 ids: vibrant muted mono dracula nord gruvbox-dark catppuccin-mocha tokyo-night rose-pine one-dark solarized-dark
  # _nf_theme_ids light has exactly 6: solarized-light gruvbox-light catppuccin-latte rose-pine-dawn tokyo-night-day paper
}
test_light_themes_have_readable_text() {
  # for each light theme: relative luminance of folder, branch, model, time, cost, dim is at most 0.45 (computed in jq from the hex values)
}
```

- [ ] **Step 2: Run; they fail.**
- [ ] **Step 3: Write the 14 files.** `test_theme_files_define_every_role` (Task 1) now covers them.
- [ ] **Step 4: Run both suites; all pass.** Render each theme with `HOME` pointed at a fake state (`scripts/screenshot.sh` style) in a dark and a light terminal window and look at it.
- [ ] **Step 5: Commit** `git commit -m "Add 14 themes modeled on popular terminal color schemes, 8 dark and 6 light"`

---

### Task 7: Theme gallery, docs and changelog

**Files:**
- Modify: `scripts/screenshot.sh` (state writes `theme` not `color`; new `themes` mode; `main` and gallery unchanged in look)
- Create: `assets/images/preview-themes.png`
- Modify: `README.md`, `skills/nerdflair/SKILL.md`, `CHANGELOG.md`

**Interfaces:**
- Consumes: everything above.

- [ ] **Step 1:** `screenshot.sh themes [dark|light]` renders, per theme, a centered label (theme name) and the full layout's three rows, for the themes of that background. Capture dark themes on a black terminal and light themes on a white one (Ghostty `--background=` override), and stack the two crops into `preview-themes.png`.
- [ ] **Step 2:** README: Features bullet for themes (count, dark and light, random per session); command table rows for `theme`, `theme-session`, `background` replacing `color-palette`; a collapsible "Themes" section with `preview-themes.png`; a line saying to run `background light` if `auto` guesses wrong. `SKILL.md`: same commands. CHANGELOG `### Added` entry for themes, random, background; `### Changed` entry for `color-palette` becoming an alias.
- [ ] **Step 3:** Run both suites; all pass.
- [ ] **Step 4: Commit** `git commit -m "Add a theme gallery to the README and document themes, random themes and background"`
