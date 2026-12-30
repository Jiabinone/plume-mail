# 01: Compose Pre-flight Send Guard

**What to build:** End-to-end local Compose Pre-flight Send Guard in `ComposeWindowView` that detects forgotten attachments (EN/ZH with quote & signature stripping), sensitive secret/PII leaks (with redacted previews), external domain recipients, large recipient groups, and empty subjects — complete with persisted per-rule toggles, a compact compose footer status strip, and a pre-send confirmation sheet before Send / Schedule Send.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Pure-Swift `ComposePreflightGuard` accurately detects forgotten attachments (EN & ZH, ignoring quoted reply text and signatures), leaked secrets/PII (API keys, PEM keys, JWT/Bearer tokens, Luhn-valid cards, Chinese IDs with redacted previews), external domains (skipping freemail-to-freemail noise), large recipient lists, and empty subjects.
- [ ] `ComposePreflightPolicy` persists user rule toggles and recipient threshold cleanly via `UserDefaults` with sensible defaults.
- [ ] `ComposeWindowView` displays a non-intrusive pre-flight warning badge/strip in the compose footer and a quick rules popover to toggle checks.
- [ ] Clicking Send (`⌘↩`) or confirming Scheduled Send when enabled warnings exist presents the Pre-flight Confirmation Sheet with *Attach File* (when applicable), *Back to Edit*, and *Send Anyway* actions.
- [ ] Full EN and ZH-Hans UI strings are supported and verified by unit tests, and the full flow is demoable in `--demo` mode.
- [ ] Swift unit tests and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass.
