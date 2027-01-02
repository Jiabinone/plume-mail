# Nested `.eml` Forwarded Email AI Bilingual Forensic Decoder & Cross-Language Escalation Studio

## 1. Problem & User Value

Cross-border legal, procurement, compliance, and customer-escalation workflows routinely attach original emails as nested `.eml` (`message/rfc822`) files—often written in another language (Japanese vendor escalations, German legal notices, English partner disputes, Chinese approvals) and containing buried forwarding hops, technical `Authentication-Results` / `Reply-To` spoofing cues, and embedded sub-attachments.

Today `NestedEmlViewerSheetView` parses and renders nested `.eml` attachments safely (Preview, Headers, Attachments, Raw Source, recursive depth drill-down), but leaves the user to manually translate foreign-language bodies, decipher RFC 5322 security headers, extract key claims/dates/amounts, and draft an evidence-backed reply or internal escalation in the right language.

This feature adds an end-to-end **AI Bilingual Forensic Decoder & Cross-Language Escalation Studio** directly inside `NestedEmlViewerSheetView` powered by Plume Mail's Responses API (`/responses`) RPCs (`ai.draft_reply` anchored on `item.messageId` and `ai.translate_text` with `[SEG N]` batch markers + `TranslationGlossaryStore` + SQLite `translation.cache_get`/`cache_set`).

## 2. Goals & Non-Goals

### Goals
1. **AI Bilingual Forensic Brief & Chain Decoder Drawer**:
   - Triggered from a compact AI pill in `NestedEmlViewerSheetView`'s header/tab bar (resets cleanly when pushing/popping nested `.eml` frames in `stack`).
   - Auto-detects the nested `.eml`'s source language (`NLLanguageRecognizer` + AI confirmation).
   - Produces a structured bilingual brief in the user's chosen reading language (`TranslationTargetLanguage`, 7 languages):
     - Overall authenticity & urgency verdict (`safe`, `caution`, `highRisk`, `critical`) explaining `NestedEmlSecuritySummary` signals (`replyToMismatch`, `authResultsSnippet`, `suspiciousHostHints`, blocked trackers) in plain human language rather than raw RFC header jargon.
     - Executive headline + 2–4 sentence summary of who said what across the nested email/forwarded chain.
     - Key extracted facts/claims (`amount`, `deadline`, `commitment`, `identity`, `risk`) with exact quoted snippets and bilingual explanations.
     - Actionable next-step recommendations.
2. **Paragraph-Level Bilingual Translation with Glossary Enforcement**:
   - Splits the nested `.eml`'s `sanitizedPreviewText` / `plainBody` into clean readable paragraphs (capped safely at 24 paragraphs / 10,000 chars with truncation indicator).
   - Uses `[SEG N]` markers via `store.client.aiTranslateText(subject:body:targetLanguage:)` with active `TranslationGlossaryStore.shared.enabledEntries` injected as explicit preserve/term instructions.
   - Displays **Bilingual Interleaved** or **Translation Only** toggle directly inside the AI Decoder drawer, with one-click Copy Bilingual Markdown.
   - Persists both the forensic brief (`nested_eml_ai_brief:<fingerprint>:<lang>`) and bilingual translation (`nested_eml_ai_tr:<fingerprint>:<lang>:<glossaryFp>`) via SQLite `translation.cache_get`/`cache_set` outside `--demo` mode (never polluting production cache in `--demo`).
3. **Cross-Language Evidence Reply & Escalation Studio (`NestedEmlAiEscalationSheetView`)**:
   - One-click CTA from the AI Decoder drawer to draft either:
     - **Reply to Original Sender** (`replyOriginal`),
     - **Forward Internal Escalation** (`internalEscalation`),
     - **Compliance / Security Report** (`securityReport`), or
     - **Request Clarification / Proof** (`requestClarification`).
   - Tone selector (`executive`, `diplomatic`, `firm`, `legalFormal`) + Target Language selector (defaulting to detected counterparty language for `replyOriginal`, or user UI language for `internalEscalation`) + **Native Back-Translation Verification** panel.
   - **Evidence Fact Guard**: verifies that key extracted dates, amounts, message IDs, and sender addresses referenced from the nested `.eml` survive intact in the generated draft (highlighting preserved vs missing tokens).
   - **One-Click Handoff to Compose**: writes subject/body/recipient into `store.composeState` (applying account signature via `ComposeSignatureHelper.applyInitialSignature`) and opens `openWindow(id: "compose")`.
