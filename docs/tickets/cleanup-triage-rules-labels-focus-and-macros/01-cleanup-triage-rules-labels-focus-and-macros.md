# Ticket: Triage, Rules, Labels, Focus & Macros Cleanup Hardening (`cleanup-triage-rules-labels-focus-and-macros-01`)

## Objective
Digest 8 queued cleanup items (`[2, 7, 8, 10, 19, 20, 23, 25]`) strictly within `PlumeTriageKit` and `PlumeTriageUI`.

## Owned Paths (Strictly Stay Within)
- `apple/Sources/PlumeTriageKit/TriageSprintAiL10n.swift`
- `apple/Sources/PlumeTriageKit/MailRuleAiCopilotEngine.swift`
- `apple/Sources/PlumeTriageKit/SavedViewAiArchitectL10n.swift`
- `apple/Sources/PlumeTriageKit/LabelAiTaxonomyEngine+AutoTagCache.swift` (new)
- `apple/Sources/PlumeTriageKit/FocusCatchUpAiL10n.swift`
- `apple/Sources/PlumeTriageKit/QuickMacroAiEngine.swift`
- `apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView.swift`
- `apple/Sources/PlumeTriageUI/Views/TriageSprintSheetView+AiCopilot.swift`
- `apple/Sources/PlumeTriageUI/Views/RulesAuditorAndSimulatorView+AiCopilot.swift`
- `apple/Sources/PlumeTriageUI/Views/MailRuleAiCopilotDrawerView.swift`
- `apple/Sources/PlumeTriageUI/Views/SavedViewEditorSheet+AiArchitect.swift`
- `apple/Sources/PlumeTriageUI/Views/SavedViewAiArchitectCardView.swift`
- `apple/Sources/PlumeTriageUI/Views/LabelAiAutoTaggerSheetView.swift`
- `apple/Sources/PlumeTriageUI/Views/LabelManagerStudioSheetView+AiTaxonomy.swift`
- `apple/Sources/PlumeTriageUI/Views/FocusCatchUpAiTriageSheetView.swift`
- `apple/Sources/PlumeTriageUI/Views/FocusCatchUpAiTriageSheetView+Streaming.swift` (new)

## Implementation Checklist
1. **`[2]` Triage Sprint Reply Fallback Intent Preservation (`TriageSprintSheetView.swift`, `TriageSprintSheetView+AiCopilot.swift`, `TriageSprintAiL10n.swift`)**:
   - Inspect `openReplyCompose(for:aiInstruction:useAiStream:)` in `TriageSprintSheetView.swift`.
   - When `store.settings.ai.enabled` is false and `aiInstruction` is non-empty, after `store.prepareReply(...)` opens compose, prepend/seed a concise editable reply intent starter block if the body is empty/quoted-only and show a clear localized feedback toast explaining that local compose opened with the accepted reply intent.
2. **`[7]` & `[8]` Mail Rules Copilot Forward Hygiene & Layout Hardening (`RulesAuditorAndSimulatorView+AiCopilot.swift`, `MailRuleAiCopilotDrawerView.swift`, `MailRuleAiCopilotEngine.swift`)**:
   - Gate `getTranslationCache` and `setTranslationCache` on `!isDemoActive` in `RulesAuditorAndSimulatorView+AiCopilot.swift` so `--demo` never reads or pollutes SQLite cache.
   - Audit `MailRuleAiCopilotDrawerView.swift` badges, header bar, and conflict-fix buttons to ensure zero horizontal truncation/overlap inside the Settings -> Rules panel.
   - Verify `MailRuleAiCopilotEngine.swift` cleanly handles both structured Responses API output and deterministic fallback.
3. **`[10]` Saved View Manual Keyword Synonym Re-Extraction (`SavedViewEditorSheet+AiArchitect.swift`, `SavedViewAiArchitectCardView.swift`, `SavedViewAiArchitectL10n.swift`)**:
   - Add an `onReextractSynonymsFromQuery: () -> Void` action wired from `SavedViewEditorSheet+AiArchitect.swift` to `SavedViewAiArchitectCardView.swift`.
   - Show the compact button whenever `CrossLanguageSearchEngine.extractPrimaryKeyword(from: currentDraftQuery)` returns a non-empty keyword; clicking it runs local + live AI (`aiTranslateText` when `isLiveAiAvailable`) synonym expansion for that keyword and refreshes selectable synonym chips and `draft.query` (preserving `undoDraftSnapshot`).
4. **`[19]` Label Auto-Tagger 15m Per-Scope SQLite KV Cache (`LabelAiTaxonomyEngine+AutoTagCache.swift`, `LabelAiAutoTaggerSheetView.swift`)**:
   - Create `LabelAiTaxonomyEngine+AutoTagCache.swift` with 15-minute (900s) TTL envelope & FNV-1a key hashing `(scope, sorted label ids/names, recent message ids, targetLanguage)`.
   - Wire cache read/write into `LabelAiAutoTaggerSheetView.swift` (skipping when `isDemoActive` or `forceRefresh == true`).
5. **`[20]` Label Taxonomy Audit Empty-Mailbox AI Fallback (`LabelManagerStudioSheetView+AiTaxonomy.swift`)**:
   - In `runAiTaxonomyAudit`, when `store.settings.ai.enabled` is true and `messages.first?.id` is nil, issue `store.client.aiTranslateText(subject: "Label Taxonomy Audit", body: prompt, targetLanguage: targetLang.aiLanguageCode)` and parse via `LabelAiTaxonomyEngine.parseTaxonomyAuditResponse(...)` before falling back to heuristic audit.
6. **`[23]` Focus Catch-Up Return-to-Desk Streaming Preview (`FocusCatchUpAiTriageSheetView.swift`, `FocusCatchUpAiTriageSheetView+Streaming.swift`, `FocusCatchUpAiL10n.swift`)**:
   - Check `store.client.aiDraftReplyStream` signature in `PlumeClient`.
   - Extract live streaming generation into `FocusCatchUpAiTriageSheetView+Streaming.swift` (keeping `FocusCatchUpAiTriageSheetView.swift` strictly ≤ 800 lines!), showing live streaming draft preview + Stop button, then parsing the final JSON + back-translation once done, with fallback to `aiDraftReply`.
7. **`[25]` Quick Macro Multi-Token Parameter Verification (`QuickMacroAiEngine.swift`)**:
   - Add `extractAllInts(pattern:in:)` and `extractAllRequestedLabels(from:existingLabels:)` helpers in `QuickMacroAiEngine.swift` (keep total lines ≤ 800), and verify every deduplicated hour, day, and label token in `verifyPromptParameters(brief:macro:)`.

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Self-check Swift syntax, EN/ZH key parity, and ensure every touched `.swift` file stays strictly **≤ 800 lines**.
- Do not add boilerplate `deferred_notes`.
