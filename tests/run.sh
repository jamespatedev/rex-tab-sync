#!/bin/sh
# Tests for rex-tab-sync against a fake rex (tests/fake-rex) and fake goose and crush CLIs (tests/fake-agent), in a
# throwaway HOME. Needs jq; checks the generated plugins' syntax if node is installed. Usage: tests/run.sh
set -u
root=$(cd "$(dirname "$0")/.." && pwd -P)
bin=$root/bin/rex-tab-sync

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/path" "$tmp/rex" "$tmp/agent" "$tmp/home"
ln -s "$root/tests/fake-rex" "$tmp/path/rex"
ln -s "$root/tests/fake-agent" "$tmp/path/goose"
ln -s "$root/tests/fake-agent" "$tmp/path/crush"
export PATH="$tmp/path:$PATH" FAKE_REX="$tmp/rex" FAKE_AGENT="$tmp/agent" HOME="$tmp/home" REX_BLOCK=block:test
unset XDG_STATE_HOME XDG_CONFIG_HOME CLAUDE_CONFIG_DIR CODEX_HOME GROK_HOOK_EVENT CRUSH_SESSION_ID
settings=$HOME/.claude/settings.json
state=$HOME/.local/state/rex-tab-sync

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
sync() { "$bin" sync "$@"; }
sessions() { printf '%s' "$1" >"$FAKE_AGENT/sessions.json"; }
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
out=$(printf '{"hook_event_name":"UserPromptSubmit","session_id":"g1","session_title":"grok"}' |
  GROK_HOOK_EVENT=user_prompt_submit "$bin" hook claude)
check "Grok Build running Claude's hooks: nothing" "untouched:" "$(tab):$out"
check "no state outside the state dir" "" "$(find "$HOME/.local/state" -mindepth 1 -maxdepth 1 ! -name rex-tab-sync)"

old=$state/claude/old
mkdir -p "${old%/*}" && printf 'window:9\nold\n' >"$old" && touch -t 202001010000 "$old"
rm -f "$state/.pruned"
claude SessionStart s7 >/dev/null
check "a sync prunes old state" "gone" "$([ -e "$old" ] && echo kept || echo gone)"

# ---- sync (the agent-agnostic core) ----------------------------------------------------------------------------------

new_tab window:6 "Window 66666666"
check "sync: first run prints nothing" "" "$(sync --agent pi --session p1)"
set_tab "from rex"
check "sync: prints the tab's new label" "from rex" "$(sync --agent pi --session p1)"
sync --agent pi --session p1 --name "from pi" >/dev/null
check "sync: agent rename renames the tab" "from pi" "$(tab)"
sync --agent pi 2>/dev/null
check "sync: missing --session is an error" "1" "$?"

new_tab window:7 "Window 77777777"
mkdir -p "$state/pi" && printf 'window:7\nold name\n' >"$state/pi/p2"
set_tab "old name"
check "sync: state from 0.1 still works" "" "$(sync --agent pi --session p2 --name "old name")"
sync --agent pi --session p2 --name "newer" >/dev/null
check "sync: ...and sees a rename" "newer" "$(tab)"

# --one-way: the agent can't take a name.
new_tab window:8 "Window 88888888"
sync --agent codex --session c1 --name "codex name" --one-way >/dev/null
check "one-way: a named session names the tab" "codex name" "$(tab)"
set_tab "my tab"
check "one-way: a tab rename prints nothing" "" "$(sync --agent codex --session c1 --name "codex name" --one-way)"
sync --agent codex --session c1 --name "codex name" --one-way >/dev/null
check "one-way: the tab rename stands" "my tab" "$(tab)"
sync --agent codex --session c1 --name "renamed" --one-way >/dev/null
check "one-way: a session rename still names the tab" "renamed" "$(tab)"

# --auto-titles: the agent's own titles stay off the tab.
new_tab window:9 "my label"
auto() { sync --agent opencode --session o1 --auto-titles "$@"; }
check "auto: unnamed session, nothing" "" "$(auto)"
set_tab "renamed early"
check "auto: an untitled session doesn't take the tab's label" "" "$(auto)"
check "auto: the generated title is ignored" "" "$(auto --name "Fix the login bug")"
check "auto: ...and stays off the tab" "renamed early" "$(tab)"
check "auto: steady with the generated title" "" "$(auto --name "Fix the login bug")"
set_tab "auth"
check "auto: a titled session takes a tab rename" "auth" "$(auto --name "Fix the login bug")"
check "auto: steady after adopting" "" "$(auto --name "auth")"
auto --name "user rename" >/dev/null
check "auto: a later rename reaches the tab" "user rename" "$(tab)"
new_tab window:10 "Window 10101010"
sync --agent opencode --session o2 --auto-titles --name "already titled" >/dev/null
check "auto: a session first seen titled names the tab" "already titled" "$(tab)"

