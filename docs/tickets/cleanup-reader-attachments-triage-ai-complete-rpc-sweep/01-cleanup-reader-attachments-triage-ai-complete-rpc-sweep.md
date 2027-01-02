# Ticket: Reader, Attachments & Triage AI Studios `ai.complete_text` Sweep

- **ID**: `cleanup-reader-attachments-triage-ai-complete-rpc-sweep-01`
- **Spec**: `docs/specs/cleanup-reader-attachments-triage-ai-complete-rpc-sweep.md`
- **Clears Cleanup Items**: `[2]`
- **Mode**: 极速零编译开发模式（严禁写测试、严禁跑 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`，编译与实景 AI/UI 验收统一延迟到每 3 轮验收轮）

## Target Files & Migration Checklist

### A. `PlumeReaderUI` (11 files)
1. **`CodeInspectorSheetView+AiDebugger.swift`** (~L256): migrate `prompt` fallback branch to `aiCompleteText(system: "Code & Log Root-Cause Diagnosis", prompt: prompt, scenario: "analysis", outputLanguage: chosenLang.aiLanguageCode, responseFormat: "json", glossary: nil)` → `rawResponse = res.text`.
2. **`CodeInspectorAiReplySheetView.swift`** (~L517): migrate `prompt` fallback branch to `aiCompleteText(system: "Incident Reply Draft", prompt: prompt, scenario: "compose", outputLanguage: chosenLang.aiLanguageCode, responseFormat: "json", glossary: nil)` → `rawBody = res.text; rawSubject = ""`. Keep back-translation (~L540) on `aiTranslateText`.
3. **`EmailTableExtractorSheetView+AiAnalyst.swift`** (~L426): inspect `buildBatchTranslationPrompt`; if JSON/structured instruction prompt, migrate to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseBatchTranslationResponse`. Keep prose/back-translation (~L505) on `aiTranslateText`.
4. **`InboxInsightsSheetView+AiStrategist.swift`** (~L234): migrate `Inbox Insights Audit` (`instruction`) to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseAuditResponse`.
5. **`InboxInsightsAiDigestSheetView.swift`** (~L456): migrate `buildDigestInstruction` to `aiCompleteText(..., scenario: "compose", responseFormat: "json", ...)` and pass `res.text` to `parseDigestResponse`. Keep back-translation calls (~L468, ~L506) on `aiTranslateText`.
6. **`LinkInspectorAiAuditSheetView.swift`** (~L596, ~L646): migrate `buildAuditPrompt` (`scenario: "analysis"`) and verification reply prompt (`scenario: "compose"`) to `aiCompleteText(..., responseFormat: "json", ...)` and pass `res.text`. Keep back-translation (~L659) on `aiTranslateText`.
7. **`SubscriptionDigestIssueSheetView+AiEditor.swift`** (~L246): migrate `buildDigestEditionPrompt` (`prompt.subject`, `prompt.body`) to `aiCompleteText(system: prompt.subject, prompt: prompt.body, scenario: "compose", outputLanguage: ..., responseFormat: "json", glossary: ...)` and pass `res.text` to `parseDigestEditionResponse`.
8. **`SubscriptionPortfolioAiAuditSheetView.swift`** (~L548, ~L593): migrate `buildPortfolioAuditPrompt` (`scenario: "analysis"`) and `buildOptOutDraftPrompt` (`scenario: "compose"`) to `aiCompleteText(..., responseFormat: "json", ...)` and pass `res.text` (with `""` for `rawSubject` where applicable).
9. **`ThreadStakeholdersAiNudgeDrawerView.swift`** (~L525): migrate nudge `prompt` to `aiCompleteText(..., scenario: "compose", responseFormat: "json", ...)` and pass `res.text` to `parseNudgeResponse`. Keep back-translation (~L544) on `aiTranslateText`.
10. **`ThreadStakeholdersAiStudioSheetView.swift`** (~L695): migrate stakeholder matrix `prompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseMatrixResponse`.
11. **`TranslationGlossarySheetView+AiArchitect.swift`** (~L655): migrate glossary mining/generation `prompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and read `res.text`.

### B. `PlumeAttachmentsUI` (2 files)
12. **`AttachmentsHubAiSynthesizerSheetView.swift`** (~L436, ~L491): migrate `buildSynthesisPrompt` (`scenario: "analysis"`) and `buildOutreachDraftPrompt` (`scenario: "compose"`) to `aiCompleteText(system: prompt.subject, prompt: prompt.body, ..., responseFormat: "json", ...)` and pass `res.text`.
13. **`ZipArchiveInspectorSheetView+AiManifest.swift`** (~L235 ONLY): migrate manifest brief `prompt` (`scenario: "analysis"`, `responseFormat: "json"`) to `aiCompleteText` and pass `res.text` to `parseManifestBrief`. **Keep** ~L351 (`segmented.payload`) on `aiTranslateText`.

