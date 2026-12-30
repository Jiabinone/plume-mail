# 01: EML/MBOX Batch Export, Archive Inspector & Vault-Safe Backup/Restore CLI

**What to build:** Pure-Rust (`#![forbid(unsafe_code)]`) data sovereignty commands in `plume-cli`: `plume export` (RFC 4155 MBOX & batch RFC 5322 EML with `manifest.json`), offline `plume archive inspect`, and vault-safe `plume backup` / `plume restore` (rules, saved views, labels, templates, sender preferences, trusted senders with SHA-256 verification and `--dry-run`), all supporting `--json` output and documented in `skills/plume/SKILL.md`.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `plume export --format mbox|eml` exports filtered messages via daemon JSON-RPC with RFC 4155 `>From ` escaping, safe RFC 5322 synthesis, path-safe filenames, `manifest.json` (for EML dir), SHA-256 digest, and `--json` output.
- [ ] `plume archive inspect <path>` parses and validates `.mbox` files, `.eml` files, and `.eml` directories offline, reporting message counts, date span, top senders, and integrity warnings in human and `--json` formats.
- [ ] `plume backup` and `plume restore [--dry-run]` snapshot and idempotently restore rules, saved views, labels, templates, sender preferences, and trusted senders via daemon JSON-RPC with SHA-256 tamper verification and zero credential exposure.
- [ ] Automated tests in `crates/plume-cli/tests/archive_backup.rs` verify MBOX/EML round-trips, `>From ` escaping, checksum tamper detection, and mock-RPC backup/restore flows.
- [ ] `skills/plume/SKILL.md` documents the new export, archive inspection, and backup/restore commands clearly.
- [ ] End-to-end `--demo` smoke test confirms `plume --json export` and `plume --json backup` succeed against a live demo daemon with `#![forbid(unsafe_code)]` intact.
