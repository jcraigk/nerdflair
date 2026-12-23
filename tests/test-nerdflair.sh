#!/usr/bin/env bash
# Usage:
#   bash tests/test-nerdflair.sh              # every test, several at a time
#   bash tests/test-nerdflair.sh bell theme   # tests whose name contains either word
#   JOBS=1 bash tests/test-nerdflair.sh       # one at a time (default: CPU count, at most 8)
#   TRACE=1 bash tests/test-nerdflair.sh
#
# Requires bash, jq, git, and python3 (used by one glyph-counting test).

set -euo pipefail

# Mirror the environment Claude Code spawns the statusline with: no locale and a
# fixed terminal width. Tests that need something else set it explicitly.
export LC_ALL=C
export COLUMNS=120
# Compaction settings from the developer's shell would move the context bar.
unset CLAUDE_CODE_AUTO_COMPACT_WINDOW CLAUDE_AUTOCOMPACT_PCT_OVERRIDE DISABLE_AUTO_COMPACT DISABLE_COMPACT
if [[ "${TRACE-0}" == "1" ]]; then
  set -o xtrace
fi

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PLUGIN_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
RENDERER="$PLUGIN_ROOT/scripts/statusline.sh"
LAUNCHER="$PLUGIN_ROOT/scripts/launcher.sh"
CONFIGURATOR="$PLUGIN_ROOT/scripts/nerdflair.sh"
BELL="$PLUGIN_ROOT/hooks/bell.sh"

# Real afplay/paplay must never run: renders and bell calls in these tests can
# reach a chime. The stubs log their arguments to $NF_TEST_PLAY_LOG when a test
# sets it (see _capture_plays).
_AUDIO_STUBS=$(mktemp -d)
for _player in afplay paplay; do
  printf '#!/bin/sh\n[ -n "$NF_TEST_PLAY_LOG" ] && echo "$@" >> "$NF_TEST_PLAY_LOG"\nexit 0\n' > "$_AUDIO_STUBS/$_player"
  chmod +x "$_AUDIO_STUBS/$_player"
done
export PATH="$_AUDIO_STUBS:$PATH"

_pass=0
_fail=0
_errors=()

_setup() {
  unset NF_TEST_PLAY_LOG
  TMPDIR_ROOT=$(mktemp -d)
  FAKE_HOME="$TMPDIR_ROOT/home"
  mkdir -p "$FAKE_HOME/.claude/nerdflair"

  FAKE_CWD="$TMPDIR_ROOT/workspace/my-project"
  mkdir -p "$FAKE_CWD"

  # Minimal git repo so renderer can detect branch
  (
    cd "$FAKE_CWD"
    git init -q
    git checkout -q -b main
    echo "hello" > file.txt
    git add -A
    git -c user.name=nerdflair -c user.email=tests@example.invalid commit -q -m "init"
    git checkout -q -b feature/test-branch
    echo "change" >> file.txt
  ) >/dev/null 2>&1
}

# Writers use a mkdir lock (no flock on macOS bash 3.2). It must never hang:
# a stale lock is broken, and a held lock is waited on briefly then bypassed.
test_config_state_lock_is_never_fatal() {
  _setup
  _configure layout full >/dev/null
  mkdir -p "$FAKE_HOME/.claude/nerdflair/state.json.lock"
  touch -t 202001010000 "$FAKE_HOME/.claude/nerdflair/state.json.lock"
  _configure layout compact >/dev/null
  assert_equals "stale lock is broken" "$(_state_field mode)" "compact"
  local gone="yes"; [[ -d "$FAKE_HOME/.claude/nerdflair/state.json.lock" ]] && gone="no"
  assert_equals "lock released after write" "$gone" "yes"
  mkdir -p "$FAKE_HOME/.claude/nerdflair/state.json.lock"
  _configure layout minimal >/dev/null
  assert_equals "fresh held lock is bypassed after a short wait" "$(_state_field mode)" "minimal"
  _teardown
}

# Another session can release the lock between our failed mkdir and the look at
# its age. The stub stands in for that moment: it releases the lock, then does
# what the real stat does (no such file) or reports the old lock it just saw.
_stat_that_loses_the_lock() {
  mkdir -p "$TMPDIR_ROOT/bin" "$FAKE_HOME/.claude/nerdflair/state.json.lock"
  printf '#!/bin/bash\nrmdir "%s" 2>/dev/null\n%s\n' "$FAKE_HOME/.claude/nerdflair/state.json.lock" "$1" > "$TMPDIR_ROOT/bin/stat"
  chmod +x "$TMPDIR_ROOT/bin/stat"
}

test_bell_survives_lock_released_by_another_session() {
  _setup
  local rc
  # Only a random chime makes a starting session write state.json.
  echo '{"terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "Stop"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _stat_that_loses_the_lock 'exit 1'
  rc=0; PATH="$TMPDIR_ROOT/bin:$PATH" _bell SessionStart lock-gone || rc=$?
  assert_exit_code "lock released before its age is read" "0" "$rc"
  _stat_that_loses_the_lock 'echo 1'
  rc=0; PATH="$TMPDIR_ROOT/bin:$PATH" _bell SessionStart lock-stale || rc=$?
  assert_exit_code "stale lock already cleared by another session" "0" "$rc"
  _teardown
}

test_state_lock_of_unknown_age_is_left_alone() {
  _setup
  local log="$TMPDIR_ROOT/rmdir.log"
  mkdir -p "$TMPDIR_ROOT/bin" "$FAKE_HOME/.claude/nerdflair/state.json.lock"
  printf '#!/bin/bash\nexit 1\n' > "$TMPDIR_ROOT/bin/stat"
  printf '#!/bin/bash\necho "$@" >> "%s"\n' "$log" > "$TMPDIR_ROOT/bin/rmdir"
  chmod +x "$TMPDIR_ROOT/bin/stat" "$TMPDIR_ROOT/bin/rmdir"
  HOME="$FAKE_HOME" PATH="$TMPDIR_ROOT/bin:$PATH" bash -c '. "$1"; _nf_state_lock' _ "$PLUGIN_ROOT/scripts/lib.sh"
  assert_equals "another session's lock is not removed" "$(cat "$log" 2>/dev/null)" ""
  _teardown
}

# Exercise the empty-bar (logo) and full-bar paths, which most tests skip.
test_renderer_bar_at_zero_and_full() {
  _setup
  local state='{"mode": "compact", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  local err_file="$TMPDIR_ROOT/err" out0 out100
  out0=$(_make_input 0 0.00 | HOME="$FAKE_HOME" bash "$RENDERER" 2>"$err_file" | _strip_ansi)
  assert_equals "no errors at 0%" "" "$(cat "$err_file")"
  assert_contains "logo glyph shown at 0%" "$out0" $'\xf3\xb0\xaf\xb4'
  out100=$(_make_input 100 9.99 | HOME="$FAKE_HOME" bash "$RENDERER" 2>"$err_file" | _strip_ansi)
  assert_equals "no errors at 100%" "" "$(cat "$err_file")"
  assert_contains "label shown at 100%" "$out100" "100%"
  _teardown
}

_teardown() {
  rm -rf "$TMPDIR_ROOT"
}

assert_contains() {
  local label="$1" haystack="$2" needle="$3"
  if [[ "$haystack" == *"$needle"* ]]; then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: $label — expected to contain '$needle'")
  fi
}

assert_not_contains() {
  local label="$1" haystack="$2" needle="$3"
  if [[ "$haystack" != *"$needle"* ]]; then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: $label — expected NOT to contain '$needle'")
  fi
}

assert_equals() {
  local label="$1" actual="$2" expected="$3"
  if [[ "$actual" == "$expected" ]]; then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: $label — expected '$expected', got '$actual'")
  fi
}

assert_exit_code() {
  local label="$1" expected="$2" actual="$3"
  if [[ "$actual" == "$expected" ]]; then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: $label — expected exit code $expected, got $actual")
  fi
}

_strip_ansi() {
  sed $'s/\033\\[[0-9;]*m//g'
}

_make_input() {
  local pct="${1:-42}" cost="${2:-5.00}" model="${3:-us.anthropic.claude-opus-4-6-v1}" display="${4:-}"
  local tokens=$(( 200000 * pct / 100 ))
  local model_json="{\"id\": \"$model\"}"
  [[ -n "$display" ]] && model_json="{\"id\": \"$model\", \"display_name\": \"$display\"}"
  cat <<EOF
{
  "workspace": {"current_dir": "$FAKE_CWD", "project_dir": "$FAKE_CWD"},
  "model": $model_json,
  "cost": {"total_cost_usd": $cost, "total_duration_ms": 120000, "total_api_duration_ms": 120000},
  "output_style": {"name": "default"},
  "session_id": "test-session-001",
  "context_window": {
    "used_percentage": $pct,
    "total_input_tokens": $tokens,
    "total_output_tokens": 0,
    "context_window_size": 200000
  }
}
EOF
}

_render() {
  local state="$1" input="$2"
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  printf '%s' "$input" | HOME="$FAKE_HOME" bash "$RENDERER"
}

_configure() {
  HOME="$FAKE_HOME" bash "$CONFIGURATOR" "$@"
}

_state_field() {
  local field="$1"
  grep -o "\"$field\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" "$FAKE_HOME/.claude/nerdflair/state.json" \
    | head -1 | sed 's/.*"\([^"]*\)"/\1/'
}

_state_field_raw() {
  local field="$1"
  grep -o "\"$field\"[[:space:]]*:[[:space:]]*[a-z]*" "$FAKE_HOME/.claude/nerdflair/state.json" \
    | head -1 | sed 's/.*:[[:space:]]*//'
}

test_renderer_full_mode_has_three_rows() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)")
  local line_count
  line_count=$(echo "$output" | wc -l | tr -d ' ')
  # The bar prints a leading \n, so full mode = row1 + \n + bar + \n + row3 = 3 content lines
  if (( line_count == 3 )); then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: full mode should have exactly 3 lines, got $line_count")
  fi
  _teardown
}

test_renderer_compact_mode_has_two_rows() {
  _setup
  local state='{"mode": "compact", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)")
  local line_count
  line_count=$(echo "$output" | wc -l | tr -d ' ')
  # Compact: row1 + \n + bar = 2 content lines
  if (( line_count == 2 )); then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: compact mode should have exactly 2 lines, got $line_count")
  fi
  _teardown
}

test_renderer_minimal_mode_has_one_row() {
  _setup
  local state='{"mode": "minimal", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)")
  local line_count
  line_count=$(echo "$output" | wc -l | tr -d ' ')
  assert_equals "minimal mode line count" "$line_count" "1"
  _teardown
}

test_renderer_shows_folder_name() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input)" | _strip_ansi)
  assert_contains "folder name in output" "$output" "my-project"
  _teardown
}

test_renderer_shows_branch() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input)" | _strip_ansi)
  assert_contains "branch in output" "$output" "feature/test-branch"
  _teardown
}

# Regression: with neither workspace.project_dir nor workspace.current_dir set,
# the folder/branch block is skipped, so anything it initializes must still have
# a default. _branch_is_multi used to be set only inside that block, so under
# `set -u` the later multi-repo truncation check aborted the whole render.
test_renderer_no_workspace_dir_does_not_crash() {
  _setup
  local state='{"mode": "full", "width": "94", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local input='{"model": {"display_name": "Opus 4.8"}, "context_window": {"used_percentage": 50, "total_input_tokens": 500000, "context_window_size": 1000000}}'
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  local err_file="$FAKE_HOME/.claude/nerdflair/render.err"
  local output
  output=$(printf '%s' "$input" | HOME="$FAKE_HOME" bash "$RENDERER" 2>"$err_file")
  local status=$?
  assert_exit_code "render without workspace dir exits 0" "0" "$status"
  local err
  err=$(cat "$err_file")
  assert_equals "render without workspace dir has empty stderr" "" "$err"
  assert_contains "renders model without workspace dir" "$(printf '%s' "$output" | _strip_ansi)" "Opus 4.8"
  _teardown
}

test_renderer_shows_model_name() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00 us.anthropic.claude-opus-4-6-v1)" | _strip_ansi)
  assert_contains "model name opus" "$output" "Opus 4.6"
  _teardown
}

# Modes (effort+thinking, fast) render as tilde-joined words right after the
# model name, in the model's color; the output style follows as its own
# segment (two spaces on, as row 1 has no bullets) in the modes color,
# behind a speech bubble icon.
# Built-in styles get short names; custom styles show their own name. Both are
# titleized and capped at 10 columns.
test_renderer_model_state_words() {
  _setup
  local bubble=$'\xf3\xb0\x86\x89'
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local base input output style expected pair
  base=$(_make_input 42 5.00)
  for pair in "explanatory|Explain" "learning|Learn" "concise|Concise" \
              "proactive|Proactive" "elegant|Elegant" "my CUSTOM style|My Custom"$'\xe2\x80\xa6'; do
    style="${pair%%|*}" expected="${pair#*|}"
    input=$(jq --arg s "$style" '.output_style.name = $s | .effort.level = "xhigh" | .thinking.enabled = true | .fast_mode = true' <<< "$base")
    output=$(_render "$state" "$input" | _strip_ansi | head -1)
    assert_contains "modes and style words for $style" "$output" "Opus 4.6 xhigh~think~fast  $bubble $expected"
  done
  # "@" separates filter from expected text, since jq filters contain "|".
  for pair in '.effort.level = "high"@high' '.thinking.enabled = true@think' \
              '.fast_mode = true@fast' '.thinking.enabled = true | .fast_mode = true@think~fast'; do
    input=$(jq "${pair%%@*}" <<< "$base")
    output=$(_render "$state" "$input" | _strip_ansi | head -1)
    assert_contains "modes words for ${pair%%@*}" "$output" "Opus 4.6 ${pair#*@}"
  done
  output=$(_render "$state" "$base" | _strip_ansi | head -1)
  assert_not_contains "no trailing bullet without modes or style" "$output" "Opus 4.6 ·"
  _teardown
}

test_renderer_row1_has_no_bullets() {
  _setup
  local mode row input
  input=$(jq '.output_style.name = "explanatory" | .effort.level = "high"' <<< "$(_make_input 42 5.00)")
  for mode in full compact minimal; do
    row=$(_render "{\"mode\": \"$mode\", \"width\": \"120\", \"terminal_bell\": \"off\", \"chime_volume\": \"0\", \"chime_style\": \"random\", \"chime_events\": \"\", \"color\": \"default\"}" "$input" | _strip_ansi | head -1)
    assert_contains "$mode: segments spaced" "$row" "my-project  "
    assert_not_contains "$mode: no bullets" "$row" "·"
  done
  row=$(_render '{"mode": "full", "width": "120", "terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "", "color": "default"}' "$input" | _strip_ansi | tail -1)
  assert_contains "row 3 without MCP: cost, two spaces, time" "$row" $'5.00  \xf3\xb0\x94\x9b 2m'
  jq -n '{mcpServers:{zeta:{}}}' > "$FAKE_HOME/.claude.json"
  row=$(_render '{"mode": "full", "width": "120", "terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "", "color": "default"}' "$input" | _strip_ansi | tail -1)
  assert_contains "row 3 with MCP: time, two spaces, cost" "$row" $'\xf3\xb0\x94\x9b 2m  \xef\x85\x955.00'
  assert_not_contains "row 3: no bullets" "$row" "·"
  _teardown
}

# A folder wrapping several repos lists each one off main in the branch
# segment, joined with commas like the MCP list, not bullets.
test_renderer_multi_repo_list_uses_commas() {
  _setup
  local wrap="$TMPDIR_ROOT/workspace/wrap" r input row
  for r in alpha:feat-a beta:feat-b; do
    mkdir -p "$wrap/${r%%:*}"
    (
      cd "$wrap/${r%%:*}"
      git init -q && git checkout -q -b main
      git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
      git checkout -q -b "${r#*:}"
    )
  done
  input=$(jq --arg w "$wrap" '.workspace = {current_dir: $w, project_dir: $w}' <<< "$(_make_input 42 5.00)")
  row=$(_render '{"mode": "full", "width": "120", "terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "", "color": "default"}' "$input" | _strip_ansi | head -1)
  assert_contains "repos joined with commas" "$row" "alpha:feat-a, beta:feat-b"
  _teardown
}

# Opus 5.5, Opus 5.6, Sonnet 5.6, Fable and Mythos models always think, so
# "think" says nothing there and is left out; effort and fast still show.
test_renderer_think_hidden_when_always_on() {
  _setup
  local state='{"mode": "full", "width": "auto", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local id output
  for id in claude-opus-5-5 us.anthropic.claude-opus-5-5-v1 claude-opus-5-6 claude-sonnet-5-6 claude-fable-5-2 claude-mythos-5-2; do
    output=$(_render "$state" "$(jq '.effort.level = "high" | .thinking.enabled = true | .fast_mode = true' <<< "$(_make_input 42 5.00 "$id")")" | _strip_ansi | head -1)
    assert_contains "effort and fast kept for $id" "$output" "high~fast"
    assert_not_contains "think hidden for $id" "$output" "think"
  done
  output=$(_render "$state" "$(jq '.effort.level = "high" | .thinking.enabled = true' <<< "$(_make_input 42 5.00 claude-sonnet-5-5)")" | _strip_ansi | head -1)
  assert_contains "think kept where it can be turned off" "$output" "Sonnet 5.5 high~think"
  _teardown
}

test_renderer_model_state_colors() {
  _setup
  local state='{"mode": "full", "width": "auto", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local input raw
  input=$(jq '.output_style.name = "concise" | .effort.level = "high" | .thinking.enabled = true' <<< "$(_make_input 42 5.00)")
  raw=$(_render "$state" "$input" | head -1)
  assert_contains "modes share the model's color run" "$raw" "Opus 4.6 high~think"
  assert_contains "style uses the modes color" "$raw" $'\033[38;2;72;200;170m\xf3\xb0\x86\x89 Concise'
  _teardown
}

# As row 1 narrows, the trailing segments condense in order: style drops its
# bubble, style to its icon, modes to icons, style hidden, modes hidden. The model name stays whole.
test_renderer_model_state_condenses() {
  _setup
  local think=$'\xf3\xb0\x9f\x83' fast=$'\xf3\xb0\xa0\xa0' e_icon=$'\xf3\xb0\xaf\xb8' bubble=$'\xf3\xb0\x86\x89'
  local input row w stage last="" seq=""
  input=$(jq '.output_style.name = "explanatory" | .effort.level = "xhigh" | .thinking.enabled = true | .fast_mode = true' <<< "$(_make_input 42 5.00)")
  for (( w = 120; w >= 30; w-- )); do
    row=$(_render "{\"mode\": \"full\", \"width\": \"$w\", \"terminal_bell\": \"off\", \"chime_volume\": \"0\", \"chime_style\": \"random\", \"chime_events\": \"\", \"color\": \"default\"}" "$input" | _strip_ansi | head -1)
    case "$row" in
      *"xhigh~think~fast"*) stage="w" ;;
      *"xhigh $think $fast"*) stage="i" ;;
      *) stage="n" ;;
    esac
    case "$row" in
      *"  $bubble Explain"*) stage+="b" ;;
      *"  Explain"*) stage+="w" ;;
      *"  $e_icon"*) stage+="i" ;;
      *) stage+="n" ;;
    esac
    [[ "$stage" != "$last" ]] && seq+="${seq:+ }$stage" && last="$stage"
    assert_contains "model name intact at width $w" "$row" "Opus 4.6"
  done
  assert_equals "condense order" "$seq" "wb ww wi ii in nn"
  _teardown
}

