#!/bin/bash
# screenshot.sh — Generate deterministic nerdflair screenshots for docs.
#
# Renders multiple statusline variations by calling the real
# statusline.sh with controlled inputs:
#   (1) Full layout, (2) compact layout and (3) minimal layout, all in the
#   default theme. "screenshot.sh themes [dark|light] [ids...]" renders the
#   theme gallery instead.
#
# The model is Opus 5.5 at high effort (thinking is always on there, so it
# is not shown) with the explanatory style, and the MCP row shows one server
# from each source: a local server, a plugin server, claude.ai connectors
# and Claude in Chrome.
#
# Usage:
#   ./scripts/screenshot.sh              # gallery for preview-variations.png
#   ./scripts/screenshot.sh main         # one status line under a mock Claude
#                                        # Code prompt, for preview-main.png
#   ./scripts/screenshot.sh > out.txt    # capture with ANSI codes (out.txt is gitignored)
#
# The script creates a throwaway git repo in /tmp so the real renderer
# picks up the folder name, branch, and diff stats we want.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RENDERER="$SCRIPT_DIR/statusline.sh"

# ── Configurable dummy values ────────────────────────────────────
FOLDER="todos-app"
BRANCH="feature/reminders"
# Use a current frontier model so the previews look up to date.
MODEL_ID="us.anthropic.claude-opus-5-5-v1"
EFFORT="high"
OUTPUT_STYLE="explanatory"
SESSION_ID="screenshot-session-fixed-id-0001"
COST_USD="12.83"
API_DURATION_MS="1560000"  # 26 minutes
CONTEXT_USED_PCT="33"  # of 1M: 330K, most of the 400K auto-compact window
CTX_WINDOW_SIZE="1000000"
# Edit stats: 3 dirty files, +153 / -14 lines
DIRTY_FILE_COUNT=3
LINES_ADDED=153
LINES_REMOVED=14

# ── Build sandboxed environment ──────────────────────────────────
TMPDIR_ROOT=$(mktemp -d)
trap 'rm -rf "$TMPDIR_ROOT"' EXIT

FAKE_HOME="$TMPDIR_ROOT/home"
mkdir -p "$FAKE_HOME/.claude/nerdflair"

FAKE_CWD="$TMPDIR_ROOT/workspace/$FOLDER"
mkdir -p "$FAKE_CWD"

# Create a git repo with the right branch and dirty state
(
  cd "$FAKE_CWD"
  git init -q
  git checkout -q -b main

  # Initial commit: put LINES_REMOVED lines in file1 only (will be erased)
  for j in $(seq 1 "$LINES_REMOVED"); do
    echo "original line $j" >> "file1.txt"
  done
  # file2 and file3 start empty (they only gain lines, so pure additions)
  touch file2.txt file3.txt
  git add -A
  git commit -q -m "initial"

  # Switch to feature branch
  git checkout -q -b "$BRANCH"

  # Dirty state: erase file1 so all LINES_REMOVED count as removals
  > file1.txt
  # Spread LINES_ADDED across all 3 files
  lines_per_file=$(( LINES_ADDED / DIRTY_FILE_COUNT ))
  remainder=$(( LINES_ADDED % DIRTY_FILE_COUNT ))
  for i in $(seq 1 "$DIRTY_FILE_COUNT"); do
    count=$lines_per_file
    (( i <= remainder )) && (( count++ ))
    for j in $(seq 1 "$count"); do
      echo "new line $j in file $i" >> "file${i}.txt"
    done
  done
) >/dev/null 2>&1

# MCP servers, one of each source: a local server (github), a plugin server
# (slack), claude.ai connectors, and Claude in Chrome.
cat > "$FAKE_HOME/.claude.json" << 'MCPEOF'
{"mcpServers":{"github":{}},
 "claudeAiMcpEverConnected":["claude.ai Notion","claude.ai Google Drive","claude.ai Gmail"],
 "claudeInChromeDefaultEnabled":true}
MCPEOF
_plugin_root="$FAKE_HOME/.claude/plugins/cache/official/slack/1.0.0"
mkdir -p "$_plugin_root"
echo '{"mcpServers":{"slack":{"type":"http"}}}' > "$_plugin_root/.mcp.json"
printf '{"version":2,"plugins":{"slack@official":[{"installPath":"%s"}]}}\n' "$_plugin_root" \
  > "$FAKE_HOME/.claude/plugins/installed_plugins.json"
echo '{"enabledPlugins":{"slack@official":true}}' > "$FAKE_HOME/.claude/settings.json"


