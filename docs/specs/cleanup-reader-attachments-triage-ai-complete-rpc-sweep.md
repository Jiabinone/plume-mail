# Reader, Attachments & Triage Pre-Batch-#5 AI Studios `ai.complete_text` RPC Sweep

## Problem Statement
Fast QA #5 identified that pre-Batch-#5 AI studios across `PlumeReaderUI`, `PlumeAttachmentsUI`, and `PlumeTriageUI` send structured-JSON or instruction prompts via `ai.translate_text`. Against real OpenAI-compatible Responses API models, `ai.translate_text` applies a translation system prompt and translates the instruction text instead of executing it and emitting JSON, causing silent fallback to deterministic local heuristics.

Audit of `ReceiptExpenseLedgerSheetView+AiAudit.swift`, `ImageMetadataInspectorSheetView+AiAuditor.swift`, and `PdfPrivacyInspectorSheetView+AiAuditor.swift` confirms their `aiTranslateText` calls translate genuine prose digests or `[SEG N]` tagged segments (not JSON instruction prompts), so they rightly remain on `aiTranslateText`. The remaining 30 files across `PlumeReaderUI`, `PlumeAttachmentsUI`, and `PlumeTriageUI` contain structured-JSON / instruction prompts that must migrate to `store.client.aiCompleteText`.

## Goals
- Migrate every structured-JSON / instruction-prompt `aiTranslateText(...)` call across the 30 audited files in `PlumeReaderUI` (11 files), `PlumeAttachmentsUI` (2 files), and `PlumeTriageUI` (17 files) to `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)`.
- Keep all genuine text translations, `[SEG N]` segmented translations, and back-translations on `aiTranslateText(...)`.
- Preserve every file's ≤ 800 line budget and exact parser compatibility.

## Design
### Standard Migration Pattern
- Replace `store.client.aiTranslateText(subject: <roleOrSubject>, body: <prompt>, targetLanguage: <lang>, tone: ..., glossary: ...)` with:
  ```swift
  let res = try await store.client.aiCompleteText(
      system: <concise role/task label>,
      prompt: <prompt>,
      scenario: <"analysis" for audits/diagnostics/search/decoding, "compose" for draft replies/outreach/digests>,
      outputLanguage: <lang>,
      responseFormat: "json",
      glossary: <existing glossary params or nil>
  )
  ```
- Pass `res.text` to the existing engine parser instead of `res.translatedBody`.
- **Call sites that previously forwarded `res.translatedSubject`**:
  - `CodeInspectorAiReplySheetView.swift` (~L517): set `rawBody = res.text; rawSubject = ""` (parser reads `subject` from JSON).
  - `InboxInsightsAiDigestSheetView.swift` (~L456): inspect `parseDigestResponse` call and pass `res.text` (with `""` or fallback title if a separate subject param is taken); keep back-translation (~L468, ~L506) on `aiTranslateText`.
  - `LinkInspectorAiAuditSheetView.swift` (~L646): inspect `parseVerificationReplyResponse` call and pass `res.text` (with `""` if `rawSubject` param exists); keep back-translation (~L659) on `aiTranslateText`.
  - `SubscriptionPortfolioAiAuditSheetView.swift` (~L593): inspect `parseOptOutDraftResponse` call and pass `res.text` (with `""` if `rawSubject` param exists).
  - `ThreadStakeholdersAiNudgeDrawerView.swift` (~L525): inspect `parseNudgeResponse` call and pass `res.text` (with `""` if `rawSubject` param exists); keep back-translation (~L544) on `aiTranslateText`.
  - `AttachmentsHubAiSynthesizerSheetView.swift` (~L436, ~L491): inspect `parseSynthesisResponse` / `parseOutreachDraftResponse` and pass `res.text` (and `""` if subject param exists).
  - `CrossLanguageSearchBarView.swift` (~L470): pass `translatedSubject: "", translatedBody: result.text` to `CrossLanguageSearchEngine.parseAiExpansion(...)`.
  - `SavedViewEditorSheet+AiArchitect.swift` (~L193, ~L295): pass `translatedSubject: "", translatedBody: result.text` to `CrossLanguageSearchEngine.parseAiExpansion(...)` (or matching parser).
- **Segmented `[SEG N]` / prose translation calls that MUST stay on `aiTranslateText`**:
  - `TempMailView+AiDecoder.swift` (~L110 `segBody`, ~L294, ~L308) — migrate ONLY ~L117 (`analysisPrompt`) and ~L215 (`prompt`).
  - `ZipArchiveInspectorSheetView+AiManifest.swift` (~L351 `segmented.payload`) — migrate ONLY ~L235 (`prompt`).
  - `EmailTableExtractorSheetView+AiAnalyst.swift` (~L505 back-translation/prose) — migrate ONLY ~L426 (`prompt` batch JSON/structured call if JSON-prompt; verify `buildBatchTranslationPrompt`).
  - `LabelManagerStudioSheetView+AiTaxonomy.swift` (~L332 `payload.body`): inspect `buildBilingualGlossPayload`; migrate to `aiCompleteText` only if it is a JSON-output prompt, keep on `aiTranslateText` if it uses `[SEG N]` translation markers. Always migrate ~L242 (`Label Taxonomy Audit` JSON prompt).
  - `OtpVaultAiSecuritySheetView.swift` (~L649 back-translation) — migrate ONLY ~L555 and ~L594.
  - `SnoozedAiReentrySheetView.swift` (~L709 back-translation) — migrate ONLY ~L685.

## Non-Goals
- Do not touch `RuleTemplates*` or `SyncActivity*` (owned by in-flight tickets).
- Do not touch `PlumePrivacyUI`, `PlumeProductivityUI`, `PlumeComposeUI`, or `PlumeApp` (owned by sibling cleanup tickets).
- Do not write tests or run build/test commands in this fast-dev round.
