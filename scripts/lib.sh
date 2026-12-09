#!/bin/bash
# lib.sh — Shared constants, helpers, and state management for nerdflair.
# Sourced by nerdflair.sh, statusline.sh, and bell.sh.

# ── Paths ────────────────────────────────────────────────────────
NF_STATE_FILE="$HOME/.claude/nerdflair/state.json"
NF_SESSION_DIR="$HOME/.claude/nerdflair/sessions"
NF_CACHE_DIR="$HOME/.claude/nerdflair/cache"
NF_SETTINGS_FILE="$HOME/.claude/settings.json"

# ── Defaults ─────────────────────────────────────────────────────
NF_DEFAULT_MODE="full"
NF_DEFAULT_WIDTH="auto"
NF_DEFAULT_THEME="default"  # a theme id from assets/themes, or random
NF_DEFAULT_BACKGROUND="auto"  # auto, dark or light: which themes random picks from
NF_DEFAULT_FOOTER_STYLE="default"  # how the turn footer sits on its row; one of NF_FOOTER_STYLES
NF_FOOTER_STYLES="default stripe bar pill pills solid fade disabled"
NF_DEFAULT_FOOTER_ALIGN="left"  # where the turn footer's stats sit: left, center or right
NF_DEFAULT_TERMINAL_BELL="on"
NF_DEFAULT_CHIME_SOUND="Glass"
NF_DEFAULT_CHIME_STYLE="random"
NF_DEFAULT_CHIME_EVENTS="Notification,PermissionRequest,PreCompact,SessionEnd,SessionStart,Stop"
NF_DEFAULT_CHIME_VOLUME="0.6"
NF_DEFAULT_CHIME_LONG_TURN="30"  # seconds a turn must run before Stop chimes; 0 = every turn
NF_DEFAULT_CHIME_CONTEXT="80"  # % of the way to auto-compact that chimes once; 0 = off
NF_DEFAULT_MCP_LIST="compact"  # compact: one list; grouped: a list per source

NF_ALL_CHIME_EVENTS="Notification PermissionRequest PreCompact SessionEnd SessionStart Stop UserPromptSubmit"
NF_VALID_MODES="full compact minimal"

# Exact-match check against NF_VALID_MODES (never treat user input as a regex).
_nf_valid_mode() {
  local m
  for m in $NF_VALID_MODES; do [[ "$1" == "$m" ]] && return 0; done
  return 1
}

# Lowercase without ${var,,}, which bash 3.2 (macOS /bin/bash) lacks.
_nf_lower() { printf "%s" "$1" | tr "[:upper:]" "[:lower:]"; }

# Session ids become filenames under NF_SESSION_DIR; allow only safe characters.
_nf_valid_session_id() { [[ "$1" =~ ^[A-Za-z0-9._-]+$ ]]; }

# ── ANSI colors (shared across scripts) ──────────────────────────
NF_CYAN='\033[38;2;86;182;194m'
NF_GREEN='\033[38;2;152;195;121m'
NF_DIM='\033[38;2;120;135;155m'
NF_RED='\033[38;2;224;108;117m'
NF_RST='\033[0m'

# ── jq check ─────────────────────────────────────────────────────
_nf_require_jq() {
  if ! command -v jq &>/dev/null; then
    printf '%b✗ jq not found — nerdflair requires jq.%b\n' "$NF_RED" "$NF_RST" >&2
    printf '  Install with: %bbrew install jq%b (macOS) or %bsudo apt install jq%b (Debian/Ubuntu)\n' \
      "$NF_CYAN" "$NF_RST" "$NF_CYAN" "$NF_RST" >&2
    exit 1
  fi
}

# ── Read the chime_recent_styles array as comma-separated ────────
_nf_read_recent_styles() {
  if [[ -f "$NF_STATE_FILE" ]]; then
    jq -r '.chime_recent_styles // [] | join(",")' "$NF_STATE_FILE" 2>/dev/null
  fi
}