test_renderer_shows_sonnet_model() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00 us.anthropic.claude-sonnet-4-6-v1)" | _strip_ansi)
  assert_contains "model name sonnet" "$output" "Sonnet 4.6"
  _teardown
}

test_renderer_prefers_display_name() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00 claude-fable-5 "Fable 5")" | _strip_ansi)
  assert_contains "model display_name fable" "$output" "Fable 5"
  _teardown
}

test_renderer_strips_context_suffix_from_display_name() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00 claude-opus-4-8 "Opus 4.8 (1M context)")" | _strip_ansi)
  assert_contains "model display_name opus" "$output" "Opus 4.8"
  assert_not_contains "context window size hidden" "$output" "1M context"
  _teardown
}

test_renderer_model_without_version_ignores_context_suffix() {
  _setup
  local state='{"mode": "full", "width": "auto", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00 claude-sonnet "Sonnet (1M context)")" | _strip_ansi)
  assert_contains "family shown" "$output" "Sonnet"
  assert_not_contains "context size not mistaken for a version" "$output" "Sonnet 1"
  _teardown
}

test_renderer_falls_back_to_id_parsing() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 5.00 us.anthropic.claude-haiku-4-5-v1)" | _strip_ansi)
  assert_contains "model id fallback haiku" "$output" "Haiku 4.5"
  _teardown
}

test_renderer_shows_context_percentage() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 65)" | _strip_ansi)
  assert_contains "context percentage" "$output" "65%"
  _teardown
}

test_renderer_shows_cost() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 42 12.50)" | _strip_ansi)
  assert_contains "cost in output" "$output" "12.50"
  assert_contains "dollar icon right against the cost" "$output" $'\xef\x85\x9512.50'
  _teardown
}

# Claude Code spawns the statusline with a minimal environment (no LANG), so
# number grouping must not depend on the locale. Run these under LC_ALL=C.
test_renderer_cost_has_thousands_separator() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(LC_ALL=C _render "$state" "$(_make_input 42 1224.92)" | _strip_ansi)
  assert_contains "cost with comma" "$output" '1,224.92'
  _teardown
}

test_renderer_lines_added_has_thousands_separator() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  # Fixture already has 1 added line; append 1662 more for 1663 total
  (cd "$FAKE_CWD" && seq 1 1662 >> file.txt)
  local output
  output=$(LC_ALL=C _render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "lines added with comma" "$output" '+1,663'
  _teardown
}

test_renderer_git_cache_lives_under_home() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  _render "$state" "$(_make_input 42 5.00)" >/dev/null
  local n
  n=$(ls "$FAKE_HOME/.claude/nerdflair/cache/" 2>/dev/null | grep -c '^git-' || true)
  assert_equals "git cache written under HOME, not /tmp" "$n" "1"
  _teardown
}

# Cache contents feed (( )) arithmetic; a planted cache must not execute code.
test_renderer_poisoned_git_cache_is_inert() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  mkdir -p "$FAKE_HOME/.claude/nerdflair/cache"
  local hash
  hash=$(printf '%s' "$FAKE_CWD" | cksum | cut -d' ' -f1)
  printf 'a[$(touch %s/pwned)]\n0\n0\nmain\n0' "$TMPDIR_ROOT" > "$FAKE_HOME/.claude/nerdflair/cache/git-$hash"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" 2>/dev/null | _strip_ansi)
  local executed="no"
  [[ -e "$TMPDIR_ROOT/pwned" ]] && executed="yes"
  assert_equals "poisoned cache did not execute" "$executed" "no"
  assert_contains "still renders a row" "$output" "my-project"
  _teardown
}

# current_dir == project_dir is the normal case; the same .mcp.json must not be
# read twice and list every server twice.
test_renderer_mcp_servers_listed_once() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo '{"mcpServers":{"alpha":{},"beta":{}}}' > "$FAKE_CWD/.mcp.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "both servers listed" "$output" "alpha, beta"
  assert_not_contains "servers not duplicated" "$output" "alpha, alpha"
  _teardown
}

# Project .mcp.json servers count only once Claude Code has approved them.
test_renderer_mcp_json_respects_approval() {
  _setup
  local state='{"mode": "full", "width": "auto", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo '{"mcpServers":{"alpha":{},"beta":{}}}' > "$FAKE_CWD/.mcp.json"
  local p; p=$(cd "$FAKE_CWD" && pwd -P)
  jq -n --arg p "$p" '{projects:{($p):{enabledMcpjsonServers:["alpha"]}}}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "approved server listed" "$output" "alpha"
  assert_not_contains "unapproved server hidden" "$output" "beta"
  _teardown
}

# Claude Code may send used_percentage as a float; bash arithmetic must not choke.
test_renderer_accepts_fractional_used_percentage() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local input err_file="$TMPDIR_ROOT/err"
  input=$(_make_input 42 5.00 | sed 's/"used_percentage": 42/"used_percentage": 42.5/')
  local output
  output=$(printf '%s' "$input" | HOME="$FAKE_HOME" bash "$RENDERER" 2>"$err_file" | _strip_ansi)
  assert_equals "no arithmetic error on float percentage" "" "$(cat "$err_file")"
  assert_contains "percentage truncated to integer" "$output" "42%"
  _teardown
}

# .mcp.json in a cloned repo is attacker-controlled; escape bytes in a server
# name must never reach the terminal.
test_renderer_strips_escape_bytes_from_mcp_names() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  printf '{"mcpServers":{"srv\\u001b[5mBLINK":{}}}' > "$FAKE_CWD/.mcp.json"
  local raw
  raw=$(_render "$state" "$(_make_input 42 5.00)")
  assert_not_contains "blink escape not emitted" "$raw" $'\033[5m'
  assert_contains "printable part of name still shown" "$(printf "%s" "$raw" | _strip_ansi)" "srv[5mBLINK"
  _teardown
}

test_renderer_mcp_name_star_is_not_glob_expanded() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo '{"mcpServers":{"*":{}}}' > "$FAKE_CWD/.mcp.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_not_contains "star not expanded to cwd files" "$output" "file.txt"
  _teardown
}

# The chime segment shows a percentage only when the volume differs from the
# default, so a fresh install does not carry a permanent "60%".
test_renderer_chime_volume_shown_only_when_not_default() {
  _setup
  local base='{"mode": "full", "width": "auto", "terminal_bell": "on", "chime_style": "random", "chime_events": "Stop", "color": "default", "chime_recent_styles": ["Marimba"]'
  local output
  output=$(_render "$base, \"chime_volume\": \"0.6\"}" "$(_make_input 42 0)" | _strip_ansi)
  assert_contains "label shown at default volume" "$output" "Marimba"
  assert_not_contains "no percentage at default volume" "$output" "Marimba 60%"
  output=$(_render "$base, \"chime_volume\": \"1\"}" "$(_make_input 42 0)" | _strip_ansi)
  assert_contains "percentage shown away from default" "$output" "Marimba 100%"
  _teardown
}

test_config_chimes_toggle_unmutes_to_default() {
  _setup
  _configure layout full >/dev/null
  _configure chime-volume 0 >/dev/null
  _configure chimes >/dev/null
  assert_equals "unmute restores the default volume" "$(_state_field "chime_volume")" "0.6"
  _teardown
}

test_renderer_non_numeric_chime_volume_does_not_error() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1)", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local err_file="$TMPDIR_ROOT/err"
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  _make_input 42 5.00 | HOME="$FAKE_HOME" bash "$RENDERER" >/dev/null 2>"$err_file"
  assert_equals "no awk syntax error from state value" "" "$(cat "$err_file")"
  _teardown
}

# Rows must be COLUMNS - 4 wide (Claude Code keeps two columns on each side of
# the status line and cuts longer rows off with "…"), and the same width
# whether or not the spawning environment has a UTF-8 locale (Claude Code
# passes no LANG).
_row_widths() {
  sed $'s/\033\\[[0-9;]*m//g' | awk 'NF' | while IFS= read -r line; do
    printf '%s ' "$(printf '%s' "$line" | LC_ALL=en_US.UTF-8 wc -m | tr -d ' ')"
  done
}
test_renderer_rows_match_columns_in_any_locale() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  local w_c w_utf
  w_c=$(_make_input 42 5.00 | COLUMNS=100 LC_ALL=C HOME="$FAKE_HOME" bash "$RENDERER" | _row_widths)
  w_utf=$(_make_input 42 5.00 | COLUMNS=100 LC_ALL=en_US.UTF-8 HOME="$FAKE_HOME" bash "$RENDERER" | _row_widths)
  assert_equals "rows are 96 wide under UTF-8" "$w_utf" "96 96 96 "
  assert_equals "rows are 96 wide under C locale" "$w_c" "96 96 96 "
  _teardown
}

# SSH and containers often pass on a LANG the machine has no locale for.
test_renderer_rows_match_columns_when_lang_is_not_installed() {
  _setup
  echo '{"mode": "full", "width": "auto"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  local widths
  widths=$(_make_input 42 5.00 | env -u LC_ALL -u LC_CTYPE COLUMNS=100 LANG=xx_XX.UTF-8 HOME="$FAKE_HOME" bash "$RENDERER" | _row_widths)
  assert_equals "rows are 96 wide" "$widths" "96 96 96 "
  _teardown
}

# Auto width follows wide terminals past the fixed width's 150 limit.
test_renderer_auto_width_is_not_capped() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  local w
  w=$(_make_input 42 5.00 | COLUMNS=300 HOME="$FAKE_HOME" bash "$RENDERER" | _row_widths)
  assert_equals "rows are 296 wide on a 300-column terminal" "$w" "296 296 296 "
  _teardown
}

# The statusLine padding setting adds that many columns on each side.
test_renderer_rows_leave_room_for_status_line_padding() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  echo '{"statusLine": {"type": "command", "command": "x", "padding": 3}}' > "$FAKE_HOME/.claude/settings.json"
  local w
  w=$(_make_input 42 5.00 | COLUMNS=100 HOME="$FAKE_HOME" bash "$RENDERER" | _row_widths)
  assert_equals "rows are 90 wide with padding 3" "$w" "90 90 90 "
  _teardown
}

# Rewriting state.json on every render races with the configurator's writes.
test_renderer_does_not_rewrite_state_when_session_unchanged() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  _render "$state" "$(_make_input 42 5.00)" >/dev/null
  local before after
  before=$(stat -c %Y "$FAKE_HOME/.claude/nerdflair/state.json" 2>/dev/null || stat -f %m "$FAKE_HOME/.claude/nerdflair/state.json")
  sleep 1
  _make_input 42 5.00 | HOME="$FAKE_HOME" bash "$RENDERER" >/dev/null
  after=$(stat -c %Y "$FAKE_HOME/.claude/nerdflair/state.json" 2>/dev/null || stat -f %m "$FAKE_HOME/.claude/nerdflair/state.json")
  assert_equals "state file untouched on second render" "$before" "$after"
  _teardown
}

# Launched inside a linked worktree (no origin remote): the folder is the
# worktree's own directory, where Claude Code started, with the plain folder
# icon; the tree icon marks the branch.
test_renderer_worktree_icon_without_remote() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  (cd "$FAKE_CWD" && git worktree add -q "$TMPDIR_ROOT/wt" -b wt-branch) >/dev/null 2>&1
  local input output
  input=$(_make_input 42 5.00 | sed "s|$FAKE_CWD|$TMPDIR_ROOT/wt|g")
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  output=$(printf '%s' "$input" | HOME="$FAKE_HOME" bash "$RENDERER" | _strip_ansi)
  assert_contains "folder icon on the launch folder" "$output" $'\xf3\xb0\x89\x8b wt'
  assert_contains "tree icon on the branch" "$output" $'\xef\x86\xbb wt-branch'
  _teardown
}

# A session moved into a worktree (--worktree or EnterWorktree): Claude Code
# reports the worktree as the project and the launch folder as
# worktree.original_cwd. The folder shows where Claude Code started.
test_renderer_worktree_session_shows_launch_folder() {
  _setup
  local state='{"mode": "full", "width": "auto", "chime_volume": "0", "theme": "default"}'
  (cd "$FAKE_CWD" && git worktree add -q "$TMPDIR_ROOT/wt" -b wt-branch) >/dev/null 2>&1
  local input output
  input=$(_make_input 42 5.00 | sed "s|$FAKE_CWD|$TMPDIR_ROOT/wt|g" \
    | jq --arg o "$FAKE_CWD" --arg p "$TMPDIR_ROOT/wt" '.worktree = {name: "wt", path: $p, branch: "wt-branch", original_cwd: $o}')
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  output=$(printf '%s' "$input" | HOME="$FAKE_HOME" bash "$RENDERER" | _strip_ansi | head -1)
  assert_contains "launch folder with the folder icon" "$output" $'\xf3\xb0\x89\x8b '"$(basename "$FAKE_CWD")"
  assert_contains "tree icon on the branch" "$output" $'\xef\x86\xbb wt-branch'
  assert_not_contains "no worktree folder name" "$output" $'\xef\x86\xbb wt '
  _teardown
}

test_renderer_plain_repo_keeps_branch_icon() {
  _setup
  local output
  output=$(_render '{"mode": "full", "width": "auto", "chime_volume": "0"}' "$(_make_input 42 5.00)" | _strip_ansi | head -1)
  assert_contains "folder icon" "$output" $'\xf3\xb0\x89\x8b '"$(basename "$FAKE_CWD")"
  assert_not_contains "no tree icon" "$output" $'\xef\x86\xbb'
  _teardown
}

# Claude Code kills slow renders with SIGTERM; the output buffer must not leak.
test_renderer_removes_buffer_when_killed() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
  local i
  for i in 1 2 3; do
    _make_input 42 5.00 | TMPDIR="$TMPDIR_ROOT" HOME="$FAKE_HOME" bash "$RENDERER" >/dev/null 2>&1 &
    local pid=$!
    sleep 0.05
    kill -TERM "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  done
  local leaked
  leaked=$(ls "$TMPDIR_ROOT" | grep -c '^nerdflair-sl\.' || true)
  assert_equals "no leaked output buffers after SIGTERM" "$leaked" "0"
  _teardown
}

# Regression for the "500 shows light on green" report. A label glyph landing on
# the fill-to-empty transition-cap cell must render as part of the fill (covered
# near-black text on the fill background), not with the light empty-area text on
# the dark empty background. The cap cell is the visual cell right after the
# last filled body cell; the fill normally draws a rounded glyph there, so a
# light digit in that cell reads as "light where the fill still is".
#
# Reproduces the exact screenshot geometry: a 94-column bar (width 96 less its caps), a 1M context window at
# 50%, giving the label "500k/1M 50%". The boundary falls on the "1", so the
# covered (near-black on fill) run must be "500k/1" = 6 glyphs. Before the fix
# the cap "1" was light-on-empty and only "500k/" = 5 glyphs were covered.
test_renderer_label_covers_transition_cap() {
  _setup
  echo '{"autoCompactWindow": 1000000}' > "$FAKE_HOME/.claude/settings.json"
  local state='{"mode": "full", "width": "96", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local input
  input=$(cat <<EOF
{
  "workspace": {"current_dir": "$FAKE_CWD", "project_dir": "$FAKE_CWD"},
  "model": {"display_name": "Opus 4.8"},
  "session_id": "test-session-cap",
  "context_window": {
    "used_percentage": 50,
    "total_input_tokens": 500000,
    "total_output_tokens": 0,
    "context_window_size": 1000000
  }
}
EOF
)
  local covered
  covered=$(_render "$state" "$input" | python3 -c '
import re, sys
COVERED = "18;20;25"                 # near-black FG on filled bar
EMPTY_BGS = {"35;38;45", "18;20;25"} # empty bg, compact-dark bg
for line in sys.stdin.read().split("\n"):
    if "%" not in line or "/" not in line:
        continue
    fg = bg = ""; n = 0
    for part in re.split(r"(\x1b\[[0-9;]*m)", line):
        m = re.match(r"\x1b\[([0-9;]*)m", part)
        if m:
            c = m.group(1)
            if c.startswith("38;2;"): fg = c[5:]
            elif c.startswith("48;2;"): bg = c[5:]
            elif c == "0": fg = bg = ""
            continue
        for ch in part:
            if ch in "0123456789kM%/" and fg == COVERED and bg not in EMPTY_BGS and bg != "":
                n += 1
    print(n); break
')
  assert_equals "label covers transition cap (covered glyph count)" "$covered" "6"
  _teardown
}

# The bar spans the auto-compact window, not the model's full context, and
# its marker sits where compaction fires (window minus a 33K buffer). 1M
# models default to a 400K window; settings and env vars change it.
_ctx_state='{"mode": "full", "width": "120", "terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "", "color": "default"}'

# Input for a model with the given context size and tokens in context.
_ctx_input() {
  local size="$1" used="$2" model="${3:-claude-opus-5-5}"
  jq -n --arg cwd "$FAKE_CWD" --arg m "$model" --argjson size "$size" --argjson used "$used" '{
    workspace: {current_dir: $cwd, project_dir: $cwd},
    model: {id: $m},
    session_id: "test-session-ctx",
    context_window: {
      used_percentage: ($used * 100 / $size | floor),
      context_window_size: $size,
      current_usage: {input_tokens: 2, output_tokens: 50, cache_creation_input_tokens: 0, cache_read_input_tokens: ($used - 2)}
    }}'
}

_ctx_label() {
  _render "$_ctx_state" "$1" | _strip_ansi | grep -o '[0-9.]*[kM]*/[0-9.]*[kM]* [0-9]*%' | head -1
}

# Where the compaction marker falls along the bar, as a whole percentage of
# the bar's width (the first cell drawn on the darker past-the-marker
# background), or "none".
_ctx_mark() {
  _render "$_ctx_state" "$1" | python3 -c '
import re, sys
for line in sys.stdin.read().split("\n"):
    if "%" not in line or "/" not in line:
        continue
    bg = ""; col = 0; mark = None
    for part in re.split(r"(\x1b\[[0-9;]*m)", line):
        m = re.match(r"\x1b\[([0-9;]*)m", part)
        if m:
            c = m.group(1)
            if c.startswith("48;2;"): bg = c[5:]
            elif c == "0": bg = ""
            continue
        for ch in part:
            if mark is None and bg == "18;20;25": mark = col
            col += 1
    print("none" if mark is None else round(mark * 100 / col)); break
'
}

