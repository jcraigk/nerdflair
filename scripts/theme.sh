#!/usr/bin/env bash
# Color themes: one JSON file per theme in assets/themes/<id>.json.
# Source after lib.sh. Callers may set NF_THEME_DIR; it defaults to the
# plugin's own themes.

NF_THEME_DIR="${NF_THEME_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../assets/themes" 2>/dev/null && pwd)}"

# Every theme defines every role, as #rrggbb.
NF_THEME_ROLES="folder branch model style edits diff_plus diff_minus diff_bracket mcp mcp_auth time cost tokens dim bar_low bar_mid bar_high bar_peak bar_track bar_beyond bar_text bar_text_covered logo pill_text"

NF_THEME_FALLBACK="vibrant"

# True when the id is safe to use in a path and names a theme file.
_nf_theme_valid_id() {
  [[ "${1:-}" =~ ^[a-z0-9-]+$ && -f "$NF_THEME_DIR/$1.json" ]]
}

# Prints theme ids, sorted; with dark or light, only themes of that background.
_nf_theme_ids() {
  local want="${1:-}" f id
  for f in "$NF_THEME_DIR"/*.json; do
    [[ -f "$f" ]] || continue
    id=$(basename "$f" .json)
    _nf_theme_valid_id "$id" || continue
    if [[ -n "$want" && "$(_nf_theme_background "$id")" != "$want" ]]; then
      continue
    fi
    printf '%s\n' "$id"
  done | sort
}

# Prints dark or light.
_nf_theme_background() {
  local bg
  bg=$(jq -r '.background // "dark"' "$NF_THEME_DIR/$1.json" 2>/dev/null)
  [[ "$bg" == "light" ]] && echo light || echo dark
}

# Prints the theme's role colors as R;G;B, separated by unit separators, or
# fails when the file is missing, unparsable, or lacks a role.
_nf_theme_rgb() {
  _nf_theme_valid_id "$1" || return 1
  jq -r --arg roles "$NF_THEME_ROLES" '
    def hex: ascii_downcase | explode | map(if . >= 97 then . - 87 else . - 48 end);
    def rgb: hex as $h | "\($h[0]*16+$h[1]);\($h[2]*16+$h[3]);\($h[4]*16+$h[5])";
    . as $t
    | [ $roles | split(" ")[] | ($t.colors[.] // "") ]
    | if all(test("^#[0-9a-fA-F]{6}$")) then map(.[1:] | rgb) | join("\u001f") else error("missing role") end
  ' "$NF_THEME_DIR/$1.json" 2>/dev/null
}

# Sets NF_T_<ROLE> (R;G;B) for every role and NF_T_ID to the theme loaded.
# Falls back to vibrant when the theme cannot be used.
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
