# 01: Frequent Contact Autocomplete & Crash-Safe Offline Draft Recovery in Compose

**What to build:** End-to-end local Frequent Contact Autocomplete (keyboard-driven `↑`/`↓`/`↩`/`Tab`/`Esc` popover with recency-weighted frequency ranking and favorite pinning) and Crash-Safe Offline Draft Recovery with remote-conflict warning inside `ComposeWindowView`, backed by `PLUME_HOME`-isolated local persistence in `PlumeModels` and self-contained EN/ZH localization.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `ContactAutocompleteStore` in `PlumeModels` indexes contacts from mailbox messages and sent recipients, persists learned/pinned contacts in a `PLUME_HOME`-aware JSON store, and ranks ASCII/CJK prefix, name, and domain matches while excluding already-selected recipients.
- [ ] `LocalDraftRecoveryStore` in `PlumeModels` persists unsent compose snapshots in a `PLUME_HOME`-aware JSON store, suppresses empty drafts, detects remote-newer conflicts, and clears snapshots on send or explicit discard.
- [ ] `ComposeWindowView` integrates `ContactAutocompletePopoverView` into `PlumeRecipientField` (`To` / `Cc` / `Bcc`) with full keyboard navigation (`↑`/`↓`/`↩`/`Tab`/`Esc`), click insertion, and favorite pin toggle, populating immediately in `--demo` mode.
- [ ] `ComposeWindowView` renders `DraftRecoveryBannerView` when an unrecovered local draft or conflict exists, offering one-click Restore and Discard actions, and keeps bottom-left footer controls single-line without vertical text wrapping.
- [ ] `ComposeProductivityL10n` provides 100% EN/ZH localization parity verified by unit tests.
- [ ] Swift unit tests (`ComposeProductivityTests.swift`) and Zero-Hijack visual QA (`decision-gate` `ui-qa`) pass.
