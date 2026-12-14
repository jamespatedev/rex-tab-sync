# Changelog

## 0.2.0 (unreleased)

- Adapters for ten more agents: Codex CLI, Qwen Code and Factory Droid (agent → tab only), and Pi, oh-my-pi,
  OpenCode, Kilo CLI, Amp, Crush and Goose (both ways). Only Claude Code has been tried in a real Rex pane; see the
  Tried column in the README.
- `install` and `uninstall` take several agents; `agents` lists what each supports.
- `status` marks adapters that are out of date (from an older version or a clone that moved).
- `debug on|off`: a log of what each sync saw and did, for bug reports.
- The Claude Code hook does nothing when Grok Build runs it from `~/.claude/settings.json`.
- Sync state records the session's name too, so a tab rename stands for agents that can't take a name. State files
  from 0.1.0 still work.

## 0.1.0 (2026-12-05)

- Claude Code: session names and Rex tab labels kept in sync both ways, through `SessionStart` and
  `UserPromptSubmit` hooks.
