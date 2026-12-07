#!/bin/bash
# Audio/visual notifications for Claude Code hook events.
# Called with event name as $1: Notification, PermissionRequest, PreCompact,
# SessionEnd, SessionStart, Stop, UserPromptSubmit.
#
# Reads settings from ~/.claude/nerdflair/state.json:
#   terminal_bell: on | off        (BEL char — hard-coded to Notification, PermissionRequest, Stop)
#   chime_sound:   macOS system sound name (fallback when no chime style)
#   chime_style:   style folder name from audio/ (or "random")
#   chime_events:  comma-separated list of enabled events for chimes
#   chime_volume:  0.0–1.0 (0 = muted, no audio plays)
#   chime_long_turn: seconds a turn must run before Stop chimes or rings (0 = every turn)

set -euo pipefail

EVENT="${1:-}"

# Read stdin payload (Claude Code passes JSON with session context)
_stdin_data=""
if ! [ -t 0 ]; then
  _stdin_data=$(cat)
fi

# Resolve plugin root (hooks/ is one level down from plugin root)
PLUGIN_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
AUDIO_DIR="$PLUGIN_ROOT/assets/audio"

# shellcheck source=../scripts/lib.sh
source "$PLUGIN_ROOT/scripts/lib.sh"
# shellcheck source=../scripts/theme.sh
source "$PLUGIN_ROOT/scripts/theme.sh"
_nf_require_jq

# Only known hook events do anything; a missing or unknown name is a no-op.
[[ -n "$EVENT" ]] || exit 0
case " $NF_ALL_CHIME_EVENTS " in
  *" $EVENT "*) ;;
  *) exit 0 ;;
esac

# Read state (populates NF_CUR_* with legacy migration)
_nf_read_state

# If no state file exists, nerdflair is not installed — exit silently
if [[ ! -f "$NF_STATE_FILE" ]]; then
  exit 0
fi

