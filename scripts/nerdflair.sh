#!/bin/bash
set -euo pipefail
# nerdflair — Configure Claude Code statusline layout and width.
#
# Usage:
#   nerdflair                      # cycle layout to next mode
#   nerdflair layout               # cycle layout: full, compact, minimal, full
#   nerdflair layout full          # set layout directly
#   nerdflair chime-events         # show/edit which events play chimes
#   nerdflair chime-style          # cycle chime style: random, BalladPiano, ..., random
#   nerdflair chime-style random   # set chime style directly
#   nerdflair chime-volume 50      # set chime volume to 50% (0 = muted)
#   nerdflair chime-long-turn 60   # Stop chimes and rings only after turns of 60s or more (off = every turn)
#   nerdflair chime-context 90     # chime once when context is 90% of the way to auto-compact (off = never)
#   nerdflair theme                # list color themes, dark and light
#   nerdflair theme nord           # set the color theme (color-palette and color are aliases)
#   nerdflair theme random         # a random theme for each new session, matching the background
#   nerdflair theme-session nord   # set the theme for the current session only
#   nerdflair background light     # which themes random picks from: auto, dark or light
#   nerdflair footer-style         # list the turn footer's styles
#   nerdflair footer-style fade    # set how the turn footer sits on its row
#   nerdflair footer-align center  # where the turn footer's stats sit: left, center or right
#   nerdflair terminal-bell        # toggle terminal bell on/off (BEL char on Notification/PermissionRequest/Stop)
#   nerdflair width 60             # set layout width to 60
#   nerdflair width auto           # reset to auto (terminal width)
#   nerdflair spinner-verbs         # toggle nerdflair spinner verbs on/off
#   nerdflair spinner-verbs enable  # enable nerdflair spinner verbs
#   nerdflair spinner-verbs disable # disable (restore Claude Code defaults)
#   nerdflair mcp-list             # toggle the MCP list: compact (one list, the default) or grouped by source
#   nerdflair mcp-list compact     # set the MCP list style directly
#   nerdflair mcp-alias            # list MCP display overrides
#   nerdflair mcp-alias Expedia Trips # show the "Expedia" MCP server as "Trips"
#   nerdflair mcp-hide "Gusto DEMO"   # leave a server out of the MCP list
#   nerdflair mcp-show Expedia     # remove an alias or hide, restoring the default
#   nerdflair info                 # show current settings without changing anything
#
# State is persisted in ~/.claude/nerdflair/state.json
# Spinner verbs are written directly to ~/.claude/settings.json (spinnerVerbs field).
# The statusline script reads this file on every render.

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"
# shellcheck source=theme.sh
source "$SCRIPT_DIR/theme.sh"
_nf_require_jq

# Ensure the directory exists
mkdir -p "$(dirname "$NF_STATE_FILE")"

# Read current state (populates NF_CUR_* variables with legacy migration)
_nf_read_state

# True when the spinnerVerbs in settings.json were written by nerdflair.
# State records this explicitly; a state file that predates the marker falls
# back to looking for one of nerdflair's own verbs.
_nf_spinners_are_ours() {
  [[ "$NF_CUR_SPINNER_VERBS" == "on" ]] && return 0
  [[ -n "$NF_CUR_SPINNER_VERBS" ]] && return 1
  [[ -f "$NF_SETTINGS_FILE" ]] || return 1
  [[ "$(jq '.spinnerVerbs.verbs // [] | map(select(contains("Chugging an estus flask"))) | length > 0' "$NF_SETTINGS_FILE" 2>/dev/null)" == "true" ]]
}
_nf_mark_spinners() { NF_CUR_SPINNER_VERBS="$1"; _nf_update_field spinner_verbs "$1"; }

# Lists the turn footer's styles, marking the current one.
_list_footer_styles() {
  local style desc mark
  printf '%bFooter styles:%b\n' "$NF_CYAN" "$NF_RST"
  for style in $NF_FOOTER_STYLES; do
    case "$style" in
      default)  desc="the stats with no background" ;;
      stripe)   desc="a full-width stripe" ;;
      bar)      desc="a full-width bar with rounded ends, like the context bar" ;;
      pill)     desc="one rounded pill around the stats" ;;
      pills)    desc="a tinted pill for each stat" ;;
      solid)    desc="a solid pill for each stat, dark text" ;;
      fade)     desc="a stripe that fades out to the right" ;;
      disabled) desc="no NerdFlair footer: Claude Code's own turn line" ;;
    esac
    if [[ "$style" == "$NF_CUR_FOOTER_STYLE" ]]; then
      printf '  %b%-8s %s  ◄%b\n' "$NF_GREEN" "$style" "$desc" "$NF_RST"
    else
      printf '  %-8s %s\n' "$style" "$desc"
    fi
  done
  printf '\n%bSet with: /nerdflair footer-style <style>%b\n' "$NF_DIM" "$NF_RST"
}

# Alias NF_CUR_* to current_* for readability in this script
current_mode="$NF_CUR_MODE"
current_width="$NF_CUR_WIDTH"
current_theme="$NF_CUR_THEME"
current_terminal_bell="$NF_CUR_TERMINAL_BELL"
current_chime_sound="$NF_CUR_CHIME_SOUND"
current_chime_style="$NF_CUR_CHIME_STYLE"
current_chime_events="$NF_CUR_CHIME_EVENTS"
current_chime_volume="$NF_CUR_CHIME_VOLUME"

# ── Parse arguments ──────────────────────────────────────────────
next_mode=""
next_width=""
toggle_terminal_bell=false
set_chime_style=""
cycle_chime_style=false
toggle_chime_event=""
set_volume=""
show_info=false
cycle_layout=false