# ---- other hook adapters ---------------------------------------------------------------------------------------------

# Codex: the name is the last thread_name for the session in session_index.jsonl.
mkdir -p "$HOME/.codex"
printf '%s\n' '{"id":"x1","thread_name":"first","updated_at":"t"}' '{"id":"other","thread_name":"no","updated_at":"t"}' \
  '{"id":"x1","thread_name":"codex thread","updated_at":"t"}' >"$HOME/.codex/session_index.jsonl"
codex() { jq -cn --arg e "$1" --arg s "$2" '{hook_event_name: $e, session_id: $s}' | "$bin" hook codex; }
new_tab window:11 "Window 11111111"
check "codex: prints nothing" "" "$(codex SessionStart x1)"
check "codex: the thread name names the tab" "codex thread" "$(tab)"
set_tab "tab name"
codex UserPromptSubmit x1 >/dev/null
check "codex: a tab rename stands" "tab name" "$(tab)"

# Qwen: SESSION.title.json next to the transcript; only manual titles count.
mkdir -p "$HOME/.qwen/projects/p/chats"
transcript=$HOME/.qwen/projects/p/chats/q1.jsonl
qwen() { jq -cn --arg s "$1" --arg t "$transcript" '{hook_event_name: "UserPromptSubmit", session_id: $s, transcript_path: $t}' |
  "$bin" hook qwen; }
new_tab window:12 "Window 12121212"
printf '{"version":1,"displayName":"auto one","source":"auto"}' >"$HOME/.qwen/projects/p/chats/q1.title.json"
check "qwen: prints nothing" "" "$(qwen q1)"
check "qwen: an auto title stays off the tab" "Window 12121212" "$(tab)"
printf '{"version":1,"displayName":"qwen manual","source":"manual"}' >"$HOME/.qwen/projects/p/chats/q1.title.json"
qwen q1 >/dev/null
check "qwen: a manual title names the tab" "qwen manual" "$(tab)"

# Droid: session_title on UserPromptSubmit; the transcript's first line on SessionStart.
mkdir -p "$HOME/.factory/sessions/d"
printf '%s\n' '{"type":"session_start","id":"d1","title":"droid title","isSessionTitleManuallySet":true}' \
  >"$HOME/.factory/sessions/d/d1.jsonl"
new_tab window:13 "Window 13131313"
out=$(jq -cn '{hook_event_name: "SessionStart", session_id: "d1", source: "startup",
  transcript_path: "~/.factory/sessions/d/d1.jsonl"}' | "$bin" hook droid)
check "droid: SessionStart reads the title from the transcript" ":droid title" "$out:$(tab)"
jq -cn '{hook_event_name: "UserPromptSubmit", session_id: "d1", session_title: "droid renamed"}' | "$bin" hook droid
check "droid: session_title names the tab" "droid renamed" "$(tab)"

# Goose: names from `goose session list`; only user-set ones count; tab renames applied with `goose session rename`.
goose() { jq -cn --arg s "$1" '{session_id: $s}' | "$bin" hook goose; }
new_tab window:14 "Window 14141414"
sessions '[{"id":"g1","name":"generated","user_set_name":false}]'
goose g1
check "goose: a generated name stays off the tab" "Window 14141414" "$(tab)"
set_tab "goose tab"
goose g1
check "goose: a tab rename renames the session" "goose tab:true" \
  "$(jq -r '.[0] | "\(.name):\(.user_set_name)"' "$FAKE_AGENT/sessions.json")"
sessions '[{"id":"g1","name":"goose renamed","user_set_name":true}]'
goose g1
check "goose: a session rename names the tab" "goose renamed" "$(tab)"
goose not-a-goose-session
check "goose: unknown sessions are ignored" "gone" "$([ -e "$state/goose/not-a-goose-session" ] && echo kept || echo gone)"

