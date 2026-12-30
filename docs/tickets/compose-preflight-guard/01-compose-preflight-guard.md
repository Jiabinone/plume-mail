# 01: Compose Pre-flight Send Guard

**What to build:** End-to-end local Compose Pre-flight Send Guard in `ComposeWindowView` that detects forgotten attachments (EN/ZH with quote & signature stripping), sensitive secret/PII leaks (with redacted previews), external domain recipients, large recipient groups, and empty subjects — complete with persisted per-rule toggles (isolated in `--demo` mode), a compact 660px-safe compose footer status badge/popover, and a pre-send confirmation sheet before Send / Schedule Send.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] Pure-Swift `ComposePreflightGuard` accurately detects forgotten attachments (EN & ZH, ignoring quoted reply text and signatures), leaked secrets/PII (API keys, PEM keys, JWT/Bearer tokens, Luhn-valid cards, checksum-valid Chinese IDs with strictly redacted previews), external domains (skipping freemail-to-freemail noise and parsing RFC 5322 display-name addresses), large deduplicated recipient lists, and empty subjects.
- [ ] `ComposePreflightPolicy` persists user rule toggles and clamped recipient threshold (`2...50`) cleanly via `UserDefaults` while staying isolated in-memory under `--demo` mode.
- [ ] `ComposeWindowView` displays a non-intrusive, single-line pre-flight shield/warning badge in the 660px compose footer (zero wrapping or clipping) and a quick rules popover to toggle checks.
- [ ] Clicking Send (`⌘↩`) or confirming Scheduled Send when enabled warnings exist presents the Pre-flight Confirmation Sheet with *Attach File* (when applicable), *Back to Edit*, and *Send Anyway* actions, respecting `accessibilityReduceMotion`.
- [ ] Full EN and ZH-Hans UI strings live in `ComposePreflightL10n` with 100% key and format-placeholder parity verified by unit tests, and the full flow is demoable in `--demo` mode.
- [ ] Swift unit tests (`ComposePreflightTests`) and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass across Light/Dark and EN/ZH.
