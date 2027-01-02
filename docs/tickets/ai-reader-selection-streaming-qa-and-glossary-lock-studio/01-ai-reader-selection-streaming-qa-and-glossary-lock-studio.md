# Ticket: ai-reader-selection-streaming-qa-and-glossary-lock-studio-01

## Objective
Upgrade Plume Mail's Reader Selection Translate & Explain floating studio with:
1. **Instant Glossary-Lock** (lock any highlighted term/phrase directly into `TranslationGlossaryStore` + Rust daemon SQLite via `upsertTranslationGlossary`, with optional 1-click full-email re-translation);
2. **Live Streaming Contextual Follow-Up Q&A & Register Compare** powered by `ai.complete_text_stream` + `AiCompleteStreamHub` (including collapsible Responses API reasoning trace, quick-ask chips, custom question input, Stop/Cancel, and Quote & Reply);
3. Clean extraction of footer controls into `SelectionTranslatePopoverView+Footer.swift` so `SelectionTranslatePopoverView.swift` stays well below 800 lines.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeReaderKit/SelectionStreamingQaModels.swift` (new)
- `apple/Sources/PlumeReaderKit/SelectionStreamingQaL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/SelectionStreamingQaEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/SelectionTranslatePopoverView.swift` (extract footer to `+Footer.swift`, integrate quick-lock & streaming Q&A panels cleanly)
- `apple/Sources/PlumeReaderUI/Views/SelectionTranslatePopoverView+Footer.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/SelectionStreamingQaSectionView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/SelectionGlossaryQuickLockView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift` (pass `store`, `detail`, and glossary-lock/retranslate callbacks into `SelectionTranslatePopoverView`)

## Implementation Plan

### 1. Models, L10n & Prompt/Demo Engine (`PlumeReaderKit`)
- `SelectionStreamingQaModels.swift`:
  - `SelectionQuickAskPreset`: `.riskAndObligations`, `.compareRegisters`, `.howToReply` (with SF symbols & localized titles).
  - `SelectionGlossaryDraft`: `sourceTerm: String`, `targetTerm: String`, `preserveOriginal: Bool`, `domain: String`, `note: String`.
  - `SelectionQaHistoryItem`: `id`, `question`, `answer`, `reasoning`, `isDemo`.
- `SelectionStreamingQaL10n.swift`:
  - Symmetric EN & ZH-Hans strings for all glossary quick-lock labels/domains/toasts, quick-ask presets, custom question placeholder, streaming/reasoning trace disclosure, Stop/Copy/Quote-Reply actions, and error states.
- `SelectionStreamingQaEngine.swift`:
  - `initialGlossaryDraft(selectionText: String, translatedText: String?) -> SelectionGlossaryDraft`: trims/sanitizes selection (defaults `preserveOriginal = true` for short uppercase acronyms/brand-like tokens, otherwise pre-fills `targetTerm` from the selection translation).
  - `buildFollowUpPrompt(selection: ReaderTextSelection, question: String, preset: SelectionQuickAskPreset?, emailSubject: String, senderLabel: String, emailExcerpt: String, targetLanguage: TranslationTargetLanguage, localeCode: String) -> (system: String, prompt: String)`: constructs a tight, email-grounded bilingual prompt for `ai.complete_text_stream`.
  - `demoStreamingResponse(selectionText: String, question: String, preset: SelectionQuickAskPreset?, targetLanguage: TranslationTargetLanguage, localeCode: String) -> (reasoning: [String], answerChunks: [String])`: generates realistic EN/ZH progressive demo chunks for `--demo` mode.

### 2. Modular Reader Selection UI (`PlumeReaderUI`)
- `SelectionTranslatePopoverView+Footer.swift`:
  - Move `cardFooterActions` and `footerActionButton` out of `SelectionTranslatePopoverView.swift` (reducing `SelectionTranslatePopoverView.swift` from 779 lines to ~690 lines) and add compact toggle pills for **"Lock Term / 锁定术语"** and **"Ask Follow-Up / 追问此段"** with active state styling.
- `SelectionGlossaryQuickLockView.swift`:
  - Inline collapsible glass panel inside the expanded selection card:
    * Source term field, Preserve Original toggle, Target translation field (disabled/dimmed when Preserve Original is on), compact Domain segmented/menu picker (`general`, `engineering`, `business`, `legal`, `product`), optional Note field.
    * **Save & Lock / 锁定入库** button that calls `TranslationGlossaryStore.shared.upsert(...)` AND `store.client.upsertTranslationGlossary(entries: [...])` (gracefully handling demo/offline fallback).
    * Upon save, displays a crisp success badge + optional **"Re-translate Email / 用新术语重译全信"** button invoking the callback.
- `SelectionStreamingQaSectionView.swift`:
  - Inline collapsible streaming Q&A panel inside the expanded selection card:
    * 3 one-click `SelectionQuickAskPreset` chips + compact custom question TextField with submit button.
    * Streams live via `AiCompleteStreamHub.shared.start(..., scenario: .analysis, outputLanguage: ..., injectStoredGlossary: true)` guarded by local `ownedStreamId`, or runs progressive `--demo` simulation when `!store.settings.ai.enabled && isDemoMode`.
    * Displays collapsible **Responses API Reasoning Trace** disclosure with live TTFT/glossary count badges, streaming answer text with `.textSelection(.enabled)`, inline **Stop** button while streaming, and **Copy** / **Quote & Reply** action buttons once settled.
    * Cleans up/cancels active stream on selection change or `.onDisappear`.
- Update `SelectionTranslatePopoverView.swift`:
  - Accept optional `store: AppStore? = nil`, `emailSubject: String = ""`, `senderLabel: String = ""`, `emailExcerpt: String = ""`, and `onRetranslateEmailWithGlossary: (() -> Void)? = nil` (defaulted for full backward compatibility).
  - Embed `SelectionGlossaryQuickLockView` and `SelectionStreamingQaSectionView` inside the expanded card scroll content when toggled open, keeping total file length safely ≤ 730 lines.

### 3. Host Wiring (`PlumeApp`)
- Update `apple/Sources/PlumeApp/Views/MessageDetailView+SelectionTranslate.swift`:
  - Pass `store`, `emailSubject: detail.summary.subject`, `senderLabel: detail.summary.from.displayLabel`, `emailExcerpt`, and `onRetranslateEmailWithGlossary` (calling `store.applyGlossaryAndRetranslate(for: detail)`) into `SelectionTranslatePopoverView`.
  - Allow quoting an AI Q&A answer back into the reply composer smoothly alongside the highlighted passage.

## Quality & Delivery Requirements (Fast Dev Mode)
- **严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（统一在每 3 轮验收轮集中验证）。
- 请人工逐行核对 Swift 6 `@MainActor` / `package` 可见性、显式模块 `import`、`SelectionTranslatePopoverView.swift` 及所有新文件严格 ≤ 800 行、EN/ZH 双语键对称与 `--demo` 流畅体验。
