@AGENTS.md

## Claude Code notes

- The `PreToolUse` guard in `.claude/settings.json` runs `.policy/hooks/agent-guard.sh`. When it asks, stop and put the question to the project owner; when it denies, do not look for another route to the same action.
- It asks on `tofu apply`, `tofu destroy`, `gh repo edit`, writes to rulesets or Actions permissions, and edits to an existing workflow.
- Use the `ak-*` skills listed in `AGENTS.md`. Call `ak-docs-seeker` before pinning a version and `ak-debug` before fixing an unexplained failure.