# ── Read all state fields into NF_CUR_* variables ────────────────
# Applies legacy migrations inline.
_nf_read_state() {
  if [[ -f "$NF_STATE_FILE" ]]; then
    # Read all fields in a single jq call
    local _json
    _json=$(jq -r '[
      .mode // "",
      .width // "",
      .theme // "",
      .terminal_bell // "",
      .chime_sound // "",
      .chime_style // "",
      .chime_events // "",
      .chime_volume // "",
      .last_session // "",
      .spinner_verbs // "",
      .mcp_list // "",
      .chime_long_turn // "",
      .chime_context // "",
      .bell // "",
      .audio_style // "",
      .audio_events // "",
      .bell_volume // "",
      .background // "",
      .color // "",
      .footer_style // "",
      .footer_align // ""
    ] | map(tostring) | join("\u001f")' "$NF_STATE_FILE" 2>/dev/null) || {
      printf "nerdflair: %s is not valid JSON; using defaults\n" "$NF_STATE_FILE" >&2
      _json=""
    }

    # Unit separator, not tab: tab is IFS whitespace and collapses empty fields.
    IFS=$'\x1f' read -r \
      NF_CUR_MODE NF_CUR_WIDTH NF_CUR_THEME \
      NF_CUR_TERMINAL_BELL NF_CUR_CHIME_SOUND NF_CUR_CHIME_STYLE \
      NF_CUR_CHIME_EVENTS NF_CUR_CHIME_VOLUME NF_CUR_LAST_SESSION NF_CUR_SPINNER_VERBS \
      NF_CUR_MCP_LIST NF_CUR_CHIME_LONG_TURN NF_CUR_CHIME_CONTEXT _old_bell _old_audio_style _old_audio_events _old_bell_volume \
      NF_CUR_BACKGROUND _old_color NF_CUR_FOOTER_STYLE NF_CUR_FOOTER_ALIGN \
      <<< "$_json"
  fi

  # Apply defaults
  NF_CUR_MODE="${NF_CUR_MODE:-$NF_DEFAULT_MODE}"
  NF_CUR_WIDTH="${NF_CUR_WIDTH:-$NF_DEFAULT_WIDTH}"
  # Legacy migration: the "color" palette becomes the theme of the same name.
  # Vibrant, the old default palette, is the default theme now.
  if [[ -z "${NF_CUR_THEME:-}" && -n "${_old_color:-}" ]]; then
    NF_CUR_THEME="$_old_color"
  fi
  [[ "${NF_CUR_THEME:-}" == "vibrant" ]] && NF_CUR_THEME="default"
  NF_CUR_THEME="${NF_CUR_THEME:-$NF_DEFAULT_THEME}"
  case "${NF_CUR_BACKGROUND:-}" in auto|dark|light) ;; *) NF_CUR_BACKGROUND="$NF_DEFAULT_BACKGROUND" ;; esac
  # none was the default footer style's name before it was called default.
  [[ "${NF_CUR_FOOTER_STYLE:-}" == "none" ]] && NF_CUR_FOOTER_STYLE="default"
  _nf_valid_footer_style "${NF_CUR_FOOTER_STYLE:-}" || NF_CUR_FOOTER_STYLE="$NF_DEFAULT_FOOTER_STYLE"
  case "${NF_CUR_FOOTER_ALIGN:-}" in left|center|right) ;; *) NF_CUR_FOOTER_ALIGN="$NF_DEFAULT_FOOTER_ALIGN" ;; esac
  NF_CUR_TERMINAL_BELL="${NF_CUR_TERMINAL_BELL:-}"
  NF_CUR_CHIME_SOUND="${NF_CUR_CHIME_SOUND:-$NF_DEFAULT_CHIME_SOUND}"
  NF_CUR_CHIME_STYLE="${NF_CUR_CHIME_STYLE:-}"
  NF_CUR_CHIME_EVENTS="${NF_CUR_CHIME_EVENTS:-}"
  NF_CUR_CHIME_VOLUME="${NF_CUR_CHIME_VOLUME:-}"
  NF_CUR_LAST_SESSION="${NF_CUR_LAST_SESSION:-}"
  NF_CUR_SPINNER_VERBS="${NF_CUR_SPINNER_VERBS:-}"  # on|off; empty = predates the marker
  [[ "${NF_CUR_CHIME_LONG_TURN:-}" =~ ^[0-9]+$ ]] || NF_CUR_CHIME_LONG_TURN="$NF_DEFAULT_CHIME_LONG_TURN"
  [[ "${NF_CUR_CHIME_CONTEXT:-}" =~ ^(100|[1-9]?[0-9])$ ]] || NF_CUR_CHIME_CONTEXT="$NF_DEFAULT_CHIME_CONTEXT"
  case "${NF_CUR_MCP_LIST:-}" in grouped|compact) ;; *) NF_CUR_MCP_LIST="$NF_DEFAULT_MCP_LIST" ;; esac

  # Legacy migration: old "bell" field becomes terminal_bell + chime_volume
  if [[ -z "$NF_CUR_TERMINAL_BELL" && -n "${_old_bell:-}" ]]; then
    case "$_old_bell" in
      both)   NF_CUR_TERMINAL_BELL="on" ;;
      visual) NF_CUR_TERMINAL_BELL="on"; NF_CUR_CHIME_VOLUME="0" ;;
      audio)  NF_CUR_TERMINAL_BELL="off" ;;
      off)    NF_CUR_TERMINAL_BELL="off"; NF_CUR_CHIME_VOLUME="0" ;;
    esac
  fi
  NF_CUR_TERMINAL_BELL="${NF_CUR_TERMINAL_BELL:-$NF_DEFAULT_TERMINAL_BELL}"

  # Legacy migration: audio_style becomes chime_style
  if [[ -z "$NF_CUR_CHIME_STYLE" && -n "${_old_audio_style:-}" ]]; then
    NF_CUR_CHIME_STYLE="$_old_audio_style"
  fi
  NF_CUR_CHIME_STYLE="${NF_CUR_CHIME_STYLE:-$NF_DEFAULT_CHIME_STYLE}"

  # Legacy migration: audio_events becomes chime_events
  if [[ -z "$NF_CUR_CHIME_EVENTS" && -n "${_old_audio_events:-}" ]]; then
    NF_CUR_CHIME_EVENTS="$_old_audio_events"
  fi
  NF_CUR_CHIME_EVENTS="${NF_CUR_CHIME_EVENTS:-$NF_DEFAULT_CHIME_EVENTS}"

  # Legacy migration: bell_volume becomes chime_volume
  if [[ -z "$NF_CUR_CHIME_VOLUME" && -n "${_old_bell_volume:-}" ]]; then
    NF_CUR_CHIME_VOLUME="$_old_bell_volume"
  fi
  NF_CUR_CHIME_VOLUME="${NF_CUR_CHIME_VOLUME:-$NF_DEFAULT_CHIME_VOLUME}"
}

