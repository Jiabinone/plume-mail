# Ticket: Scheduled Card Polish, Contacts Warning Fix & Productivity/Compose/App `ai.complete_text` Migration

- **ID**: `cleanup-scheduled-card-contacts-warning-and-compose-ai-rpc-01`
- **Spec**: `docs/specs/cleanup-scheduled-card-contacts-warning-and-compose-ai-rpc.md`
- **Clears Cleanup Items**: `[0, 1, 3]`
- **Mode**: 极速零编译开发模式（严禁写测试、严禁跑 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`，编译与实景 AI/UI 验收统一延迟到每 3 轮验收轮）

## Work Items

### A. Compiler Warning & Narrow-Width UI Polish
1. **`apple/Sources/PlumeProductivityUI/Views/ContactsDirectorySheetView+AiStrategist.swift`**:
   - Remove unused `let candidates = discoverCandidates` at line 27.
2. **`apple/Sources/PlumeProductivityUI/Views/ScheduledOutboxAiCardView.swift`**:
   - Keep `headerRow` title and subtitle non-truncating (`fixedSize(horizontal: false, vertical: true)`).
   - Wrap `metadataBadgesRow` in `ViewThatFits(in: .horizontal)` (horizontal `HStack` preferred, stacked `VStack(alignment: .leading, spacing: 4)` fallback) with `.fixedSize(horizontal: true, vertical: false)` on `infoChip` so neither chip truncates in narrow panes.
   - Wrap `footerActionRow` in `ViewThatFits(in: .horizontal)` (`HStack` with `Spacer` preferred; `VStack(alignment: .leading, spacing: 6)` fallback with full-width trailing CTA) so `--view scheduled --lang en --appearance dark` never truncates title, subtitle, verdict badge, or CTA.

### B. `PlumeProductivityUI` JSON Prompt Migration → `aiCompleteText`
3. **`EmailActionTasksCardView+AiCopilot.swift`** (~L258, ~L469):
   - Migrate `buildMiningPrompt` (`scenario: "analysis"`, `responseFormat: "json"`) and reply draft prompt (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseMiningResponse` / `parseReplyResponse`.
   - Keep back-translation (~L489) on `aiTranslateText`.
4. **`SignatureHarvesterSheetView+AiEnricher.swift`** (~L203):
   - Migrate `buildEnrichmentPrompt` (`scenario: "analysis"`, `responseFormat: "json"`) to `aiCompleteText`; inspect `parseEnrichmentResponse` call args and pass `res.text` (and `""` if a separate subject param exists).
5. **`SignatureHarvesterAiStudioSheetView.swift`** (~L496, ~L548):
   - Migrate `buildEnrichmentPrompt` (`scenario: "analysis"`, `responseFormat: "json"`) and `buildIntroPrompt` (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseEnrichmentResponse` / `parseIntroResponse`. Keep any pure back-translation calls on `aiTranslateText`.

### C. `PlumeComposeUI` JSON Prompt Migration → `aiCompleteText`
6. **`ComposeAttachmentAiStudioSheetView.swift`** (~L537):
   - Migrate `prompt` call (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText`, reading `.text` for `parseStudioResponse`. Keep back-translation (~L615) on `aiTranslateText`.
7. **`ComposeIdentityAiGuardSheetView.swift`** (~L630, ~L689):
   - Migrate `buildSafeRewritePrompt` and `buildDisclosureNoticePrompt` (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text`. Keep any back-translation on `aiTranslateText`.
8. **`ComposeMeetingSlotsAiSheetView.swift`** (~L704):
   - Migrate `buildProposalPrompt` (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseAiProposalResponse`.
9. **`ComposeQuoteAiStudioSheetView.swift`** (~L616):
   - Migrate `buildCondensePrompt` (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseCondenseResponse`. Keep back-translation (~L668) on `aiTranslateText`.
10. **`ComposeSlashAiExpanderSheetView.swift`** (~L545, ~L610):
    - Migrate `buildVariableAutofillPrompt` (`scenario: "compose"`, `responseFormat: "json"`) and `buildExpansionPrompt` (inspect expected output format: `"json"` if JSON-parsed, else `nil`) to `aiCompleteText` and read `res.text`. Keep back-translation (~L622, ~L687) on `aiTranslateText`.
11. **`ComposeSlashSnippetBarView+AiExpander.swift`** (~L202):
    - Migrate `buildVariableAutofillPrompt` (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseVariableAutofillResponse`.

### D. `PlumeApp` JSON Prompt Migration → `aiCompleteText`
12. **`BounceRecoverySheetView+AiForensics.swift`** (~L257):
    - Migrate `Bounce Forensic Analysis` prompt (`scenario: "analysis"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseForensicResponse`.
13. **`ComposeWindowView+ClarityAi.swift`** (~L183):
    - Migrate `buildPrompt` (`scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText`; inspect `parseRewriteResponse` args and pass `res.text` (instead of `translatedSubject`/`translatedBody`). Keep back-translation (~L244) on `aiTranslateText`.
14. **`InboxBriefingSheet+BilingualStudio.swift`** (~L428 ONLY):
    - Migrate handover JSON prompt (`"Return strict JSON only..."`, `scenario: "compose"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseHandoverResponse`.
    - **Do NOT touch** lines ~267 and ~285 (`[SEG N]` briefing translation and retry — keep on `aiTranslateText`).
15. **`LocalArchiveInspectorSheetView+AiHistorian.swift`** (~L530 ONLY):
    - Inspect Q&A `prompt` at ~L530 and migrate to `aiCompleteText` (`scenario: "analysis"`, `responseFormat: "json"` if JSON-parsed else `nil`), reading `res.text`.
    - **Do NOT touch** line ~296 (`[SEG N]` segmented message translation — keep on `aiTranslateText`).
16. **`SnoozedQueueBarView+AiReentry.swift`** (~L196):
    - Migrate `Snoozed Queue Audit` prompt (`scenario: "analysis"`, `responseFormat: "json"`) to `aiCompleteText` and read `res.text`.

## Guardrails & Redlines
- Keep every modified file ≤ 800 lines (note `ComposeIdentityAiGuardSheetView.swift` is 789L and `ComposeMeetingSlotsAiSheetView.swift` is 780L — keep edits compact so neither crosses 800 lines!).
- Do **not** touch `ComposeWindowView+Header.swift`, `ComposeRecipientTimezoneStripView*`, or `ComposeTimezoneAi*`.
- Do **not** write tests or run `cargo`/`swift`/`scripts/check-file-lines.sh`.

## Acceptance Checklist (Static Self-Check Before Commit)
- [ ] Unused `let candidates` removed from `ContactsDirectorySheetView+AiStrategist.swift`.
- [ ] `ScheduledOutboxAiCardView.swift` wraps metadata chips and footer action bar cleanly with `ViewThatFits`.
- [ ] All 14 JSON-prompt studio files across `PlumeProductivityUI`, `PlumeComposeUI`, and `PlumeApp` use `aiCompleteText` with `.text` and remain ≤ 800 lines.
- [ ] All pure translation / back-translation / `[SEG N]` calls stay on `aiTranslateText`.
