# Reader Image OCR & AI Bilingual Visual Decoder Studio

## Problem & Motivation
Cross-language email users constantly receive embedded images and screenshots: Japanese/Chinese/English UI screenshots, Slack/Teams chat captures, scanned invoices/receipts, shipping labels, error dialogs, event flyers, and chart slides. Today `ReaderImageLightboxSheetView` only zooms, rotates, copies, and saves pixels — users must manually retype foreign text from screenshots or copy-paste into external translators.

## Product Solution
Upgrade `ReaderImageLightboxSheetView` into a native macOS **Vision OCR + AI Bilingual Visual Decoder & Reply Studio** with zero third-party packages:
1. **On-Device Apple Vision OCR (`VNRecognizeTextRequest`)**:
   - Triggered explicitly by the user clicking **AI Decode / AI 图文解码** in the Lightbox top toolbar (never auto-runs or transmits raw pixels).
   - Runs `VNRecognizeTextRequest` with `.accurate` recognition, language correction enabled, and multi-language recognition hints (`zh-Hans`, `zh-Hant`, `en-US`, `ja-JP`, `ko-KR`, `fr-FR`, `de-DE`, `es-ES`) on `currentPayload.image` (`CGImage`).
   - Preserves reading-order text blocks (normalized top-to-bottom, left-to-right grouping with per-block confidence) so dense screenshots, receipts, and posters produce clean segmented paragraphs.
   - Under `--demo` (or when `currentPayload.isDemoPreview == true`), produces rich, deterministic multi-block offline OCR transcripts matched to the image filename/email context so every demo image works instantaneously with zero network calls.
2. **AI Bilingual Visual Decoder Drawer (`ReaderImageAiDecoderDrawerView`)**:
   - Docked collapsible 340pt right-hand Atelier inspector panel inside `ReaderImageLightboxSheetView` (expandable via toolbar toggle without blocking zoom/pan/rotate).
   - **7-Language Target Switcher**: `zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es` (defaults to the app UI locale or user-selected language).
   - **Executive Visual Brief & Document Classification**: Calls real daemon AI (`store.client.aiDraftReply(messageId: detail.summary.id, instruction: ...)` via Responses API) to classify the image (`screenshotUi`, `receiptInvoice`, `posterFlyer`, `chartSlide`, `errorLog`, `documentScan`, `general`) and return a crisp executive summary + key takeaways + extracted structured facts (dates, amounts, URLs, tracking/order/error codes, action items).
   - **Segmented Bilingual OCR Translation (`[SEG N]`)**: Translates OCR text blocks via `store.client.aiTranslateText` with active Translation Glossary hints and tolerant `[SEG N]` parser (plus line-alignment fallback), rendering interleaved Original + Translated blocks with per-block copy and one-click **Copy Bilingual Markdown**.
   - **Deterministic OCR Fact Guard**: Extracts numeric amounts, dates, URLs, emails, and alphanumeric error/order codes from raw OCR text and verifies whether the AI summary/facts/translation preserve them verbatim and introduce zero hallucinated codes/numbers, surfacing a clean verified/warning badge.
   - **24h SQLite KV Cache**: Persists decoded reports via `store.client.getTranslationCache` / `setTranslationCache` under `img_ai:<fnv1a>` (keyed by messageId, partId, OCR text hash, targetLanguage, uiLocale, glossary fingerprint; skips writes in `--demo` mode; supports explicit **Regenerate**).
3. **Bilingual Visual Follow-Up / Reply Studio (`ReaderImageAiReplySheetView`)**:
   - Opened from the decoder drawer's **Draft Reply / 生成回复** action.
   - Four image-aware intents: *Acknowledge & Confirm*, *Clarify Visual Detail*, *Report Error / Bug from Screenshot*, *Share Bilingual Summary*.
   - Supports 7 target languages, 4 cultural tones (*Warm Professional*, *Executive Crisp*, *Technical Concise*, *Polite Formal*), optional user note, **Side-by-Side Back-Translation Verification**, **OCR Fact Guard**, and **1-Click Open in Compose** handoff (`store.prepareReply(detail: detail, replyAll: false)` + pre-filled subject/body + `openWindow(id: "compose")`).

