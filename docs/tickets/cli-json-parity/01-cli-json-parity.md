# 01: CLI `--json` Full Capability Parity & Agent Skill Upgrade

**What to build:** Expose Plume daemon's existing persisted productivity, RAG, and triage RPCs (`briefing`, `ask`, `labels`, `rules`, `saved-views`, `attachments`, `subscriptions`, `templates`, `sender`, `thread`, `batch`, plus `flag --pin/--mute`) through `plume-cli` with clean `--json` and human-readable output, automated CLI tests, and an updated `skills/plume/SKILL.md`.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `plume-cli` implements `briefing`, `ask`, `labels` (`list|create|delete|set`), `rules` (`list|preview|run|delete`), `saved-views` (`list|delete`), `attachments`, `subscriptions` (`list|unsubscribe|archive`), `templates` (`list|create|delete`), `sender` (`profile` / `--vip`), `thread`, `batch` (`flag|move|delete`), and `flag --pin/--mute`.
- [ ] Every new subcommand supports `--json` output and clean human-readable output, routing to existing `plume-daemon` JSON-RPC methods with zero credential exposure and `#![forbid(unsafe_code)]`.
- [ ] Automated tests in `crates/plume-cli/tests/cli_commands.rs` verify clap parsing and exact JSON-RPC request/response framing over a local socket for the new subcommands.
- [ ] `skills/plume/SKILL.md` documents all new commands and safety guardrails cleanly.
- [ ] End-to-end `--demo` smoke check confirms `--json` commands succeed against a live demo daemon.
