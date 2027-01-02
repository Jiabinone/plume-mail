# Compose Markdown Bilingual Split-Preview & Structure-Preserving Translator Studio

## Problem Statement
Plume Mail includes a rich Markdown composer with a live split-pane preview (`ComposeMarkdownPreviewView`). When writing structured international emails — release notes, RFCs, technical proposals, executive updates with headings, tables, bullet lists, blockquotes, links, and fenced code blocks — generic plain-text translation frequently breaks Markdown syntax, corrupts fenced code snippets or URLs, and offers no way to preview or synthesize a clean **interleaved bilingual Markdown email** (original + translation per section) right beside the editor.

## Goals
- Create a pure-Swift structure-preserving Markdown AST translation, bilingual interleaving, and syntax/fact integrity engine in `PlumeComposeKit` (`ComposeMarkdownAiModels.swift`, `ComposeMarkdownAiEngine.swift`, `ComposeMarkdownAiL10n.swift`).
- Enhance `ComposeMarkdownPreviewView` (keeping all existing call sites such as `ComposeMailMergeDiagnosticsView` 100% source-compatible via default `nil` parameters) with an inline **Preview Mode Segmented Toggle** (`Source` / `Translated` / `Bilingual`) and a compact **"AI Bilingual Studio"** launch button in its header bar (`ComposeMarkdownPreviewView+AiBilingual.swift`).
- Wire `store` and `onApplyMarkdown` from `ComposeWindowView+EditorAndActions.swift` into `ComposeMarkdownPreviewView` so users can translate, inspect, and apply directly to the live compose draft.
- Power live AI translation and structural readability polish through `store.client.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json", glossary:TranslationGlossaryStore.shared.rpcGlossaryParams)` with strict preservation of fenced code blocks, inline code, URLs, Markdown tables, and numeric values.
- Provide a dedicated `ComposeMarkdownAiStudioSheetView` (`820 × 600` Atelier sheet) featuring:
  - Target language selector (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`), register/tone selector (`Executive`, `Technical`, `Warm`, `Concise`), and glossary-lock badge;
  - Deterministic **Markdown Syntax & Fact Guard** verifying code-fence parity, URL parity, heading count parity, and numeric/currency preservation;
  - Structural polish suggestions (e.g. concise TL;DR callout banner, heading hierarchy improvements, scannable action bullets);
  - Three one-click actions: **Replace Draft with Translation**, **Insert Interleaved Bilingual Markdown** (paired section-by-section Original + Translation), and **Copy Bilingual Markdown**.

## Design
### 1. Domain Kit (`PlumeComposeKit`)
- **`ComposeMarkdownAiModels.swift`**:
  - `ComposeMarkdownPreviewMode`: `.source`, `.translated`, `.interleavedBilingual`.
  - `ComposeMarkdownAiTone`: `.executive`, `.technical`, `.warm`, `.concise`.
  - `ComposeMarkdownBlockPair`: `id` (index), `kind` (`heading`, `paragraph`, `listItem`, `blockquote`, `codeBlock`, `table`, `divider`), `sourceMarkdown: String`, `translatedMarkdown: String`, `isFrozenLiteral: Bool` (true for fenced code blocks so code is never altered).
  - `ComposeMarkdownIntegrityReport`: `sourceCodeFenceCount`, `translatedCodeFenceCount`, `preservedUrlCount`, `totalSourceUrlCount`, `missingUrls: [String]`, `preservedNumberCount`, `totalSourceNumberCount`, `missingNumbers: [String]`, `isClean: Bool`.
  - `ComposeMarkdownAiResult`: `targetLanguage: TranslationTargetLanguage`, `tone: ComposeMarkdownAiTone`, `translatedMarkdown: String`, `interleavedMarkdown: String`, `blockPairs: [ComposeMarkdownBlockPair]`, `structureSuggestions: [String]`, `tldrCallout: String?`, `integrity: ComposeMarkdownIntegrityReport`, `source: ComposeMarkdownAiSource` (`.ai` / `.localFallback`).
- **`ComposeMarkdownAiEngine.swift`**:
  - `segmentMarkdownBlocks(_ markdown: String) -> [(kind: ComposeMarkdownBlockKind, raw: String, isFrozen: Bool)]`: splits Markdown cleanly into logical blocks while keeping fenced code blocks (` ``` `) intact and flagged `isFrozen = true`.
  - `buildTranslationPrompt(markdown:targetLanguage:tone:localeCode:)`: constructs a strict JSON prompt instructing the model to translate each non-frozen block by index while preserving exact Markdown markers (`#`, `-`, `>`, `**`, `[label](url)`, inline `` `code` ``, table pipes) and numbers, plus optional `tldr_callout` and up to 3 `structure_suggestions`.
  - `parseAiResponse(rawText:sourceMarkdown:targetLanguage:tone:localeCode:) -> ComposeMarkdownAiResult`: fence-tolerant JSON parser that reconstructs `translatedMarkdown`, re-injects frozen code blocks verbatim, builds `interleavedMarkdown` (pairing each translatable block with its localized counterpart in clean blockquote/parallel formatting while keeping code blocks single-instance), and computes `ComposeMarkdownIntegrityReport`.
  - `buildDeterministicFallback(sourceMarkdown:targetLanguage:tone:localeCode:) -> ComposeMarkdownAiResult`: instant local fallback and `--demo` preview synthesizer so preview toggles and studio sheets render immediately even before live AI completes.
  - `evaluateIntegrity(source:translated:) -> ComposeMarkdownIntegrityReport`: extracts URLs (`https?://...`), fenced code blocks, and numeric tokens (`$12,500`, `99.9%`, `Q3`, `2027-01-15`) to surface real-time green/amber integrity badges.