# ── Helper: write state file and render ──────────────────────────
render_variation() {
  local mode="$1"
  local color="$2"
  local pct_override="${3:-}"
  local label="$4"

  # Section header: centered label
  if [[ -n "$label" ]]; then
    local LABEL_COLOR="${SHOT_LABEL_COLOR:-\033[1;38;2;35;38;42m}"
    local HEADER_RESET='\033[0m'
    local cols
    cols=${COLUMNS:-$(tput cols 2>/dev/null || echo 80)}
    local label_len=${#label}
    local pad=$(( (cols - label_len) / 2 ))
    (( pad < 0 )) && pad=0
    local spaces
    spaces=$(printf '%*s' "$pad" '')
    printf "${SHOT_GAP-\\n\\n}%s%b%s%b\\n" "$spaces" "$LABEL_COLOR" "$label" "$HEADER_RESET"
  else
    printf '\n\n'
  fi

  # Write state file into the sandboxed HOME
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" << STATEEOF
{"mode": "$mode", "width": "auto", "terminal_bell": "on", "chime_volume": "0.6", "chime_style": "random", "chime_events": "Stop", "chime_context": "0", "theme": "$color", "last_session": "$SESSION_ID"}
STATEEOF

  # Write session file as JSON (chime style)
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  printf '{"chime":"TestStyle"}\n' > "$FAKE_HOME/.claude/nerdflair/sessions/$SESSION_ID"

  # Build JSON payload
  local json_input json_pct json_tokens json_cost json_api_ms
  json_pct="${pct_override:-$CONTEXT_USED_PCT}"
  json_tokens=$(( CTX_WINDOW_SIZE * json_pct / 100 ))
  json_cost="$COST_USD"
  json_api_ms="$API_DURATION_MS"
  json_input=$(cat << JSONEOF
{
  "workspace": {
    "current_dir": "$FAKE_CWD",
    "project_dir": "$FAKE_CWD"
  },
  "model": {
    "id": "$MODEL_ID"
  },
  "effort": {
    "level": "$EFFORT"
  },
  "thinking": {
    "enabled": true
  },
  "fast_mode": false,
  "cost": {
    "total_cost_usd": $json_cost,
    "total_duration_ms": $json_api_ms,
    "total_api_duration_ms": $json_api_ms
  },
  "output_style": {
    "name": "$OUTPUT_STYLE"
  },
  "session_id": "$SESSION_ID",
  "context_window": {
    "used_percentage": $json_pct,
    "total_input_tokens": $json_tokens,
    "context_window_size": $CTX_WINDOW_SIZE
  }
}
JSONEOF
  )

  # Run the renderer with an overridden HOME so it reads our state file
  printf '%s' "$json_input" | HOME="$FAKE_HOME" bash "$RENDERER"
}

# The turn footer as hooks/footer-style.ts draws it, on Claude Code's prompt
# background (dark or light, as theme $1 is). Style $2: default (the default),
# the parts at the left with no background; pills, each part in a rounded pill
# tinted a quarter of the way to its color; or bar, the parts centered on one
# rounded bar $3 columns wide.
render_footer() {
  local rgb t c k track
  rgb=$(jq -r '[.colors.time, .colors.cost, .colors.tokens, (if .background == "light" then "#f0f0f0" else "#373737" end)]
    | map(.[1:] | ascii_downcase | explode
    | map(if . >= 97 then . - 87 else . - 48 end) | "\(.[0]*16+.[1]);\(.[2]*16+.[3]);\(.[4]*16+.[5])") | join(" ")' \
    "$SCRIPT_DIR/../assets/themes/$1.json")
  read -r t c k track <<< "$rgb"
  local coins=$'\xf3\xb0\x9a\x95' up=$'\xe2\x96\xb4' down=$'\xe2\x96\xbe'
  local watch=$'\xf3\xb0\x94\x9b' dollar=$'\xef\x85\x95'
  local cap_l=$'\xee\x82\xb6' cap_r=$'\xee\x82\xb4'
  _footer_pill() {  # $1 part color, $2 text
    local tint
    _nf_tint tint "$track" "$1"
    printf '\033[38;2;%sm%s\033[48;2;%sm\033[38;2;%sm %s \033[0m\033[38;2;%sm%s\033[0m' \
      "$tint" "$cap_l" "$tint" "$1" "$2" "$tint" "$cap_r"
  }
  if [[ "${2:-default}" == "default" ]]; then
    printf '\033[38;2;%sm%s  \033[38;2;%sm%s  \033[38;2;%sm%s\033[0m\n' \
      "$k" "$coins 85k$up 4.2k$down 61/s" "$t" "$watch 1m 24s" "$c" "${dollar}0.38"
    return
  fi
  if [[ "$2" == "bar" ]]; then
    local plain="$coins 85k$up 4.2k$down 61/s  $watch 1m 24s  ${dollar}0.38"
    # Two caps and a space inside each; the rest is shared either side.
    local fill=$(( $3 - 4 - ${#plain} ))
    (( fill < 0 )) && fill=0
    local left=$(( fill / 2 )) right=$(( fill - fill / 2 ))
    printf '\033[38;2;%sm%s\033[48;2;%sm %*s\033[38;2;%sm%s  \033[38;2;%sm%s  \033[38;2;%sm%s%*s \033[0m\033[38;2;%sm%s\033[0m\n' \
      "$track" "$cap_l" "$track" "$left" '' "$k" "$coins 85k$up 4.2k$down 61/s" "$t" "$watch 1m 24s" "$c" "${dollar}0.38" "$right" '' "$track" "$cap_r"
    return
  fi
  _footer_pill "$k" "$coins 85k$up 4.2k$down 61/s"; printf ' '
  _footer_pill "$t" "$watch 1m 24s"; printf ' '
  _footer_pill "$c" "${dollar}0.38"; printf '\n'
}

# Sets the variable named $1 to the R;G;B a quarter of the way from $2 to $3.
_nf_tint() {
  local fr fg fb tr tg tb
  IFS=';' read -r fr fg fb <<< "$2"
  IFS=';' read -r tr tg tb <<< "$3"
  printf -v "$1" '%d;%d;%d' $(( fr + (tr - fr) / 4 )) $(( fg + (tg - fg) / 4 )) $(( fb + (tb - fb) / 4 ))
}

# ── Main preview: the status line under a mock Claude Code prompt ──
if [[ "${1:-}" == "main" ]]; then
  cols=${COLUMNS:-$(tput cols 2>/dev/null || echo 98)}
  rule=$(printf '%*s' "$cols" '' | sed 's/ /─/g')
  ORANGE='\033[38;2;215;119;87m'; GRAY='\033[38;2;100;100;100m'; RST='\033[0m'
  # A finished turn's reply and its footer, then the next turn's spinner, so
  # the preview shows the turn stats and the spinner verbs together.
  printf '\n● Added due-date reminders to the todo list, with a test for each repeat interval.\n\n'
  render_footer default default
  verb=$(grep -m1 'Bullseyeing womp rats' "$SCRIPT_DIR/../assets/text/spinners.txt")
  printf '\n%b✢ %s…%b\n\n' "$ORANGE" "$verb" "$RST"
  printf '%b%s%b\n' "$GRAY" "$rule" "$RST"
  printf '%b❯%b \033[7m \033[0m\n' "$GRAY" "$RST"
  printf '%b%s%b\n' "$GRAY" "$rule" "$RST"
  # Claude Code indents the status line by two columns and keeps two free on
  # the right; the renderer leaves room for both.
  COLUMNS=$cols render_variation "full" "default" "15" "" | sed '1,2d; s/^/  /'
  printf '\n'
  exit 0
fi

# ── Theme gallery: every theme of one background, full layout ─────
# Usage: screenshot.sh themes [dark|light] [ids...]. Capture dark themes on a
# black terminal and light themes on a white one. Each theme's status line is
# followed by its turn footer.
if [[ "${1:-}" == "themes" ]]; then
  # shellcheck source=lib.sh
  source "$SCRIPT_DIR/lib.sh"
  # shellcheck source=theme.sh
  source "$SCRIPT_DIR/theme.sh"
  _shot_bg="${2:-dark}"
  SHOT_GAP='\n'  # one blank line between themes (the footer ends its line)
  SHOT_LABEL_COLOR='\033[1;38;2;120;120;120m'  # theme names, readable on black or white
  _shot_ids="${*:3}"  # optional: only these themes
  for _shot_id in ${_shot_ids:-$(_nf_theme_ids "$_shot_bg")}; do
    render_variation "full" "$_shot_id" "" "$(_nf_theme_name "$_shot_id")"
    printf '\n'  # the status line ends without a newline
    render_footer "$_shot_id" default
  done
  printf '\n\n'
  exit 0
fi

# ── (1) Full layout ──────────────────────────────────────────────
render_variation "full" "default" "" "Layout: full"

# ── (2) Compact layout ───────────────────────────────────────────
render_variation "compact" "default" "" "Layout: compact"

# ── (3) Minimal layout ──────────────────────────────────────────
render_variation "minimal" "default" "" "Layout: minimal"

printf '\n\n'