4. **Offline `--demo` & AI-Disabled Graceful Experience**:
   - In `--demo` mode (`store.isDemoMode || store.launchDemoMode`), provides rich, realistic bilingual EN & ZH-Hans demo forensic briefs, paragraph-by-paragraph bilingual translations, and escalation drafts with back-translations without requiring network calls.
   - Outside `--demo`, when `!store.settings.ai.enabled`, shows deterministic local forensic summary derived from `NestedEmlInspection.security` + inline CTA button invoking `@Environment(\.openSettings)` to configure AI.

### Non-Goals
- No new Rust RPC endpoints or third-party Swift packages.
- No modification to `NestedEmlViewerEngine.swift`, `LocalArchiveParser.swift`, or shared `PlumeModels`/`PlumeClient` files.
- No automatic network fetches on opening `NestedEmlViewerSheetView` unless the user explicitly toggles/runs AI Decoder (or hits cache).

## 3. Architecture & File Ownership

### `PlumeAttachmentsKit` (Pure Swift, `Sendable`, Zero UI Imports)
1. `apple/Sources/PlumeAttachmentsKit/NestedEmlAiModels.swift`
   - `NestedEmlAiRiskLevel`: `safe`, `caution`, `highRisk`, `critical`
   - `NestedEmlAiFactCategory`: `amount`, `deadline`, `commitment`, `identity`, `security`, `attachment`
   - `NestedEmlAiExtractedFact`: `id`, `category`, `label`, `verbatimValue`, `bilingualExplanation`
   - `NestedEmlAiForensicBrief`: `detectedSourceLanguage`, `targetLanguage`, `riskLevel`, `headline`, `executiveSummary`, `securityPlainExplanation`, `facts: [NestedEmlAiExtractedFact]`, `recommendedActions: [String]`, `isHeuristicFallback: Bool`
   - `NestedEmlBilingualParagraph`: `id: Int`, `original: String`, `translated: String`
   - `NestedEmlBilingualTranslation`: `targetLanguage`, `translatedSubject`, `paragraphs: [NestedEmlBilingualParagraph]`, `wasTruncated: Bool`, `glossaryTermCount: Int`
   - `NestedEmlEscalationIntent`: `replyOriginal`, `internalEscalation`, `securityReport`, `requestClarification`
   - `NestedEmlEscalationTone`: `executive`, `diplomatic`, `firm`, `legalFormal`
   - `NestedEmlFactGuardItem` & `NestedEmlFactGuardResult`
   - `NestedEmlEscalationDraft`: `recipientSuggestion`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `targetLanguage`, `nativeLanguage`, `factGuard: NestedEmlFactGuardResult`
2. `apple/Sources/PlumeAttachmentsKit/NestedEmlAiL10n.swift`
   - Complete EN & ZH-Hans dictionary with 1:1 key parity (`nested_eml_ai.*` namespace) and `string(_:localeCode:)` / `format(_:localeCode:_:)`.
3. `apple/Sources/PlumeAttachmentsKit/NestedEmlAiEngine.swift`
   - Deterministic FNV-1a 64-bit content fingerprint over `inspection.fileName`, `inspection.depth`, `inspection.message.messageId`, `inspection.message.subject`, and `inspection.message.sanitizedPreviewText`.
   - Cache key builders (`nested_eml_ai_brief:...`, `nested_eml_ai_tr:...`) + JSON encode/decode helpers.
   - `detectSourceLanguage(for inspection:)` using `NaturalLanguage.NLLanguageRecognizer`.
   - `splitParagraphs(from inspection:, maxParagraphs: 24, maxChars: 10_000)` + `[SEG N]` marker encoder & tolerant parser (`encodeSegmentedBody`, `parseSegmentedTranslation`) with glossary prompt block (`buildGlossaryDirective`).
   - `buildForensicPrompt(inspection:, targetLanguage:)` & tolerant JSON extractor/parser (`parseForensicBrief(raw:, inspection:, targetLanguage:)`).
   - `buildHeuristicBrief(inspection:, targetLanguage:)` for instant local/AI-disabled fallback.
   - `buildEscalationPrompt(...)`, `parseEscalationDraft(...)`, and `verifyEvidenceFacts(draftText:, inspection:, selectedFacts:)` (checks exact dates, currency/amounts, email addresses, Message-ID tokens).
   - `demoForensicBrief(...)`, `demoBilingualTranslation(...)`, and `demoEscalationDraft(...)` for `--demo` offline mode in both EN & ZH-Hans.
   - `exportBilingualMarkdown(inspection:, brief:, translation:, localeCode:)`.

