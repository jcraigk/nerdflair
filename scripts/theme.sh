#!/usr/bin/env bash
# Color themes: one JSON file per theme in assets/themes/<id>.json.
# Source after lib.sh. Callers may set NF_THEME_DIR; it defaults to the
# plugin's own themes.

NF_THEME_DIR="${NF_THEME_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../assets/themes" 2>/dev/null && pwd)}"

# Every theme defines every role, as #rrggbb.
NF_THEME_ROLES="folder branch model style edits diff_plus diff_minus diff_bracket mcp mcp_auth time cost tokens dim bar_low bar_mid bar_high bar_peak bar_track bar_beyond bar_text bar_text_covered logo pill_text"

NF_THEME_FALLBACK="default"

# True when the id is safe to use in a path and names a theme file.
_nf_theme_valid_id() {
  [[ "${1:-}" =~ ^[a-z0-9-]+$ && -f "$NF_THEME_DIR/$1.json" ]]
}

# Prints theme ids, sorted; with dark or light, only themes of that background.
# One jq call reads every file's background; if any file will not parse, each
# is read on its own so one broken file hides only itself.
_nf_theme_ids() {
  local want="${1:-}" f id bg listing
  listing=$(jq -r '[input_filename, (.background // "dark")] | @tsv' "$NF_THEME_DIR"/*.json 2>/dev/null) || {
    listing=""
    for f in "$NF_THEME_DIR"/*.json; do
      [[ -f "$f" ]] || continue
      bg=$(jq -r '.background // "dark"' "$f" 2>/dev/null) || continue
      listing+="$f"$'\t'"$bg"$'\n'
    done
  }
  while IFS=$'\t' read -r f bg; do
    [[ -n "$f" ]] || continue
    id=$(basename "$f" .json)
    _nf_theme_valid_id "$id" || continue
    [[ "$bg" == "light" ]] || bg="dark"
    [[ -z "$want" || "$bg" == "$want" ]] && printf '%s\n' "$id"
  done <<< "$listing" | sort
}

# Prints dark or light.
_nf_theme_background() {
  local bg
  bg=$(jq -r '.background // "dark"' "$NF_THEME_DIR/$1.json" 2>/dev/null)
  [[ "$bg" == "light" ]] && echo light || echo dark
}

# Prints the theme's display name, or its id when it has none.
_nf_theme_name() {
  local name
  name=$(jq -r '.name // empty' "$NF_THEME_DIR/$1.json" 2>/dev/null)
  printf '%s\n' "${name:-$1}"
}

# Lists the themes, dark then light, the default first, marking the current
# one ($1).
_nf_list_themes() {
  local current="${1:-}" bg id mark
  for bg in dark light; do
    [[ "$bg" == "dark" ]] && printf '%bDark themes:%b\n' "${NF_CYAN:-}" "${NF_RST:-}" \
      || printf '\n%bLight themes:%b\n' "${NF_CYAN:-}" "${NF_RST:-}"
    while IFS= read -r id; do
      [[ -n "$id" ]] || continue
      if [[ "$id" == "$current" ]]; then
        printf '  %b%-18s %s  ◄%b\n' "${NF_GREEN:-}" "$(_nf_theme_name "$id")" "$id" "${NF_RST:-}"
      else
        printf '  %-18s %s\n' "$(_nf_theme_name "$id")" "$id"
      fi
    done <<< "$(_nf_theme_ids "$bg" | awk -v d="$NF_DEFAULT_THEME" '$0 == d { print; next } { rest = rest $0 "\n" } END { printf "%s", rest }')"
  done
  mark=""
  [[ "$current" == "random" ]] && mark="  ◄"
  printf '\n  %b%-18s %s%s%b\n' "${NF_DIM:-}" "Random" "random" "$mark" "${NF_RST:-}"
  printf '  %ba %s theme for each new session (background: %s)%b\n' "${NF_DIM:-}" "$(_nf_resolve_background)" "${NF_CUR_BACKGROUND:-auto}" "${NF_RST:-}"
  printf '\n%bSet with: nerdflair theme <id|random>%b\n' "${NF_DIM:-}" "${NF_RST:-}"
}

# Prints the session's own theme id, if its session file has a valid one.
_nf_session_theme() {
  local file="$NF_SESSION_DIR/${1:-}" id
  _nf_valid_session_id "${1:-}" && [[ -f "$file" ]] || return 0
  id=$(jq -r '.theme // empty | strings' "$file" 2>/dev/null)
  _nf_theme_valid_id "$id" && printf '%s\n' "$id"
  return 0
}

# Writes the theme into the session's file, keeping its other keys.
_nf_set_session_theme() {
  local file="$NF_SESSION_DIR/$1"
  mkdir -p "$NF_SESSION_DIR"
  if [[ -f "$file" ]] && jq -e 'type == "object"' "$file" >/dev/null 2>&1; then
    _nf_jq_write "$file" --arg t "$2" '.theme = $t' "$file"
  else
    jq -n --arg t "$2" '{theme: $t}' > "$file"
  fi
}

# Removes the session's own theme, so the setting applies to it again.
_nf_clear_session_theme() {
  local file="$NF_SESSION_DIR/${1:-}"
  _nf_valid_session_id "${1:-}" && [[ -f "$file" ]] || return 0
  _nf_jq_write "$file" 'if type == "object" then del(.theme) else {} end' "$file" 2>/dev/null || true
}

NF_THEME_RECENT_MAX=5

# Prints a random theme for the resolved background, avoiding the state's
# theme_recent picks when any other theme of that background is left, and
# records the pick in theme_recent. Needs _nf_read_state first.
_nf_pick_random_theme() {
  _nf_state_lock
  _nf_pick_random_theme_unlocked
  _nf_state_unlock
}

# _nf_pick_random_theme for a caller already holding the state lock.
_nf_pick_random_theme_unlocked() {
  local ids=() candidates=() recent pick id
  while IFS= read -r id; do
    [[ -n "$id" ]] && ids+=("$id")
  done <<< "$(_nf_theme_ids "$(_nf_resolve_background)")"
  if (( ${#ids[@]} == 0 )); then
    echo "$NF_THEME_FALLBACK"
    return
  fi
  recent=""
  [[ -f "$NF_STATE_FILE" ]] && recent=$(jq -r '.theme_recent // [] | if type == "array" then map(strings) | join(" ") else "" end' "$NF_STATE_FILE" 2>/dev/null)
  for id in "${ids[@]}"; do
    [[ " $recent " == *" $id "* ]] || candidates+=("$id")
  done
  (( ${#candidates[@]} > 0 )) || candidates=("${ids[@]}")
  pick="${candidates[$((RANDOM % ${#candidates[@]}))]}"
  if [[ -f "$NF_STATE_FILE" ]]; then
    _nf_jq_write "$NF_STATE_FILE" --arg p "$pick" --argjson n "$NF_THEME_RECENT_MAX" \
      '.theme_recent = (((.theme_recent // []) | if type == "array" then . else [] end) + [$p] | .[-$n:])' \
      "$NF_STATE_FILE" 2>/dev/null || true
  fi
  echo "$pick"
}

# Prints the session's theme, picking a random one and saving it in the
# session file first when it has none. bell.sh at SessionStart and the
# session's first render both call this; the state lock makes the check and
# the pick one step, so a session gets exactly one pick.
_nf_ensure_session_theme() {
  local id
  _nf_state_lock
  id=$(_nf_session_theme "$1")
  if [[ -z "$id" ]]; then
    id=$(_nf_pick_random_theme_unlocked)
    _nf_set_session_theme "$1" "$id"
  fi
  _nf_state_unlock
  printf '%s\n' "$id"
}

# Prints the theme's role colors as R;G;B, separated by unit separators, or
# fails when the file is missing, unparsable, or lacks a role.
_nf_theme_rgb() {
  _nf_theme_valid_id "$1" || return 1
  jq -r --arg roles "$NF_THEME_ROLES" '
    def hex: ascii_downcase | explode | map(if . >= 97 then . - 87 else . - 48 end);
    def rgb: hex as $h | "\($h[0]*16+$h[1]);\($h[2]*16+$h[3]);\($h[4]*16+$h[5])";
    def color: type == "string" and test("^#[0-9a-fA-F]{6}$");
    # An optional list of exactly 10 colors, as space-separated R;G;B.
    def list($v): if $v == null then ""
      elif ($v | type == "array" and length == 10 and all(color)) then $v | map(.[1:] | rgb) | join(" ")
      else error("bad bar list") end;
    . as $t
    | [ $roles | split(" ")[] | ($t.colors[.] // "") ]
    | if all(color) | not then error("missing role") else . end
    | ($t.colors.logo_glow // $t.colors.bar_beyond) as $glow
    | if ($glow | color) | not then error("bad logo_glow") else . end
    | map(.[1:] | rgb) + [($glow[1:] | rgb), list($t.bar_tiers), list($t.bar_gradient)]
    | join("\u001f")
  ' "$NF_THEME_DIR/$1.json" 2>/dev/null
}

# Sets NF_T_<ROLE> (R;G;B) for every role and NF_T_ID to the theme loaded.
# NF_T_LOGO_GLOW is the optional logo_glow, else bar_beyond. NF_T_BAR_TIERS
# and NF_T_BAR_GRADIENT hold the optional bar_tiers and bar_gradient lists (10
# space-separated R;G;B each), empty when the theme blends its bar instead.
# Falls back to the default theme when the theme cannot be used.
_nf_load_theme() {
  local id="${1:-}" rgb
  rgb=$(_nf_theme_rgb "$id") || { id="$NF_THEME_FALLBACK"; rgb=$(_nf_theme_rgb "$id"); }
  NF_T_ID="$id"
  IFS=$'\x1f' read -r \
    NF_T_FOLDER NF_T_BRANCH NF_T_MODEL NF_T_STYLE NF_T_EDITS \
    NF_T_DIFF_PLUS NF_T_DIFF_MINUS NF_T_DIFF_BRACKET NF_T_MCP NF_T_MCP_AUTH \
    NF_T_TIME NF_T_COST NF_T_TOKENS NF_T_DIM \
    NF_T_BAR_LOW NF_T_BAR_MID NF_T_BAR_HIGH NF_T_BAR_PEAK \
    NF_T_BAR_TRACK NF_T_BAR_BEYOND NF_T_BAR_TEXT NF_T_BAR_TEXT_COVERED \
    NF_T_LOGO NF_T_PILL_TEXT \
    NF_T_LOGO_GLOW NF_T_BAR_TIERS NF_T_BAR_GRADIENT \
    <<< "$rgb"
}

# Sets the variable named $1 to the integer blend of two R;G;B colors:
# from + (to - from) * num / den, per channel. No subshell, for the renderer.
_nf_blend_v() {
  local _fr _fg _fb _tr _tg _tb
  IFS=';' read -r _fr _fg _fb <<< "$2"
  IFS=';' read -r _tr _tg _tb <<< "$3"
  printf -v "$1" '%d;%d;%d' \
    $(( _fr + (_tr - _fr) * $4 / $5 )) \
    $(( _fg + (_tg - _fg) * $4 / $5 )) \
    $(( _fb + (_tb - _fb) * $4 / $5 ))
}

# Prints the blend of two R;G;B colors (see _nf_blend_v).
_nf_blend() {
  local _out
  _nf_blend_v _out "$@"
  printf '%s\n' "$_out"
}

# Prints dark or light: the background random picks themes for. A background
# set to dark or light wins. For auto: Claude Code's own theme when it names
# one, then the terminal's COLORFGBG (background field 7 or 15 means light),
# then dark.
_nf_resolve_background() {
  case "${NF_CUR_BACKGROUND:-auto}" in
    dark|light) echo "$NF_CUR_BACKGROUND"; return ;;
  esac
  local cc_theme=""
  [[ -f "$HOME/.claude.json" ]] && cc_theme=$(jq -r '.theme // "" | strings' "$HOME/.claude.json" 2>/dev/null)
  case "$cc_theme" in
    light|light-daltonized|light-ansi) echo light; return ;;
    dark|dark-daltonized|dark-ansi) echo dark; return ;;
  esac
  if [[ -n "${COLORFGBG:-}" ]]; then
    case "${COLORFGBG##*;}" in
      7|15) echo light ;;
      *) echo dark ;;
    esac
    return
  fi
  echo dark
}