## Architecture & Owned Files
- **`PlumeReaderKit`** (depends only on `PlumeModels`; uses Apple system `Vision` & `CoreGraphics`):
  - `ReaderImageAiModels.swift`: `ReaderImageOcrBlock`, `ReaderImageOcrTranscript`, `ReaderImageVisualKind`, `ReaderImageExtractedFact`, `ReaderImageTranslatedBlock`, `ReaderImageFactGuardReport`, `ReaderImageAiDecodeReport`, `ReaderImageReplyIntent`, `ReaderImageReplyTone`, `ReaderImageReplyDraft`, `ReaderImageAiCacheEnvelope` (24h TTL), `ReaderImageAiDecoderState` (bundled single `@State` value for the Lightbox view).
  - `ReaderImageAiEngine.swift`:
    - `recognizeText(from cgImage: CGImage) async throws -> ReaderImageOcrTranscript` (off-main-actor `Task.detached` using `VNRecognizeTextRequest`).
    - Deterministic FNV-1a 64-bit cache key builder (`img_ai:<hex>`) + 24h TTL envelope codec.
    - Prompt builders for Responses API JSON visual brief/facts extraction, `[SEG N]` glossary-aware OCR block translation, and contextual reply + back-translation generation.
    - Tolerant JSON fence extractor, `[SEG N]` segment aligner, Markdown bilingual transcript exporter, and deterministic `evaluateOcrFactGuard(ocrText:summary:facts:translatedText:)`.
    - Rich offline `--demo` OCR transcripts, bilingual decode reports, and reply fixtures in EN & ZH-Hans.
  - `ReaderImageAiL10n.swift`: Complete `en` and `zh-Hans` tables with 100% key parity.
- **`PlumeReaderUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`):
  - `ReaderImageAiDecoderDrawerView.swift`: Docked 340pt Atelier side panel showing OCR status, visual kind badge, target language picker, executive brief, Fact Guard pill, extracted key facts chips, bilingual OCR blocks (Original / Bilingual / Translated filter), copy/export buttons, regenerate, and "Draft Reply" CTA.
  - `ReaderImageAiReplySheetView.swift`: 780×560 sheet for intent/language/tone selection, generated reply + back-translation verification, Fact Guard check, Copy, and Open in Compose handoff.
  - `ReaderImageLightboxSheetView+AiDecoder.swift`: Orchestrates OCR extraction, SQLite KV cache lookup/store, live AI RPC dispatch (`aiDraftReply` + `aiTranslateText`), graceful AI-disabled banner with Settings CTA, `--demo` offline path, image-switch state sync, and compose handoff.
  - `ReaderImageLightboxSheetView.swift`: Minimal wiring hook (≤ 40 lines added, stays < 700 lines) adding `@State var aiDecoderState = ReaderImageAiDecoderState()`, toolbar **AI Decode** button, horizontal split hosting `ReaderImageAiDecoderDrawerView` when toggled open, `.sheet` for `ReaderImageAiReplySheetView`, and exposing needed internal properties (`currentItem`, `currentPayload`, `localeCode`, `feedbackMessage`, `feedbackIsError`) for the sibling extension.

## Privacy & Graceful Degradation
- **Explicit Opt-In & Zero-Pixel Upload**: Only local Apple Vision OCR text + compact email subject/sender metadata is sent to the configured AI provider when the user clicks **AI Decode**; raw image bytes never leave the Mac.
- **No Text Detected**: When OCR finds no text on a pure photo, shows a calm empty-OCR notice with an option to retry after rotating the image (in case a scan was upside-down).
- **AI Disabled Outside `--demo`**: Still runs 100% local Apple Vision OCR so the user can view/copy the extracted OCR text immediately, alongside an inline CTA to enable AI in Settings -> AI for bilingual translation & fact extraction.

## Hard Constraints
- Zero third-party Swift dependencies (native `Vision`, `AppKit`, `SwiftUI` only).
- All production files strictly ≤ 800 lines; keep `ReaderImageLightboxSheetView.swift` under 720 lines.
- EN and ZH-Hans L10n key sets must be 100% symmetric.
- Fast zero-compile mode: do not write tests or invoke build/test/line-check scripts.