while [[ $# -gt 0 ]]; do
  case "$1" in
    info)
      show_info=true
      shift
      ;;
    layout)
      if [[ -n "${2:-}" && "${2:-}" != -* ]]; then
        if ! _nf_valid_mode "$2"; then
          printf '%b✗ Unknown layout "%s"%b\n' "$NF_RED" "$2" "$NF_RST"
          printf '  Valid layouts: %s\n' "$NF_VALID_MODES"
          exit 1
        fi
        next_mode="$2"
        shift 2
      else
        cycle_layout=true
        shift
      fi
      ;;
    width|--width|-w)
      if [[ -z "${2:-}" ]]; then
        printf '%b✗ width requires a value (number or "auto")%b\n' "$NF_RED" "$NF_RST"
        exit 1
      fi
      if [[ "$2" == "auto" ]]; then
        next_width="auto"
      elif [[ "$2" =~ ^[0-9]+$ ]] && (( $2 >= 50 && $2 <= 150 )); then
        next_width="$2"
      else
        printf '%b✗ Width must be 50-150 or "auto"%b\n' "$NF_RED" "$NF_RST"
        exit 1
      fi
      shift 2
      ;;
    terminal-bell|bell)
      toggle_terminal_bell=true
      shift
      ;;
    chimes)
      # Legacy: treat as alias for chime-volume toggle (not documented)
      # If chimes are muted, restore the default volume; otherwise mute
      _cur_muted=$(awk -v v="$current_chime_volume" 'BEGIN {print (v+0 <= 0) ? 1 : 0}')
      if [[ "$_cur_muted" == "1" ]]; then
        set_volume="$NF_DEFAULT_CHIME_VOLUME"
      else
        set_volume="0"
      fi
      shift
      ;;
    chime-session)
      # Set the chime style for the current session only (does not change global setting)
      # Uses last_session from state to find the active session file
      _cs_session="$NF_CUR_LAST_SESSION"
      _nf_valid_session_id "$_cs_session" || _cs_session=""
      if [[ -z "$_cs_session" ]]; then
        printf '%b✗ No active session found%b\n' "$NF_RED" "$NF_RST"
        exit 1
      fi
      _cs_session_file="$NF_SESSION_DIR/${_cs_session}"

      AUDIO_DIR="$(cd "$SCRIPT_DIR/../assets/audio" 2>/dev/null && pwd)" || AUDIO_DIR=""
      _cs_styles=()
      if [[ -n "$AUDIO_DIR" && -d "$AUDIO_DIR" ]]; then
        while IFS= read -r d; do
          _cs_styles+=("$(basename "$d")")
        done < <(find "$AUDIO_DIR" -mindepth 1 -maxdepth 1 -type d | sort)
      fi
      if (( ${#_cs_styles[@]} == 0 )); then
        printf '%b✗ No chime styles found under %s%b\n' "$NF_RED" "${AUDIO_DIR:-assets/audio}" "$NF_RST"
        exit 1
      fi

      if [[ -n "${2:-}" && "${2:-}" != -* ]]; then
        # Set directly
        _cs_target="$2"
        shift 2
      else
        # No argument: list available styles with numbers and current marker
        _cs_current=""
        if [[ -f "$_cs_session_file" ]]; then
          _cs_current=$(jq -r '.chime // empty' "$_cs_session_file" 2>/dev/null || true)
        fi
        printf '%bSession chime styles:%b\n' "$NF_CYAN" "$NF_RST"
        for i in "${!_cs_styles[@]}"; do
          _num=$((i + 1))
          if [[ "${_cs_styles[$i]}" == "$_cs_current" ]]; then
            printf '  %b%2d. %s  ◄%b\n' "$NF_GREEN" "$_num" "${_cs_styles[$i]}" "$NF_RST"
          else
            printf '  %2d. %s\n' "$_num" "${_cs_styles[$i]}"
          fi
        done
        printf '\n%bSet with: nerdflair chime-session <name|number>%b\n' "$NF_DIM" "$NF_RST"
        exit 0
      fi

      # If target is a number, resolve to style name
      if [[ "$_cs_target" =~ ^[0-9]+$ ]]; then
        _cs_idx=$((_cs_target - 1))
        if (( _cs_idx >= 0 && _cs_idx < ${#_cs_styles[@]} )); then
          _cs_target="${_cs_styles[$_cs_idx]}"
        else
          printf '%b✗ Invalid number "%s" (1-%d)%b\n' "$NF_RED" "$_cs_target" "${#_cs_styles[@]}" "$NF_RST"
          exit 1
        fi
      fi

      # Validate style name
      _cs_matched=""
      for s in "${_cs_styles[@]}"; do
        if [[ "$(_nf_lower "$s")" == "$(_nf_lower "$_cs_target")" ]]; then
          _cs_matched="$s"
          break
        fi
      done
      if [[ -z "$_cs_matched" ]]; then
        printf '%b✗ Unknown chime style "%s"%b\n' "$NF_RED" "$_cs_target" "$NF_RST"
        printf '  Available: %s\n' "${_cs_styles[*]}"
        exit 1
      fi

      # Create session file if it doesn't exist (e.g. session started before plugin was installed)
      if [[ ! -f "$_cs_session_file" ]]; then
        mkdir -p "$NF_SESSION_DIR"
        jq -n --arg c "$_cs_matched" '{chime:$c}' > "$_cs_session_file"
      else
        # Update session file: overwrite chime
        _nf_jq_write "$_cs_session_file" --arg chime "$_cs_matched" '.chime = $chime' "$_cs_session_file"
      fi

      printf '%b✓ Session chime: %s%b (this session only)\n' "$NF_GREEN" "$_cs_matched" "$NF_RST"

      # Play the SessionStart sound for the new style
      _cs_audio="$AUDIO_DIR/$_cs_matched/$_cs_matched-SessionStart.mp3"
      _nf_play_audio "$_cs_audio" "$NF_CUR_CHIME_VOLUME"
      exit 0
      ;;
    chime-style)
      if [[ -n "${2:-}" && "${2:-}" != -* ]]; then
        set_chime_style="$2"
        shift 2
      else
        cycle_chime_style=true
        shift
      fi
      ;;
    bell-sound|audio-style)
      # Legacy aliases
      if [[ -n "${2:-}" && "${2:-}" != -* ]]; then
        set_chime_style="$2"
        shift 2
      else
        cycle_chime_style=true
        shift
      fi
      ;;
    chime-events|audio-events)
      if [[ -n "${2:-}" && "${2:-}" != -* ]]; then
        toggle_chime_event="$2"
        shift 2
      else
        toggle_chime_event="__show__"
        shift
      fi
      ;;
    chime-volume|volume)
      if [[ -z "${2:-}" ]]; then
        printf '%b✗ chime-volume requires a value (0-100)%b\n' "$NF_RED" "$NF_RST"
        exit 1
      fi
      _vol="$2"
      if [[ "$_vol" =~ ^[0-9]+%?$ ]]; then
        _vol="${_vol%\%}"
        _vol=$((10#$_vol))  # "08" is eight percent, not octal
        if (( _vol < 0 || _vol > 100 )); then
          printf '%b✗ Volume must be 0-100%b\n' "$NF_RED" "$NF_RST"
          exit 1
        fi
        set_volume=$(LC_ALL=C awk -v v="$_vol" 'BEGIN {printf "%.2f", v / 100}')
      else
        printf '%b✗ Volume must be 0-100 (integer)%b\n' "$NF_RED" "$NF_RST"
        exit 1
      fi
      shift 2
      ;;
    spinner-verbs|spinner)
      # Toggle nerdflair spinner verbs in ~/.claude/settings.json
      # Reads verbs from assets/text/spinners.txt (one per line)
      _verbs_file="$(cd "$SCRIPT_DIR/../assets/text" 2>/dev/null && pwd)/spinners.txt"
      _sv_action="${2:-__toggle__}"
      shift
      [[ "$_sv_action" != "__toggle__" ]] && shift

      # Check if nerdflair verbs are currently enabled
      _sv_enabled=false
      _nf_spinners_are_ours && _sv_enabled=true

      if [[ "$_sv_action" == "__toggle__" || "$_sv_action" == "enable" || "$_sv_action" == "disable" ]]; then
        # Determine target state
        if [[ "$_sv_action" == "enable" ]]; then
          _target="on"
        elif [[ "$_sv_action" == "disable" ]]; then
          _target="off"
        elif [[ "$_sv_enabled" == "true" ]]; then
          _target="off"
        else
          _target="on"
        fi

        _backup_file="$HOME/.claude/nerdflair/spinnerVerbs.backup.json"

        if [[ "$_target" == "on" ]]; then
          # Read verbs from file
          if [[ ! -f "$_verbs_file" ]]; then
            printf '%b✗ Verbs file not found: %s%b\n' "$NF_RED" "$_verbs_file" "$NF_RST"
            exit 1
          fi
          _verbs_json=$(jq -R -s '[split("\n")[] | select(length > 0)]' < "$_verbs_file")
          _count=$(echo "$_verbs_json" | jq 'length')
          if [[ "$_count" -eq 0 ]]; then
            printf '%b✗ No verbs found in %s%b\n' "$NF_RED" "$_verbs_file" "$NF_RST"
            exit 1
          fi
          # Back up existing spinnerVerbs if they exist and aren't nerdflair's
          if [[ -f "$NF_SETTINGS_FILE" ]] && jq -e '.spinnerVerbs' "$NF_SETTINGS_FILE" &>/dev/null; then
            if ! _nf_spinners_are_ours; then
              mkdir -p "$(dirname "$_backup_file")"
              jq '.spinnerVerbs' "$NF_SETTINGS_FILE" > "$_backup_file"
              printf '%b✓ Backed up existing spinner verbs to %s%b\n' "$NF_CYAN" "$_backup_file" "$NF_RST"
            fi
          fi
          # Write to settings.json
          if [[ ! -f "$NF_SETTINGS_FILE" ]]; then
            echo '{}' > "$NF_SETTINGS_FILE"
          fi
          _nf_jq_write "$NF_SETTINGS_FILE" --argjson verbs "$_verbs_json" '.spinnerVerbs = {"mode": "replace", "verbs": $verbs}' "$NF_SETTINGS_FILE"
          _nf_mark_spinners on
          printf '%b✓ Spinner verbs: on%b (%s verbs loaded). Restart Claude Code to apply.\n' "$NF_GREEN" "$NF_RST" "$_count"
        else
          # Restore backed-up spinnerVerbs, or remove entirely
          if [[ -f "$_backup_file" ]]; then
            _backup_json=$(cat "$_backup_file")
            _nf_jq_write "$NF_SETTINGS_FILE" --argjson sv "$_backup_json" '.spinnerVerbs = $sv' "$NF_SETTINGS_FILE"
            rm "$_backup_file"
            _nf_mark_spinners off
            printf '%b✓ Spinner verbs: restored%b (previous verbs recovered from backup). Restart Claude Code to apply.\n' "$NF_GREEN" "$NF_RST"
          else
            if [[ -f "$NF_SETTINGS_FILE" ]] && jq -e '.spinnerVerbs' "$NF_SETTINGS_FILE" &>/dev/null && _nf_spinners_are_ours; then
              _nf_jq_write "$NF_SETTINGS_FILE" 'del(.spinnerVerbs)' "$NF_SETTINGS_FILE"
            fi
            _nf_mark_spinners off
            printf '%b✓ Spinner verbs: off%b (back to defaults). Restart Claude Code to apply.\n' "$NF_GREEN" "$NF_RST"
          fi
        fi
        exit 0

      else
        printf '%b✗ Unknown spinner-verbs action "%s"%b\n' "$NF_RED" "$_sv_action" "$NF_RST"
        printf '  Usage: nerdflair spinner-verbs [enable|disable]\n'
        exit 1
      fi
      ;;
    theme|color-palette|color)
      if [[ -z "${2:-}" ]]; then
        _nf_list_themes "$current_theme"
        exit 0
      fi
      if [[ "$2" != "random" ]] && ! _nf_theme_valid_id "$2"; then
        printf '%b✗ Unknown theme "%s"%b\n' "$NF_RED" "$2" "$NF_RST"
        printf '  Themes: %s, random\n' "$(_nf_theme_ids | paste -sd, - | sed 's/,/, /g')"
        exit 1
      fi
      _nf_update_field theme "$2"
      # Takes effect in the current session at once, even over its random
      # pick; with random, it draws a fresh one on its next render.
      _nf_clear_session_theme "$NF_CUR_LAST_SESSION"
      if [[ "$2" == "random" ]]; then
        printf '%b✓ Theme: random%b (a %s theme for each new session)\n' "$NF_GREEN" "$NF_RST" "$(_nf_resolve_background)"
      else
        printf '%b✓ Theme: %s%b\n' "$NF_GREEN" "$(_nf_theme_name "$2")" "$NF_RST"
      fi
      exit 0
      ;;
    theme-session)
      # Set the theme for the current session only (does not change the global setting)
      _ts_session="$NF_CUR_LAST_SESSION"
      _nf_valid_session_id "$_ts_session" || _ts_session=""
      if [[ -z "$_ts_session" ]]; then
        printf '%b✗ No active session found%b\n' "$NF_RED" "$NF_RST"
        exit 1
      fi
      if [[ -z "${2:-}" ]] || ! _nf_theme_valid_id "$2"; then
        printf '%b✗ Unknown theme "%s"%b\n' "$NF_RED" "${2:-}" "$NF_RST"
        printf '  Themes: %s\n' "$(_nf_theme_ids | paste -sd, - | sed 's/,/, /g')"
        exit 1
      fi
      _nf_set_session_theme "$_ts_session" "$2"
      printf '%b✓ Session theme: %s%b (this session only)\n' "$NF_GREEN" "$(_nf_theme_name "$2")" "$NF_RST"
      exit 0
      ;;
    background)
      case "${2:-}" in
        auto|dark|light) ;;
        *) printf '%b✗ background must be auto, dark or light%b\n' "$NF_RED" "$NF_RST"
           exit 1 ;;
      esac
      _nf_update_field background "$2"
      NF_CUR_BACKGROUND="$2"
      printf '%b✓ Background: %s%b (random picks %s themes)\n' "$NF_GREEN" "$2" "$NF_RST" "$(_nf_resolve_background)"
      exit 0
      ;;
    footer-align)
      case "${2:-}" in
        left|center|right) ;;
        "") printf 'Footer alignment: %s%b (left, center or right; fade always draws left)%b\n' "$NF_CUR_FOOTER_ALIGN" "$NF_DIM" "$NF_RST"
            exit 0 ;;
        *) printf '%b✗ footer-align must be left, center or right%b\n' "$NF_RED" "$NF_RST"
           exit 1 ;;
      esac
      _nf_update_field footer_align "$2"
      printf '%b✓ Footer alignment: %s%b (from the next turn)\n' "$NF_GREEN" "$2" "$NF_RST"
      exit 0
      ;;
    footer-style)
      if [[ -z "${2:-}" ]]; then
        _list_footer_styles
        exit 0
      fi
      _fs="$2"
      [[ "$_fs" == "none" ]] && _fs="default"  # its name before it was called default
      if ! _nf_valid_footer_style "$_fs"; then
        printf '%b✗ Unknown footer style "%s"%b\n\n' "$NF_RED" "$2" "$NF_RST"
        _list_footer_styles
        exit 1
      fi
      _nf_update_field footer_style "$_fs"
      printf '%b✓ Footer style: %s%b (from the next turn)\n' "$NF_GREEN" "$_fs" "$NF_RST"
      exit 0
      ;;
    chime-long-turn)
      # Seconds a turn must run before its Stop chime and terminal bell; 0 or off = every turn.
      case "${2:-}" in
        off) _lt=0 ;;
        "") printf '%b✗ chime-long-turn requires a value (seconds, or off)%b\n' "$NF_RED" "$NF_RST"
            exit 1 ;;
        *) if [[ "$2" =~ ^[0-9]+$ ]] && (( 10#$2 <= 86400 )); then
             _lt=$((10#$2))
           else
             printf '%b✗ chime-long-turn must be 0-86400 seconds, or off%b\n' "$NF_RED" "$NF_RST"
             exit 1
           fi ;;
      esac
      _nf_update_field chime_long_turn "$_lt"
      if (( _lt == 0 )); then
        printf '%b✓ Stop chimes after every turn%b\n' "$NF_GREEN" "$NF_RST"
      else
        printf '%b✓ Stop chimes only after turns of %ss or more%b\n' "$NF_GREEN" "$_lt" "$NF_RST"
      fi
      exit 0
      ;;
    chime-context)
      # Percent of the way to auto-compact that plays the PreCompact chime once; 0 or off = never.
      case "${2:-}" in
        off) _cc=0 ;;
        "") printf '%b✗ chime-context requires a value (1-100, or off)%b\n' "$NF_RED" "$NF_RST"
            exit 1 ;;
        *) if [[ "$2" =~ ^[0-9]+%?$ ]] && (( 10#${2%\%} <= 100 )); then
             _cc=$((10#${2%\%}))
           else
             printf '%b✗ chime-context must be 1-100, or off%b\n' "$NF_RED" "$NF_RST"
             exit 1
           fi ;;
      esac
      _nf_update_field chime_context "$_cc"
      if (( _cc == 0 )); then
        printf '%b✓ Context alert off%b\n' "$NF_GREEN" "$NF_RST"
      else
        printf '%b✓ Chime once when context is %s%% of the way to auto-compact%b\n' "$NF_GREEN" "$_cc" "$NF_RST"
      fi
      exit 0
      ;;
    mcp-list)
      # Every server in one list (compact, the default), or one list per source (grouped).
      case "${2:-}" in
        grouped|compact) _ml="$2" ;;
        "") if [[ "$NF_CUR_MCP_LIST" == "compact" ]]; then _ml="grouped"; else _ml="compact"; fi ;;
        *) printf '%b✗ Unknown MCP list style "%s"%b\n' "$NF_RED" "$2" "$NF_RST"
           printf '  Valid styles: grouped, compact\n'
           exit 1 ;;
      esac
      _nf_update_field mcp_list "$_ml"
      printf '%b✓ MCP list: %s%b\n' "$NF_GREEN" "$_ml" "$NF_RST"
      exit 0
      ;;
    mcp-alias|mcp-hide|mcp-show)
      # Display overrides for the MCP list, keyed by the name shown by default.
      _mcp_cmd="$1"
      if [[ "$_mcp_cmd" == "mcp-alias" && $# -eq 1 ]]; then
        _overrides=$(jq -r '.mcp_aliases // {} | to_entries[] | "\(.key): \(.value // "hidden")"' "$NF_STATE_FILE" 2>/dev/null || true)
        if [[ -z "$_overrides" ]]; then
          printf '%bNo MCP overrides%b\n' "$NF_DIM" "$NF_RST"
        else
          printf '%bMCP overrides:%b\n' "$NF_CYAN" "$NF_RST"
          while IFS= read -r _line; do printf '  %s\n' "$_line"; done <<< "$_overrides"
        fi
        printf '\n%bSet with: nerdflair mcp-alias <name> <display> | mcp-hide <name> | mcp-show <name>%b\n' "$NF_DIM" "$NF_RST"
        exit 0
      fi
      if [[ -z "${2:-}" ]] || [[ "$_mcp_cmd" == "mcp-alias" && -z "${3:-}" ]]; then
        case "$_mcp_cmd" in
          mcp-alias) printf '%b✗ Usage: nerdflair mcp-alias <name> <display>%b\n' "$NF_RED" "$NF_RST" ;;
          *)         printf '%b✗ Usage: nerdflair %s <name>%b\n' "$NF_RED" "$_mcp_cmd" "$NF_RST" ;;
        esac
        exit 1
      fi
      case "$_mcp_cmd" in
        mcp-alias)
          _nf_set_mcp_override "$2" alias "$3"
          printf '%b✓ MCP server "%s" shown as "%s"%b\n' "$NF_GREEN" "$2" "$3" "$NF_RST" ;;
        mcp-hide)
          _nf_set_mcp_override "$2" hide
          printf '%b✓ MCP server "%s" hidden%b\n' "$NF_GREEN" "$2" "$NF_RST" ;;
        mcp-show)
          _nf_set_mcp_override "$2" show
          printf '%b✓ MCP server "%s" shown under its default name%b\n' "$NF_GREEN" "$2" "$NF_RST" ;;
      esac
      exit 0
      ;;
    install)
      # Idempotent install / upgrade: preserve user settings, refresh plugin state.
      if [[ ! -f "$NF_STATE_FILE" ]]; then
        # NF_CUR_* already hold the defaults applied by _nf_read_state.
        _nf_write_state
        printf '%b✓ Settings initialized to defaults%b\n' "$NF_GREEN" "$NF_RST"
      else
        # Re-write state to apply migrations and clean up legacy fields
        _nf_write_state
        printf '%b✓ Existing settings preserved%b\n' "$NF_GREEN" "$NF_RST"
      fi

      # Configure statusLine: a launcher at a fixed path that finds the current
      # plugin version on every refresh (see launcher.sh), plus the folder this
      # install ran from, for development checkouts and as a fallback.
      mkdir -p "$HOME/.claude/nerdflair"
      cp "$SCRIPT_DIR/launcher.sh" "$HOME/.claude/nerdflair/statusline.sh"
      (cd "$SCRIPT_DIR/.." && pwd) > "$HOME/.claude/nerdflair/plugin_root"
      _sl_cmd="bash \"$HOME/.claude/nerdflair/statusline.sh\""  # quoted: the path may contain spaces
      if [[ ! -f "$NF_SETTINGS_FILE" ]]; then
        echo '{}' > "$NF_SETTINGS_FILE"
      fi
      _nf_jq_write "$NF_SETTINGS_FILE" --arg cmd "$_sl_cmd" '.statusLine = {"type": "command", "command": $cmd}' "$NF_SETTINGS_FILE"
      printf '%b✓ statusLine configured in settings.json%b\n' "$NF_GREEN" "$NF_RST"

      # Refresh spinnerVerbs if nerdflair spinners were previously enabled
      if [[ -f "$NF_SETTINGS_FILE" ]] && jq -e '.spinnerVerbs' "$NF_SETTINGS_FILE" &>/dev/null; then
        if _nf_spinners_are_ours; then
          _verbs_file="$(cd "$SCRIPT_DIR/../assets/text" 2>/dev/null && pwd)/spinners.txt"
          if [[ -f "$_verbs_file" ]]; then
            _verbs_json=$(jq -R -s '[split("\n")[] | select(length > 0)]' < "$_verbs_file")
            _count=$(echo "$_verbs_json" | jq 'length')
            _nf_jq_write "$NF_SETTINGS_FILE" --argjson verbs "$_verbs_json" '.spinnerVerbs = {"mode": "replace", "verbs": $verbs}' "$NF_SETTINGS_FILE"
            _nf_mark_spinners on
            printf '%b✓ Spinner verbs refreshed%b (%s verbs)\n' "$NF_GREEN" "$NF_RST" "$_count"
          fi
        fi
      fi

      exit 0
      ;;
    uninstall)
      # Remove all nerdflair traces from ~/.claude
      _nerdflair_dir="$HOME/.claude/nerdflair"

      printf '%bUninstalling nerdflair...%b\n' "$NF_DIM" "$NF_RST"

      # Restore or remove spinnerVerbs from settings.json
      _backup_file="$_nerdflair_dir/spinnerVerbs.backup.json"
      if [[ -f "$_backup_file" ]]; then
        _backup_json=$(cat "$_backup_file")
        _nf_jq_write "$NF_SETTINGS_FILE" --argjson sv "$_backup_json" '.spinnerVerbs = $sv' "$NF_SETTINGS_FILE"
        printf '  %b✓%b Restored previous spinnerVerbs from backup\n' "$NF_GREEN" "$NF_RST"
      elif [[ -f "$NF_SETTINGS_FILE" ]] && jq -e '.spinnerVerbs' "$NF_SETTINGS_FILE" &>/dev/null && _nf_spinners_are_ours; then
        _nf_jq_write "$NF_SETTINGS_FILE" 'del(.spinnerVerbs)' "$NF_SETTINGS_FILE"
        printf '  %b✓%b Removed spinnerVerbs from settings.json\n' "$NF_GREEN" "$NF_RST"
      else
        printf '  %b· No spinnerVerbs in settings.json%b\n' "$NF_DIM" "$NF_RST"
      fi

      # Remove statusLine from settings.json, but only nerdflair's: another
      # tool's statusline is not ours to delete.
      if [[ -f "$NF_SETTINGS_FILE" ]] && jq -e '.statusLine.command // "" | contains("nerdflair")' "$NF_SETTINGS_FILE" &>/dev/null; then
        _nf_jq_write "$NF_SETTINGS_FILE" 'del(.statusLine)' "$NF_SETTINGS_FILE"
        printf '  %b✓%b Removed statusLine from settings.json\n' "$NF_GREEN" "$NF_RST"
      elif [[ -f "$NF_SETTINGS_FILE" ]] && jq -e '.statusLine' "$NF_SETTINGS_FILE" &>/dev/null; then
        printf '  %b· Left the statusLine in settings.json: it is not nerdflair'"'"'s%b\n' "$NF_DIM" "$NF_RST"
      else
        printf '  %b· No statusLine in settings.json%b\n' "$NF_DIM" "$NF_RST"
      fi

      # Remove nerdflair data directory
      if [[ -d "$_nerdflair_dir" ]]; then
        rm -rf "$_nerdflair_dir"
        printf '  %b✓%b Removed ~/.claude/nerdflair/\n' "$NF_GREEN" "$NF_RST"
      else
        printf '  %b· No ~/.claude/nerdflair/ directory%b\n' "$NF_DIM" "$NF_RST"
      fi

      printf '\n%b✓ Uninstall complete.%b Restart Claude Code to apply.\n' "$NF_GREEN" "$NF_RST"
      printf '%b  The plugin files themselves remain in place — disable or remove\n' "$NF_DIM"
      printf '  the plugin from Claude Code settings to fully remove.%b\n' "$NF_RST"
      exit 0
      ;;
    *)
      # Treat as layout mode for backwards compat
      if [[ -z "$next_mode" ]]; then
        if ! _nf_valid_mode "$1"; then
          printf '%b✗ Unknown command "%s"%b\n' "$NF_RED" "$1" "$NF_RST"
          printf '  Commands: background, chime-context, chime-events, chime-long-turn, chime-session,\n'
          printf '            chime-style, chime-volume, footer-align, footer-style, info, install, layout,\n'
          printf '            mcp-alias, mcp-hide, mcp-list, mcp-show, spinner-verbs, terminal-bell, theme,\n'
          printf '            theme-session, uninstall, width\n'
          exit 1
        fi
        next_mode="$1"
      fi
      shift
      ;;
  esac