- **`ComposeMarkdownAiL10n.swift`**: complete EN and ZH-Hans key dictionary (`compose_md_ai.*`) with 100% key parity.

### 2. Compose UI (`PlumeComposeUI` + minimal mount in `ComposeWindowView+EditorAndActions.swift`)
- **`ComposeMarkdownPreviewView.swift`**:
  - Keep `init(markdown: String, localeCode: String)` backwards-compatible by adding optional defaulted params: `store: AppStore? = nil`, `onApplyMarkdown: ((String) -> Void)? = nil`.
  - Add `@State` for `previewMode: ComposeMarkdownPreviewMode = .source`, `targetLanguage: TranslationTargetLanguage`, `aiResult: ComposeMarkdownAiResult?`, `isTranslating: Bool`, `showAiStudioSheet: Bool`.
  - Render effective markdown (`source`, `aiResult.translatedMarkdown`, or `aiResult.interleavedMarkdown`) in the existing sandboxed preview & instant native preview, and mount the header controls + sheet from `ComposeMarkdownPreviewView+AiBilingual.swift`.
- **`ComposeMarkdownPreviewView+AiBilingual.swift`**:
  - Compact Atelier header strip (when `store != nil`) with 3-state mode pill (`Source` / `Translated` / `Bilingual`), target language menu, live translate trigger, integrity badge, and "Studio" button opening `ComposeMarkdownAiStudioSheetView`.
  - Inline loading/error micro-banner without breaking WebView stability.
- **`ComposeMarkdownAiStudioSheetView.swift`**:
  - `820 × 600` Atelier sheet with target language + tone selectors, glossary-lock indicator, live AI translate button, Integrity Guard summary bar (Code Fences / URLs / Numbers), block-by-block Side-by-Side Diff & Structural Polish panel (including optional one-click "Prepend TL;DR Callout"), and footer actions: **Replace Draft**, **Insert Interleaved Bilingual**, and **Copy Markdown**.
- **`ComposeWindowView+EditorAndActions.swift`**:
  - Update the `ComposeMarkdownPreviewView(...)` call in `composeBodyStudio` (~8 lines) to pass `store: store` and `onApplyMarkdown: { updated in store.composeState.body = updated; draftSaved = false; scheduleDraftAutosave() }`.

## Non-Goals
- Do not touch `ComposeAttachmentBudgetBarView.swift`, `ComposeImagePrivacyPopoverView*`, `ComposeCrossLang*`, `AppStore.swift`, `Models.swift`, or any Rust crate.
- Do not break `ComposeMailMergeDiagnosticsView.swift` (its 2-argument `ComposeMarkdownPreviewView(markdown:localeCode:)` call must continue compiling unchanged).
- Fast-dev zero-compile mode: do not write unit tests or run build/test/line-check commands.
