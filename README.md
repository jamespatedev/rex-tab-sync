# rex-tab-sync

Keep [Rex](https://www.superlogical.com/rex) tab names and coding-agent session names in sync, both ways where the agent
allows.

Rename the session in the agent (Claude Code's `/rename`, Pi's `/name`, ...) and its Rex tab takes the name; rename
the tab in Rex and the session takes it. Eleven agents have adapters: see [Agents](#agents).

Status: only Claude Code has been tried end to end. The other adapters were built from each agent's docs and source
(December 2026) and tested against stand-ins: see the Tried column in [Agents](#agents).

## Install

Needs Rex, `jq`, and a POSIX shell (macOS or Linux).

```sh
git clone https://github.com/jamespatedev/rex-tab-sync.git
ln -s "$PWD/rex-tab-sync/bin/rex-tab-sync" ~/.local/bin/   # or anywhere on PATH
rex-tab-sync install claude pi opencode                    # the agents you use
```

`install` adds the agent's hooks to its config file, or writes a plugin into its plugin folder, leaving everything
else alone (the table below says where). It's safe to rerun, and running it from a new location replaces the old
copy. Restart running sessions of that agent to pick it up; `install` says if the agent needs anything else.

```sh
rex-tab-sync agents                     # the agents and what syncs for each
rex-tab-sync status                     # what's installed; this pane's tab and the sessions synced to it
rex-tab-sync uninstall pi               # remove the adapter
rex-tab-sync uninstall pi --purge       # and delete the sync state
```

### Updating

```sh
git -C path/to/rex-tab-sync pull
rex-tab-sync status                     # marks adapters that are out of date
rex-tab-sync install claude pi          # rerun for the ones it marks
```

Hooks run the script in your clone, so most changes apply as soon as you pull. Plugins, and the hook settings
`install` writes, are copies: `status` marks any that differ from what `install` would write now (a newer plugin, or
a clone that moved), and rerunning `install` updates them. Then restart those agents. See [CHANGELOG.md](CHANGELOG.md)
for what changed.

## Agents

"Next prompt" means the change reaches the other side when you next send a prompt in that session; "at once" means
the agent reports renames as they happen. "Tried" is the last version tried in a real Rex pane; "no" means built from
the agent's docs and source and tested against a stand-in only, so expect rough edges and please
[report them](https://github.com/jamespatedev/rex-tab-sync/issues/new/choose).

| Agent | `install` | Agent → tab | Tab → agent | Through | Tried | |
| --- | --- | --- | --- | --- | --- | --- |
| [Claude Code](https://code.claude.com/docs/en/hooks) | `claude` | next prompt | next prompt | hooks in `~/.claude/settings.json` | 0.1.0 | Custom titles only (`/rename`, `-n`); AI-generated titles never sync. |
| [Codex CLI](https://learn.chatgpt.com/docs/hooks) | `codex` | next prompt | no | hooks in `~/.codex/hooks.json` | no | Trust the hooks in Codex's `/hooks`, or Codex skips them. |
| [Qwen Code](https://qwenlm.github.io/qwen-code-docs/en/users/features/hooks) | `qwen` | next prompt | no | hooks in `~/.qwen/settings.json` | no | `/rename` titles only, not generated ones. |
| [Factory Droid](https://docs.factory.com/reference/hooks-reference) | `droid` | next prompt | no | hooks in `~/.factory/settings.json` | no | `/rename` titles only. |
| [Pi](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/extensions.md) | `pi` | at once | next prompt | extension in `~/.pi/agent/extensions/` | no | `/name`, `pi -n`. |
| [oh-my-pi](https://github.com/can1357/oh-my-pi/blob/main/docs/extensions.md) | `omp` | next prompt | next prompt | extension in `~/.omp/agent/extensions/` | no | `/rename` titles only. Set `title.icons` to `boring`, or `/rename`'s icon prefix syncs too. |
| [OpenCode](https://opencode.ai/docs/build/plugins/cli/) 2.x | `opencode` | at once | next prompt | TUI plugin in `~/.config/opencode/plugins/rex-tab-sync/` | no | Generated titles stay off the tab (below). Turn off OpenCode's terminal title. |
| [Kilo CLI](https://kilo.ai/docs/automate/extending/plugins) | `kilo` | at once | next prompt | plugin in `~/.config/kilo/plugin/` | no | Generated titles stay off the tab. Not with `kilo daemon`. Set `KILO_DISABLE_TERMINAL_TITLE=1`. |
| [Amp](https://ampcode.com/manual/plugin-api) | `amp` | at once | next prompt | plugin in `~/.config/amp/plugins/` | no | Generated titles stay off the tab. Renames with `amp threads rename`. Local executor only. |
| [Crush](https://github.com/charmbracelet/crush/blob/main/docs/integrations/hooks/index.md) | `crush` | next prompt | next prompt | hooks in `~/.config/crush/crushrc` | no | Generated titles stay off the tab. Renames with `crush session rename`; an open TUI shows it when it next loads the session. |
| [Goose](https://github.com/aaif-goose/goose/blob/main/documentation/docs/guides/context-engineering/hooks.md) | `goose` | next prompt | next prompt | plugin in `~/.agents/plugins/rex-tab-sync/` | no | Names you set only (`goose session -n`, `goose session rename`); the goose CLI doesn't show them. |

Config paths follow `CLAUDE_CONFIG_DIR`, `CODEX_HOME` and `XDG_CONFIG_HOME` where the agent does.

### Not supported

| Agent | Why |
| --- | --- |
| [Antigravity CLI](https://antigravity.google/docs/hooks) (`agy`) | Hooks don't get the conversation's title, and nothing renames one. Its window-`title` command does get it (`conversation_title`), but that command sets the window title itself. |
| [Gemini CLI](https://geminicli.com/docs/hooks/reference) | Sessions have no names, only AI summaries. (Individual accounts moved to Antigravity in June 2026.) |
| [Grok Build](https://docs.grok.com/build/features/hooks) (was Cursor CLI) | Hooks don't get the session's name or set it; Grok shows the name in its terminal title. It also runs the hooks in `~/.claude/settings.json`; the Claude adapter ignores them there. The legacy `cursor-agent` has the same gaps. |
| [GitHub Copilot CLI](https://docs.github.com/en/copilot/reference/hooks-configuration) | Hooks don't get the name (`--name`, `/rename`); only the status-line command does. Renaming from outside needs the experimental SDK. |
| [Kiro CLI](https://kiro.dev/docs/hooks) | Hooks get no title and can't set one; `/sessions rename` works only in the session. |
| [Aider](https://aider.chat/docs/config/options.html) | No sessions, names or hooks. |

## How it behaves

| You do | What happens |
| --- | --- |
| Rename the session in the agent | The tab takes the name, at once or at your next prompt (see the table). |
| Rename the tab in Rex | The session takes the name at your next prompt. For agents that can't take a name (Codex, Qwen, Droid), the tab keeps it until you rename the session. |
| Start or resume a named session | The tab takes the name right away. |
| Rename both before the next sync | The tab's name wins. |
| Start an unnamed session in a tab | Nothing: the tab's existing label is never pushed to a new session, so Rex's default labels (`Window 1a2b3c4d`) don't become session names. Rename either side to start syncing. |

Why the next prompt: most agents run hooks only at session start and before each prompt, and nothing outside a
running session can rename it. Where an agent reports renames (Pi, OpenCode, Kilo, Amp), the tab follows at once; the
other direction still waits for a prompt, since nothing tells the agent the tab changed.

**Agents that title sessions themselves.** OpenCode, Kilo, Amp and Crush give a new session a generated title after
its first prompt, stored like one you set. For them, the first title a session gets after rex-tab-sync has seen it
untitled counts as generated: it never reaches the tab, and an untitled session doesn't take the tab's label (the
agent would overwrite it). Names set after that sync both ways. Two edges: a session rex-tab-sync first sees already
titled (from before installing, or titled outside Rex) counts as named, and a rename before the first prompt is taken
for the generated title (rename again). Claude Code, Qwen, Droid, oh-my-pi and Goose mark which titles are the user's,
so only those sync. Pi and Codex (local threads) don't generate titles.

Outside a Rex pane, or if Rex isn't running, the adapters do nothing. They never block or fail a prompt, and print
nothing the agent would pass to the model.

## How it works

Every adapter calls the core, `rex-tab-sync sync`, with the session's ID and current name:

```sh
rex-tab-sync sync --agent AGENT --session SESSION_ID --name "CURRENT NAME" [--one-way] [--auto-titles]
# Renames the tab if the session's name changed; prints the tab's label if the tab was renamed and the session
# should take it. --one-way: the agent can't take a name, never print one. --auto-titles: see above.
```

It compares the session's name and the tab's label (`rex block inspect`, `rex session inspect`) with what it last
synced for that session, kept in `~/.local/state/rex-tab-sync/AGENT/SESSION_ID` (or under `$XDG_STATE_HOME`). The side
that changed is pushed to the other: `rex window rename` for the tab, the adapter for the session. The tab is the Rex
window holding the agent's pane (`$REX_BLOCK`). State for sessions unseen for 30 days is pruned.

The adapters are of three kinds, all in `bin/rex-tab-sync` or generated from `adapters/`:

- **Hooks** (`rex-tab-sync hook AGENT`): Claude Code, Codex, Qwen and Droid have Claude-style JSON hooks; Crush and
  Goose run hooks too, and read and rename sessions with their own CLIs. Where the hook input lacks the name, the hook
  reads it where the agent keeps it (Codex's `session_index.jsonl`, Qwen's `.title.json`, Droid's transcript).
- **Plugins** (`adapters/*.ts`): Pi and oh-my-pi extensions, an OpenCode TUI plugin, a Kilo plugin and an Amp plugin.
  `install` writes them with this script's path filled in; they run inside the agent and call `rex-tab-sync sync`.
- `install` marks what it writes ("Generated by rex-tab-sync"), and `uninstall` only removes what carries the mark.

An agent that can report its name but not set it gets one-way sync (`--one-way`).

## Limits

- **Not instant**, mostly. See above. Rex could make the agent-to-tab direction instant for every agent by letting a
  tab follow its focused pane's terminal title: Claude Code, Codex, Pi, oh-my-pi, Qwen, Droid, Copilot and Grok put
  the session's name there.
- **One agent per tab.** Two agent sessions in one tab each push their own name to it, and a tab rename renames both.
- **Terminal titles.** OpenCode and Kilo set their own; turn them off (see the table) so they don't compete.
- **Rex preview.** It reads `rex block inspect` and `rex session inspect` JSON, which may change between preview
  releases.

## Troubleshooting

Hooks and plugins stay silent when they can't sync, so the agent never stalls or shows errors over them. To see why a
rename didn't carry over:

```sh
rex-tab-sync status       # in that pane: the adapter installed and current, the tab, the sessions synced to it
rex-tab-sync debug on     # log every sync: what it saw and what it did
                          # then restart the agent, rename again, send a prompt
rex-tab-sync debug off    # stop, and delete the log
```

The log (`status` shows where) gets a line per sync, such as `claude 1f2e…: name 'auth', tab window:3 'fix auth',
last synced window:3 'fix auth' 'fix auth', auto '' -> renamed the tab to 'auth'`, or the reason it stopped early:
not in a Rex pane, `rex` not on PATH, Rex not answering. No line at all means the agent didn't run the adapter: check
`status` and the agent's row in [Agents](#agents) (Codex skips hooks you haven't trusted, for one). It keeps the last
2,000 lines or so.

To report a bug, [open an issue](https://github.com/jamespatedev/rex-tab-sync/issues/new/choose) with the agent's
version, `status`, and the log lines. The log has session IDs and names; trim anything private.

## Development

```sh
task test   # tests/run.sh: against a fake rex and fake goose/crush (tests/fake-agent), in a throwaway HOME;
            # also checks the generated plugins parse, if node is installed
task lint   # shellcheck
task docs   # tests/check-agent-docs.sh: every agent's docs page still loads (network)
```

CI ([.github/workflows/test.yml](.github/workflows/test.yml)) runs the lint and the tests on Linux and macOS for every
push and pull request, and `task docs` every Monday.

## Maintenance

Instructions for whoever keeps this repo current, person or agent: mainly the agent list. Coding-agent CLIs change
their hooks and plugin APIs often, and a wrong adapter means a name that never syncs, or a hook that writes into the
model's context. They also add what an unsupported agent is missing. Check about once a month, when an agent ships a
major version, or when an adapter stops syncing.

1. Run `task docs`. For a page that no longer answers 200, find the agent's current page for hooks or plugins, on its
   own site or repo, not a mirror.
2. For each supported agent, read its page (and changelog; the source when the docs are thin) and compare with its
   adapter (`bin/rex-tab-sync`, `adapters/`):
   - the config file and its shape (`json_file`, `plugin_file`, `GOOSE_DIR`, `CRUSHRC`), and the events used;
   - where the session ID and name come from, and whether the agent still tells names the user set from generated
     ones (if it starts to, drop `--auto-titles` for it);
   - how a name is set (hook output, plugin API, CLI), and whether hook stdout reaches the model (those adapters print
     nothing);
   - whether the tool still exists under that name. In 2026, Cursor CLI became Grok Build, Gemini CLI handed
     individual accounts to Antigravity, Pi moved from `badlogic/pi-mono` to `earendil-works/pi`, and Goose from
     `block` to `aaif-goose`.
3. For every unsupported or one-way agent, look for what would change its row: a hook that gets the name, a way to
   set it (hook output, plugin API, a CLI that renames a running session), a rename event (makes agent → tab
   instant). Known leads:
   - Codex: the app-server's `thread/name/set` renames a running TUI live, but only when the TUI is attached to
     `codex app-server daemon` (experimental);
   - Copilot: `session.name.set` (SDK, experimental) and the hidden `--ui-server` flag;
   - Grok Build: the undocumented `x.ai/session/rename`; the name in hook input;
   - Antigravity, Kiro: the title in hook input; any rename API;
   - Droid: `session_title` on SessionStart, a setter; Claude Code: a hook that fires on `/rename`.
4. Look for widely used coding-agent CLIs that aren't listed (start from rex-agent-scheduler's harness list). Add one
   if a hook or plugin can read its session names.
5. Update the adapter, `agent_table` in `bin/rex-tab-sync` (same order as the tables here), the tables in
   [Agents](#agents) and [Not supported](#not-supported), and `tests/run.sh` (a stand-in in `tests/fake-agent` if the
   adapter runs the agent's CLI). Run `task check` and `task docs`. If you can install the agent, try it in a Rex
   pane (rename each side, restart, resume) and set its Tried column to this version; otherwise set it to "no".
6. Say what you couldn't verify (an agent you couldn't install and run, a page that contradicts itself) in the commit
   or pull request. Keep adapter changes separate from changes to the core.

An unattended agent doing this opens a pull request with its changes and doesn't merge it; if nothing changed, it
reports that in one line.

## License

[Apache 2.0](LICENSE)
