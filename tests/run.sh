#!/bin/sh
# Tests for rex-tab-sync against a fake rex (tests/fake-rex), in a throwaway HOME. Needs jq. Usage: tests/run.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd -P)
bin=$root/bin/rex-tab-sync

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/path" "$tmp/rex" "$tmp/home"
ln -s "$root/tests/fake-rex" "$tmp/path/rex"
export PATH="$tmp/path:$PATH" FAKE_REX="$tmp/rex" HOME="$tmp/home" REX_BLOCK=block:test
unset XDG_STATE_HOME CLAUDE_CONFIG_DIR
settings=$HOME/.claude/settings.json

pass=0 fail=0
check() { # check DESCRIPTION EXPECTED ACTUAL
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'FAIL: %s\n  expected: %s\n  actual:   %s\n' "$1" "$2" "$3"
  fi
}
tab() { cat "$FAKE_REX/label"; }
set_tab() { printf '%s' "$1" >"$FAKE_REX/label"; }
new_tab() { printf '%s' "$1" >"$FAKE_REX/window" && set_tab "$2"; }
# claude EVENT SESSION [TITLE] [SOURCE]: runs the Claude hook and prints the title it sets, if any. Shaped like Claude
# Code's input: `session_title` only when set, `source` only on SessionStart.
claude() {
  jq -cn --arg e "$1" --arg s "$2" --arg t "${3-}" --arg src "${4-startup}" \
    '{hook_event_name: $e, session_id: $s}
      + (if $e == "SessionStart" then {source: $src} else {} end)
      + (if $t == "" then {} else {session_title: $t} end)' |
    "$bin" hook claude | jq -r '.hookSpecificOutput.sessionTitle // empty'
}
prompt() { claude UserPromptSubmit "$@"; }

# ---- Claude hook -----------------------------------------------------------------------------------------------------

new_tab window:1 "Window 1a2b3c4d"
check "unnamed session doesn't take a default label" "" "$(claude SessionStart s1)"
check "tab label left alone" "Window 1a2b3c4d" "$(tab)"
check "nothing changed, nothing to do" "" "$(prompt s1)"

set_tab "fix auth"
check "tab rename names the session" "fix auth" "$(prompt s1)"
check "session took it, nothing more to do" "" "$(prompt s1 "fix auth")"

check "/rename renames the tab (no session output)" "" "$(prompt s1 "auth-refactor")"
check "tab has the session's name" "auth-refactor" "$(tab)"
check "steady" "" "$(prompt s1 "auth-refactor")"

set_tab "from tab"
check "both renamed: the tab wins" "from tab" "$(prompt s1 "from claude")"

new_tab window:2 "Window 99999999"
check "resumed named session names a new tab" "" "$(claude SessionStart s2 "resumed" resume)"
check "tab renamed on resume" "resumed" "$(tab)"

set_tab "new tab name"
check "SessionStart on /clear does nothing" "" "$(claude SessionStart s3 "" clear)"
check "tab untouched by /clear" "new tab name" "$(tab)"

new_tab window:3 "start"
prompt s4 >/dev/null
# shellcheck disable=SC2016 # a literal $ in a label
set_tab 'quotes "and" $dollars & more'
# shellcheck disable=SC2016
check "odd characters survive" 'quotes "and" $dollars & more' "$(prompt s4)"

new_tab window:4 "Window 44444444"
prompt s5 "named" >/dev/null
check "a named session's first prompt names the tab" "named" "$(tab)"

new_tab window:5 "untouched"
check "outside a Rex pane: nothing" "" "$(REX_BLOCK='' prompt s6 "x")"
check "outside a Rex pane: tab untouched" "untouched" "$(tab)"
touch "$FAKE_REX/down"
out=$(printf '{"hook_event_name":"UserPromptSubmit","session_id":"s6","session_title":"x"}' | "$bin" hook claude 2>&1)
check "Rex not running: exits 0 silently" "0:" "$?:$out"
rm "$FAKE_REX/down"
out=$(printf 'not json' | "$bin" hook claude 2>&1)
check "bad input: exits 0 silently" "0:" "$?:$out"
check "path-like session IDs are ignored" "" "$(prompt ../escape "x")"
check "no state outside the state dir" "" "$(find "$HOME/.local/state" -mindepth 1 -maxdepth 1 ! -name rex-tab-sync)"

old=$HOME/.local/state/rex-tab-sync/claude/old
mkdir -p "${old%/*}" && printf 'window:9\nold\n' >"$old" && touch -t 202001010000 "$old"
claude SessionStart s7 >/dev/null
check "SessionStart prunes old state" "gone" "$([ -e "$old" ] && echo kept || echo gone)"

# ---- sync (the agent-agnostic core) ----------------------------------------------------------------------------------

new_tab window:6 "Window 66666666"
check "sync: first run prints nothing" "" "$("$bin" sync --agent pi --session p1)"
set_tab "from rex"
check "sync: prints the tab's new label" "from rex" "$("$bin" sync --agent pi --session p1)"
"$bin" sync --agent pi --session p1 --name "from pi" >/dev/null
check "sync: agent rename renames the tab" "from pi" "$(tab)"
"$bin" sync --agent pi 2>/dev/null
check "sync: missing --session is an error" "1" "$?"

# ---- install / uninstall ---------------------------------------------------------------------------------------------

mkdir -p "$HOME/.claude"
cat >"$settings" <<'EOF'
{"model": "opus", "hooks": {"UserPromptSubmit": [{"hooks": [{"type": "command", "command": "other-tool"}]}]}}
EOF
"$bin" install claude >/dev/null
cmd="\"$root/bin/rex-tab-sync\" hook claude"
check "install adds both hooks" "SessionStart UserPromptSubmit" \
  "$(jq -r --arg c "$cmd" '[.hooks | to_entries[] | select(any(.value[].hooks[]; .command == $c)) | .key] | sort | join(" ")' "$settings")"
check "install keeps other hooks and settings" "other-tool opus" \
  "$(jq -r '"\(.hooks.UserPromptSubmit[0].hooks[0].command) \(.model)"' "$settings")"
before=$(cat "$settings")
"$bin" install claude >/dev/null
check "install is idempotent" "$before" "$(cat "$settings")"

mkdir "$tmp/moved" && cp "$bin" "$tmp/moved/rex-tab-sync"
"$tmp/moved/rex-tab-sync" install claude >/dev/null
check "reinstall from another path replaces the old hooks" "2 0" \
  "$(jq -r --arg old "$cmd" '[[.. | .command? // empty | select(test("rex-tab-sync"))] | length,
    ([.. | .command? // empty | select(. == $old)] | length)] | join(" ")' "$settings")"

"$bin" uninstall claude --purge >/dev/null
check "uninstall leaves only other hooks" '{"UserPromptSubmit":[{"hooks":[{"type":"command","command":"other-tool"}]}]}' \
  "$(jq -c .hooks "$settings")"
check "--purge deletes the state" "gone" "$([ -e "$HOME/.local/state/rex-tab-sync/claude" ] && echo kept || echo gone)"

rm "$settings"
"$bin" install claude >/dev/null
check "install creates settings.json" "2" "$(jq '.hooks | length' "$settings")"
printf '{broken' >"$settings"
"$bin" install claude 2>/dev/null
check "install refuses invalid JSON" "1:{broken" "$?:$(cat "$settings")"

"$bin" install nope 2>/dev/null
check "unknown agent is an error" "1" "$?"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