done

# ── Info mode: print current state and exit ─────────────────────
if [[ "$show_info" == "true" ]]; then
  case "$current_mode" in
    full)    mode_desc="3 rows -- folder/branch, progress bar, mcp/cost" ;;
    compact) mode_desc="2 rows -- folder/branch, progress bar (cost in bar)" ;;
    minimal) mode_desc="1 row  -- progress bar only" ;;
    *)       mode_desc="unknown layout" ;;
  esac

  printf '%bStatusline: %s%b (%s)' "$NF_CYAN" "$current_mode" "$NF_RST" "$mode_desc"
  if [[ "$current_width" == "auto" ]]; then
    printf ' %bwidth: auto%b' "$NF_DIM" "$NF_RST"
  else
    printf ' %bwidth: %s%b' "$NF_DIM" "$current_width" "$NF_RST"
  fi
  if [[ "$current_terminal_bell" == "on" ]]; then
    printf ' %bterminal-bell: on%b' "$NF_GREEN" "$NF_RST"
  else
    printf ' %bterminal-bell: off%b' "$NF_DIM" "$NF_RST"
  fi
  _vol_pct=$(LC_ALL=C awk -v v="$current_chime_volume" 'BEGIN {printf "%g", v * 100}')
  if [[ "$_vol_pct" == "0" ]]; then
    printf ' %bchime-volume: muted%b' "$NF_DIM" "$NF_RST"
  else
    printf ' %bchime-volume: %s%%%b %b(%s)%b' "$NF_GREEN" "$_vol_pct" "$NF_RST" "$NF_DIM" "$current_chime_style" "$NF_RST"
    _evt_count=$(echo "$current_chime_events" | tr ',' '\n' | grep -c . || true)
    printf ' %b(%s events)%b' "$NF_DIM" "$_evt_count" "$NF_RST"
  fi
  if [[ "$NF_CUR_CHIME_CONTEXT" == "0" ]]; then
    printf ' %bchime-context: off%b' "$NF_DIM" "$NF_RST"
  else
    printf ' %bchime-context: %s%%%b' "$NF_GREEN" "$NF_CUR_CHIME_CONTEXT" "$NF_RST"
  fi
  if [[ "$NF_CUR_CHIME_LONG_TURN" == "0" ]]; then
    printf ' %bchime-long-turn: off%b' "$NF_DIM" "$NF_RST"
  else
    printf ' %bchime-long-turn: %ss%b' "$NF_GREEN" "$NF_CUR_CHIME_LONG_TURN" "$NF_RST"
  fi
  printf ' %btheme: %s%b' "$NF_GREEN" "$current_theme" "$NF_RST"
  if [[ "$current_theme" == "random" ]]; then
    _info_session_theme=$(_nf_session_theme "$NF_CUR_LAST_SESSION")
    [[ -n "$_info_session_theme" ]] && printf ' %b(this session: %s)%b' "$NF_DIM" "$_info_session_theme" "$NF_RST"
  fi
  printf ' %bbackground: %s (%s)%b' "$NF_DIM" "$NF_CUR_BACKGROUND" "$(_nf_resolve_background)" "$NF_RST"
  printf ' %bfooter-style: %s%b' "$NF_GREEN" "$NF_CUR_FOOTER_STYLE" "$NF_RST"
  printf ' %bfooter-align: %s%b' "$NF_GREEN" "$NF_CUR_FOOTER_ALIGN" "$NF_RST"
  if [[ -f "$NF_SETTINGS_FILE" ]] && jq -e '.spinnerVerbs' "$NF_SETTINGS_FILE" &>/dev/null; then
    _sv_count=$(jq '.spinnerVerbs.verbs | length' "$NF_SETTINGS_FILE")
    printf ' %bspinner-verbs: on (%s)%b' "$NF_GREEN" "$_sv_count" "$NF_RST"
  else
    printf ' %bspinner-verbs: off%b' "$NF_DIM" "$NF_RST"
  fi
  if [[ "$NF_CUR_MCP_LIST" == "grouped" ]]; then
    printf ' %bmcp-list: grouped%b' "$NF_GREEN" "$NF_RST"
  else
    printf ' %bmcp-list: compact%b' "$NF_DIM" "$NF_RST"
  fi
  printf '\n'
  exit 0
