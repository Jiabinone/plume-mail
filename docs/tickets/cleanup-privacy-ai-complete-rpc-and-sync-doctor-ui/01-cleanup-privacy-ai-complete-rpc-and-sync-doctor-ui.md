# Ticket: PlumePrivacyUI `ai.complete_text` RPC Migration & Sync Doctor 756px Polish

- **ID**: `cleanup-privacy-ai-complete-rpc-and-sync-doctor-ui-01`
- **Spec**: `docs/specs/cleanup-privacy-ai-complete-rpc-and-sync-doctor-ui.md`
- **Clears Cleanup Items**: `[4, 5, 6]`
- **Mode**: 极速零编译开发模式（严禁写测试、严禁跑 `cargo test`/`swift test`/`cargo check`/`swift build`/`scripts/check-file-lines.sh`，编译与实景 AI/UI 验收统一延迟到每 3 轮验收轮）

## Target Files & Exact Call Sites
All edits are strictly confined to `apple/Sources/PlumePrivacyUI/Views/`:

1. **`StorageAndSyncHealthView+AiDoctor.swift`** (~L127):
   - Migrate `SyncStorageAiDoctorEngine.buildDiagnosisPrompt` call from `aiTranslateText` to `aiCompleteText(system: "Sync & Storage Health Diagnosis", prompt: prompt, scenario: "analysis", outputLanguage: uiLang.aiLanguageCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)` and pass `res.text` to `parseDiagnosisResponse`.
2. **`SyncStorageAiDoctorSheetView.swift`** (~L581):
   - Migrate `SyncStorageAiDoctorEngine.buildItTicketPrompt` call to `aiCompleteText(system: "Sync & Storage IT Escalation Ticket", prompt: prompt, scenario: "compose", outputLanguage: ticketLanguage.aiLanguageCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)` and pass `res.text` to `parseItTicketResponse`.
   - Keep `verifyBackTranslation()` (~L621) on `aiTranslateText`.
3. **`SyncStorageAiDoctorDrawerView.swift`**:
   - Audit and harden `headerControls`, `summaryStrip`, and `summaryStatusPills` for 756px Settings width (`--open-settings connection --lang en --appearance dark` and `zh-Hans`): ensure pills use `.fixedSize(horizontal: true, vertical: false)` so `ViewThatFits(in: .horizontal)` reliably switches to the 2-row layout before `Top Storage Driver: ...` ever truncates, and ensure `headerControls` buttons stay compact and single-line without crowding the section title.
4. **`SearchIndexHealthSheetView+AiDoctor.swift`** (~L213):
   - Migrate `buildDiagnosisPrompt` call to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseDiagnosisResponse`.
5. **`SearchIndexAiDoctorSheetView.swift`** (~L544, ~L595):
   - Migrate both `buildDiagnosisPrompt` (`scenario: "analysis"`) and `buildQueryPackPrompt` (`scenario: "analysis"`) calls to `aiCompleteText(..., responseFormat: "json", ...)` and pass `res.text` to `parseDiagnosisResponse` / `parseQueryPackResponse`.
6. **`OfflineQueueSectionView+AiStrategist.swift`** (~L186, ~L377):
   - Migrate `buildAuditPrompt` (`scenario: "analysis"`) and `buildCatchUpPrompt` (`scenario: "compose"`) calls to `aiCompleteText(..., responseFormat: "json", ...)` and pass `res.text` to `parseAuditResponse` / `parseCatchUpResponse`. Keep any pure back-translation calls on `aiTranslateText`.
7. **`TrackerRadarSheetView+AiAuditor.swift`** (~L235):
   - Migrate `Tracker Surveillance Audit` prompt call to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseAuditResponse`.
8. **`TrackerRadarAiOptOutSheetView.swift`** (~L645):
   - Migrate `Privacy Opt-Out Notice` prompt branch to `aiCompleteText(system: "Privacy Opt-Out Notice", prompt: prompt, scenario: "compose", outputLanguage: lang.aiLanguageCode, responseFormat: "json", glossary: ...)` setting `rawBody = res.text` and `rawSubject = ""`.
   - Keep genuine back-translation calls (~L672, ~L723) on `aiTranslateText`.
9. **`BounceDiagnosticCardView+AiForensics.swift`** (~L180):
   - Migrate `Bounce Forensic Analysis` prompt call to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseForensicResponse`.
10. **`BounceAiOutreachSheetView.swift`** (~L549):
    - Migrate `prompt` branch to `aiCompleteText(system: "Bounce Recovery Outreach Draft", prompt: prompt, scenario: "compose", outputLanguage: ..., responseFormat: "json", glossary: ...)` and pass `res.text` to `parseOutreachResponse`. Keep back-translation (~L620) on `aiTranslateText`.
11. **`CredentialLeakRadarSheetView+AiAudit.swift`** (~L264):
    - Migrate `Credential Blast-Radius Audit` prompt call to `aiCompleteText(..., scenario: "analysis", responseFormat: "json", ...)` and pass `res.text` to `parseAuditReport`.
12. **`CredentialLeakAiNoticeSheetView.swift`** (~L563):
    - Migrate `prompt` branch to `aiCompleteText(system: "Credential Leak Rotation Notice", prompt: prompt, scenario: "compose", outputLanguage: ..., responseFormat: "json", glossary: ...)` and pass `res.text` to `parseNoticeDraft`. Keep back-translation (~L620) on `aiTranslateText`.
13. **`PrivacyPolicyDashboardView+AiStrategist.swift`** (~L155):
    - Migrate `Mailbox Security Posture Analysis` (`body: instruction`) call to `aiCompleteText(system: "Mailbox Security Posture Analysis", prompt: instruction, scenario: "analysis", outputLanguage: ..., responseFormat: "json", glossary: ...)` and pass `res.text` to `parsePostureReport`.
14. **`SecurityPostureAiComplianceSheetView.swift`** (~L498):
    - Migrate `body: instruction` branch to `aiCompleteText(system: chosenIntent.localizedTitle(localeCode: localeCode), prompt: instruction, scenario: "compose", outputLanguage: chosenLang.aiLanguageCode, responseFormat: "json", glossary: nil)` setting `rawText = res.text`. Keep back-translation (~L546) on `aiTranslateText`.

## Guardrails & Redlines
- Verify `PlumeClient` and `PlumeModels` imports are already present in each file; `aiCompleteText` returns `AiCompleteTextResult` with `.text: String`.
- Keep every modified file ≤ 800 lines (check line count mentally; edits are near 1:1 replacements).
- Do **not** touch `StructuredEntityCardView*`, `StructuredEntityAi*`, or any files outside `owned_paths`.
- Do **not** write tests or run `cargo`/`swift`/`scripts/check-file-lines.sh`.

## Acceptance Checklist (Static Self-Check Before Commit)
- [ ] All 15 structured-JSON prompt sites across the 13 `PlumePrivacyUI` files call `store.client.aiCompleteText(..., responseFormat: "json", ...)` and read `.text`.
- [ ] All genuine back-translation / Markdown translation calls remain on `store.client.aiTranslateText(...)`.
- [ ] `SyncStorageAiDoctorDrawerView` cleanly handles 756px Settings width with no truncation on `Top Storage Driver` or status pills.
- [ ] Zero syntax/type errors (`rawSubject` / `res.text` / optional `glossary` arguments verified by reading surrounding context) and every file stays ≤ 800 lines.