# ── State file lock ──────────────────────────────────────────────
# statusline.sh, bell.sh and nerdflair.sh can all write state.json within
# milliseconds of each other on session start. mkdir is atomic and works on
# macOS bash 3.2, which has no flock. Best effort only: wait up to ~0.5s,
# break a lock older than 5s, and never block a render indefinitely.
_NF_STATE_LOCK="${NF_STATE_FILE}.lock"
_nf_state_lock() {
  local _i _age
  for (( _i=0; _i<50; _i++ )); do
    mkdir "$_NF_STATE_LOCK" 2>/dev/null && return 0
    _age=$(( $(date +%s) - $(stat -c %Y "$_NF_STATE_LOCK" 2>/dev/null || stat -f %m "$_NF_STATE_LOCK" 2>/dev/null || echo 0) ))
    (( _age > 5 )) && rmdir "$_NF_STATE_LOCK" 2>/dev/null
    sleep 0.01
  done
  return 0
}
_nf_state_unlock() { rmdir "$_NF_STATE_LOCK" 2>/dev/null || true; }

# ── Atomic JSON write ────────────────────────────────────────────
# Usage: _nf_jq_write <target> <jq args...>
# Runs jq into a temp file and renames it over <target>. On jq failure the
# target is untouched and the temp file is removed.
_nf_jq_write() {
  local _target="$1"; shift
  local _tmp="${_target}.tmp.$$"
  if jq "$@" > "$_tmp"; then
    mv "$_tmp" "$_target"
  else
    rm -f "$_tmp"
    return 1
  fi
}