test_renderer_ctx_1m_defaults_to_400k_window() {
  _setup
  assert_equals "1M model bar spans 400K" "$(_ctx_label "$(_ctx_input 1000000 91354)")" "91k/400k 22%"
  _teardown
}

test_renderer_ctx_200k_window_unchanged() {
  _setup
  assert_equals "200K model bar spans 200K" "$(_ctx_label "$(_ctx_input 200000 84000 claude-sonnet-4-6)")" "84k/200k 42%"
  _teardown
}

test_renderer_ctx_mark_at_compaction_point() {
  _setup
  local m
  m=$(_ctx_mark "$(_ctx_input 1000000 91354)")
  # 367K of 400K is 92%; allow a cell either way for rounding.
  assert_equals "marker near 92% of a 400K window" "$(( m >= 90 && m <= 93 ))" "1"
  m=$(_ctx_mark "$(_ctx_input 200000 40000 claude-sonnet-4-6)")
  # 167K of 200K is 84%.
  assert_equals "marker near 84% of a 200K window" "$(( m >= 82 && m <= 85 ))" "1"
  _teardown
}

# The minimal layout's pill colors on the same scale as the bar: full color
# at the compaction marker. 300K of a 400K window is 75%, 82% of the way to
# the marker at 91%, so the pill takes the 81-90 tier, not the top one.
test_renderer_ctx_pill_scales_to_marker() {
  _setup
  local raw state='{"mode": "minimal", "width": "120", "terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "", "color": "default"}'
  raw=$(_render "$state" "$(_ctx_input 1000000 300000)")
  assert_contains "pill in the 81-90 tier" "$raw" $'\033[48;2;148;125;60m\033[38;2;18;20;25m 75%'
  _teardown
}

test_renderer_ctx_window_from_env() {
  _setup
  local input label
  input=$(_ctx_input 1000000 91354)
  label=$(CLAUDE_CODE_AUTO_COMPACT_WINDOW=600k _ctx_label "$input")
  assert_equals "suffixed env window" "$label" "91k/600k 15%"
  label=$(CLAUDE_CODE_AUTO_COMPACT_WINDOW=250000 _ctx_label "$input")
  assert_equals "bare env window is tokens" "$label" "91k/250k 36%"
  label=$(CLAUDE_CODE_AUTO_COMPACT_WINDOW=5000000 _ctx_label "$input")
  assert_equals "env window capped at the model's context" "$label" "91k/1M 9%"
  label=$(CLAUDE_CODE_AUTO_COMPACT_WINDOW=200 _ctx_label "$input")
  assert_equals "env window under 100K ignored" "$label" "91k/400k 22%"
  _teardown
}

test_renderer_ctx_window_from_settings() {
  _setup
  local input
  input=$(_ctx_input 1000000 91354)
  echo '{"autoCompactWindow": 300000}' > "$FAKE_HOME/.claude/settings.json"
  assert_equals "top-level setting" "$(_ctx_label "$input")" "91k/300k 30%"
  echo '{"autoCompactWindow": 300000, "modelSettings": {"claude-opus-5-5": {"autoCompactWindow": 500000}}}' > "$FAKE_HOME/.claude/settings.json"
  assert_equals "per-model setting wins" "$(_ctx_label "$input")" "91k/500k 18%"
  echo '{"autoCompactWindow": 300000, "modelSettings": {"claude-opus-5-5": {"autoCompactWindow": "auto"}}}' > "$FAKE_HOME/.claude/settings.json"
  assert_equals "per-model auto" "$(_ctx_label "$input")" "91k/400k 22%"
  mkdir -p "$FAKE_CWD/.claude"
  echo '{"modelSettings": {}}' > "$FAKE_HOME/.claude/settings.json"
  echo '{"autoCompactWindow": 300000}' > "$FAKE_CWD/.claude/settings.json"
  echo '{"autoCompactWindow": 700000}' > "$FAKE_CWD/.claude/settings.local.json"
  assert_equals "local project settings win" "$(_ctx_label "$input")" "91k/700k 13%"
  echo '{"env": {"CLAUDE_CODE_AUTO_COMPACT_WINDOW": "800k"}}' > "$FAKE_CWD/.claude/settings.local.json"
  assert_equals "env block in settings" "$(_ctx_label "$input")" "91k/800k 11%"
  _teardown
}

test_renderer_ctx_pct_override() {
  _setup
  local input m
  input=$(_ctx_input 1000000 91354)
  # On 1M models the override makes the default window the full 1M.
  assert_equals "override widens 1M default" "$(CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50 _ctx_label "$input")" "91k/1M 9%"
  m=$(CLAUDE_AUTOCOMPACT_PCT_OVERRIDE=50 _ctx_mark "$input")
  assert_equals "override puts the marker at 50%" "$(( m >= 49 && m <= 51 ))" "1"
  _teardown
}

# Usage past the worked-out window means the real window is bigger (a
# --autocompact launch flag, say), so the bar falls back to the full context
# and drops the marker rather than reading over 100%.
test_renderer_ctx_usage_past_window_falls_back() {
  _setup
  local input
  input=$(_ctx_input 1000000 830000)
  assert_equals "past window: full context" "$(_ctx_label "$input")" "830k/1M 83%"
  assert_equals "past window: no marker" "$(_ctx_mark "$input")" "none"
  _teardown
}

test_renderer_ctx_auto_compact_off() {
  _setup
  local input
  input=$(_ctx_input 1000000 91354)
  assert_equals "disabled: full window" "$(DISABLE_AUTO_COMPACT=1 _ctx_label "$input")" "91k/1M 9%"
  assert_equals "disabled: no marker" "$(DISABLE_AUTO_COMPACT=1 _ctx_mark "$input")" "none"
  echo '{"autoCompactEnabled": false}' > "$FAKE_HOME/.claude/settings.json"
  assert_equals "setting off: full window" "$(_ctx_label "$input")" "91k/1M 9%"
  assert_equals "setting off: no marker" "$(_ctx_mark "$input")" "none"
  _teardown
}

test_renderer_compact_cost_in_bar() {
  _setup
  local state='{"mode": "compact", "width": "100", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local bar
  bar=$(_render "$state" "$(_make_input 42 12.50)" | _strip_ansi | sed -n 2p)
  assert_contains "cost in the bar row" "$bar" '$12.50'
  _teardown
}

test_renderer_zero_cost_not_shown() {
  _setup
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input 10 0)" | _strip_ansi)
  assert_not_contains "zero cost hidden" "$output" "0.00"
  _teardown
}

test_renderer_mcp_servers_shown() {
  _setup
  cat > "$FAKE_HOME/.claude.json" << 'EOF'
{"mcpServers":{"Slack":{},"Glean":{}}}
EOF
  local state='{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  local output
  output=$(_render "$state" "$(_make_input)" | _strip_ansi)
  assert_contains "MCP servers in output" "$output" "Glean"
  _teardown
}

# Servers from plugins, claude.ai connectors and Claude in Chrome are not in
# any mcpServers block of ~/.claude.json, so each source is read separately.
test_renderer_mcp_servers_from_plugins_and_connectors() {
  _setup
  local state='{"mode": "full", "width": "200", "flair": true, "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  local pd="$FAKE_HOME/.claude/plugins"
  # Installed plugin: server via plugin.json path reference; one enabled, one not
  mkdir -p "$pd/cache/m/on/1/.claude-plugin" "$pd/cache/m/off/1"
  echo '{"name":"on","mcpServers":"./servers.json"}' > "$pd/cache/m/on/1/.claude-plugin/plugin.json"
  echo '{"mcpServers":{"inst-srv":{"type":"http"}}}' > "$pd/cache/m/on/1/servers.json"
  echo '{"mcpServers":{"off-srv":{"type":"http"}}}' > "$pd/cache/m/off/1/.mcp.json"
  jq -n --arg a "$pd/cache/m/on/1" --arg b "$pd/cache/m/off/1" \
    '{version:2, plugins:{"on@m":[{installPath:$a}], "off@m":[{installPath:$b}]}}' > "$pd/installed_plugins.json"
  echo '{"enabledPlugins":{"on@m":true,"off@m":false}}' > "$FAKE_HOME/.claude/settings.json"
  # Org-synced plugin with two servers in a bare .mcp.json; one disabled per project
  mkdir -p "$pd/synced/org/corp"
  echo '{"marketplace_name":"Corp"}' > "$pd/synced/org/corp.meta.json"
  echo '{"sync-a":{"type":"http"},"sync-b":{"type":"http"}}' > "$pd/synced/org/corp/.mcp.json"
  local p; p=$(cd "$FAKE_CWD" && pwd -P)
  jq -n --arg p "$p" '{claudeAiMcpEverConnected:["claude.ai Linear"], claudeInChromeDefaultEnabled:true,
    projects:{($p):{disabledMcpServers:["plugin:corp:sync-b"]}}}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "plugin servers listed" "$output" "inst-srv, sync-a"
  assert_contains "connector listed" "$output" "Linear"
  assert_contains "chrome listed" "$output" "Chrome"
  assert_not_contains "disabled plugin's server hidden" "$output" "off-srv"
  assert_not_contains "project-disabled plugin server hidden" "$output" "sync-b"
  _teardown
}

# Built-in and connector names carry vendor prefixes and mixed casing; they are
# shortened so more fit before truncation. Local server names are left alone.
test_renderer_mcp_display_names_shortened() {
  _setup
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  jq -n '{mcpServers:{"Google Local":{}},
    claudeAiMcpEverConnected:["claude.ai Claude Docs","claude.ai Google Sheets","claude.ai Gmail"],
    claudeInChromeDefaultEnabled:true}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "chrome shortened" "$output" "Chrome"
  assert_not_contains "chrome long name gone" "$output" "claude-in-chrome"
  assert_contains "Claude prefix stripped" "$output" "Docs"
  assert_not_contains "Claude Docs long name gone" "$output" "Claude Docs"
  assert_contains "Google prefix stripped" "$output" "Sheets"
  assert_not_contains "Google Sheets long name gone" "$output" "Google Sheets"
  assert_contains "local server name untouched" "$output" "Google Local"
  _teardown
}

# The list truncates from the end, so the servers most specific to this
# project come first: local, then plugin, then connector, then built-in.
test_renderer_mcp_ordered_by_source() {
  _setup
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  local pd="$FAKE_HOME/.claude/plugins"
  mkdir -p "$pd/cache/m/pl/1"
  echo '{"mcpServers":{"mid-srv":{"type":"http"}}}' > "$pd/cache/m/pl/1/.mcp.json"
  jq -n --arg a "$pd/cache/m/pl/1" '{version:2, plugins:{"pl@m":[{installPath:$a}]}}' > "$pd/installed_plugins.json"
  echo '{"enabledPlugins":{"pl@m":true}}' > "$FAKE_HOME/.claude/settings.json"
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Asana"], claudeInChromeDefaultEnabled:true}' \
    > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  local plug=$'\xee\xaa\x85' puzzle=$'\xef\x92\x92' cloud=$'\xef\x92\xac' globe=$'\xf3\xb0\xb3\xbe'
  assert_contains "grouped in source order with a glyph each" "$output" \
    "$plug zeta  $puzzle mid-srv  $cloud Asana  $globe Chrome"
  _teardown
}

# A truncated list keeps every source visible: groups shrink to one name each
# (last source first), each with its own "+N" hidden count.
test_renderer_mcp_truncation_keeps_groups() {
  _setup
  local state='{"mode": "full", "width": "40", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Asana","claude.ai Basecamp","claude.ai Confluence","claude.ai Dropbox"],
    claudeInChromeDefaultEnabled:true}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 0)" | _strip_ansi)
  local plug=$'\xee\xaa\x85' cloud=$'\xef\x92\xac' globe=$'\xf3\xb0\xb3\xbe'
  assert_contains "truncated group keeps first name" "$output" "$plug zeta  $cloud Asana"
  assert_contains "hidden count on the truncated group" "$output" " +"
  assert_contains "later source still shown" "$output" "$globe Chrome"
  assert_not_contains "old wording gone" "$output" "more"
  _teardown
}

# When even one name per source does not fit, sources collapse to "icon +N",
# last source first, so every tool type stays on the row.
test_renderer_mcp_groups_collapse_to_counts() {
  _setup
  local state='{"mode": "full", "width": "50", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  jq -n '{mcpServers:{zeta:{}},
    claudeAiMcpEverConnected:["claude.ai Asana Enterprise Workspace","claude.ai Basecamp Enterprise Workspace"],
    claudeInChromeDefaultEnabled:true}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 0)" | _strip_ansi)
  local plug=$'\xee\xaa\x85' cloud=$'\xef\x92\xac' globe=$'\xf3\xb0\xb3\xbe'
  assert_contains "every source shown, long one as a count" "$output" "$plug zeta  $cloud +2  $globe"
  _teardown
}

# Connectors Claude Code has flagged as needing re-auth are shown dimmed at
# the end of the connector group when there is room, and dropped first
# (uncounted) when there is not.
test_renderer_mcp_needs_auth_connector_dimmed_when_room() {
  _setup
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Asana","claude.ai Gusto"], claudeInChromeDefaultEnabled:true}' \
    > "$FAKE_HOME/.claude.json"
  echo '{"claude.ai Gusto":{"timestamp":1}}' > "$FAKE_HOME/.claude/mcp-needs-auth-cache.json"
  local raw output
  raw=$(_render "$state" "$(_make_input 42 5.00)")
  output=$(printf '%s' "$raw" | _strip_ansi)
  local cloud=$'\xef\x92\xac' globe=$'\xf3\xb0\xb3\xbe'
  assert_contains "needs-auth connector last in the connector group" "$output" "$cloud Asana, Gusto  $globe Chrome"
  assert_contains "needs-auth connector name dimmed" "$raw" $', \033[38;2;118;103;107mGusto'
  assert_not_contains "no separate needs-auth group" "$output" "Chrome  $cloud"
  _teardown
}

test_renderer_mcp_needs_auth_connector_dropped_first() {
  _setup
  local state='{"mode": "full", "width": "40", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Asana","claude.ai Gusto Payroll Demo Sandbox Account"]}' \
    > "$FAKE_HOME/.claude.json"
  echo '{"claude.ai Gusto Payroll Demo Sandbox Account":{"timestamp":1}}' > "$FAKE_HOME/.claude/mcp-needs-auth-cache.json"
  local output
  output=$(_render "$state" "$(_make_input 42 0)" | _strip_ansi)
  local plug=$'\xee\xaa\x85' cloud=$'\xef\x92\xac'
  assert_contains "working servers kept" "$output" "$plug zeta  $cloud Asana"
  assert_not_contains "needs-auth connector dropped" "$output" "Gusto"
  assert_not_contains "dropped connector not counted" "$output" "Asana +"
  _teardown
}

# User overrides from `nerdflair mcp-alias` / `mcp-hide` rename or remove a
# server by its default display name; a hidden server is not counted.
test_renderer_mcp_user_overrides() {
  _setup
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped", "mcp_aliases": {"Calendar": "Cal", "Gusto": null, "zeta": "Zed"}}'
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Google Calendar","claude.ai Gusto","claude.ai Asana"]}' \
    > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  local plug=$'\xee\xaa\x85' cloud=$'\xef\x92\xac'
  assert_contains "aliases applied and sorted by alias" "$output" "$plug Zed  $cloud Asana, Cal"
  assert_not_contains "hidden server gone" "$output" "Gusto"
  assert_not_contains "hidden server not counted" "$output" "Cal +"
  _teardown
}

# Well-known servers declared in lowercase get their brand spelling, and
# Calendar shortens to Cal. Names a user cased themselves are left alone.
test_renderer_mcp_builtin_display_names() {
  _setup
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  jq -n '{mcpServers:{github:{}, "laravel-boost":{}, gitLab:{}, zeta:{}},
    claudeAiMcpEverConnected:["claude.ai Google Calendar","claude.ai Gmail"]}' > "$FAKE_HOME/.claude.json"
  local pd="$FAKE_HOME/.claude/plugins"
  mkdir -p "$pd/cache/m/sl/1"
  echo '{"mcpServers":{"slack":{"type":"http"}}}' > "$pd/cache/m/sl/1/.mcp.json"
  jq -n --arg a "$pd/cache/m/sl/1" '{version:2, plugins:{"sl@m":[{installPath:$a}]}}' > "$pd/installed_plugins.json"
  echo '{"enabledPlugins":{"sl@m":true}}' > "$FAKE_HOME/.claude/settings.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "brand casing for local servers" "$output" "GitHub, gitLab, Laravel Boost, zeta"
  assert_contains "brand casing for plugin servers" "$output" "Slack"
  assert_contains "Calendar shortened" "$output" " Cal"
  assert_not_contains "Calendar long form gone" "$output" "Calendar"
  assert_contains "Gmail keeps its name" "$output" "Cal, Gmail"
  assert_not_contains "Gmail not shortened" "$output" "Mail,"
  _teardown
}

test_renderer_mcp_builtin_display_names_security_tools() {
  _setup
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'
  jq -n '{mcpServers:{onelayer:{}, runlayer:{}}, claudeAiMcpEverConnected:["claude.ai claude_security"]}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "OneLayer and Runlayer spelled out" "$output" "OneLayer, Runlayer"
  assert_contains "claude_security shown as Security" "$output" $'\xef\x92\xac Security'
  _teardown
}

# An override can name a server by its configured or its displayed spelling,
# in any case, so `mcp-alias slack slack` restores the lowercase name.
test_renderer_mcp_override_matches_configured_name() {
  _setup
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped", "mcp_aliases": {"github": "gh", "CAL": "Calendar"}}'
  jq -n '{mcpServers:{github:{}}, claudeAiMcpEverConnected:["claude.ai Google Calendar"]}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "configured name matched" "$output" " gh "
  assert_contains "displayed name matched case-insensitively" "$output" "Calendar"
  _teardown
}

# hooks/register.tsx saves the tool names of the session's claude.ai connectors,
# one per line. Stands in for it; no names means no connector is live.
_live_connector_tools() {
  local dir="$FAKE_HOME/.claude/nerdflair/sessions"
  mkdir -p "$dir"
  printf '%s' "${@/%/$'\n'}" > "$dir/test-session-001.connectors"
}

