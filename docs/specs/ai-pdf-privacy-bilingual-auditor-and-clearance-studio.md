# Spec: AI PDF Privacy Risk Auditor, Bilingual Hidden-Note Translator & Clearance Studio

## 1. Background & User Problem
`PdfPrivacyInspectorSheetView` currently inspects PDF attachments locally via `PdfPrivacyEngine` and displays raw document-info metadata (`Author`, `Creator`, `Producer`, `Title`, `Subject`, `Keywords`, timestamps), embedded annotations/comments/links, bookmark counts, and form fields alongside manual scrub toggles.

For cross-border executives, legal/finance teams, and consultants handling international PDFs, three critical gaps remain:
1. **Risk Blindness**: Raw metadata and sticky-note annotations do not explain *why* a leak matters (e.g., an internal employee handle in `Author`, a draft legal caveat in page 2 comments, or an internal build toolchain in `Producer`) or which scrub flags should be enabled.
2. **Foreign-Language Hidden Notes**: Embedded PDF review comments, sticky notes, and metadata fields frequently arrive in foreign languages (Japanese, German, French, Chinese, etc.). Users cannot quickly read what hidden remarks say before deciding whether to scrub them or push back to the sender.
3. **Clearance & Pushback Loop**: After auditing or scrubbing a PDF, users still manually draft either a compliance clearance cover note ("Sanitized PDF attached; N hidden items stripped") or a cross-language pushback email asking the sender for a clean release version — risking accidentally pasting the exact scrubbed PII back into the email.

## 2. Goals & Non-Goals
### Goals
- Add an optional slide-in **AI Privacy Auditor Drawer** (`PdfPrivacyAiAuditorDrawerView`) inside `PdfPrivacyInspectorSheetView` with two tabs:
  - **Audit (`audit`)**: Responses API-powered exposure diagnosis with calibrated risk score (`0–100`), clearance verdict (`safeToShare` / `scrubRecommended` / `doNotShareUnscrubbed`), executive summary, itemized exposure findings (referencing metadata keys or annotation page indices), and a **Recommended Scrub Policy** with one-click **Apply Policy** + **Undo Policy** directly mutating `scrubOptions`.
  - **Bilingual (`bilingual`)**: Batch `[SEG N]` translation of all non-empty PDF metadata values (`title`, `subject`, `keywords`, `author`) and embedded annotation comments (`contentsPreview`) across all 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), honoring `TranslationGlossaryStore.shared` terms, with side-by-side original vs translated cards and copyable Bilingual Audit Markdown report.
- Add an **AI Bilingual Clearance & Pushback Memo Studio** (`PdfPrivacyAiClearanceSheetView`) supporting 3 intents (`clearanceCoverNote` / `senderCleanCopyRequest` / `internalComplianceMemo`), 3 tones (`formalCompliance` / `politePartner` / `internalSecurity`), target language selector, instant **Back-Translation Verification**, and a dual **Evidence & Non-Leak Fact Guard**:
  - **Fact Preservation Check**: verifies exact filename, page count, and scrubbed item count appear accurately.
  - **PII Non-Leak Check**: verifies sensitive scrubbed author/comment values are *not* accidentally pasted verbatim into an external clearance or pushback draft!
  - One-click **Copy Bilingual Memo** and **Open in Compose** (`store.prepareNewCompose()` + `openWindow(id: "compose")`).
- Persist AI audit & bilingual translation payloads in SQLite KV cache (`translation.cache_get` / `translation.cache_set`) using deterministic FNV-1a content keys (`pdf_ai_audit:<hash>:<lang>` and `pdf_ai_bilingual:<hash>:<lang>`) with 6-hour TTL (skipping cache writes for demo samples).
- Provide complete offline `--demo` fixtures matching `PdfPrivacyEngine.makeDemoSensitivePDF()` and heuristic fallback + `Settings -> AI` CTA when cloud AI is disabled.

### Non-Goals
- No third-party Swift packages, no Rust daemon schema changes, and no new backend RPC endpoints (reuse `store.client.aiDraftReply`, `store.client.aiTranslateText`, `getTranslationCache`, `setTranslationCache`).
- Do not modify `PdfPrivacyEngine.swift` or `PdfPrivacyModels.swift` (keep strictly additive in new `PdfPrivacyAi*` files).