### C. `PlumeTriageUI` (17 files)
14. **`CrossLanguageSearchBarView.swift`** (~L470): migrate `buildAiExpansionPrompt` to `aiCompleteText(system: "Cross-Language Search Expansion", prompt: prompt, scenario: "analysis", outputLanguage: targetLanguage, responseFormat: "json", glossary: nil)` and pass `translatedSubject: "", translatedBody: result.text` to `parseAiExpansion`.
15. **`FocusHeldTriageSectionView+AiBriefing.swift`** (~L191): migrate `Focus Catch-Up Brief` prompt to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseBriefResponse`.
16. **`LabelManagerStudioSheetView+AiTaxonomy.swift`** (~L242; verify ~L332): migrate `Label Taxonomy Audit` (~L242) to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)`. Inspect `buildBilingualGlossPayload` for ~L332 — migrate to `aiCompleteText` only if JSON-output prompt, keep on `aiTranslateText` if `[SEG N]` translation.
17. **`NotificationRulesSectionView+AiArchitect.swift`** (~L207): migrate `buildAuditPrompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`.
18. **`NotificationRulesAiArchitectSheetView.swift`** (~L620, ~L675): migrate `buildCompilePrompt` and `buildAuditPrompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`.
19. **`OtpVaultAiSecuritySheetView.swift`** (~L555, ~L594 ONLY): migrate `buildDecodePrompt` (`scenario: "analysis"`) and `buildIncidentDraftPrompt` (`scenario: "compose"`) to `aiCompleteText(..., responseFormat: "json", ...)` and pass `res.text`. **Keep** ~L649 back-translation on `aiTranslateText`.
20. **`QuickActionMacrosStudioSheetView+AiArchitect.swift`** (~L195): migrate macro audit `prompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`.
21. **`QuickMacroAiArchitectSheetView.swift`** (~L584): migrate macro compiler `instruction` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and read `res.text`.
22. **`RetentionPoliciesView+AiArchitect.swift`** (~L176): migrate `buildAuditPrompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`.
23. **`RetentionAiArchitectSheetView.swift`** (~L620, ~L663): migrate `buildCompilePrompt` and `buildAuditPrompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`.
24. **`RulesAuditorAndSimulatorView+AiCopilot.swift`** (~L128): migrate `Plume Mail Rules Policy Analysis` prompt to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`.
25. **`SavedViewEditorSheet+AiArchitect.swift`** (~L193, ~L295): migrate both `expansionPrompt` calls to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `result.text` (with `""` for `translatedSubject` where needed).
26. **`SieveStudioSheetView+AiArchitect.swift`** (~L182): migrate `Plume RFC 5228 Sieve Audit` `instruction` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`.
27. **`SieveAiArchitectSheetView.swift`** (~L593): migrate Sieve compiler `instruction` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and read `res.text`.
28. **`SmartSnoozePaletteView+AiWakeHint.swift`** (~L225): migrate wake-hint `prompt` to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and read `res.text`.
29. **`SnoozedAiReentrySheetView.swift`** (~L685 ONLY): migrate re-entry `prompt` to `aiCompleteText(..., scenario: "compose", responseFormat: "json", ...)` and read `res.text`. **Keep** ~L709 back-translation on `aiTranslateText`.
30. **`TempMailView+AiDecoder.swift`** (~L117, ~L215 ONLY): migrate `analysisPrompt` (~L117) and `buildAliasAuditPrompt` (~L215) to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text`. **Keep** ~L110 (`segBody`), ~L294, ~L308 genuine translations on `aiTranslateText`.

## Guardrails & Redlines
- Keep every modified file ≤ 800 lines (edits are near 1:1 replacements; watch `SnoozedAiReentrySheetView.swift` 769L, `OtpVaultAiSecuritySheetView.swift` 752L, `ThreadStakeholdersAiStudioSheetView.swift` 749L, `LinkInspectorAiAuditSheetView.swift` 739L).
- Do **not** touch `RuleTemplates*` or `SyncActivity*` or any files outside `owned_paths`.
- Do **not** write tests or run `cargo`/`swift`/`scripts/check-file-lines.sh`.

## Acceptance Checklist (Static Self-Check Before Commit)
- [ ] All 30 files route their structured-JSON / instruction prompts through `store.client.aiCompleteText(..., responseFormat: "json", ...)` and pass `.text` to the parser.
- [ ] Every `[SEG N]` / prose translation and back-translation call remains untouched on `store.client.aiTranslateText(...)`.
- [ ] Every modified file remains ≤ 800 lines with clean Swift 6 syntax and matching parameter labels.