# The speedometer was removed: a session-wide average of output tokens over
# API time barely moved and mostly reflected the mix of tool calls.
test_renderer_has_no_speedometer() {
  _setup
  local t="$TMPDIR_ROOT/session.jsonl" input output
  local state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default"}'
  echo '{"type":"assistant","message":{"id":"msg_a","usage":{"output_tokens":6000}}}' > "$t"
  input=$(jq --arg t "$t" '.transcript_path = $t' <<< "$(_make_input 42 5.00)")
  output=$(_render "$state" "$input" | _strip_ansi)
  assert_not_contains "no speedometer on row 3" "$output" $'\xf3\xb0\x93\x85'
  _teardown
}

_connector_state='{"mode": "full", "width": "200", "terminal_bell": "on", "chime_volume": "1", "chime_style": "random", "chime_events": "Stop", "color": "default", "mcp_list": "grouped"}'

# ~/.claude.json lists every connector ever connected; the saved tool names say
# which ones this session actually has, so removed connectors drop out.
test_renderer_connectors_follow_live_tools() {
  _setup
  jq -n '{claudeAiMcpEverConnected:["claude.ai Gmail","claude.ai Claude Docs","claude.ai Gusto DEMO"]}' > "$FAKE_HOME/.claude.json"
  _live_connector_tools mcp__claude_ai_Gmail__search_threads mcp__claude_ai_Claude_Docs__create
  local output
  output=$(_render "$_connector_state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "live connectors shown" "$output" "Docs, Gmail"
  assert_not_contains "connector that isn't live hidden" "$output" "Gusto"
  _live_connector_tools
  output=$(_render "$_connector_state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_not_contains "none live, none shown" "$output" "Gmail"
  _teardown
}

test_renderer_connector_with_only_auth_tools_needs_auth() {
  _setup
  jq -n '{claudeAiMcpEverConnected:["claude.ai Gmail","claude.ai Google Calendar"]}' > "$FAKE_HOME/.claude.json"
  _live_connector_tools mcp__claude_ai_Gmail__search_threads \
    mcp__claude_ai_Google_Calendar__authenticate mcp__claude_ai_Google_Calendar__complete_authentication
  local input raw
  input=$(_make_input 42 5.00)
  raw=$(_render "$_connector_state" "$input")
  assert_contains "needs-auth connector dimmed at the end of its group" "$raw" $'Gmail, \033[38;2;118;103;107mCal'
  _teardown
}

# The compact MCP list (the default) puts every server in one list behind the
# plug icon, live servers alphabetized (ignoring case), then needs-auth
# connectors dimmed at the end.
test_renderer_mcp_compact_list() {
  _setup
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Gmail","claude.ai Google Calendar"], claudeInChromeDefaultEnabled:true}' \
    > "$FAKE_HOME/.claude.json"
  _live_connector_tools mcp__claude_ai_Gmail__search_threads \
    mcp__claude_ai_Google_Calendar__authenticate mcp__claude_ai_Google_Calendar__complete_authentication
  local input raw state mcp_icon=$'\xef\x87\xa6'
  input=$(_make_input 42 5.00)
  state=$(jq -c 'del(.mcp_list)' <<< "$_connector_state")
  raw=$(_render "$state" "$input")
  assert_contains "one list behind the plug icon" "$(_strip_ansi <<< "$raw")" "$mcp_icon Chrome, Gmail, zeta, Cal"
  assert_contains "needs-auth dimmed at the end" "$raw" $'zeta, \033[38;2;118;103;107mCal'
  assert_not_contains "no per-source icons" "$(_strip_ansi <<< "$raw")" $'\xef\x92\xac'
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Gmail","claude.ai Linear","claude.ai Google Calendar"]}' \
    > "$FAKE_HOME/.claude.json"
  _live_connector_tools mcp__claude_ai_Gmail__search_threads \
    mcp__claude_ai_Google_Calendar__authenticate mcp__claude_ai_Linear__authenticate mcp__claude_ai_Linear__complete_authentication
  raw=$(_render "$state" "$input" | _strip_ansi)
  assert_contains "needs-auth alphabetized" "$raw" "zeta, Cal, Linear"
  jq -n '{mcpServers:{zeta:{}, "long-server-one":{}, "long-server-two":{}, "long-server-three":{}},
          claudeAiMcpEverConnected:["claude.ai Gmail","claude.ai Google Calendar"], claudeInChromeDefaultEnabled:true}' \
    > "$FAKE_HOME/.claude.json"
  state=$(jq -c '.mcp_list = "compact" | .width = "80"' <<< "$_connector_state")
  raw=$(_render "$state" "$input" | _strip_ansi)
  assert_not_contains "narrow: needs-auth dropped" "$raw" "Cal"
  assert_contains "narrow: hidden count" "$raw" "+"
  _teardown
}

test_renderer_connector_group_all_needs_auth_dimmed() {
  _setup
  jq -n '{mcpServers:{zeta:{}}, claudeAiMcpEverConnected:["claude.ai Google Calendar"]}' > "$FAKE_HOME/.claude.json"
  _live_connector_tools mcp__claude_ai_Google_Calendar__authenticate mcp__claude_ai_Google_Calendar__complete_authentication
  local input raw
  input=$(_make_input 42 5.00)
  raw=$(_render "$_connector_state" "$input")
  assert_contains "icon and name dimmed" "$raw" $'\033[38;2;118;103;107m\xef\x92\xac Cal'
  _teardown
}

# Before the first request, or on a Claude Code build without hooks modules, the
# ever-connected list is used.
test_renderer_connectors_without_saved_tools() {
  _setup
  jq -n '{claudeAiMcpEverConnected:["claude.ai Gmail","claude.ai Gusto DEMO"]}' > "$FAKE_HOME/.claude.json"
  local output
  output=$(_render "$_connector_state" "$(_make_input 42 5.00)" | _strip_ansi)
  assert_contains "falls back to ever-connected" "$output" "Gmail, Gusto DEMO"
  _teardown
}

# The transcript holds the conversation, so nothing may open it.
test_renderer_never_reads_the_transcript() {
  _setup
  local input output t="$TMPDIR_ROOT/session.jsonl"
  jq -n '{claudeAiMcpEverConnected:["claude.ai Gmail"]}' > "$FAKE_HOME/.claude.json"
  echo '{"type":"assistant","message":{"usage":{"input_tokens":100000}}}' > "$t"
  echo '{"type":"attachment","attachment":{"type":"deferred_tools_delta","addedNames":["mcp__claude_ai_Other__x"],"removedNames":[]}}' >> "$t"
  input=$(jq --arg t "$t" '.transcript_path = $t | del(.context_window.used_percentage)' <<< "$(_make_input 42 5.00)")
  output=$(_render "$_connector_state" "$input" | _strip_ansi)
  assert_contains "connectors don't come from it" "$output" "Gmail"
  assert_not_contains "context use doesn't come from it" "$output" "100k"
  assert_equals "no script names it" "$(grep -l transcript "$PLUGIN_ROOT"/scripts/*.sh "$PLUGIN_ROOT"/hooks/*.sh "$PLUGIN_ROOT"/hooks/*.ts*)" ""
  _teardown
}

# `check` tells the install skill what is missing. It has to work without jq and
# change nothing.
test_config_check_reports_requirements() {
  _setup
  rm -rf "$FAKE_HOME/.claude/nerdflair"
  local bin="$TMPDIR_ROOT/checkbin" out
  mkdir -p "$bin"
  printf '#!/bin/bash\nexit 0\n' > "$bin/find"; chmod +x "$bin/find"
  out=$(PATH="$bin:$PATH" _configure check)
  assert_contains "jq found" "$out" "jq: found"
  assert_contains "font missing" "$out" "Nerd Font: missing"
  assert_contains "no statusLine" "$out" "statusLine: none"
  assert_equals "check writes nothing" "$([[ -e "$FAKE_HOME/.claude/nerdflair" ]] && echo yes || echo no)" "no"
  mkdir -p "$FAKE_HOME/.local/share/fonts/x"
  touch "$FAKE_HOME/.local/share/fonts/x/FooNerdFont.ttf"
  echo '{"statusLine":{"type":"command","command":"bash ~/mine.sh"}}' > "$FAKE_HOME/.claude/settings.json"
  out=$(_configure check)
  assert_contains "font found" "$out" "Nerd Font: found"
  assert_contains "another tool's statusLine named" "$out" "statusLine: other (bash ~/mine.sh)"
  echo '{"statusLine":{"type":"command","command":"\"/h/.claude/nerdflair/statusline.sh\""}}' > "$FAKE_HOME/.claude/settings.json"
  assert_contains "own statusLine recognized" "$(_configure check)" "statusLine: nerdflair"
  _teardown
}

test_config_check_works_without_jq() {
  _setup
  local bin="$TMPDIR_ROOT/nojq" t out rc=0
  mkdir -p "$bin"
  for t in dirname find head mkdir cat; do ln -s "$(command -v "$t")" "$bin/$t"; done
  out=$(PATH="$bin" HOME="$FAKE_HOME" /bin/bash "$CONFIGURATOR" check 2>&1) || rc=$?
  assert_equals "exits cleanly" "$rc" "0"
  assert_contains "jq missing" "$out" "jq: missing"
  _teardown
}

# The skill pre-approves nerdflair's own script and nothing else.
test_skill_allows_only_its_own_script() {
  local tools
  tools=$(sed -n '/^allowed-tools:/,/^[a-z-]*: /p' "$PLUGIN_ROOT/skills/nerdflair/SKILL.md" | grep '^  - ')
  assert_equals "only nerdflair.sh is pre-approved" "$(grep -v 'Bash(bash .*/scripts/nerdflair\.sh"\{0,1\} \*)' <<< "$tools")" ""
  assert_contains "nerdflair.sh is pre-approved" "$tools" 'CLAUDE_PLUGIN_ROOT}/scripts/nerdflair.sh'
}

test_renderer_no_state_file_uses_defaults() {
  _setup
  rm -f "$FAKE_HOME/.claude/nerdflair/state.json"
  local output
  output=$(printf '%s' "$(_make_input)" | HOME="$FAKE_HOME" bash "$RENDERER")
  local stripped
  stripped=$(echo "$output" | _strip_ansi)
  assert_contains "defaults: folder" "$stripped" "my-project"
  assert_contains "defaults: percentage" "$stripped" "42%"
  _teardown
}