fi

# Handle flair toggle

# Handle terminal-bell toggle: on, off, on
next_terminal_bell="$current_terminal_bell"
if [[ "$toggle_terminal_bell" == "true" ]]; then
  if [[ "$current_terminal_bell" == "on" ]]; then
    next_terminal_bell="off"
  else
    next_terminal_bell="on"
  fi
fi

next_chime_sound="$current_chime_sound"

# Handle chime-style: cycle or set directly
AUDIO_DIR="$(cd "$SCRIPT_DIR/../assets/audio" 2>/dev/null && pwd)" || AUDIO_DIR=""
_available_styles=("random")
if [[ -n "$AUDIO_DIR" && -d "$AUDIO_DIR" ]]; then
  while IFS= read -r d; do
    _available_styles+=("$(basename "$d")")
  done < <(find "$AUDIO_DIR" -mindepth 1 -maxdepth 1 -type d | sort)
fi

next_chime_style="$current_chime_style"
if [[ -n "$set_chime_style" ]]; then
  _matched=""
  for s in "${_available_styles[@]}"; do
    if [[ "$(_nf_lower "$s")" == "$(_nf_lower "$set_chime_style")" ]]; then
      _matched="$s"
      break
    fi
  done
  if [[ -n "$_matched" ]]; then
    next_chime_style="$_matched"
  else
    printf '%b✗ Unknown chime style "%s"%b\n' "$NF_RED" "$set_chime_style" "$NF_RST"
    printf '  Available: %s\n' "${_available_styles[*]}"
    exit 1
  fi
