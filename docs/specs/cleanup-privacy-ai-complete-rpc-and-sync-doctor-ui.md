# PlumePrivacyUI AI Complete RPC Migration & Sync Doctor 756px Hardening

## Problem Statement
1. In Fast QA #5, live Responses API testing revealed that sending structured-JSON instruction prompts through `ai.translate_text` causes the model to translate the English prompt instructions instead of executing them and returning JSON, silently falling back to deterministic local heuristics. Commit `9b1eee8` introduced the dedicated non-translation `ai.complete_text` RPC (`PlumeAPIClient.aiCompleteText`) and migrated Batch #5 card views, leaving 13 pre-Batch-#5 and newly landed `PlumePrivacyUI` studios (including `SyncStorageAiDoctor`, `SearchIndexAiDoctor`, `OfflineQueueSectionView+AiStrategist`, `TrackerRadar`, `BounceForensics`, `CredentialLeak`, and `SecurityPosture`) still calling `aiTranslateText` for JSON-output prompts.
2. In `settings_connection_en_dark.png` (756px Settings window width), `SyncStorageAiDoctorDrawerView`'s summary strip (`Top Storage Driver: Compact S...`) tail-truncated; commit `9b1eee8` added a `ViewThatFits` wrapper but did not verify narrow header/pill fit across both EN/ZH locales or execute a visual QA screenshot pass.

## Goals
- Route every structured-JSON / instruction-prompt RPC call in `PlumePrivacyUI` through `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)`.
- Keep all genuine prose translation, Markdown report translation, and back-translation calls on `store.client.aiTranslateText(...)` untouched.
- Harden `SyncStorageAiDoctorDrawerView` at 756px Settings width so neither the section header controls nor the summary strip (`Top Storage Driver: ...` + status pills + source badge) truncate or clip in EN or ZH-Hans.
- Keep every modified file strictly ≤ 800 lines with zero new third-party dependencies.

## Design
### 1. RPC Migration Pattern (`aiTranslateText` → `aiCompleteText`)
For each structured-JSON prompt site in `PlumePrivacyUI`:
- Replace `store.client.aiTranslateText(subject: ..., body: prompt, targetLanguage: lang, tone: ..., glossary: ...)` with:
  ```swift
  let res = try await store.client.aiCompleteText(
      system: <concise role/task title>,
      prompt: prompt,
      scenario: <"analysis" for audits/diagnoses, "compose" for outreach/ticket/notice drafts>,
      outputLanguage: <target AI language code>,
      responseFormat: "json",
      glossary: <existing glossary params or nil>
  )
  ```
- Pass `res.text` to the existing `parse*` engine method instead of `res.translatedBody`.
- For `TrackerRadarAiOptOutSheetView.swift` (line ~645), which previously passed `rawBody: res.translatedBody` and `rawSubject: res.translatedSubject`, pass `rawBody: res.text` and `rawSubject: ""` (the parser already extracts `subject` from the JSON object and falls back cleanly). Keep the genuine back-translation call at line ~672 on `aiTranslateText`.
- Preserve `aiDraftReply` primary branches where present (e.g., `TrackerRadarAiOptOutSheetView`, `BounceAiOutreachSheetView`, `CredentialLeakAiNoticeSheetView`, `SecurityPostureAiComplianceSheetView`), replacing only their `aiTranslateText` JSON-prompt branch with `aiCompleteText`.

### 2. SyncStorageAiDoctorDrawerView 756px Fit Polish
- Audit `headerControls` and `summaryStrip` in `SyncStorageAiDoctorDrawerView.swift`:
  - Ensure `SettingsSectionCard` header row does not squeeze `sync_doctor_ai.drawer.section_title` against `headerControls` at 756px width (add `lineLimit(1)` / compact spacing where needed).
  - Ensure `summaryStrip`'s `ViewThatFits(in: .horizontal)` fallback stack aligns `topDriverText` cleanly with `lineLimit(2)` and `.fixedSize(horizontal: false, vertical: true)` so long English/Chinese storage driver labels never tail-truncate (`Compact S...`).
  - Ensure `summaryStatusPills` pills have `.fixedSize(horizontal: true, vertical: false)` so pills never compress horizontally inside `ViewThatFits`.

## Non-Goals
- Do not modify `StructuredEntityCardView*`, `StructuredEntityAi*`, `DuplicateCleaner*`, or `StorageSpaceHogs*`.
- Do not alter genuine back-translation or Markdown-report translation calls that legitimately use `ai.translate_text`.
- Do not write unit tests or execute build/test commands in this fast-dev round (deferred to the scheduled 3-round QA pass).