test_renderer_width_respected() {
  _setup
  local state_narrow='{"mode": "full", "width": "50", "flair": false, "terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "", "color": "default"}'
  local state_wide='{"mode": "full", "width": "120", "flair": false, "terminal_bell": "off", "chime_volume": "0", "chime_style": "random", "chime_events": "", "color": "default"}'
  local out_narrow out_wide len_narrow len_wide
  out_narrow=$(_render "$state_narrow" "$(_make_input 50 0)" | _strip_ansi | head -1)
  out_wide=$(_render "$state_wide" "$(_make_input 50 0)" | _strip_ansi | head -1)
  len_narrow=${#out_narrow}
  len_wide=${#out_wide}
  if (( len_wide > len_narrow )); then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: wide ($len_wide) should be wider than narrow ($len_narrow)")
  fi
  _teardown
}

test_config_install_on_fresh_home_writes_defaults() {
  _setup
  _configure install >/dev/null
  assert_equals "install default mode" "$(_state_field "mode")" "full"
  assert_equals "install default chime events" "$(_state_field "chime_events")" "Notification,PermissionRequest,PreCompact,SessionEnd,SessionStart,Stop"
  assert_equals "install default chime volume is 60%" "$(_state_field "chime_volume")" "0.6"
  assert_not_contains "dead flair field no longer written" "$(cat "$FAKE_HOME/.claude/nerdflair/state.json")" "flair"
  _teardown
}

test_config_install_quotes_statusline_path() {
  _setup
  _configure install >/dev/null
  local cmd
  cmd=$(jq -r '.statusLine.command' "$FAKE_HOME/.claude/settings.json")
  assert_contains "statusline path is quoted" "$cmd" 'bash "'
  assert_contains "statusline path ends quoted" "$cmd" 'statusline.sh"'
  _teardown
}

# statusLine runs a launcher at a fixed path in ~/.claude/nerdflair, which
# finds the current plugin version on every refresh, so a plugin update takes
# effect without re-running install.

# A stand-in plugin whose renderer prints its label and the stdin it got.
_fake_plugin() {
  mkdir -p "$1/scripts"
  printf '#!/bin/bash\nprintf "%%s:%%s" "%s" "$(cat)"\n' "$2" > "$1/scripts/statusline.sh"
}

_launch() {
  printf 'in' | HOME="$FAKE_HOME" bash "$LAUNCHER"
}

test_config_install_points_statusline_at_launcher() {
  _setup
  _configure install >/dev/null
  local launcher="$FAKE_HOME/.claude/nerdflair/statusline.sh"
  assert_equals "statusLine runs the launcher" "$(jq -r '.statusLine.command' "$FAKE_HOME/.claude/settings.json")" "bash \"$launcher\""
  assert_equals "launcher installed" "$(cmp -s "$LAUNCHER" "$launcher" && echo same)" "same"
  assert_equals "plugin root recorded" "$(cat "$FAKE_HOME/.claude/nerdflair/plugin_root")" "$PLUGIN_ROOT"
  _teardown
}

test_launcher_follows_plugin_updates() {
  _setup
  local cache="$FAKE_HOME/.claude/plugins/cache/mkt/nerdflair"
  _fake_plugin "$cache/1.0.0" v1
  _fake_plugin "$cache/2.0.0" v2
  echo "$cache/1.0.0" > "$FAKE_HOME/.claude/nerdflair/plugin_root"
  jq -n --arg p "$cache/2.0.0" '{version: 2, plugins: {"other@mkt": [{installPath: "/nowhere"}], "nerdflair@mkt": [{installPath: $p}]}}' \
    > "$FAKE_HOME/.claude/plugins/installed_plugins.json"
  assert_equals "runs the installed version, with stdin" "$(_launch)" "v2:in"
  _teardown
}

test_launcher_keeps_dev_checkout() {
  _setup
  local cache="$FAKE_HOME/.claude/plugins/cache/mkt/nerdflair"
  _fake_plugin "$cache/2.0.0" v2
  _fake_plugin "$TMPDIR_ROOT/checkout" dev
  echo "$TMPDIR_ROOT/checkout" > "$FAKE_HOME/.claude/nerdflair/plugin_root"
  jq -n --arg p "$cache/2.0.0" '{version: 2, plugins: {"nerdflair@mkt": [{installPath: $p}]}}' \
    > "$FAKE_HOME/.claude/plugins/installed_plugins.json"
  assert_equals "installed from a checkout: stays on it" "$(_launch)" "dev:in"
  _teardown
}

test_launcher_falls_back_to_recorded_root() {
  _setup
  local cache="$FAKE_HOME/.claude/plugins/cache/mkt/nerdflair"
  _fake_plugin "$cache/1.0.0" v1
  echo "$cache/1.0.0" > "$FAKE_HOME/.claude/nerdflair/plugin_root"
  assert_equals "no plugin list: recorded root" "$(_launch)" "v1:in"
  jq -n '{version: 2, plugins: {"nerdflair@mkt": [{installPath: "/gone/2.0.0"}]}}' \
    > "$FAKE_HOME/.claude/plugins/installed_plugins.json"
  assert_equals "listed path missing: recorded root" "$(_launch)" "v1:in"
  _teardown
}

test_launcher_without_plugin_says_how_to_fix() {
  _setup
  local out rc=0
  out=$(_launch) || rc=$?
  assert_exit_code "exits cleanly" "0" "$rc"
  assert_contains "says to reinstall" "$out" "/nerdflair install"
  _teardown
}

# Ownership of spinnerVerbs is recorded in state, not inferred from one verb
# the user is allowed to edit out of spinners.txt.
test_config_spinner_verbs_ownership_survives_verb_edits() {
  _setup
  echo '{}' > "$FAKE_HOME/.claude/settings.json"
  _configure spinner-verbs enable >/dev/null
  assert_equals "state marks verbs as ours" "$(_state_field spinner_verbs)" "on"
  jq '.spinnerVerbs.verbs |= map(select(contains("estus") | not))' "$FAKE_HOME/.claude/settings.json" > "$TMPDIR_ROOT/s.json" && mv "$TMPDIR_ROOT/s.json" "$FAKE_HOME/.claude/settings.json"
  _configure spinner-verbs enable >/dev/null
  local backups
  backups=$(ls "$FAKE_HOME/.claude/nerdflair/" | grep -c backup || true)
  assert_equals "re-enable does not back up our own verbs" "$backups" "0"
  _configure spinner-verbs disable >/dev/null
  assert_equals "disable removes our verbs" "$(jq 'has("spinnerVerbs")' "$FAKE_HOME/.claude/settings.json")" "false"
  assert_equals "state marks verbs off" "$(_state_field spinner_verbs)" "off"
  _teardown
}

test_config_spinner_verbs_disable_keeps_user_verbs() {
  _setup
  echo '{"spinnerVerbs":{"mode":"replace","verbs":["Mine"]}}' > "$FAKE_HOME/.claude/settings.json"
  _configure layout full >/dev/null
  _configure spinner-verbs disable >/dev/null
  assert_equals "user verbs untouched by disable" "$(jq -r '.spinnerVerbs.verbs[0]' "$FAKE_HOME/.claude/settings.json")" "Mine"
  _teardown
}

test_config_failed_settings_write_leaves_no_temp_file() {
  _setup
  echo '{ not json' > "$FAKE_HOME/.claude/settings.json"
  local rc=0
  _configure spinner-verbs enable >/dev/null 2>&1 || rc=$?
  assert_exit_code "enable fails on corrupt settings" "1" "$rc"
  assert_equals "settings.json left as it was" "$(cat "$FAKE_HOME/.claude/settings.json")" "{ not json"
  assert_equals "no temp files left behind" "$(ls "$FAKE_HOME/.claude/" | grep -c '\.tmp\.' || true)" "0"
  _teardown
}

test_config_layout_cycle() {
  _setup
  _configure layout full >/dev/null
  _configure layout >/dev/null
  assert_equals "full -> compact" "$(_state_field "mode")" "compact"
  _configure layout >/dev/null
  assert_equals "compact -> minimal" "$(_state_field "mode")" "minimal"
  _configure layout >/dev/null
  assert_equals "minimal -> full" "$(_state_field "mode")" "full"
  _teardown
}

test_config_layout_direct_set() {
  _setup
  _configure layout compact >/dev/null
  assert_equals "set compact" "$(_state_field "mode")" "compact"
  _configure layout minimal >/dev/null
  assert_equals "set minimal" "$(_state_field "mode")" "minimal"
  _teardown
}

# MCP overrides are keyed by the name the status line shows by default.
_mcp_override() {
  jq -c --arg k "$1" '.mcp_aliases | if has($k) then .[$k] else "<unset>" end' "$FAKE_HOME/.claude/nerdflair/state.json"
}

test_config_mcp_alias_hide_show() {
  _setup
  _configure layout full >/dev/null
  _configure mcp-alias Calendar Cal >/dev/null
  assert_equals "alias stored" "$(_mcp_override Calendar)" '"Cal"'
  _configure mcp-hide "Gusto DEMO" >/dev/null
  assert_equals "hide stored as null" "$(_mcp_override "Gusto DEMO")" "null"
  _configure mcp-show Calendar >/dev/null
  assert_equals "show removes the override" "$(_mcp_override Calendar)" '"<unset>"'
  _teardown
}

test_config_mcp_overrides_survive_other_settings() {
  _setup
  _configure layout full >/dev/null
  _configure mcp-hide Gusto >/dev/null
  _configure layout compact >/dev/null
  assert_equals "override kept after a full state write" "$(_mcp_override Gusto)" "null"
  _teardown
}

test_config_mcp_alias_requires_name_and_display() {
  _setup
  _configure layout full >/dev/null
  local rc=0
  _configure mcp-alias Calendar >/dev/null 2>&1 || rc=$?
  assert_exit_code "alias without display name exits nonzero" "1" "$rc"
  rc=0
  _configure mcp-hide >/dev/null 2>&1 || rc=$?
  assert_exit_code "hide without a name exits nonzero" "1" "$rc"
  _teardown
}

test_config_mcp_alias_lists_overrides() {
  _setup
  _configure layout full >/dev/null
  _configure mcp-alias Calendar Cal >/dev/null
  _configure mcp-hide Gusto >/dev/null
  local output
  output=$(_configure mcp-alias 2>&1 | _strip_ansi)
  assert_contains "alias listed" "$output" "Calendar: Cal"
  assert_contains "hidden server listed" "$output" "Gusto: hidden"
  _teardown
}

test_config_invalid_layout_fails() {
  _setup
  _configure layout full >/dev/null
  local rc=0
  _configure layout bogus >/dev/null 2>&1 || rc=$?
  assert_exit_code "invalid layout exits nonzero" "1" "$rc"
  _teardown
}

test_config_width_set() {
  _setup
  _configure layout full >/dev/null
  _configure width 60 >/dev/null
  assert_equals "width 60" "$(_state_field "width")" "60"
  _configure width auto >/dev/null
  assert_equals "width auto" "$(_state_field "width")" "auto"
  _teardown
}

test_config_width_validation() {
  _setup
  _configure layout full >/dev/null
  local rc=0
  _configure width 999 >/dev/null 2>&1 || rc=$?
  assert_exit_code "width > 150 rejected" "1" "$rc"
  rc=0
  _configure width 10 >/dev/null 2>&1 || rc=$?
  assert_exit_code "width < 50 rejected" "1" "$rc"
  _teardown
}

test_config_terminal_bell_toggle() {
  _setup
  _configure layout full >/dev/null
  assert_equals "bell default on" "$(_state_field "terminal_bell")" "on"
  _configure terminal-bell >/dev/null
  assert_equals "bell toggled off" "$(_state_field "terminal_bell")" "off"
  _configure terminal-bell >/dev/null
  assert_equals "bell toggled on" "$(_state_field "terminal_bell")" "on"
  _teardown
}

test_config_mcp_list() {
  _setup
  _configure layout full >/dev/null
  assert_equals "compact by default" "$(_state_field mcp_list)" "compact"
  _configure mcp-list >/dev/null
  assert_equals "toggle to grouped" "$(_state_field mcp_list)" "grouped"
  _configure layout compact >/dev/null
  assert_equals "kept through other settings" "$(_state_field mcp_list)" "grouped"
  _configure mcp-list >/dev/null
  assert_equals "toggle back to compact" "$(_state_field mcp_list)" "compact"
  _configure mcp-list grouped >/dev/null
  assert_equals "set directly" "$(_state_field mcp_list)" "grouped"
  local rc=0
  _configure mcp-list sideways >/dev/null 2>&1 || rc=$?
  assert_exit_code "unknown value exits nonzero" "1" "$rc"
  assert_contains "info shows it" "$(_configure info 2>&1)" "mcp-list: grouped"
  _teardown
}

test_config_invalid_color_fails() {
  _setup
  _configure layout full >/dev/null
  local rc=0
  _configure color-palette neon >/dev/null 2>&1 || rc=$?
  assert_exit_code "invalid color exits nonzero" "1" "$rc"
  _teardown
}

test_config_chime_volume() {
  _setup
  _configure layout full >/dev/null
  _configure chime-volume 50 >/dev/null
  assert_equals "volume 50%" "$(_state_field "chime_volume")" "0.50"
  _configure chime-volume 0 >/dev/null
  assert_equals "volume muted" "$(_state_field "chime_volume")" "0.00"
  _teardown
}

test_config_chime_volume_validation() {
  _setup
  _configure layout full >/dev/null
  local rc=0
  _configure chime-volume 200 >/dev/null 2>&1 || rc=$?
  assert_exit_code "volume > 100 rejected" "1" "$rc"
  _teardown
}

test_config_chime_events_toggle() {
  _setup
  _configure layout full >/dev/null
  local events
  events=$(_state_field "chime_events")
  assert_contains "default has Stop" "$events" "Stop"
  assert_contains "default has SessionEnd" "$events" "SessionEnd"
  _configure chime-events Stop >/dev/null
  events=$(_state_field "chime_events")
  if echo ",$events," | grep -q ",Stop,"; then
    (( _fail++ ))
    _errors+=("FAIL: Stop still present as standalone event: $events")
  else
    (( _pass++ ))
  fi
  _configure chime-events Stop >/dev/null
  events=$(_state_field "chime_events")
  assert_contains "Stop re-added" "$events" "Stop"
  _teardown
}

test_config_chime_events_toggle_does_not_corrupt_substring_events() {
  _setup
  _configure layout full >/dev/null
  # Enable UserPromptSubmit (not in default) to test substring safety
  _configure chime-events UserPromptSubmit >/dev/null
  local events
  events=$(_state_field "chime_events")
  assert_contains "has UserPromptSubmit" "$events" "UserPromptSubmit"
  assert_contains "has Stop" "$events" "Stop"
  _configure chime-events Stop >/dev/null
  events=$(_state_field "chime_events")
  # Use comma-sandwich to verify bare "Stop" is gone (can't use plain assert_not_contains
  # because "UserPromptSubmit" contains the substring "Stop")
  if echo ",$events," | grep -q ",Stop,"; then
    (( _fail++ ))
    _errors+=("FAIL: Stop still present as standalone event: $events")
  else
    (( _pass++ ))
  fi
  assert_contains "UserPromptSubmit intact" "$events" "UserPromptSubmit"
  _teardown
}

test_config_invalid_chime_event_fails() {
  _setup
  _configure layout full >/dev/null
  local rc=0
  _configure chime-events BogusEvent >/dev/null 2>&1 || rc=$?
  assert_exit_code "invalid event exits nonzero" "1" "$rc"
  _teardown
}

test_config_info_mode() {
  _setup
  _configure layout full >/dev/null
  local output
  output=$(_configure info 2>&1 | _strip_ansi)
  assert_contains "info shows mode" "$output" "full"
  assert_contains "info shows width" "$output" "width"
  _teardown
}

test_config_no_args_cycles_layout() {
  _setup
  _configure layout full >/dev/null
  _configure >/dev/null
  assert_equals "no args cycles to compact" "$(_state_field "mode")" "compact"
  _teardown
}

test_config_invalid_command_fails() {
  _setup
  local rc=0
  _configure nonsense >/dev/null 2>&1 || rc=$?
  assert_exit_code "unknown command exits nonzero" "1" "$rc"
  _teardown
}

# ${var,,} is bash 4 only; the plugin must run on macOS /bin/bash 3.2.
test_config_chime_style_matches_case_insensitively() {
  _setup
  _configure layout full >/dev/null
  local err_file="$TMPDIR_ROOT/err"
  HOME="$FAKE_HOME" /bin/bash "$CONFIGURATOR" chime-style balladpiano >/dev/null 2>"$err_file" || true
  assert_equals "chime-style has no stderr on bash 3.2" "" "$(cat "$err_file")"
  assert_equals "chime-style resolves canonical name" "$(_state_field "chime_style")" "BalladPiano"
  _teardown
}

test_config_layout_rejects_regex_like_argument() {
  _setup
  _configure layout full >/dev/null
  local rc=0
  _configure layout f.ll >/dev/null 2>&1 || rc=$?
  assert_exit_code "regex-like layout rejected" "1" "$rc"
  assert_equals "layout unchanged after bad arg" "$(_state_field "mode")" "full"
  _teardown
}

test_config_corrupt_state_warns_instead_of_dying_silently() {
  _setup
  echo '{"mode": "full", "wid' > "$FAKE_HOME/.claude/nerdflair/state.json"
  local rc=0 err_file="$TMPDIR_ROOT/err"
  _configure info >/dev/null 2>"$err_file" || rc=$?
  assert_exit_code "info survives corrupt state" "0" "$rc"
  assert_contains "warns about invalid JSON" "$(cat "$err_file")" "not valid JSON"
  _teardown
}

# The state reader joins 14 fields; an empty one (here chime_sound) must not
# shift every later field into the wrong variable.
test_config_reads_state_correctly_with_empty_fields() {
  _setup
  echo '{"mode": "compact", "chime_style": "BalladPiano", "chime_volume": "0.25"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  local output
  output=$(_configure info 2>/dev/null | _strip_ansi)
  assert_contains "mode read" "$output" "compact"
  assert_contains "chime style read from correct field" "$output" "25% (BalladPiano)"
  _teardown
}

test_config_volume_leading_zero_is_decimal() {
  _setup
  _configure layout full >/dev/null
  local err_file="$TMPDIR_ROOT/err"
  _configure chime-volume 08 >/dev/null 2>"$err_file" || true
  assert_equals "no octal error" "" "$(cat "$err_file")"
  assert_equals "08 means 8 percent" "$(_state_field "chime_volume")" "0.08"
  _teardown
}

test_config_volume_uses_dot_decimal_in_any_locale() {
  _setup
  _configure layout full >/dev/null
  LC_ALL=de_DE.UTF-8 _configure chime-volume 50 >/dev/null 2>&1 || true
  assert_equals "volume written with a dot" "$(_state_field "chime_volume")" "0.50"
  _teardown
}

# Uninstall removes only what nerdflair added: its statusLine and spinner
# verbs, and its data folder. Other settings stay.
test_config_uninstall_removes_nerdflair() {
  _setup
  _configure install >/dev/null
  _configure spinner-verbs enable >/dev/null
  jq '.theme = "dark"' "$FAKE_HOME/.claude/settings.json" > "$TMPDIR_ROOT/s.json" && mv "$TMPDIR_ROOT/s.json" "$FAKE_HOME/.claude/settings.json"
  _configure uninstall >/dev/null
  local settings="$FAKE_HOME/.claude/settings.json"
  assert_equals "statusLine removed" "$(jq -r 'has("statusLine")' "$settings")" "false"
  assert_equals "spinner verbs removed" "$(jq -r 'has("spinnerVerbs")' "$settings")" "false"
  assert_equals "other settings kept" "$(jq -r '.theme' "$settings")" "dark"
  assert_equals "data folder removed" "$([[ -d "$FAKE_HOME/.claude/nerdflair" ]] && echo present || echo gone)" "gone"
  _teardown
}

# A statusLine some other tool set is not nerdflair's to remove.
test_config_uninstall_keeps_foreign_statusline() {
  _setup
  jq -n '{statusLine: {type: "command", command: "bash ~/bin/my-statusline.sh"}}' > "$FAKE_HOME/.claude/settings.json"
  _configure uninstall >/dev/null
  assert_equals "foreign statusLine kept" "$(jq -r '.statusLine.command' "$FAKE_HOME/.claude/settings.json")" "bash ~/bin/my-statusline.sh"
  _teardown
}

test_config_chime_session_sets_style() {
  _setup
  echo '{"mode": "full", "chime_volume": "0", "chime_style": "random", "last_session": "sess-1"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  local session="$FAKE_HOME/.claude/nerdflair/sessions/sess-1" first
  _configure chime-session vibraphone >/dev/null
  assert_equals "set by name" "$(jq -r '.chime' "$session")" "Vibraphone"
  first=$(find "$PLUGIN_ROOT/assets/audio" -mindepth 1 -maxdepth 1 -type d | sort | head -1)
  _configure chime-session 1 >/dev/null
  assert_equals "set by number" "$(jq -r '.chime' "$session")" "$(basename "$first")"
  assert_equals "global style unchanged" "$(_state_field chime_style)" "random"
  assert_contains "lists styles" "$(_configure chime-session 2>&1 | _strip_ansi)" "Vibraphone"
  _configure chime-session 999 >/dev/null
  assert_equals "bad number rejected" "$?" "1"
  _teardown
}

test_config_layout_descriptions() {
  _setup
  assert_contains "full" "$(_configure layout full 2>&1 | _strip_ansi)" "MCP servers, time and cost"
  assert_contains "minimal" "$(_configure layout minimal 2>&1 | _strip_ansi)" "context pill"
  _teardown
}

test_bell_exits_early_when_all_disabled() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "off", "chime_sound": "Glass", "chime_volume": "0", "chime_style": "random", "chime_events": "Stop", "color": "default"}
EOF
  local rc=0
  echo '{}' | HOME="$FAKE_HOME" bash "$BELL" Stop || rc=$?
  assert_exit_code "bell exits 0 when all disabled" "0" "$rc"
  _teardown
}

test_bell_reads_state_correctly() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "off", "chime_sound": "Glass", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "Stop", "color": "default"}
EOF
  local output rc=0
  output=$(echo '{}' | HOME="$FAKE_HOME" bash "$BELL" Stop 2>&1) || rc=$?
  assert_exit_code "bell runs without error" "0" "$rc"
  assert_equals "bell silent when disabled" "$output" ""
  _teardown
}

test_bell_picks_random_style_on_session_start() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "off", "chime_sound": "Glass", "chime_volume": "0", "chime_style": "random", "chime_events": "SessionStart", "color": "default"}
EOF
  echo '{"session_id":"test-new-session"}' | HOME="$FAKE_HOME" bash "$BELL" SessionStart >/dev/null 2>&1 || true
  local resolved=""
  local _session_file="$FAKE_HOME/.claude/nerdflair/sessions/test-new-session"
  if [[ -f "$_session_file" ]]; then
    resolved=$(grep -o '"chime"[[:space:]]*:[[:space:]]*"[^"]*"' "$_session_file" | head -1 | sed 's/.*"\([^"]*\)"/\1/')
  fi
  if [[ -n "$resolved" && "$resolved" != "random" ]]; then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: per-session chime style should be a real style, got '$resolved'")
  fi
  _teardown
}

# session_id comes from stdin JSON and is used as a filename; reject traversal.
test_bell_rejects_traversal_in_session_id() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF2'
{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "off", "chime_sound": "Glass", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "SessionStart", "color": "default"}
EOF2
  echo '{"session_id":"../../../pwned"}' | HOME="$FAKE_HOME" bash "$BELL" SessionStart >/dev/null 2>&1 || true
  local escaped="no"
  [[ -e "$FAKE_HOME/pwned" ]] && escaped="yes"
  assert_equals "no file written outside sessions dir" "$escaped" "no"
  _teardown
}

test_bell_ignores_missing_or_unknown_event() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF2'
{"mode": "full", "width": "auto", "terminal_bell": "off", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "SessionStart", "color": "default"}
EOF2
  local rc=0
  echo '{"session_id":"s1"}' | HOME="$FAKE_HOME" bash "$BELL" >/dev/null 2>&1 || rc=$?
  assert_exit_code "no event exits 0" "0" "$rc"
  echo '{"session_id":"s1"}' | HOME="$FAKE_HOME" bash "$BELL" Bogus >/dev/null 2>&1 || rc=$?
  assert_exit_code "unknown event exits 0" "0" "$rc"
  local created="no"; [[ -e "$FAKE_HOME/.claude/nerdflair/sessions/s1" ]] && created="yes"
  assert_equals "no side effects without a valid event" "$created" "no"
  _teardown
}

# The 7-day prune keys on mtime; a live session must refresh its file.
test_bell_touches_session_file_on_events() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF2'
{"mode": "full", "width": "auto", "terminal_bell": "off", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "Stop", "color": "default"}
EOF2
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  echo '{"chime":"BalladPiano"}' > "$FAKE_HOME/.claude/nerdflair/sessions/s2"
  touch -t 202001010000 "$FAKE_HOME/.claude/nerdflair/sessions/s2"
  echo '{"session_id":"s2"}' | HOME="$FAKE_HOME" bash "$BELL" Stop >/dev/null 2>&1 || true
  local stale="yes"
  [[ -n "$(find "$FAKE_HOME/.claude/nerdflair/sessions" -name s2 -newer "$FAKE_HOME/.claude/nerdflair/state.json" 2>/dev/null)" || -n "$(find "$FAKE_HOME/.claude/nerdflair/sessions" -name s2 -mtime -1)" ]] && stale="no"
  assert_equals "session file mtime refreshed" "$stale" "no"
  _teardown
}

test_bell_suppresses_resume() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "on", "chime_sound": "Glass", "chime_volume": "1", "chime_style": "random", "chime_events": "SessionStart", "color": "default"}
EOF
  local rc=0
  echo '{"session_id":"old-session","source":"resume"}' | HOME="$FAKE_HOME" bash "$BELL" SessionStart >/dev/null 2>&1 || rc=$?
  local _session_file="$FAKE_HOME/.claude/nerdflair/sessions/old-session"
  if [[ ! -f "$_session_file" ]]; then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: resume should not create per-session style file, but it exists")
  fi
  _teardown
}

test_bell_suppresses_post_compaction_restart() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF2'
{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "off", "chime_sound": "Glass", "chime_volume": "0", "chime_style": "random", "chime_events": "SessionStart", "color": "default"}
EOF2
  echo '{"session_id":"compacted-session","source":"compact"}' | HOME="$FAKE_HOME" bash "$BELL" SessionStart >/dev/null 2>&1 || true
  local created="no"
  [[ -f "$FAKE_HOME/.claude/nerdflair/sessions/compacted-session" ]] && created="yes"
  assert_equals "compact restart does not start a new chime session" "$created" "no"
  _teardown
}

test_bell_cleans_up_session_file_on_session_end() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "flair": true, "terminal_bell": "off", "chime_sound": "Glass", "chime_volume": "0", "chime_style": "random", "chime_events": "SessionStart,SessionEnd", "color": "default"}
EOF
  echo '{"session_id":"cleanup-session"}' | HOME="$FAKE_HOME" bash "$BELL" SessionStart >/dev/null 2>&1 || true
  local _session_file="$FAKE_HOME/.claude/nerdflair/sessions/cleanup-session"
  if [[ ! -f "$_session_file" ]]; then
    (( _fail++ ))
    _errors+=("FAIL: session file should exist after SessionStart")
    _teardown
    return
  fi
  echo '{"session_id":"cleanup-session"}' | HOME="$FAKE_HOME" bash "$BELL" SessionEnd >/dev/null 2>&1 || true
  if [[ ! -f "$_session_file" ]]; then
    (( _pass++ ))
  else
    (( _fail++ ))
    _errors+=("FAIL: session file should be removed after SessionEnd")
  fi
  _teardown
}