## 3. Architecture & Module Ownership
### `PlumeAttachmentsKit` (Pure Domain Logic, depends only on `PlumeModels`)
- `PdfPrivacyAiModels.swift`:
  - `PdfAiDrawerTab` (`audit`, `bilingual`)
  - `PdfAiClearanceVerdict` (`safeToShare`, `scrubRecommended`, `doNotShareUnscrubbed`)
  - `PdfAiExposureCategory` (`identityLeak`, `hiddenCommentary`, `toolchainFingerprint`, `timelineTrace`, `externalLink`, `interactiveStructure`)
  - `PdfAiExposureFinding`, `PdfAiRecommendedPolicy`, `PdfAiAuditReport`
  - `PdfAiTranslatedSegment` (`id`, `sourceKind`, `label`, `pageIndex`, `originalText`, `translatedText`, `severity`)
  - `PdfAiBilingualTranslation`
  - `PdfAiClearanceIntent` (`clearanceCoverNote`, `senderCleanCopyRequest`, `internalComplianceMemo`)
  - `PdfAiClearanceTone` (`formalCompliance`, `politePartner`, `internalSecurity`)
  - `PdfAiFactGuardReport` (`preservedFacts`, `missingFacts`, `leakedSensitiveTokens`, `isClean`)
  - `PdfAiClearanceDraft` (`intent`, `tone`, `targetLanguage`, `subject`, `body`, `backTranslation`, `factGuard`, `generatedAt`, `isDemo`, `isHeuristic`)
- `PdfPrivacyAiEngine.swift`:
  - Deterministic FNV-1a cache key builders (`auditCacheKey`, `bilingualCacheKey`, 6h TTL envelope)
  - Compact structured prompt builders for Responses API audit JSON, `[SEG N]` bilingual batch translation (integrating `TranslationGlossaryStore.shared.activeTerms()`), and clearance/pushback drafting + back-translation
  - Fault-tolerant JSON fence stripper & decoder + `[SEG N]` tolerant parser
  - Dual **Evidence & Non-Leak Fact Guard** (`evaluateFactGuard(draft:report:scrubResult:intent:)`)
  - Rich deterministic `demoAuditReport(...)`, `demoBilingualTranslation(...)`, `demoClearanceDraft(...)`, and `heuristicAuditReport(...)` / `heuristicClearanceDraft(...)`
  - `exportBilingualAuditMarkdown(...)`
- `PdfPrivacyAiL10n.swift`:
  - Complete symmetric EN / `zh-Hans` string tables (`pdf_ai.*` namespace) with zero missing keys.

### `PlumeAttachmentsUI` (Native SwiftUI Views)
- `PdfPrivacyInspectorSheetView.swift`:
  - Minimal hook: add `@Environment(\.openWindow)` & `@Environment(\.openSettings)`, AI drawer/sheet `@State` properties, header **AI Auditor** sparkle toggle button, smooth dynamic sheet width (`760` collapsed / `1080` expanded with trailing `320pt` drawer), `.sheet(isPresented: $showAiClearanceSheet)`, and `onDisappear` task cancellation. Keep file well under 620 lines.
- `PdfPrivacyInspectorSheetView+AiAuditor.swift`:
  - All orchestration: SQLite KV cache lookup/save, live Responses API calls (`aiDraftReply` anchored to `item.messageId` or `store.messages.first?.id`, graceful fallback to `aiTranslateText`), `[SEG N]` batch translation, one-click `applyRecommendedScrubPolicy` with `previousScrubOptions` Undo, Markdown copy, and `openInCompose` handoff.
- `PdfPrivacyAiAuditorDrawerView.swift`:
  - 320pt trailing drawer following Plume Atelier visual grammar: header with target language picker + refresh/close controls, segmented `Audit | Bilingual` tabs, risk score gauge + clearance verdict badge, one-click Recommended Policy card (Apply / Undo), itemized exposure cards, bilingual original-vs-translated segment cards, and sticky footer CTA (`Copy Bilingual Audit` + `Clearance Memo Studio`).
- `PdfPrivacyAiClearanceSheetView.swift`:
  - Dedicated `820×600` studio sheet: intent & tone segmented selectors, 7-language target picker, optional user instruction field, side-by-side editable Target Draft (Subject + Body) and Back-Translation Verification pane, live **Evidence & Non-Leak Fact Guard** pill strip (highlighting both preserved facts and any accidental PII re-leak warning), plus `Copy Bilingual Memo` and `Open in Compose`.

## 4. Live AI & Fallback Strategy
1. If `isDemoActive`: return rich localized demo fixtures immediately (no network call, no SQLite cache pollution).
2. If `!store.settings.ai.enabled`: return deterministic local `heuristicAuditReport` / `heuristicClearanceDraft` + inline banner with one-click **Open AI Settings** button (`store.selectedSettingsTab = .ai; dismiss(); openSettings()`).
3. If live AI is enabled:
   - Check SQLite KV cache (`getTranslationCache(key:)`) unless `forceRefresh == true`.
   - Call `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: targetLang.rawValue)` (if no `anchorId` exists in an empty mailbox, gracefully fall back to `aiTranslateText` + heuristic merge).
   - For Bilingual tab and Back-Translation, call `store.client.aiTranslateText(subject: ..., body: segPayload, targetLanguage: targetLang.rawValue)`.
   - Persist successful live responses to `setTranslationCache(key:contentJson:)`.

## 5. File Size & Concurrency Compliance
- Every Swift file strictly `<= 800` lines; Swift 6 strict concurrency (`Sendable` models, `@MainActor` UI state, cancellable `Task` handles).
- Zero third-party dependencies; explicit `import PlumeAttachmentsKit` / `import PlumeModels` / `import PlumeClient` / `import PlumeAppCore`.
