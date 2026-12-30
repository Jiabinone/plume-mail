# 01: Full Compose Window Reply Templates, `/shortcut` Inline Expansion & Variable Substitution

**What to build:** Bring Plume's saved Reply Templates and `/shortcut` inline snippet expansion into the full Compose window (`ComposeWindowView`) across both Plain Text and Markdown modes, with smart variable substitution from Compose fields, a non-intrusive slash hint bar, and full EN/ZH parity.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Acceptance Criteria

- [ ] `ComposeTemplateHelper` in `PlumeModels` deterministically extracts the primary recipient name from RFC 5322 `To:` text (including quoted names, CJK names, multiple recipients, and empty fallback), builds `ReplyTemplateRenderer.Context`, inserts rendered template text cleanly, and handles trailing `/shortcut` matching with dismissed-token suppression.
- [ ] `ComposeTemplateL10n` in `PlumeModels` provides 100% EN/ZH key and format-placeholder parity without modifying `Localizable.strings`.
- [ ] `ComposeSlashHintBarView` renders a crisp, Reduce-Motion-compliant inline suggestion bar when a trailing `/shortcut` matches a saved template, offering one-click/keyboard expand and dismiss actions.
- [ ] `ComposeWindowView` integrates a Templates toolbar button (presenting `ReplyTemplatesPopover`), wires `/shortcut` inline expansion in both Plain Text and Markdown modes, records usage via `store.recordReplyTemplateUse`, and preserves clean single-row footer layout at 660pt width in EN and ZH.
- [ ] `ComposeTemplateTests` passes all unit tests, and Zero-Hijack `--demo` UI QA passes in Light/Dark × EN/ZH.