# ── Write state file atomically using jq ─────────────────────────
# Usage: _nf_write_state
# Writes NF_CUR_* variables to state.json, preserving chime_recent_styles.
_nf_write_state() {
  mkdir -p "$(dirname "$NF_STATE_FILE")"
  local _rc=0
  _nf_state_lock
  _nf_write_state_unlocked || _rc=$?
  _nf_state_unlock
  return $_rc
}
_nf_write_state_unlocked() {

  # Preserve chime_recent_styles, theme_recent and mcp_aliases from existing file
  local recent_styles="[]" recent_themes="[]" mcp_aliases="{}"
  if [[ -f "$NF_STATE_FILE" ]]; then
    recent_styles=$(jq -c '.chime_recent_styles // []' "$NF_STATE_FILE" 2>/dev/null || echo "[]")
    recent_themes=$(jq -c '.theme_recent // [] | if type == "array" then . else [] end' "$NF_STATE_FILE" 2>/dev/null || echo "[]")
    mcp_aliases=$(jq -c '.mcp_aliases // {} | if type == "object" then . else {} end' "$NF_STATE_FILE" 2>/dev/null || echo "{}")
  fi

  _nf_jq_write "$NF_STATE_FILE" -n \
    --arg mode "$NF_CUR_MODE" \
    --arg width "$NF_CUR_WIDTH" \
    --arg terminal_bell "$NF_CUR_TERMINAL_BELL" \
    --arg chime_sound "$NF_CUR_CHIME_SOUND" \
    --arg chime_volume "$NF_CUR_CHIME_VOLUME" \
    --arg chime_style "$NF_CUR_CHIME_STYLE" \
    --arg chime_events "$NF_CUR_CHIME_EVENTS" \
    --arg theme "$NF_CUR_THEME" \
    --arg background "$NF_CUR_BACKGROUND" \
    --arg footer_style "$NF_CUR_FOOTER_STYLE" \
    --arg footer_align "$NF_CUR_FOOTER_ALIGN" \
    --arg last_session "$NF_CUR_LAST_SESSION" \
    --arg spinner_verbs "$NF_CUR_SPINNER_VERBS" \
    --arg mcp_list "$NF_CUR_MCP_LIST" \
    --arg chime_long_turn "$NF_CUR_CHIME_LONG_TURN" \
    --arg chime_context "$NF_CUR_CHIME_CONTEXT" \
    --argjson recent "$recent_styles" \
    --argjson recent_themes "$recent_themes" \
    --argjson mcp_aliases "$mcp_aliases" \
    '{
      mode: $mode,
      width: $width,
      terminal_bell: $terminal_bell,
      chime_sound: $chime_sound,
      chime_volume: $chime_volume,
      chime_style: $chime_style,
      chime_events: $chime_events,
      chime_long_turn: $chime_long_turn,
      chime_context: $chime_context,
      theme: $theme,
      background: $background,
      footer_style: $footer_style,
      footer_align: $footer_align,
      theme_recent: $recent_themes,
      last_session: $last_session,
      spinner_verbs: $spinner_verbs,
      mcp_list: $mcp_list,
      chime_recent_styles: $recent,
      mcp_aliases: $mcp_aliases
    }'
}

