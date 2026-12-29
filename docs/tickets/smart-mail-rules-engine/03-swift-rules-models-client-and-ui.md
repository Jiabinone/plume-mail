# 03: Swift Rules Models, Client Contract, Settings Rules UI & Detail Quick Entry

**What to build:** Deliver the native macOS Smart Mail Rules experience—Swift models & `PlumeAPIClient` RPCs, dedicated Settings → Rules tab with inline AI natural-language rule bar, visual Rule Editor sheet with live matched-email dry-run preview before saving, one-click `"Create Rule for Sender"` from `MessageDetailView`, Command Palette entry, and full EN/ZH localization.

**Blocked by:** 02: Daemon Rules RPCs, Incoming Sync Hook & AI Natural-Language Rule Authoring

**Status:** done

- [x] `PlumeModels` defines `MailRule`, `RuleMatchMode`, `RuleConditionField`, `RuleConditionOp`, `RuleCondition`, `RuleActionKind`, `RuleAction`, `RulePreviewResult`, `RuleRunResult`, `AiParseRuleResult`, `--open-settings rules` launch option, and localized human-readable condition/action summary helpers.
- [x] `PlumeAPIClient` implements `listMailRules`, `upsertMailRule`, `deleteMailRule`, `previewMailRule`, `runMailRule`, and `aiParseMailRule`, verified with real `AF_UNIX` socket contract tests in `PlumeAppTests`.
- [x] `AppStore` manages rules state, CRUD, debounced live dry-run preview, Run Now (refreshing messages & counts cleanly), AI rule generation (pre-filling the editor without auto-saving), and `"Create Rule for Sender"` quick handoff into Settings → Rules.
- [x] `SettingsView` adds `SettingsTab.rules` (`规则` / `Rules`) featuring an inline AI rule bar, scannable rule cards (enable toggle, hit badge, Run Now, Edit, Delete), starter templates when empty, and a clean `MailRuleEditorSheet` with live preview matches; `MessageDetailView` and `CommandPaletteView` wire quick entry points.
- [x] All EN and ZH localization keys have 100% parity and zero orphaned keys; `swift test --package-path apple && swift build --package-path apple` pass cleanly with 0 warnings.