# The afplay stub logs each sound played to PLAY_LOG. Playback runs in the
# background, so _wait_for_plays polls until the log holds the expected count.
_capture_plays() {
  PLAY_LOG="$TMPDIR_ROOT/plays.log"
  : > "$PLAY_LOG"
  export NF_TEST_PLAY_LOG="$PLAY_LOG"
}

_wait_for_plays() {
  local want="$1" i=0
  while (( i < 40 )); do
    (( $(wc -l < "$PLAY_LOG") >= want )) && break
    sleep 0.05
    i=$((i + 1))
  done
  wc -l < "$PLAY_LOG" | tr -d ' '
}

_bell() {
  local event="$1" session="$2"
  printf '{"session_id":"%s"}' "$session" | HOME="$FAKE_HOME" bash "$BELL" "$event" >/dev/null
}

_long_turn_state() {
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<EOF
{"mode": "full", "width": "auto", "terminal_bell": "off", "chime_volume": "0.5", "chime_style": "BalladPiano", "chime_events": "Stop", "chime_long_turn": "$1", "color": "default"}
EOF
}

# Writes the session file as if the turn was submitted <ago> seconds earlier.
_turn_started_ago() {
  local session="$1" ago="$2"
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  jq -n --argjson t "$(( $(date +%s) - ago ))" '{chime:"BalladPiano", turn_start:$t}' \
    > "$FAKE_HOME/.claude/nerdflair/sessions/$session"
}

test_bell_records_turn_start_on_prompt_submit() {
  _setup
  _long_turn_state 30
  local before after recorded
  before=$(date +%s)
  _bell UserPromptSubmit lt1
  after=$(date +%s)
  recorded=$(jq -r '.turn_start // empty' "$FAKE_HOME/.claude/nerdflair/sessions/lt1" 2>/dev/null || true)
  local in_range="no"
  [[ -n "$recorded" ]] && (( recorded >= before && recorded <= after )) && in_range="yes"
  assert_equals "turn start recorded at submit time" "$in_range" "yes"
  _teardown
}

test_bell_records_turn_start_even_when_muted() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "terminal_bell": "off", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "Stop", "chime_long_turn": "30", "color": "default"}
EOF
  _bell UserPromptSubmit lt2
  local recorded="no"
  [[ -n "$(jq -r '.turn_start // empty' "$FAKE_HOME/.claude/nerdflair/sessions/lt2" 2>/dev/null || true)" ]] && recorded="yes"
  assert_equals "turn start recorded with chimes muted" "$recorded" "yes"
  _teardown
}

test_bell_keeps_chime_style_when_recording_turn_start() {
  _setup
  _long_turn_state 30
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  echo '{"chime":"Vibraphone"}' > "$FAKE_HOME/.claude/nerdflair/sessions/lt3"
  _bell UserPromptSubmit lt3
  assert_equals "session chime kept" "$(jq -r '.chime' "$FAKE_HOME/.claude/nerdflair/sessions/lt3")" "Vibraphone"
  _teardown
}

test_bell_skips_stop_chime_for_short_turn() {
  _setup
  _capture_plays
  _long_turn_state 30
  _turn_started_ago short 5
  _bell Stop short
  # A long turn afterwards proves playback works; only its chime may be logged.
  _turn_started_ago long 45
  _bell Stop long
  assert_equals "only the long turn chimed" "$(_wait_for_plays 1)" "1"
  _teardown
}

test_bell_skips_short_turn_by_default() {
  _setup
  _capture_plays
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "terminal_bell": "off", "chime_volume": "0.5", "chime_style": "BalladPiano", "chime_events": "Stop", "color": "default"}
EOF
  _turn_started_ago short 10
  _bell Stop short
  _turn_started_ago long 45
  _bell Stop long
  assert_equals "a 10s turn is quiet with no setting saved" "$(_wait_for_plays 1)" "1"
  _teardown
}

test_bell_plays_stop_chime_for_long_turn() {
  _setup
  _capture_plays
  _long_turn_state 30
  _turn_started_ago lt4 45
  _bell Stop lt4
  assert_equals "long turn chimed" "$(_wait_for_plays 1)" "1"
  assert_contains "plays the style's Stop chime" "$(cat "$PLAY_LOG")" "BalladPiano-Stop.mp3"
  _teardown
}

test_bell_plays_stop_chime_every_turn_when_threshold_is_zero() {
  _setup
  _capture_plays
  _long_turn_state 0
  _turn_started_ago lt5 1
  _bell Stop lt5
  assert_equals "short turn chimes with no threshold" "$(_wait_for_plays 1)" "1"
  _teardown
}

test_bell_plays_stop_chime_when_turn_start_unknown() {
  _setup
  _capture_plays
  _long_turn_state 30
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  echo '{"chime":"BalladPiano"}' > "$FAKE_HOME/.claude/nerdflair/sessions/lt6"
  _bell Stop lt6
  assert_equals "chimes when the turn start was never recorded" "$(_wait_for_plays 1)" "1"
  _teardown
}

test_config_chime_long_turn() {
  _setup
  _configure layout full >/dev/null
  assert_equals "30 seconds by default" "$(_state_field chime_long_turn)" "30"
  _configure chime-long-turn 45 >/dev/null
  assert_equals "set in seconds" "$(_state_field chime_long_turn)" "45"
  _configure layout compact >/dev/null
  assert_equals "kept through other settings" "$(_state_field chime_long_turn)" "45"
  assert_contains "info shows it" "$(_configure info 2>&1 | _strip_ansi)" "chime-long-turn: 45s"
  _configure chime-long-turn off >/dev/null
  assert_equals "off clears it" "$(_state_field chime_long_turn)" "0"
  assert_contains "info shows off" "$(_configure info 2>&1 | _strip_ansi)" "chime-long-turn: off"
  _configure layout full >/dev/null
  assert_equals "off survives a rewrite of state" "$(_state_field chime_long_turn)" "0"
  local rc=0
  _configure chime-long-turn soon >/dev/null 2>&1 || rc=$?
  assert_exit_code "non-numeric value exits nonzero" "1" "$rc"
  rc=0
  _configure chime-long-turn >/dev/null 2>&1 || rc=$?
  assert_exit_code "missing value exits nonzero" "1" "$rc"
  _teardown
}

# A 200k window compacts at 83% (167k), so a threshold of 80 means 80% of the
# way there: about 67% of the window. Pass "" as the threshold to leave the
# field out of state.
_context_state() {
  local threshold="$1" volume="${2:-0.5}" field=""
  [[ -n "$threshold" ]] && field="\"chime_context\": \"$threshold\", "
  echo "{\"mode\": \"full\", \"width\": \"120\", \"terminal_bell\": \"off\", \"chime_volume\": \"$volume\", \"chime_style\": \"BalladPiano\", \"chime_events\": \"\", ${field}\"color\": \"default\"}"
}

_render_at() {
  _render "$1" "$(_make_input "$2")" >/dev/null 2>&1 || true
}

test_statusline_context_alert_chimes_once_per_crossing() {
  _setup
  _capture_plays
  local state; state=$(_context_state 80)
  _render_at "$state" 90
  _render_at "$state" 92
  # Compaction drops usage back under the threshold, which re-arms the alert.
  _render_at "$state" 10
  _render_at "$state" 90
  assert_equals "one chime per crossing" "$(_wait_for_plays 2)" "2"
  assert_contains "plays the style's PreCompact chime" "$(head -1 "$PLAY_LOG")" "BalladPiano-PreCompact.mp3"
  _teardown
}

test_statusline_context_alert_measures_toward_compaction_by_default() {
  _setup
  _capture_plays
  local state; state=$(_context_state "")
  # 60% of the window is 72% of the way to compaction: quiet. 70% is 84%: chime.
  _render_at "$state" 60
  _render_at "$state" 70
  assert_equals "chimes at 80% of the way to compaction" "$(_wait_for_plays 1)" "1"
  _teardown
}

test_statusline_context_alert_uses_window_without_compaction() {
  _setup
  _capture_plays
  local state; state=$(_context_state 80)
  DISABLE_AUTO_COMPACT=1 _render_at "$state" 75
  DISABLE_AUTO_COMPACT=1 _render_at "$state" 85
  assert_equals "measures the window when nothing compacts" "$(_wait_for_plays 1)" "1"
  _teardown
}

test_statusline_context_alert_off_and_muted_stay_quiet() {
  _setup
  _capture_plays
  _render_at "$(_context_state 0)" 95
  _render_at "$(_context_state 80 0)" 95
  # Neither claimed the alert, so it still fires once turned on and unmuted.
  _render_at "$(_context_state 80)" 95
  assert_equals "only the enabled, unmuted render chimed" "$(_wait_for_plays 1)" "1"
  _teardown
}

test_statusline_context_alert_uses_session_style() {
  _setup
  _capture_plays
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  echo '{"chime":"Vibraphone"}' > "$FAKE_HOME/.claude/nerdflair/sessions/test-session-001"
  _render_at "$(_context_state 80)" 90
  _wait_for_plays 1 >/dev/null
  assert_contains "plays the session's style" "$(cat "$PLAY_LOG")" "Vibraphone-PreCompact.mp3"
  _teardown
}

test_bell_session_end_removes_context_alert_marker() {
  _setup
  cat > "$FAKE_HOME/.claude/nerdflair/state.json" <<'EOF'
{"mode": "full", "width": "auto", "terminal_bell": "off", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "", "color": "default"}
EOF
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  echo '{"chime":"BalladPiano"}' > "$FAKE_HOME/.claude/nerdflair/sessions/ca1"
  : > "$FAKE_HOME/.claude/nerdflair/sessions/ca1.context-alert"
  _bell SessionEnd ca1
  local left="no"
  [[ -e "$FAKE_HOME/.claude/nerdflair/sessions/ca1.context-alert" ]] && left="yes"
  assert_equals "marker removed at session end" "$left" "no"
  _teardown
}

test_config_chime_context() {
  _setup
  _configure layout full >/dev/null
  assert_equals "80 by default" "$(_state_field chime_context)" "80"
  _configure chime-context 90 >/dev/null
  assert_equals "set as a percentage" "$(_state_field chime_context)" "90"
  _configure layout compact >/dev/null
  assert_equals "kept through other settings" "$(_state_field chime_context)" "90"
  assert_contains "info shows it" "$(_configure info 2>&1 | _strip_ansi)" "chime-context: 90%"
  _configure chime-context off >/dev/null
  assert_equals "off clears it" "$(_state_field chime_context)" "0"
  assert_contains "info shows off" "$(_configure info 2>&1 | _strip_ansi)" "chime-context: off"
  local rc=0
  _configure chime-context 101 >/dev/null 2>&1 || rc=$?
  assert_exit_code "over 100 exits nonzero" "1" "$rc"
  rc=0
  _configure chime-context >/dev/null 2>&1 || rc=$?
  assert_exit_code "missing value exits nonzero" "1" "$rc"
  _teardown
}

# Runs a snippet with lib.sh and theme.sh loaded. NF_THEME_DIR defaults to the
# plugin's own themes.
_with_theme_lib() {
  HOME="$FAKE_HOME" NF_THEME_DIR="${NF_THEME_DIR:-$PLUGIN_ROOT/assets/themes}" bash -c "
    source '$PLUGIN_ROOT/scripts/lib.sh'
    source '$PLUGIN_ROOT/scripts/theme.sh'
    $1
  "
}

