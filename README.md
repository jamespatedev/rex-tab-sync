# rex-tab-sync

Keep [Rex](https://www.superlogical.com/rex) tab names and coding-agent session names in sync, both ways.

Rename the session in the agent (Claude Code's `/rename`) and its Rex tab takes the name; rename the tab in Rex and
the session takes it. Supported agents: **Claude Code**. The core is agent-agnostic (see [Other agents](#other-agents)).

## Install

Needs Rex, `jq`, and a POSIX shell (macOS or Linux).

```sh
git clone https://github.com/jamesfpate/rex-tab-sync.git
ln -s "$PWD/rex-tab-sync/bin/rex-tab-sync" ~/.local/bin/   # or anywhere on PATH
rex-tab-sync install claude
```

`install claude` adds a `SessionStart` and a `UserPromptSubmit` hook to `~/.claude/settings.json` (or
`$CLAUDE_CONFIG_DIR/settings.json`), leaving everything else in it alone. It's safe to rerun, and running it from a new
location replaces the old hooks. Restart running Claude Code sessions to pick it up.

```sh
rex-tab-sync status                   # hooks installed? this pane's tab and the sessions synced to it
rex-tab-sync uninstall claude         # remove the hooks
rex-tab-sync uninstall claude --purge # and delete the sync state
```

## How it behaves

| You do | What happens |
| --- | --- |
| `/rename` in Claude Code | The tab takes the name at your next prompt. |
| Rename the tab in Rex | The session takes the name at your next prompt. |
| Start with `claude -n NAME` or resume a named session | The tab takes the name right away. |
| Rename both before the next prompt | The tab's name wins. |
| Start an unnamed session in a tab | Nothing: the tab's existing label is never pushed to a new session, so Rex's default labels (`Window 1a2b3c4d`) don't become session names. Rename either side to start syncing. |

Why the next prompt: Claude Code has no hook that fires on `/rename`, and nothing outside a running session can rename
it. A `UserPromptSubmit` hook can read the session's custom title (`session_title`) and set it (`sessionTitle`), so
that's where the sync happens. AI-generated session titles aren't custom titles and are never synced.

Outside a Rex pane, or if Rex isn't running, the hooks do nothing. They never block or fail a prompt.

## How it works

Each sync compares three names: the session's, the tab's label, and the last name synced for that session (kept in
`~/.local/state/rex-tab-sync/AGENT/SESSION_ID`, or under `$XDG_STATE_HOME`). Whichever side differs from the last
synced name changed, and is pushed to the other: `rex window rename` for the tab, the agent's own mechanism for the
session. The tab is the Rex window holding the agent's pane (`$REX_BLOCK`). State for sessions unseen for 30 days is
pruned.

## Limits

- **Not instant.** See above. Rex could make the agent-to-tab direction instant by letting a tab follow its focused
  pane's terminal title, which Claude Code sets to the session's name.
- **One agent per tab.** Two agent sessions in one tab each push their own name to it, and a tab rename renames both.
- **Rex preview.** It reads `rex block inspect` and `rex session inspect` JSON, which may change between preview
  releases.

## Other agents

An agent needs an adapter that, from its own hooks or plugin API, calls the core with the session's current name and
applies any name it prints:

```sh
rex-tab-sync sync --agent AGENT --session SESSION_ID --name "CURRENT NAME"
# Renames the tab if the session's name changed; prints the tab's label if the tab was renamed.
```

An agent that can report its name but not set it still gets one-way sync (agent to tab). Adapters for OpenCode, Pi,
oh-my-pi and Codex depend on what each lets a plugin or hook read and set; not done yet.

## Development

```sh
task test   # tests/run.sh: against a fake rex, in a throwaway HOME
task lint   # shellcheck
```

## License

[Apache 2.0](LICENSE)