elif [[ "$cycle_chime_style" == "true" ]]; then
  _found=false
  for i in "${!_available_styles[@]}"; do
    if [[ "${_available_styles[$i]}" == "$current_chime_style" ]]; then
      _next_idx=$(( (i + 1) % ${#_available_styles[@]} ))
      next_chime_style="${_available_styles[$_next_idx]}"
      _found=true
      break
    fi
  done
  if [[ "$_found" == "false" ]]; then
    next_chime_style="random"
  fi
fi

# Handle chime-events: toggle individual events or show current
next_chime_events="$current_chime_events"
if [[ "$toggle_chime_event" == "__show__" ]]; then
  printf '%bChime events:%b\n' "$NF_CYAN" "$NF_RST"
  for evt in $NF_ALL_CHIME_EVENTS; do
    if echo ",$current_chime_events," | grep -q ",$evt,"; then
      printf '  %b✓ %s%b\n' "$NF_GREEN" "$evt" "$NF_RST"
    else
      printf '  %b✗ %s%b\n' "$NF_DIM" "$evt" "$NF_RST"
    fi
  done
  printf '\n%bToggle with: nerdflair chime-events <EventName>%b\n' "$NF_DIM" "$NF_RST"
  exit 0
elif [[ -n "$toggle_chime_event" ]]; then
  _valid_event=false
  for evt in $NF_ALL_CHIME_EVENTS; do
    if [[ "$evt" == "$toggle_chime_event" ]]; then
      _valid_event=true
      break
    fi
  done
  if [[ "$_valid_event" == "false" ]]; then
    printf '%b✗ Unknown event "%s"%b\n' "$NF_RED" "$toggle_chime_event" "$NF_RST"
    printf '  Valid events: %s\n' "$NF_ALL_CHIME_EVENTS"
    exit 1
  fi
  if echo ",$current_chime_events," | grep -q ",$toggle_chime_event,"; then
    # Remove event from comma-separated list using exact-match sandwich to avoid
    # substring corruption (e.g. removing "Stop" must not damage "UserPromptSubmit")
    next_chime_events=$(printf ',%s,' "$current_chime_events" | sed "s/,$toggle_chime_event,/,/" | sed 's/^,//;s/,$//')
  else
    if [[ -z "$current_chime_events" ]]; then
      next_chime_events="$toggle_chime_event"
    else
      next_chime_events="$current_chime_events,$toggle_chime_event"
    fi
  fi
fi

# If no action specified at all — cycle layout
if [[ -z "$next_mode" && "$cycle_layout" == "false" && "$toggle_terminal_bell" == "false" && "$cycle_chime_style" == "false" && -z "$set_chime_style" && -z "$toggle_chime_event" && -z "$set_volume" && -z "$next_width" ]]; then
  cycle_layout=true
fi

if [[ "$cycle_layout" == "true" && -z "$next_mode" ]]; then
  case "$current_mode" in
    full)    next_mode="compact" ;;
    compact) next_mode="minimal" ;;
    *)       next_mode="full" ;;
  esac