# Crush: titles from `crush session show`, set with `crush session rename`; crush titles sessions itself.
crush() { CRUSH_SESSION_ID=$1 "$bin" hook crush; }
new_tab window:15 "my crush tab"
sessions '[{"id":"k1","title":"New Session"}]'
crush k1
set_tab "renamed before the first prompt"
crush k1
check "crush: an untitled session isn't renamed" "New Session" "$(jq -r '.[0].title' "$FAKE_AGENT/sessions.json")"
sessions '[{"id":"k1","title":"Generated title"}]'
crush k1
check "crush: the generated title stays off the tab" "renamed before the first prompt" "$(tab)"
set_tab "crush tab"
crush k1
check "crush: a tab rename renames the session" "crush tab" "$(jq -r '.[0].title' "$FAKE_AGENT/sessions.json")"
sessions '[{"id":"k1","title":"crush renamed"}]'
crush k1
check "crush: a session rename names the tab" "crush renamed" "$(tab)"

# ---- debug log -------------------------------------------------------------------------------------------------------

log=$state/debug.log
"$bin" debug on >/dev/null
check "debug on" "on: $log" "$("$bin" debug)"
new_tab window:20 "debug tab"
sync --agent claude --session dbg --name "dbg name" >/dev/null
check "the log says what a sync saw and did" "yes" "$(grep -q \
  "claude dbg: name 'dbg name', tab window:20 'debug tab', last synced never '' '', auto '' -> renamed the tab to 'dbg name'" \
  "$log" && echo yes)"
env REX_BLOCK= "$bin" sync --agent claude --session dbg --name x
check "the log says why nothing synced" "yes" "$(tail -n 1 "$log" | grep -q 'not in a Rex pane' && echo yes)"
printf 'x\n' | "$bin" hook claude
check "the log says the hook's input was bad" "yes" \
  "$(tail -n 1 "$log" | grep -q "claude ?: the hook's input isn't JSON" && echo yes)"
awk 'BEGIN { for (i = 0; i < 30000; i++) print "old line, long enough to make the log go over its limit" }' >"$log"
rm -f "$state/.pruned"
sync --agent claude --session dbg --name "dbg name" >/dev/null
check "a big log is trimmed (to 2000 lines, then this sync's)" "2001" "$(($(wc -l <"$log")))"
"$bin" debug off >/dev/null
check "debug off deletes the log" "gone" "$([ -e "$log" ] && echo kept || echo gone)"
sync --agent claude --session dbg --name "dbg name 2" >/dev/null
check "no log while off" "gone" "$([ -e "$log" ] && echo kept || echo gone)"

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
check "--purge deletes the state" "gone" "$([ -e "$state/claude" ] && echo kept || echo gone)"

rm "$settings"
"$bin" install claude >/dev/null
check "install creates settings.json" "2" "$(jq '.hooks | length' "$settings")"
printf '{broken' >"$settings"
"$bin" install claude 2>/dev/null
check "install refuses invalid JSON" "1:{broken" "$?:$(cat "$settings")"
rm "$settings"

"$bin" install nope 2>/dev/null
check "unknown agent is an error" "1" "$?"
out=$("$bin" install gemini 2>&1)
check "unsupported agent says why" "1:yes" "$?:$(printf '%s' "$out" | grep -q "Gemini CLI can't be supported yet" && echo yes)"

# Every agent with an adapter installs, shows in status, and uninstalls cleanly. The plugins' syntax is checked with
# Node's stripTypeScriptTypes (Node 22.13 or later), if it's there; CI sets REQUIRE_NODE so it must be.
node_ts=$(node -e 'process.exit(require("node:module").stripTypeScriptTypes ? 0 : 1)' 2>/dev/null && echo 1)
[ -n "$node_ts" ] || [ -z "${REQUIRE_NODE:-}" ] || check "node with stripTypeScriptTypes" "yes" "no"
agents=$("$bin" agents | awk '$0 !~ /not supported/ { print $1 }')
check "agents lists eleven adapters" "11" "$(echo "$agents" | wc -l | tr -d ' ')"
# shellcheck disable=SC2086 # a list of names
"$bin" install $agents >/dev/null
check "install several agents at once" "0" "$?"
check "codex hooks" "2" "$(jq '.hooks | length' "$HOME/.codex/hooks.json")"
check "qwen hooks" "2" "$(jq '.hooks | length' "$HOME/.qwen/settings.json")"
check "droid hooks" "2" "$(jq '.hooks | length' "$HOME/.factory/settings.json")"
check "goose plugin" "SessionStart UserPromptSubmit" \
  "$(jq -r '.hooks | keys | join(" ")' "$HOME/.agents/plugins/rex-tab-sync/hooks/hooks.json")"