test_theme_files_define_every_role() {
  _setup
  local roles f bad
  roles=$(_with_theme_lib 'echo "$NF_THEME_ROLES"')
  assert_contains "roles are listed" "$roles" "folder"
  for f in "$PLUGIN_ROOT"/assets/themes/*.json; do
    bad=$(jq -r --arg roles "$roles" '
      ($roles | split(" ")) as $r
      | [ (if (.name | type) == "string" and (.name | length) > 0 then empty else "name" end),
          (if .background == "dark" or .background == "light" then empty else "background" end),
          ($r[] as $k | if ((.colors[$k] // "") | test("^#[0-9a-f]{6}$")) then empty else $k end) ]
      | join(" ")' "$f" 2>&1)
    assert_equals "$(basename "$f") defines every role" "$bad" ""
  done
  _teardown
}

test_theme_ids_filter_by_background() {
  _setup
  local dark
  dark=$(_with_theme_lib '_nf_theme_ids dark' | tr '\n' ' ')
  assert_contains "dark lists default" "$dark" "default"
  assert_contains "dark lists muted" "$dark" "muted"
  assert_contains "dark lists mono" "$dark" "mono"
  assert_equals "default is dark" "$(_with_theme_lib '_nf_theme_background default')" "dark"
  assert_equals "a dark theme is not listed as light" "$(_with_theme_lib '_nf_theme_ids light' | grep -c '^default$')" "0"
  _teardown
}

test_theme_load_sets_role_colors() {
  _setup
  assert_equals "folder color" "$(_with_theme_lib '_nf_load_theme default; echo "$NF_T_FOLDER"')" "95;179;255"
  assert_equals "covered label color" "$(_with_theme_lib '_nf_load_theme muted; echo "$NF_T_BAR_TEXT_COVERED"')" "20;24;20"
  assert_equals "loaded id" "$(_with_theme_lib '_nf_load_theme mono; echo "$NF_T_ID"')" "mono"
  _teardown
}

test_theme_load_falls_back_to_default() {
  _setup
  local dir="$TMPDIR_ROOT/themes"
  mkdir -p "$dir"
  cp "$PLUGIN_ROOT"/assets/themes/*.json "$dir/"
  jq 'del(.colors.folder)' "$dir/mono.json" > "$dir/broken.json"
  printf 'not json' > "$dir/garbled.json"
  local id
  for id in nope ../etc broken garbled; do
    assert_equals "$id falls back" "$(NF_THEME_DIR="$dir" _with_theme_lib "_nf_load_theme '$id'; echo \"\$NF_T_ID \$NF_T_FOLDER\"")" "default 95;179;255"
  done
  _teardown
}

# Copies the plugin's themes to a temp dir and points NF_THEME_DIR at it, adding
# "testtheme": default with the folder color #010203.
_test_theme_dir() {
  local dir="$TMPDIR_ROOT/themes"
  mkdir -p "$dir"
  cp "$PLUGIN_ROOT"/assets/themes/*.json "$dir/"
  jq '.name = "Test" | .colors.folder = "#010203"' "$dir/default.json" > "$dir/testtheme.json"
  echo "$dir"
}

test_renderer_uses_theme_folder_color() {
  _setup
  local NF_THEME_DIR
  NF_THEME_DIR=$(_test_theme_dir)
  export NF_THEME_DIR
  local row1
  row1=$(_render '{"mode": "full", "width": "auto", "color": "testtheme"}' "$(_make_input 42 5.00)" | head -1)
  assert_contains "folder uses the theme's color" "$row1" $'\033[38;2;1;2;3m'
  _teardown
}

test_renderer_missing_theme_renders_default() {
  _setup
  local out
  out=$(_render '{"mode": "full", "width": "auto", "color": "nope"}' "$(_make_input 42 5.00)")
  assert_contains "folder uses default's color" "$(head -1 <<< "$out")" $'\033[38;2;95;179;255m'
  assert_equals "three rows" "$(wc -l <<< "$out" | tr -d ' ')" "3"
  _teardown
}

test_blend_endpoints() {
  _setup
  assert_equals "start" "$(_with_theme_lib '_nf_blend "0;0;0" "100;50;10" 0 5')" "0;0;0"
  assert_equals "end" "$(_with_theme_lib '_nf_blend "0;0;0" "100;50;10" 5 5')" "100;50;10"
  assert_equals "middle" "$(_with_theme_lib '_nf_blend "0;0;0" "100;50;10" 1 2')" "50;25;5"
  assert_equals "downward" "$(_with_theme_lib '_nf_blend "100;50;10" "0;0;0" 1 2')" "50;25;5"
  _teardown
}

test_state_migrates_color_to_theme() {
  _setup
  echo '{"mode": "full", "width": "auto", "color": "mono"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  assert_contains "info shows the migrated theme" "$(_configure info 2>&1 | _strip_ansi)" "theme: mono"
  _configure layout compact >/dev/null
  assert_equals "written as theme" "$(_state_field theme)" "mono"
  assert_equals "color is no longer written" "$(jq 'has("color")' "$FAKE_HOME/.claude/nerdflair/state.json")" "false"
  _teardown
}

test_configure_theme_sets_theme() {
  _setup
  _configure theme muted >/dev/null
  assert_equals "theme set" "$(_state_field theme)" "muted"
  _configure theme random >/dev/null
  assert_equals "random set" "$(_state_field theme)" "random"
  _teardown
}

test_configure_theme_rejects_unknown() {
  _setup
  _configure theme muted >/dev/null
  local rc=0 out
  out=$(_configure theme nope 2>&1) || rc=$?
  assert_exit_code "unknown theme exits nonzero" "1" "$rc"
  assert_contains "lists valid themes" "$out" "default"
  assert_equals "theme unchanged" "$(_state_field theme)" "muted"
  rc=0
  _configure theme ../default >/dev/null 2>&1 || rc=$?
  assert_exit_code "unsafe id exits nonzero" "1" "$rc"
  _teardown
}

test_configure_theme_lists_themes() {
  _setup
  _configure theme mono >/dev/null
  local out
  out=$(_configure theme 2>&1 | _strip_ansi)
  assert_contains "shows names" "$out" "Default"
  assert_contains "shows ids" "$out" "default"
  assert_contains "groups dark themes" "$out" "Dark"
  assert_contains "marks the current theme" "$out" "mono  ◄"
  assert_contains "offers random" "$out" "random"
  _teardown
}

test_configure_color_palette_alias() {
  _setup
  _configure color-palette mono >/dev/null
  assert_equals "color-palette sets theme" "$(_state_field theme)" "mono"
  _configure color muted >/dev/null
  assert_equals "color sets theme" "$(_state_field theme)" "muted"
  assert_contains "no argument lists" "$(_configure color-palette 2>&1 | _strip_ansi)" "Default"
  assert_equals "listing changes nothing" "$(_state_field theme)" "muted"
  _teardown
}

test_configure_background() {
  _setup
  _configure background light >/dev/null
  assert_equals "light" "$(_state_field background)" "light"
  _configure background dark >/dev/null
  assert_equals "dark" "$(_state_field background)" "dark"
  _configure background auto >/dev/null
  assert_equals "auto" "$(_state_field background)" "auto"
  local rc=0
  _configure background purple >/dev/null 2>&1 || rc=$?
  assert_exit_code "unknown background exits nonzero" "1" "$rc"
  assert_contains "info shows it" "$(_configure info 2>&1 | _strip_ansi)" "background: auto (dark)"
  _teardown
}

test_configure_theme_session() {
  _setup
  _configure theme default >/dev/null
  jq '.last_session = "s-theme"' "$FAKE_HOME/.claude/nerdflair/state.json" > "$TMPDIR_ROOT/s.json" && mv "$TMPDIR_ROOT/s.json" "$FAKE_HOME/.claude/nerdflair/state.json"
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  printf '{"chime":"BalladPiano"}' > "$FAKE_HOME/.claude/nerdflair/sessions/s-theme"
  _configure theme-session mono >/dev/null
  assert_equals "session theme written" "$(jq -r '.theme' "$FAKE_HOME/.claude/nerdflair/sessions/s-theme")" "mono"
  assert_equals "chime kept" "$(jq -r '.chime' "$FAKE_HOME/.claude/nerdflair/sessions/s-theme")" "BalladPiano"
  assert_equals "global unchanged" "$(_state_field theme)" "default"
  local rc=0
  _configure theme-session random >/dev/null 2>&1 || rc=$?
  assert_exit_code "random is not a session theme" "1" "$rc"
  rc=0
  _configure theme-session nope >/dev/null 2>&1 || rc=$?
  assert_exit_code "unknown session theme exits nonzero" "1" "$rc"
  _teardown
}

test_background_auto_reads_claude_theme() {
  _setup
  local cfg="$FAKE_HOME/.claude.json"
  echo '{"theme":"light-ansi"}' > "$cfg"
  assert_equals "light-ansi" "$(_with_theme_lib '_nf_read_state; _nf_resolve_background')" "light"
  echo '{"theme":"dark-daltonized"}' > "$cfg"
  assert_equals "dark-daltonized" "$(_with_theme_lib '_nf_read_state; _nf_resolve_background')" "dark"
  echo '{"theme":"auto"}' > "$cfg"
  assert_equals "auto with a light COLORFGBG" "$(COLORFGBG='0;15' _with_theme_lib '_nf_read_state; _nf_resolve_background')" "light"
  assert_equals "auto with a dark COLORFGBG" "$(COLORFGBG='15;0' _with_theme_lib '_nf_read_state; _nf_resolve_background')" "dark"
  rm -f "$cfg"
  assert_equals "nothing set" "$(COLORFGBG= _with_theme_lib '_nf_read_state; _nf_resolve_background')" "dark"
  echo '{"background":"light"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  assert_equals "explicit setting wins" "$(_with_theme_lib '_nf_read_state; _nf_resolve_background')" "light"
  _teardown
}

# Themes for picking: three dark ones and "lighttest", the only light one.
_light_theme_dir() {
  local dir="$TMPDIR_ROOT/picks"
  mkdir -p "$dir"
  cp "$PLUGIN_ROOT"/assets/themes/{default,muted,mono}.json "$dir/"
  jq '.name = "Light Test" | .background = "light"' "$dir/default.json" > "$dir/lighttest.json"
  echo "$dir"
}

test_bell_session_start_picks_random_theme() {
  _setup
  echo '{"mode": "full", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "Stop", "theme": "random", "background": "dark"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _bell SessionStart s-rand
  local picked dark
  picked=$(jq -r '.theme // empty' "$FAKE_HOME/.claude/nerdflair/sessions/s-rand")
  dark=$(_with_theme_lib '_nf_theme_ids dark' | tr '\n' ' ')
  assert_contains "picked a dark theme" " $dark" " $picked "
  assert_equals "chime kept beside it" "$(jq -r '.chime' "$FAKE_HOME/.claude/nerdflair/sessions/s-rand")" "BalladPiano"
  assert_equals "remembered as recent" "$(jq -r '.theme_recent | last' "$FAKE_HOME/.claude/nerdflair/state.json")" "$picked"
  _teardown
}

test_bell_session_start_without_random_writes_no_theme() {
  _setup
  echo '{"mode": "full", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "Stop", "theme": "nord"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _bell SessionStart s-fixed
  assert_equals "no session theme" "$(jq -r 'has("theme")' "$FAKE_HOME/.claude/nerdflair/sessions/s-fixed")" "false"
  _teardown
}

test_random_theme_respects_light_background() {
  _setup
  local NF_THEME_DIR
  NF_THEME_DIR=$(_light_theme_dir)
  export NF_THEME_DIR
  echo '{"theme": "random", "background": "light", "theme_recent": ["lighttest"]}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  local i
  for i in 1 2 3; do
    assert_equals "pick $i is the light theme" "$(_with_theme_lib '_nf_read_state; _nf_pick_random_theme')" "lighttest"
  done
  _teardown
}

test_random_theme_avoids_recent() {
  _setup
  local dir
  dir="$TMPDIR_ROOT/three"
  mkdir -p "$dir"
  cp "$PLUGIN_ROOT"/assets/themes/{default,muted,mono}.json "$dir/"
  echo '{"theme": "random", "background": "dark", "theme_recent": ["muted", "mono"]}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  assert_equals "picks the one not used recently" "$(NF_THEME_DIR="$dir" _with_theme_lib '_nf_read_state; _nf_pick_random_theme')" "default"
  _teardown
}

test_renderer_session_theme_wins() {
  _setup
  local NF_THEME_DIR
  NF_THEME_DIR=$(_test_theme_dir)
  export NF_THEME_DIR
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  echo '{"chime":"BalladPiano","theme":"testtheme"}' > "$FAKE_HOME/.claude/nerdflair/sessions/test-session-001"
  local row1
  row1=$(_render '{"mode": "full", "width": "auto", "theme": "default"}' "$(_make_input 42 5.00)" | head -1)
  assert_contains "folder uses the session's theme" "$row1" $'\033[38;2;1;2;3m'
  _teardown
}

test_renderer_old_session_file_gets_a_theme() {
  _setup
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  local file="$FAKE_HOME/.claude/nerdflair/sessions/test-session-001"
  echo '{"chime":"BalladPiano"}' > "$file"
  local state='{"mode": "full", "width": "auto", "theme": "random", "background": "dark"}'
  _render "$state" "$(_make_input 42 5.00)" >/dev/null
  local first
  first=$(jq -r '.theme // empty' "$file")
  assert_equals "first render picks a dark theme" "$(_with_theme_lib "_nf_theme_background '$first'")" "dark"
  assert_equals "chime kept" "$(jq -r '.chime' "$file")" "BalladPiano"
  _render "$state" "$(_make_input 42 5.00)" >/dev/null
  assert_equals "second render keeps it" "$(jq -r '.theme' "$file")" "$first"
  _teardown
}

test_configure_theme_applies_to_current_session() {
  _setup
  mkdir -p "$FAKE_HOME/.claude/nerdflair/sessions"
  local file="$FAKE_HOME/.claude/nerdflair/sessions/test-session-001"
  echo '{"chime":"BalladPiano","theme":"muted"}' > "$file"
  echo '{"mode": "full", "width": "auto", "theme": "random", "last_session": "test-session-001"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _configure theme mono >/dev/null
  assert_equals "session theme cleared" "$(jq -r 'has("theme")' "$file")" "false"
  assert_equals "chime kept" "$(jq -r '.chime' "$file")" "BalladPiano"
  local row1
  row1=$(printf '%s' "$(_make_input 42 5.00)" | HOME="$FAKE_HOME" bash "$RENDERER" | head -1)
  assert_contains "next render uses mono" "$row1" $'\033[38;2;190;190;190m'
  _teardown
}

test_theme_set_is_complete() {
  _setup
  assert_equals "dark themes" "$(_with_theme_lib '_nf_theme_ids dark' | tr '\n' ' ')" \
    "catppuccin-mocha default dracula ember forest gruvbox-dark high-contrast mono muted nord ocean one-dark rose-pine solarized-dark synthwave tokyo-night "
  assert_equals "light themes" "$(_with_theme_lib '_nf_theme_ids light' | tr '\n' ' ')" \
    "arctic catppuccin-latte gruvbox-light paper rose-pine-dawn sepia solarized-light tokyo-night-light "
  _teardown
}

# Text on a light terminal must be dark enough to read: relative luminance at
# most 0.30 for each text role (3:1 contrast on white), and at most 0.37
# (2.5:1) for the two quiet ones, dim and servers waiting on sign-in.
test_light_themes_have_readable_text() {
  _setup
  local id f bright
  for id in $(_with_theme_lib '_nf_theme_ids light'); do
    f="$PLUGIN_ROOT/assets/themes/$id.json"
    bright=$(jq -r '
      def ch: . / 255 | if . <= 0.03928 then . / 12.92 else pow((. + 0.055) / 1.055; 2.4) end;
      def lum: ascii_downcase | ltrimstr("#") | explode
        | map(if . >= 97 then . - 87 else . - 48 end)
        | [(.[0]*16+.[1]), (.[2]*16+.[3]), (.[4]*16+.[5])] | map(ch)
        | 0.2126 * .[0] + 0.7152 * .[1] + 0.0722 * .[2];
      [ "folder", "branch", "model", "style", "edits", "mcp", "time", "cost", "tokens", "dim", "mcp_auth" ] as $roles
      | [ $roles[] as $r | select((.colors[$r] | lum) > (if $r == "dim" or $r == "mcp_auth" then 0.37 else 0.30 end)) | $r ] | join(" ")' "$f")
    assert_equals "$id text is dark enough" "$bright" ""
  done
  _teardown
}

# The output style must not look like the added lines at the end of its row.
test_themes_keep_style_apart_from_added_lines() {
  _setup
  local same
  same=$(jq -r 'select(.colors.style == .colors.diff_plus) | .name' "$PLUGIN_ROOT"/assets/themes/*.json)
  assert_equals "style differs from added lines in every theme" "$same" ""
  _teardown
}

# Time and cost read as one quiet pair, and cost never competes with the green
# of the added lines above it.
test_themes_draw_cost_in_the_time_color() {
  _setup
  local differ
  differ=$(jq -r 'select(.colors.cost != .colors.time) | .name' "$PLUGIN_ROOT"/assets/themes/*.json)
  assert_equals "cost matches time in every theme" "$differ" ""
  _teardown
}

# SessionStart and the first render race to give a random session its theme;
# exactly one pick must win and stay.
test_random_session_start_and_first_render_pick_once() {
  _setup
  local state='{"mode": "full", "width": "auto", "chime_volume": "0", "chime_style": "BalladPiano", "chime_events": "Stop", "theme": "random", "background": "dark"}'
  local file="$FAKE_HOME/.claude/nerdflair/sessions/test-session-001"
  local i first second
  for i in 1 2 3 4 5; do
    rm -rf "$FAKE_HOME/.claude/nerdflair/sessions"
    echo "$state" > "$FAKE_HOME/.claude/nerdflair/state.json"
    _bell SessionStart test-session-001 &
    first=$(printf '%s' "$(_make_input 42 5.00)" | HOME="$FAKE_HOME" bash "$RENDERER" | head -1)
    wait
    second=$(printf '%s' "$(_make_input 42 5.00)" | HOME="$FAKE_HOME" bash "$RENDERER" | head -1)
    assert_equals "run $i: one recent pick" "$(jq '.theme_recent | length' "$FAKE_HOME/.claude/nerdflair/state.json")" "1"
    assert_equals "run $i: same theme on both renders" "$first" "$second"
    assert_equals "run $i: chime kept" "$(jq -r '.chime' "$file")" "BalladPiano"
  done
  _teardown
}

# The NerdFlair Default theme is 1.8.1's look, bar included, and the default.
test_theme_default_is_the_default() {
  _setup
  rm -f "$FAKE_HOME/.claude/nerdflair/state.json"
  assert_equals "no state means default" "$(_with_theme_lib '_nf_read_state; echo "$NF_CUR_THEME"')" "default"
  assert_equals "named NerdFlair Default" "$(_with_theme_lib '_nf_theme_name default')" "NerdFlair Default"
  _teardown
}

test_theme_vibrant_settings_become_default() {
  _setup
  local f="$FAKE_HOME/.claude/nerdflair/state.json"
  echo '{"theme": "vibrant"}' > "$f"
  assert_equals "theme vibrant" "$(_with_theme_lib '_nf_read_state; echo "$NF_CUR_THEME"')" "default"
  echo '{"color": "vibrant"}' > "$f"
  assert_equals "legacy color vibrant" "$(_with_theme_lib '_nf_read_state; echo "$NF_CUR_THEME"')" "default"
  echo '{"color": "default"}' > "$f"
  assert_equals "legacy color default" "$(_with_theme_lib '_nf_read_state; echo "$NF_CUR_THEME"')" "default"
  echo '{"color": "muted"}' > "$f"
  assert_equals "legacy color muted" "$(_with_theme_lib '_nf_read_state; echo "$NF_CUR_THEME"')" "muted"
  _teardown
}

# 1.8.1's hand-tuned pill tiers, kept exactly by the bar_tiers in each file.
test_renderer_original_themes_keep_1_8_1_tiers() {
  _setup
  local theme want raw
  for theme in default:148\;125\;60 muted:158\;132\;70 mono:170\;170\;170; do
    want="${theme#*:}"
    raw=$(_render "{\"mode\": \"minimal\", \"width\": \"120\", \"chime_volume\": \"0\", \"theme\": \"${theme%%:*}\"}" "$(_ctx_input 1000000 300000)")
    assert_contains "${theme%%:*} 81-90 tier" "$raw" $'\033[48;2;'"$want"$'m\033[38;2;18;20;25m 75%'
  done
  raw=$(_render '{"mode": "minimal", "width": "120", "chime_volume": "0", "theme": "default"}' "$(_ctx_input 1000000 30000)")
  assert_contains "default 0-10 tier" "$raw" $'\033[48;2;42;48;46m'
  _teardown
}

test_theme_bar_lists_load() {
  _setup
  assert_equals "gradient" "$(_with_theme_lib '_nf_load_theme default; echo "$NF_T_BAR_GRADIENT"')" \
    "48;62;48 50;74;48 55;88;50 65;105;52 88;112;54 115;116;55 140;122;58 160;125;60 180;120;58 200;55;50"
  assert_equals "glow" "$(_with_theme_lib '_nf_load_theme default; echo "$NF_T_LOGO_GLOW"')" "8;8;12"
  assert_equals "no lists, no tiers" "$(_with_theme_lib '_nf_load_theme nord; echo "[$NF_T_BAR_TIERS]"')" "[]"
  assert_equals "glow defaults to bar_beyond" "$(_with_theme_lib '_nf_load_theme nord; [[ "$NF_T_LOGO_GLOW" == "$NF_T_BAR_BEYOND" ]] && echo same')" "same"
  _teardown
}

test_theme_list_puts_default_first() {
  _setup
  local out
  out=$(_with_theme_lib '_nf_list_themes nord')
  assert_equals "first theme listed" "$(sed -n 2p <<< "$out" | awk '{print $1, $2}')" "NerdFlair Default"
  assert_equals "listed once" "$(grep -c 'NerdFlair Default' <<< "$out")" "1"
  _teardown
}

test_theme_bad_bar_list_falls_back() {
  _setup
  local dir="$TMPDIR_ROOT/themes"
  mkdir -p "$dir"
  cp "$PLUGIN_ROOT"/assets/themes/*.json "$dir/"
  jq '.bar_tiers = ["#000000", "#111111"]' "$dir/nord.json" > "$dir/short.json"
  jq '.bar_gradient = ["red","red","red","red","red","red","red","red","red","red"]' "$dir/nord.json" > "$dir/named.json"
  local id
  for id in short named; do
    assert_equals "$id falls back" "$(NF_THEME_DIR="$dir" _with_theme_lib "_nf_load_theme '$id'; echo \"\$NF_T_ID\"")" "default"
  done
  _teardown
}

test_configure_footer_style() {
  _setup
  _configure footer-style fade >/dev/null
  assert_equals "fade" "$(_state_field footer_style)" "fade"
  _configure footer-style default >/dev/null
  assert_equals "default" "$(_state_field footer_style)" "default"
  _configure footer-style fade >/dev/null
  _configure footer-style none >/dev/null
  assert_equals "none, the old name, sets default" "$(_state_field footer_style)" "default"
  _configure footer-style disabled >/dev/null
  assert_equals "disabled" "$(_state_field footer_style)" "disabled"
  _configure footer-style default >/dev/null
  local rc=0
  _configure footer-style sparkly >/dev/null 2>&1 || rc=$?
  assert_exit_code "unknown style exits nonzero" "1" "$rc"
  assert_equals "unknown style leaves it" "$(_state_field footer_style)" "default"
  assert_contains "info shows it" "$(_configure info 2>&1 | _strip_ansi)" "footer-style: default"
  _teardown
}

test_configure_footer_style_lists_styles() {
  _setup
  local out
  out=$(_configure footer-style 2>&1 | _strip_ansi)
  local s
  for s in default stripe bar pill pills solid fade disabled; do
    assert_contains "lists $s" "$out" "  $s"
  done
  assert_equals "default comes first" "$(sed -n 2p <<< "$out" | awk '{print $1}')" "default"
  assert_not_contains "none is no longer listed" "$out" "  none"
  assert_contains "marks the current one" "$(grep -E '^  default ' <<< "$out")" "◄"
  _teardown
}

test_footer_style_defaults_to_default_and_survives_other_writes() {
  _setup
  rm -f "$FAKE_HOME/.claude/nerdflair/state.json"
  _configure layout compact >/dev/null
  assert_equals "default written" "$(_state_field footer_style)" "default"
  _configure footer-style stripe >/dev/null
  _configure layout full >/dev/null
  assert_equals "kept by another write" "$(_state_field footer_style)" "stripe"
  local rc=0
  _configure footer-style split >/dev/null 2>&1 || rc=$?
  assert_exit_code "split is no longer a style" "1" "$rc"
  echo '{"footer_style": "bogus"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _configure layout full >/dev/null
  assert_equals "a bad value is reset" "$(_state_field footer_style)" "default"
  echo '{"footer_style": "none"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _configure layout full >/dev/null
  assert_equals "a saved none becomes default" "$(_state_field footer_style)" "default"
  _teardown
}

test_configure_footer_align() {
  _setup
  rm -f "$FAKE_HOME/.claude/nerdflair/state.json"
  _configure layout full >/dev/null
  assert_equals "defaults to left" "$(_state_field footer_align)" "left"
  _configure footer-align right >/dev/null
  assert_equals "right" "$(_state_field footer_align)" "right"
  _configure layout compact >/dev/null
  assert_equals "kept by another write" "$(_state_field footer_align)" "right"
  local rc=0
  _configure footer-align middle >/dev/null 2>&1 || rc=$?
  assert_exit_code "unknown alignment exits nonzero" "1" "$rc"
  assert_equals "unknown alignment leaves it" "$(_state_field footer_align)" "right"
  assert_contains "info shows it" "$(_configure info 2>&1 | _strip_ansi)" "footer-align: right"
  assert_contains "no argument names the choices" "$(_configure footer-align 2>&1 | _strip_ansi)" "left, center or right"
  echo '{"footer_align": "bogus"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _configure layout full >/dev/null
  assert_equals "a bad value is reset" "$(_state_field footer_align)" "left"
  _teardown
}

# A fixed width is the whole row, end caps included, so "width 100" fits 100 columns.
test_renderer_fixed_width_is_the_row_width() {
  _setup
  local w state widths
  for w in 50 100 150; do
    state="{\"mode\": \"full\", \"width\": \"$w\"}"
    widths=$(_render "$state" "$(_make_input 42 5.00)" | _row_widths)
    assert_equals "rows at width $w" "$widths" "$w $w $w "
  done
  _teardown
}

# The compaction marker takes the first cell past the bar's reachable part, so
# a cost that only just fits must not start there and lose its "$".
test_renderer_compact_cost_keeps_dollar_sign() {
  _setup
  local volume columns input bar
  input=$(jq '.context_window.context_window_size = 1000000 | .context_window.total_input_tokens = 330000' <<< "$(_make_input 33 12.83)")
  for volume in 0.6 0; do
    echo "{\"mode\": \"compact\", \"width\": \"auto\", \"chime_volume\": \"$volume\"}" > "$FAKE_HOME/.claude/nerdflair/state.json"
    for columns in 70 74 78 80 82 84 90 114 118 122 126 130; do
      bar=$(COLUMNS=$columns HOME="$FAKE_HOME" bash "$RENDERER" <<< "$input" | _strip_ansi | tail -1)
      assert_not_contains "no clipped cost at $columns columns, volume $volume" "${bar//\$12.83/}" "2.83"
    done
  done
  echo '{"mode": "compact", "width": "auto", "chime_volume": "0.6"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  bar=$(COLUMNS=80 HOME="$FAKE_HOME" bash "$RENDERER" <<< "$input" | _strip_ansi | tail -1)
  assert_contains "cost shown on an 80-column terminal" "$bar" '$12.83'
  _teardown
}

# With auto-compact off the bar has no marker, so the cost goes after whichever
# reaches further right: the fill, the context label, or the logo at 0%.
test_renderer_compact_cost_without_auto_compact() {
  _setup
  local pct columns bar rest
  echo '{"mode": "compact", "width": "auto", "chime_volume": "0.6"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  echo '{"autoCompactEnabled": false}' > "$FAKE_HOME/.claude/settings.json"
  for pct in 0 20 50 70; do
    bar=$(_make_input "$pct" 12.83 | COLUMNS=100 HOME="$FAKE_HOME" bash "$RENDERER" | _strip_ansi | tail -1)
    assert_contains "cost shown at $pct%" "$bar" ' $12.83'
  done
  for columns in 40 60 100; do
    for pct in 0 1 45 60 75 80 83 85 88 90 92 95 99 100; do
      bar=$(_make_input "$pct" 12.83 | COLUMNS=$columns HOME="$FAKE_HOME" bash "$RENDERER" | _strip_ansi | tail -1)
      rest="${bar//\$12.83/}"
      assert_not_contains "no clipped cost at $pct%, $columns columns" "$rest" "83 "
      (( pct == 0 )) || assert_contains "context label whole at $pct%, $columns columns" "$bar" " ${pct}% "
    done
  done
  _teardown
}

test_renderer_shows_lines_added_and_removed() {
  _setup
  (
    cd "$FAKE_CWD"
    printf 'one\ntwo\nthree\n' > file.txt
    git -c user.name=nerdflair -c user.email=tests@example.invalid commit -qam "three lines"
    printf 'one\nnew\n' > file.txt
  )
  local row
  row=$(_render '{"mode": "full", "width": "120"}' "$(_make_input)" | _strip_ansi | head -1)
  assert_contains "one line added, two removed" "$row" "[+1 -2]"
  _teardown
}

test_renderer_formats_api_duration() {
  _setup
  local case row
  for case in 5000:5s 3540000:59m 3600000:1h 5400000:1.5h 7170000:2h 3603600000:1,001h; do
    row=$(_render '{"mode": "full", "width": "120"}' "$(jq --argjson ms "${case%%:*}" '.cost.total_api_duration_ms = $ms' <<< "$(_make_input 42 5.00)")" | _strip_ansi | tail -1)
    assert_contains "${case%%:*} ms" "$row " " ${case#*:} "
  done
  _teardown
}

# Makes a folder of repos, one per "name:branch" argument, and prints its path.
_multi_repo_folder() {
  local wrap="$TMPDIR_ROOT/workspace/wrap" r
  for r in "$@"; do
    mkdir -p "$wrap/${r%%:*}"
    (
      cd "$wrap/${r%%:*}"
      git init -q && git checkout -q -b "${r#*:}"
      git -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init
    )
  done
  echo "$wrap"
}

# As the row narrows, long branches are shortened, then the list becomes a count.
test_renderer_multi_repo_list_fits_the_row() {
  _setup
  local wrap input w row out
  wrap=$(_multi_repo_folder alpha-service:feature/long-branch-name beta-frontend:feature/another-long-branch gamma:fix-x)
  input=$(jq --arg w "$wrap" '.workspace = {current_dir: $w, project_dir: $w}' <<< "$(_make_input 42 5.00)")
  for w in 52 62 72 82 92 112 132 150; do
    out=$(_render "{\"mode\": \"compact\", \"width\": \"$w\"}" "$input")
    assert_equals "rows stay equal at width $w" "$(_row_widths <<< "$out" | tr ' ' '\n' | sort -u | grep -c .)" "1"
    row=$(_strip_ansi <<< "$out" | head -1)
    case "$w" in
      52)  assert_contains "a count when nothing fits" "$row" "3 branches" ;;
      92)  assert_contains "shortened entries" "$row" "…, gamma:fix-x" ;;
      150) assert_contains "whole entries when they fit" "$row" "alpha-service:feature/long-branch-name, beta-frontend:feature/another-long-branch, gamma:fix-x" ;;
    esac
  done
  _teardown
}

test_renderer_multi_repo_all_on_main_shows_count() {
  _setup
  local wrap input
  wrap=$(_multi_repo_folder alpha:main beta:master)
  input=$(jq --arg w "$wrap" '.workspace = {current_dir: $w, project_dir: $w}' <<< "$(_make_input 42 5.00)")
  assert_contains "repo count" "$(_render '{"mode": "full", "width": "120"}' "$input" | _strip_ansi | head -1)" "2 repos"
  _teardown
}

# Without jq nothing can be read, so say what to install. The PATH here is the
# system's own tools with jq (which newer macOS ships) taken out.
test_missing_jq_says_how_to_install() {
  _setup
  local bin="$TMPDIR_ROOT/bin" script out rc
  mkdir "$bin"
  ln -s /usr/bin/* "$bin" 2>/dev/null
  ln -s /bin/* "$bin" 2>/dev/null
  rm -f "$bin/jq"
  for script in "$RENDERER" "$CONFIGURATOR" "$BELL"; do
    rc=0
    out=$(echo '{}' | PATH="$bin" HOME="$FAKE_HOME" /bin/bash "$script" 2>&1) || rc=$?
    assert_exit_code "$(basename "$script") fails" "1" "$rc"
    assert_contains "$(basename "$script") names jq" "$out" "nerdflair requires jq"
  done
  _teardown
}

# settings.json belongs to the user: install may only add statusLine.
test_config_install_keeps_other_settings() {
  _setup
  local settings="$FAKE_HOME/.claude/settings.json"
  echo '{"theme": "dark", "permissions": {"allow": ["Bash(ls)"]}, "spinnerVerbs": {"mode": "append", "verbs": ["Mine"]}}' > "$settings"
  _configure install >/dev/null
  assert_equals "everything but statusLine is unchanged" "$(jq -cS 'del(.statusLine)' "$settings")" \
    '{"permissions":{"allow":["Bash(ls)"]},"spinnerVerbs":{"mode":"append","verbs":["Mine"]},"theme":"dark"}'
  assert_equals "statusLine added" "$(jq -r '.statusLine.type' "$settings")" "command"
  _teardown
}

test_config_install_leaves_invalid_settings_alone() {
  _setup
  local settings="$FAKE_HOME/.claude/settings.json" rc=0
  echo '{not json' > "$settings"
  _configure install >/dev/null 2>&1 || rc=$?
  assert_exit_code "install fails" "1" "$([[ "$rc" != 0 ]] && echo 1 || echo 0)"
  assert_equals "file untouched" "$(cat "$settings")" "{not json"
  _teardown
}

_own_verbs='{"mode":"append","verbs":["Mine"]}'

test_config_spinner_verbs_disable_restores_own_verbs() {
  _setup
  local settings="$FAKE_HOME/.claude/settings.json"
  echo "{\"spinnerVerbs\": $_own_verbs}" > "$settings"
  _configure spinner-verbs enable >/dev/null
  assert_equals "nerdflair's verbs in place" "$(jq -r '.spinnerVerbs.mode' "$settings")" "replace"
  _configure install >/dev/null
  _configure spinner-verbs disable >/dev/null
  assert_equals "own verbs restored" "$(jq -c '.spinnerVerbs' "$settings")" "$_own_verbs"
  _teardown
}

test_config_uninstall_restores_own_verbs() {
  _setup
  local settings="$FAKE_HOME/.claude/settings.json"
  echo "{\"spinnerVerbs\": $_own_verbs}" > "$settings"
  _configure spinner-verbs enable >/dev/null
  _configure uninstall >/dev/null
  assert_equals "own verbs restored" "$(jq -c '.spinnerVerbs' "$settings")" "$_own_verbs"
  _teardown
}

test_config_chime_style_cycles() {
  _setup
  echo '{"chime_style": "BalladPiano"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  _configure chime-style >/dev/null
  assert_equals "next style" "$(_state_field chime_style)" "DelicateBells"
  _configure chime-style WoodenKeys >/dev/null
  _configure chime-style >/dev/null
  assert_equals "wraps after the last style" "$(_state_field chime_style)" "random"
  _teardown
}

# Settings written before 1.0 used bell and audio_* fields.
test_state_migrates_bell_and_audio_fields() {
  _setup
  local case
  for case in both:on:0.3 visual:on:0 audio:off:0.3 off:off:0; do
    echo "{\"bell\": \"${case%%:*}\", \"audio_style\": \"Vibraphone\", \"audio_events\": \"Stop\", \"bell_volume\": \"0.3\"}" > "$FAKE_HOME/.claude/nerdflair/state.json"
    _configure layout compact >/dev/null
    assert_equals "bell ${case%%:*}" "$(_state_field terminal_bell):$(_state_field chime_volume)" "${case#*:}"
  done
  assert_equals "style and events carried over" "$(_state_field chime_style) $(_state_field chime_events)" "Vibraphone Stop"
  _teardown
}

# The bell goes to the terminal of the process that started the hook, found by
# walking up with ps. This ps reports a file as that terminal: the name is
# joined to /dev/, so it climbs back out.
test_bell_rings_terminal_on_attention_events() {
  _setup
  local tty="$TMPDIR_ROOT/tty" bin="$TMPDIR_ROOT/bin" event rang=""
  mkdir "$bin"
  printf '#!/bin/sh\necho "..%s"\n' "$tty" > "$bin/ps"
  chmod +x "$bin/ps"
  echo '{"terminal_bell": "on", "chime_volume": "0"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  for event in Notification PermissionRequest PreCompact SessionStart SessionEnd Stop UserPromptSubmit; do
    : > "$tty"
    PATH="$bin:$PATH" _bell "$event" ring1
    [[ "$(cat "$tty")" == $'\a' ]] && rang+="$event "
  done
  assert_equals "events that ring" "$rang" "Notification PermissionRequest Stop "
  echo '{"terminal_bell": "off", "chime_volume": "0.5"}' > "$FAKE_HOME/.claude/nerdflair/state.json"
  : > "$tty"
  PATH="$bin:$PATH" _bell Notification ring1
  assert_equals "silent when off" "$(cat "$tty")" ""
  _teardown
}

test_bell_plays_each_events_own_chime_at_the_set_volume() {
  _setup
  _capture_plays
  local event n=0 all="Notification PermissionRequest PreCompact SessionStart SessionEnd Stop UserPromptSubmit"
  echo "{\"terminal_bell\": \"off\", \"chime_volume\": \"0.35\", \"chime_style\": \"BalladPiano\", \"chime_events\": \"${all// /,}\", \"chime_long_turn\": \"0\"}" \
    > "$FAKE_HOME/.claude/nerdflair/state.json"
  for event in $all; do
    _bell "$event" "own-$event"
    n=$((n + 1))
    _wait_for_plays "$n" >/dev/null
    assert_equals "$event" "$(tail -1 "$PLAY_LOG")" "--volume 0.35 $PLUGIN_ROOT/assets/audio/BalladPiano/BalladPiano-$event.mp3"
  done
  _teardown
}

# Linux has no afplay; paplay takes a volume from 0 to 65536.
test_play_audio_uses_paplay_without_afplay() {
  _setup
  _capture_plays
  local bin="$TMPDIR_ROOT/bin" tool
  mkdir "$bin"
  for tool in awk nohup; do ln -s "$(command -v "$tool")" "$bin/$tool"; done
  cp "$_AUDIO_STUBS/paplay" "$bin/paplay"
  : > "$TMPDIR_ROOT/chime.mp3"
  (
    source "$PLUGIN_ROOT/scripts/lib.sh"
    PATH="$bin"
    _nf_play_audio "$TMPDIR_ROOT/chime.mp3" 0.5
  )
  _wait_for_plays 1 >/dev/null
  assert_equals "volume scaled for paplay" "$(cat "$PLAY_LOG")" "--volume=32768 $TMPDIR_ROOT/chime.mp3"
  _teardown
}

# With every style but one recently used, the pick can only be that one.
test_bell_random_style_avoids_recent() {
  _setup
  local styles
  styles=$(find "$PLUGIN_ROOT/assets/audio" -mindepth 1 -maxdepth 1 -type d -exec basename {} \; | grep -v '^Vibraphone$' | jq -R . | jq -sc .)
  echo "{\"terminal_bell\": \"off\", \"chime_volume\": \"0\", \"chime_style\": \"random\", \"chime_recent_styles\": $styles}" > "$FAKE_HOME/.claude/nerdflair/state.json"
  _bell SessionStart recent1
  assert_equals "picks the style not used lately" "$(jq -r '.chime' "$FAKE_HOME/.claude/nerdflair/sessions/recent1")" "Vibraphone"
  assert_equals "remembers the last 10" "$(jq -c '[(.chime_recent_styles | length), .chime_recent_styles[-1]]' "$FAKE_HOME/.claude/nerdflair/state.json")" '[10,"Vibraphone"]'
  _teardown
}

_tests=()
while IFS= read -r fn; do
  if (( $# > 0 )); then
    _wanted=false
    for _pattern in "$@"; do [[ "$fn" == *"$_pattern"* ]] && _wanted=true; done
    [[ "$_wanted" == "true" ]] || continue
  fi
  _tests+=("$fn")
done < <(declare -F | awk '{print $3}' | grep '^test_' | sort)
if (( ${#_tests[@]} == 0 )); then
  echo "No test name contains: $*" >&2
  exit 1
fi

_jobs="${JOBS:-}"
if [[ ! "$_jobs" =~ ^[1-9][0-9]*$ ]]; then
  _jobs=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)
  (( _jobs > 8 )) && _jobs=8
fi

_results_dir=$(mktemp -d)
trap 'rm -rf "$_results_dir" "$_AUDIO_STUBS"' EXIT
# Background workers ignore Ctrl-C, so stop them here.
trap 'kill $(jobs -p) 2>/dev/null; exit 130' INT TERM

# Runs one test in a subshell, so a test that exits ends only itself. Writes
# "<passed> <failed>" to <test>.count and the failure messages to <test>.errors.
_run_test() (
  t="$1"
  # Also remove the fixture dir of a test that crashed before its own _teardown.
  trap 'rm -rf "${TMPDIR_ROOT:-}"' EXIT
  _err_file="$_results_dir/$t.err"
  _pass=0
  _fail=0
  _errors=()
  # stderr is captured rather than discarded: with errexit suspended inside the
  # if, a failing command would otherwise vanish silently, so any stderr output
  # counts as a failure and is shown in the summary.
  if ! "$t" 2>"$_err_file" && (( _fail == 0 )); then
    (( _fail++ ))
    _errors+=("FAIL: $t -- returned nonzero")
  elif (( _pass + _fail == 0 )); then
    (( _fail++ ))
    _errors+=("FAIL: $t made no assertions")
  fi
  if [[ -s "$_err_file" ]]; then
    (( _fail++ ))
    _errors+=("FAIL: $t wrote to stderr: $(head -3 "$_err_file" | tr '\n' '|')")
  fi
  (( _fail > 0 )) && printf '%s\n' "${_errors[@]}" > "$_results_dir/$t.errors"
  echo "$_pass $_fail" > "$_results_dir/$t.count"
)

# Each worker walks the whole list and runs the tests no other has claimed.
_worker() {
  local t status
  for t in "${_tests[@]}"; do
    mkdir "$_results_dir/$t.claim" 2>/dev/null || continue
    _run_test "$t" || true
    status="ok"
    if [[ ! -f "$_results_dir/$t.count" ]]; then
      status="FAIL (crashed)"
      echo "0 1" > "$_results_dir/$t.count"
      echo "FAIL: $t -- exited early: $(tail -1 "$_results_dir/$t.err" 2>/dev/null)" > "$_results_dir/$t.errors"
    elif [[ -f "$_results_dir/$t.errors" ]]; then
      status="FAIL"
    fi
    printf '  %-76s%s\n' "$t" "$status"
  done
}

echo "Running ${#_tests[@]} tests, $_jobs at a time..."
echo ""
for (( _w = 0; _w < _jobs; _w++ )); do _worker & done
wait

_total_pass=0
_total_fail=0
for t in "${_tests[@]}"; do
  read -r _p _f < "$_results_dir/$t.count"
  _total_pass=$(( _total_pass + _p ))
  _total_fail=$(( _total_fail + _f ))
done

echo ""
echo "Results: $_total_pass passed, $_total_fail failed"

if (( _total_fail > 0 )); then
  echo ""
  for t in "${_tests[@]}"; do
    [[ -f "$_results_dir/$t.errors" ]] && sed 's/^/  /' "$_results_dir/$t.errors"
  done
  exit 1
fi

exit 0