fi

# Apply: keep current values for anything not explicitly changed
next_mode="${next_mode:-$current_mode}"
next_width="${next_width:-$current_width}"
next_chime_volume="${set_volume:-$current_chime_volume}"

# Write new state using jq (preserves chime_recent_styles automatically)
NF_CUR_MODE="$next_mode"
NF_CUR_WIDTH="$next_width"
NF_CUR_TERMINAL_BELL="$next_terminal_bell"
NF_CUR_CHIME_SOUND="$next_chime_sound"
NF_CUR_CHIME_VOLUME="$next_chime_volume"
NF_CUR_CHIME_STYLE="$next_chime_style"
NF_CUR_CHIME_EVENTS="$next_chime_events"
_nf_write_state

# ── Visual feedback ──────────────────────────────────────────────
case "$next_mode" in
  full)    mode_desc="3 rows: folder, branch and model; context bar; MCP servers, time and cost" ;;
  compact) mode_desc="2 rows: folder, branch and model; context bar with the cost" ;;
  minimal) mode_desc="1 row: folder, branch and model with a context pill" ;;
  *)       mode_desc="unknown layout" ;;
esac

printf '%b⟳ Statusline: %s%b (%s)' "$NF_CYAN" "$next_mode" "$NF_RST" "$mode_desc"

