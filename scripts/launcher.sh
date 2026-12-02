#!/bin/bash
# launcher.sh — Fixed entry point for the statusline.
#
# `/nerdflair install` copies this file to ~/.claude/nerdflair/statusline.sh
# and points settings.json's statusLine at that copy. Claude Code installs
# each plugin version in its own folder (…/plugins/cache/<marketplace>/
# nerdflair/<version>/), so a statusLine pointing straight at the plugin
# would stay on the version that was current at install time. This copy
# never moves; on every refresh it finds the current plugin and hands over.
#
# Which renderer runs:
#   1. When install ran from a marketplace copy (under ~/.claude/plugins/),
#      the nerdflair entry in installed_plugins.json, which Claude Code
#      updates when the plugin updates.
#   2. Otherwise, or if that entry is missing or its folder is gone, the
#      folder install ran from (a development checkout stays pinned there).
#
# Kept to plain bash 3.2 and one jq call: it runs on every refresh.

NF_DIR="$HOME/.claude/nerdflair"
PLUGINS_DIR="$HOME/.claude/plugins"

_root=""
[[ -f "$NF_DIR/plugin_root" ]] && IFS= read -r _root < "$NF_DIR/plugin_root"

_target=""
if [[ -z "$_root" || "$_root" == "$PLUGINS_DIR/"* ]] && [[ -f "$PLUGINS_DIR/installed_plugins.json" ]]; then
  while IFS= read -r _path; do
    if [[ -f "$_path/scripts/statusline.sh" ]]; then
      _target="$_path"
      break
    fi
  done < <(jq -r '.plugins // {} | to_entries[] | select(.key | startswith("nerdflair@"))
                  | .value[]? | .installPath // empty' "$PLUGINS_DIR/installed_plugins.json" 2>/dev/null)
fi
if [[ -z "$_target" && -n "$_root" && -f "$_root/scripts/statusline.sh" ]]; then
  _target="$_root"
fi

if [[ -z "$_target" ]]; then
  cat > /dev/null  # drain the session JSON Claude Code pipes in
  printf 'nerdflair: plugin not found, run /nerdflair install'
  exit 0
fi
exec bash "$_target/scripts/statusline.sh"