# True when $1 is one of NF_FOOTER_STYLES.
_nf_valid_footer_style() {
  [[ -n "${1:-}" && " $NF_FOOTER_STYLES " == *" $1 "* ]]
}

# ── Update a single field in state.json atomically ───────────────
# Usage: _nf_update_field <field> <value>
# Creates the file with defaults if it doesn't exist.
_nf_update_field() {
  local field="$1" value="$2" _rc=0
  mkdir -p "$(dirname "$NF_STATE_FILE")"
  _nf_state_lock
  if [[ ! -f "$NF_STATE_FILE" ]]; then
    _nf_read_state  # populate NF_CUR_* with defaults
    _nf_write_state_unlocked
  fi
  _nf_jq_write "$NF_STATE_FILE" --arg f "$field" --arg v "$value" '.[$f] = $v' "$NF_STATE_FILE" || _rc=$?
  _nf_state_unlock
  return $_rc
}

# ── Set or clear an MCP server display override ──────────────────
# Usage: _nf_set_mcp_override <name> alias <display>
#        _nf_set_mcp_override <name> hide
#        _nf_set_mcp_override <name> show   (removes the override)
# Overrides live in state.json .mcp_aliases, keyed by the name the statusline
# shows by default; a null value hides the server.
_nf_set_mcp_override() {
  local name="$1" action="$2" display="${3:-}" _filter _rc=0
  case "$action" in
    alias) _filter='.mcp_aliases = ((.mcp_aliases // {}) + {($k): $v})' ;;
    hide)  _filter='.mcp_aliases = ((.mcp_aliases // {}) + {($k): null})' ;;
    show)  _filter='.mcp_aliases = ((.mcp_aliases // {}) | del(.[$k]))' ;;
    *) return 1 ;;
  esac
  mkdir -p "$(dirname "$NF_STATE_FILE")"
  _nf_state_lock
  if [[ ! -f "$NF_STATE_FILE" ]]; then
    _nf_read_state
    _nf_write_state_unlocked
  fi
  _nf_jq_write "$NF_STATE_FILE" --arg k "$name" --arg v "$display" "$_filter" "$NF_STATE_FILE" || _rc=$?
  _nf_state_unlock
  return $_rc
}

# ── Play audio file (cross-platform) ──────────────────────────────
# Usage: _nf_play_audio <file> <volume>
# volume: 0.0–1.0 float (afplay scale)
# Supports: afplay (macOS), paplay (PulseAudio/PipeWire on Linux)
_nf_play_audio() {
  local file="$1" volume="${2:-1}"
  [[ ! -f "$file" ]] && return 1
  if command -v afplay &>/dev/null; then
    nohup afplay --volume "$volume" "$file" &>/dev/null &
  elif command -v paplay &>/dev/null; then
    # paplay volume: 0–65536 (65536 = 100%)
    local _pa_vol
    _pa_vol=$(awk -v v="$volume" 'BEGIN {printf "%d", v * 65536}')
    nohup paplay --volume="$_pa_vol" "$file" &>/dev/null &
  fi
}

# ── Update chime_recent_styles array ─────────────────────────────
# Usage: _nf_update_recent_styles <comma_separated_styles>
_nf_update_recent_styles() {
  local styles_csv="$1" _rc=0
  mkdir -p "$(dirname "$NF_STATE_FILE")"
  _nf_state_lock
  if [[ ! -f "$NF_STATE_FILE" ]]; then
    _nf_read_state
    _nf_write_state_unlocked
  fi
  _nf_jq_write "$NF_STATE_FILE" --arg csv "$styles_csv" '.chime_recent_styles = ($csv | split(","))' "$NF_STATE_FILE" || _rc=$?
  _nf_state_unlock
  return $_rc
}