if [[ "$next_width" == "auto" ]]; then
  printf ' %bwidth: auto%b' "$NF_DIM" "$NF_RST"
else
  printf ' %bwidth: %s%b' "$NF_DIM" "$next_width" "$NF_RST"
fi

if [[ "$next_terminal_bell" == "on" ]]; then
  printf ' %bterminal-bell: on%b' "$NF_GREEN" "$NF_RST"
else
  printf ' %bterminal-bell: off%b' "$NF_DIM" "$NF_RST"
fi
_vol_pct=$(LC_ALL=C awk -v v="$next_chime_volume" 'BEGIN {printf "%g", v * 100}')
if [[ "$_vol_pct" == "0" ]]; then
  printf ' %bchime-volume: muted%b' "$NF_DIM" "$NF_RST"
else
  printf ' %bchime-volume: %s%%%b %b(%s)%b' "$NF_GREEN" "$_vol_pct" "$NF_RST" "$NF_DIM" "$next_chime_style" "$NF_RST"
  _evt_count=$(echo "$next_chime_events" | tr ',' '\n' | grep -c . || true)
  printf ' %b(%s events)%b' "$NF_DIM" "$_evt_count" "$NF_RST"
fi

printf ' %btheme: %s%b' "$NF_GREEN" "$current_theme" "$NF_RST"
printf '\n'