### `PlumeAttachmentsUI` (Native SwiftUI Atelier)
4. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlViewerSheetView.swift`
   - Minimal surgical edits (keep total lines <= 705):
     - Expose minimal needed `@State` / helpers from `private` to `internal` (`stack`, `currentInspection`, `localeCode`, `isDemoActive`, `feedbackMessage`, `feedbackIsError`, `palette`) for sibling extension access.
     - Add AI Decoder `@State` properties (`showAiDrawer`, `aiTargetLanguage`, `aiBrief`, `aiTranslation`, `isRunningAiBrief`, `isRunningAiTranslation`, `aiErrorMessage`, `showAiEscalationSheet`, `aiBriefTask`, `aiTranslationTask`).
     - Place `aiDecoderHeaderButton` in `headerBar` (next to close button) and render `aiDecoderDrawerContainer(inspection)` as a collapsible right-hand split pane (`width: 340`, expanding sheet width smoothly from `820` to `1120` when open, or clean inline split within `1080×600`) when `showAiDrawer` is active.
     - Attach `.sheet(isPresented: $showAiEscalationSheet)` presenting `NestedEmlAiEscalationSheetView`.
     - Reset/cancel AI state cleanly inside `drillIntoNestedAttachment`, `popNestedFrame`, `loadInitial`, and `.onDisappear`.
5. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlViewerSheetView+AiDecoder.swift`
   - Async orchestration methods (`runAiForensicBrief(forceRefresh:)`, `runAiBilingualTranslation(forceRefresh:)`, `resetAiStateForFrameChange()`, `copyAiBilingualMarkdown()`, `openAiEscalationSheet()`).
   - Uses SQLite cache (`getTranslationCache`/`setTranslationCache`) when `!isDemoActive`, Live Responses API (`store.client.aiDraftReply(messageId: item.messageId, instruction: ..., outputLanguage: ...)` and `store.client.aiTranslateText(subject:body:targetLanguage:)`) when `store.settings.ai.enabled`, and rich `--demo` / local heuristic fallback otherwise.
6. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlAiDecoderDrawerView.swift`
   - Sleek Plume Atelier right-hand drawer with:
     - Target language menu (7 `TranslationTargetLanguage` options) + Refresh button + Close button.
     - Segmented mode switcher: **Forensic Brief** (`brief`) | **Bilingual Reader** (`bilingual`).
     - **Forensic Brief** view: risk badge + plain-language security verdict card (translating SPF/DKIM/DMARC/Reply-To signals), executive headline & summary, selectable extracted fact cards (checkable to cite in escalation draft), recommended action list, and primary CTA **"Draft Bilingual Reply / Escalation"**.
     - **Bilingual Reader** view: display mode toggle (**Interleaved** / **Translation Only**), glossary badge showing active preserved term count, translated subject card, scrollable paragraph-by-paragraph original + translated pairs, truncation notice if applicable, and **Copy Bilingual Markdown** button.
     - AI-disabled banner with one-click **Open AI Settings** button (`@Environment(\.openSettings)`).
7. `apple/Sources/PlumeAttachmentsUI/Views/NestedEmlAiEscalationSheetView.swift`
   - Focused 740×580 modal sheet for cross-language reply/escalation drafting:
     - Intent chips (`replyOriginal`, `internalEscalation`, `securityReport`, `requestClarification`), Tone chips (`executive`, `diplomatic`, `firm`, `legalFormal`), Target Language picker, and selectable evidence facts from the nested `.eml`.
     - **Generate / Regenerate** action via Responses API (or `--demo` fixture).
     - Split or stacked **Target-Language Draft** (editable recipient/subject/body) + **Native Back-Translation Verification** card + **Evidence Fact Guard** pill strip showing preserved vs missing tokens (dates, amounts, sender/message-IDs).
     - **Copy Draft** and **Open in Compose** buttons (handoff via `store.composeState` + `ComposeSignatureHelper.applyInitialSignature` + `openWindow(id: "compose")`).

## 4. Verification Plan (Deferred to Consolidated Verification Round)
- Fast-dev zero-compile mode: compile, file-size redline checks, unit tests, and Zero-Hijack Peekaboo UI checks (`--view unified_inbox --lang en`, `--lang zh-Hans`, `--appearance dark` opening a `.eml` attachment in Attachments / Reader) are executed in the scheduled 3-round verification pass.