terminal_bell="$NF_CUR_TERMINAL_BELL"
chime_sound="$NF_CUR_CHIME_SOUND"
chime_style="$NF_CUR_CHIME_STYLE"
chime_events="$NF_CUR_CHIME_EVENTS"
chime_volume="$NF_CUR_CHIME_VOLUME"
chime_long_turn=$((10#$NF_CUR_CHIME_LONG_TURN))  # digits only, checked by _nf_read_state

# Hard-coded events that trigger the terminal bell (BEL character)
TERMINAL_BELL_EVENTS="Notification,PermissionRequest,Stop"

# Extract session_id from stdin payload
_session_id=""
if [[ -n "$_stdin_data" ]]; then
  _session_id=$(echo "$_stdin_data" | jq -r '.session_id // empty' 2>/dev/null || true)
fi
_nf_valid_session_id "$_session_id" || _session_id=""

# Suppress SessionStart for resumed sessions and post-compaction restarts.
# Two checks:
#   1. source is "resume" (/resume) or "compact" (restart after compaction)
#   2. session_id == last_session (same session already seen by statusline)
if [[ "$EVENT" == "SessionStart" ]]; then
  _source=""
  if [[ -n "$_stdin_data" ]]; then
    _source=$(echo "$_stdin_data" | jq -r '.source // empty' 2>/dev/null || true)
  fi
  if [[ "$_source" == "resume" || "$_source" == "compact" ]]; then
    exit 0
  fi
  if [[ -n "$_session_id" && -n "$NF_CUR_LAST_SESSION" ]]; then
    if [[ "$_session_id" == "$NF_CUR_LAST_SESSION" ]]; then
      exit 0
    fi
  fi
fi

# ── Resolve chime style (per-session) ──
# Each session gets a JSON file: ~/.claude/nerdflair/sessions/<session_id>
#   {"chime":"StyleName"}
# The global chime_recent_styles list in the shared state file prevents
# repeats across sessions. The statusline reads the per-session file.
mkdir -p "$NF_SESSION_DIR"
_session_file=""
if [[ -n "$_session_id" ]]; then
  _session_file="$NF_SESSION_DIR/${_session_id}"
fi

_resolved_style="$chime_style"
if [[ "$_resolved_style" == "random" ]]; then
  if [[ "$EVENT" == "SessionStart" && -d "$AUDIO_DIR" ]]; then
    # New session: pick a fresh random style, avoiding recently used ones
    _styles=()
    while IFS= read -r d; do
      _styles+=("$(basename "$d")")
    done < <(find "$AUDIO_DIR" -mindepth 1 -maxdepth 1 -type d | sort)
    if [[ ${#_styles[@]} -gt 0 ]]; then
      _recent_csv=$(_nf_read_recent_styles)
      _recent=()
      if [[ -n "$_recent_csv" ]]; then
        IFS=',' read -ra _recent <<< "$_recent_csv"
      fi
      _candidates=()
      for s in "${_styles[@]}"; do
        _is_recent=false
        if [[ ${#_recent[@]} -gt 0 ]]; then
          for r in "${_recent[@]}"; do
            if [[ "$s" == "$r" ]]; then _is_recent=true; break; fi
          done
        fi
        if [[ "$_is_recent" == "false" ]]; then
          _candidates+=("$s")
        fi
      done
      if [[ ${#_candidates[@]} -eq 0 ]]; then
        _candidates=("${_styles[@]}")
      fi
      _resolved_style="${_candidates[$((RANDOM % ${#_candidates[@]}))]}"
      # Update global recent history (keep last 10)
      _recent+=("$_resolved_style")
      while [[ ${#_recent[@]} -gt 10 ]]; do
        _recent=("${_recent[@]:1}")
      done
      _recent_joined=$(IFS=','; printf '%s' "${_recent[*]}")
      _nf_update_recent_styles "$_recent_joined"
    fi
  elif [[ -n "$_session_file" && -f "$_session_file" ]]; then
    # Non-SessionStart: reuse this session's resolved style from session JSON
    _prev=$(jq -r '.chime // empty' "$_session_file" 2>/dev/null || true)
    if [[ -n "$_prev" && "$_prev" != "random" ]]; then
      _resolved_style="$_prev"
    fi
  fi
else
  # Non-random global style: check for per-session override (set by chime-session)
  if [[ "$EVENT" != "SessionStart" && -n "$_session_file" && -f "$_session_file" ]]; then
    _prev=$(jq -r '.chime // empty' "$_session_file" 2>/dev/null || true)
    if [[ -n "$_prev" && "$_prev" != "$_resolved_style" ]]; then
      _resolved_style="$_prev"
    fi
  fi
fi

# Write session file as JSON
if [[ -n "$_session_file" ]]; then
  if [[ "$EVENT" == "SessionStart" ]]; then
    # Merge, not overwrite: the session's first render may already have
    # picked its random theme.
    _nf_jq_write "$_session_file" --arg c "$_resolved_style" \
      '(if type == "object" then . else {} end) + {chime: $c}' "$_session_file" 2>/dev/null \
      || jq -n --arg c "$_resolved_style" '{chime:$c}' > "$_session_file"
    # A random theme is picked once per session and kept in its file.
    if [[ "$NF_CUR_THEME" == "random" ]]; then
      _nf_ensure_session_theme "$_session_id" >/dev/null
    fi
  elif [[ "$_resolved_style" != "random" && ! -f "$_session_file" ]]; then
    jq -n --arg c "$_resolved_style" '{chime:$c}' > "$_session_file"
  elif [[ -f "$_session_file" ]]; then
    touch "$_session_file" 2>/dev/null || true  # keep the 7-day prune from removing a live session
  fi
fi

# ── Long-turn gate ──
# UserPromptSubmit stamps the turn's start in the session file, so Stop can stay
# quiet (no chime, no bell) for turns shorter than chime_long_turn seconds.
# A turn with no recorded start chimes as before.
_short_turn=false
if [[ -n "$_session_file" ]]; then
  if [[ "$EVENT" == "UserPromptSubmit" ]]; then
    _now=$(date +%s)
    _nf_jq_write "$_session_file" --argjson t "$_now" '. + {turn_start: $t}' "$_session_file" 2>/dev/null \
      || jq -n --argjson t "$_now" '{turn_start: $t}' > "$_session_file"
  elif [[ "$EVENT" == "Stop" && "$chime_long_turn" -gt 0 && -f "$_session_file" ]]; then
    _turn_start=$(jq -r '.turn_start // empty' "$_session_file" 2>/dev/null || true)
    if [[ "$_turn_start" =~ ^[0-9]+$ ]] && (( $(date +%s) - _turn_start < chime_long_turn )); then
      _short_turn=true
    fi
  fi
fi

# Clean up per-session file on SessionEnd
if [[ "$EVENT" == "SessionEnd" && -n "$_session_file" ]]; then
  rm -f "$_session_file" "$_session_file.context-alert"
fi

# On SessionStart, prune stale session files older than 7 days
if [[ "$EVENT" == "SessionStart" ]]; then
  find "$NF_SESSION_DIR" -type f -mtime +7 -delete 2>/dev/null || true
fi

[[ "$_short_turn" == "true" ]] && exit 0

# Exit early if terminal bell is off and chime volume is 0
_chime_muted=$(awk -v v="$chime_volume" 'BEGIN {print (v+0 <= 0) ? 1 : 0}')
if [[ "$terminal_bell" == "off" && "$_chime_muted" == "1" ]]; then
  exit 0
fi

# Hooks run without a controlling TTY, so /dev/tty won't work.
# Walk up the process tree to find the TTY of the parent Claude process.
_find_tty() {
  local pid=$$
  while [ "$pid" -gt 1 ]; do
    local tty
    tty=$(ps -o tty= -p "$pid" 2>/dev/null | tr -d ' ')
    # macOS prints "??" for no TTY, Linux prints "?" (procps) or "-".
    if [ -n "$tty" ] && [ "$tty" != "??" ] && [ "$tty" != "?" ] && [ "$tty" != "-" ]; then
      echo "/dev/$tty"
      return 0
    fi
    pid=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
  done
  return 1
}

# Send terminal bell (BEL character) — hard-coded to attention-seeking events only
if [[ "$terminal_bell" == "on" ]] && echo ",$TERMINAL_BELL_EVENTS," | grep -q ",$EVENT,"; then
  if tty_path=$(_find_tty); then
    printf "\a" > "$tty_path" 2>/dev/null || true
  fi
fi

# Play chime — user-configurable events, skip if volume is 0 or no audio player
if [[ "$_chime_muted" != "1" ]] && echo ",$chime_events," | grep -q ",$EVENT,"; then
  _audio_file="$AUDIO_DIR/$_resolved_style/$_resolved_style-$EVENT.mp3"
  if [[ -f "$_audio_file" ]]; then
    _nf_play_audio "$_audio_file" "$chime_volume"
  else
    # Fallback to macOS system sound
    [[ "$chime_sound" =~ ^[A-Za-z0-9_-]+$ ]] || chime_sound="Glass"  # state value becomes a path segment
    _sys_sound="/System/Library/Sounds/${chime_sound}.aiff"
    if [[ -f "$_sys_sound" ]]; then
      _nf_play_audio "$_sys_sound" "$chime_volume"
    fi
  fi
fi