check "crush hooks" "2" "$(grep -c '^hook add .* --name rex-tab-sync' "$HOME/.config/crush/crushrc")"
for f in "$HOME/.pi/agent/extensions/rex-tab-sync.ts" "$HOME/.omp/agent/extensions/rex-tab-sync.ts" \
  "$HOME/.config/opencode/plugins/rex-tab-sync/tui.ts" "$HOME/.config/kilo/plugin/rex-tab-sync.ts" \
  "$HOME/.config/amp/plugins/rex-tab-sync.ts"; do
  check "plugin written: ${f#"$HOME"/}" "yes" "$(grep -q "const BIN: string = \"$root/bin/rex-tab-sync\"" "$f" && echo yes)"
  if [ -n "$node_ts" ]; then
    # Strip the types (which fails on bad TypeScript), then check the JavaScript left.
    out=$(node --no-warnings -e 'const fs = require("fs"), { stripTypeScriptTypes } = require("node:module")
      fs.writeFileSync(process.argv[2], stripTypeScriptTypes(fs.readFileSync(process.argv[1], "utf8")))' \
      "$f" "$tmp/check.mjs" 2>&1 && node --check "$tmp/check.mjs" 2>&1)
    check "plugin parses: ${f#"$HOME"/}" "" "$out"
  fi
done
check "omp gets its own agent name" "yes" \
  "$(grep -q 'const AGENT: string = "omp"' "$HOME/.omp/agent/extensions/rex-tab-sync.ts" && echo yes)"
check "status shows every adapter installed" "0" "$("$bin" status | grep -c 'not installed')"
check "status: nothing out of date" "0" "$("$bin" status | grep -c 'out of date')"
installed() { cat "$settings" "$HOME/.config/crush/crushrc" "$HOME/.config/kilo/plugin/rex-tab-sync.ts" \
  "$HOME/.agents/plugins/rex-tab-sync/hooks/hooks.json"; }
printf '// edited\n' >>"$HOME/.config/kilo/plugin/rex-tab-sync.ts"
sed 's/--timeout 5/--timeout 9/' "$HOME/.config/crush/crushrc" >"$tmp/crushrc" && cat "$tmp/crushrc" >"$HOME/.config/crush/crushrc"
before=$(installed)
check "status: a changed plugin and crushrc are out of date" "crush kilo" \
  "$("$bin" status | awk '/out of date/ { sub(":", "", $1); print $1 }' | sort | tr '\n' ' ' | sed 's/ $//')"
check "status changes nothing" "$before" "$(installed)"
check "status: hooks from another copy of the script are out of date" "claude codex crush droid goose qwen" \
  "$("$tmp/moved/rex-tab-sync" status 2>/dev/null | awk '/out of date/ { sub(":", "", $1); print $1 }' | sort | tr '\n' ' ' | sed 's/ $//')"
"$bin" install crush kilo >/dev/null
check "install brings them up to date" "0" "$("$bin" status | grep -c 'out of date')"
before=$(cat "$HOME/.config/crush/crushrc" "$HOME/.config/kilo/plugin/rex-tab-sync.ts")
"$bin" install crush kilo >/dev/null
check "reinstall changes nothing" "$before" "$(cat "$HOME/.config/crush/crushrc" "$HOME/.config/kilo/plugin/rex-tab-sync.ts")"

printf 'other plugin\n' >"$HOME/.config/amp/plugins/rex-tab-sync.ts"
"$bin" install amp 2>/dev/null
check "install won't overwrite a file it didn't write" "1:other plugin" \
  "$?:$(cat "$HOME/.config/amp/plugins/rex-tab-sync.ts")"
printf '%s\n' 'source ~/other.sh' >"$HOME/.config/crush/crushrc.keep"
{ cat "$HOME/.config/crush/crushrc.keep"; cat "$HOME/.config/crush/crushrc"; } >"$HOME/.config/crush/crushrc.new"
mv "$HOME/.config/crush/crushrc.new" "$HOME/.config/crush/crushrc"

# shellcheck disable=SC2086
"$bin" uninstall $agents >/dev/null
check "uninstall removes every adapter" "11" "$("$bin" status | grep -c 'not installed')"
check "uninstall leaves a file it didn't write" "other plugin" "$(cat "$HOME/.config/amp/plugins/rex-tab-sync.ts")"
check "uninstall keeps the rest of crushrc" "source ~/other.sh" "$(cat "$HOME/.config/crush/crushrc")"
check "uninstall removes OpenCode's plugin folder" "gone" \
  "$([ -e "$HOME/.config/opencode/plugins/rex-tab-sync" ] && echo kept || echo gone)"

printf '%d passed, %d failed\n' "$pass" "$fail"
[ "$fail" -eq 0 ]
