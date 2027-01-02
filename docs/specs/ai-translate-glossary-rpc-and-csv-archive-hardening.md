# Spec: Structured Glossary/Tone in `ai.translate_text`, Chunked Wide-CSV Header Translation, Single-Message Archive Export & Token-Aware Sieve Block Splitting

## Background & Goals
Four concrete cleanup items in `CLOSING_CLEANUP_QUEUE` strengthen Plume Mail's AI translation pipeline, attachment translation resilience, and Sieve parser reliability without touching any in-flight files:

1. **First-class `glossary` & `tone` parameters on `ai.translate_text`**: `ai.translate_stream` already supports `tone` and structured `TranslationGlossaryParam` entries via `plume-ai`'s `describe_translation_tone` and `build_glossary_prompt_section`, while `ai.translate_text` only accepts `(subject, body, target_language)`. Adding optional `tone` and `glossary` fields to `ai.translate_text` lets `GlossaryAiSandboxSheetView` (and any future non-streaming translator) pass structured glossary constraints directly to Responses API (`/responses`) instead of stuffing prompt directives into `target_language`.
2. **Chunked `[SEG N]` header translation for wide CSV/TSV tables**: Wide spreadsheets (`> 24` columns) currently send all headers in a single `[SEG N]` prompt, risking truncated or dropped segments on long tables. Splitting headers into bounded sequential batches (`24` columns per batch) ensures reliable translation for 40+ column datasets.
3. **Single-message bilingual `.md` / `.txt` export in Local Archive Inspector**: Users can export the full archive Historian dossier, but individual email bilingual translations inside `LocalArchiveAiDrawerView` currently only support clipboard copy. Adding direct `.md` / `.txt` file export completes the offline archive workflow.
4. **Token-aware Sieve block extraction in `SieveAiArchitectEngine`**: `extractRuleBlocks(from:)` currently counts `{` and `}` characters naively on raw lines, which breaks when a quoted string (`"..."`), line comment (`# ...`), block comment (`/* ... */`), or RFC 5228 `text:` multiline literal contains literal braces.

## Functional Design

### 1. Structured `glossary` & `tone` Support in `ai.translate_text` (Rust + Swift)
- **`crates/plume-ai/src/translation.rs`**:
  - Widen `describe_translation_tone` and `build_glossary_prompt_section` visibility from private `fn` to `pub(crate) fn` so `tasks.rs` shares the exact same terminology and tone prompt rules with `translate_stream`.
- **`crates/plume-ai/src/tasks.rs`**:
  - Add `pub async fn translate_with_options(&self, subject: &str, body: &str, target_language: &str, tone: Option<&str>, glossary: &[TranslationGlossaryItem]) -> Result<(String, String)>`:
    - Build `lang_desc = describe_language(target_language)`.
    - Preserve existing `[SEG N]` vs standard email JSON output contract (`{"translated_subject": "...", "translated_body": "..."}`).
    - When `tone` is `Some(t)` and non-empty, append `Style & Tone: {describe_translation_tone(t)}`.
    - When `glossary` is non-empty, append `build_glossary_prompt_section(glossary)`.
    - Keep `pub async fn translate(&self, subject: &str, body: &str, target_language: &str) -> Result<(String, String)>` delegating directly to `self.translate_with_options(subject, body, target_language, None, &[]).await` for 100% source compatibility.
- **`crates/plume-daemon/src/rpc/ai_polish_translate.rs`**:
  - Extend `AiTranslateTextParams` (preserving `#[serde(deny_unknown_fields)]` with backward-compatible defaults):
    - `#[serde(default)] tone: Option<String>`
    - `#[serde(default)] glossary: Vec<TranslationGlossaryParam>` (importing `TranslationGlossaryParam` from `plume_protocol`).
  - Map `p.glossary` into `Vec<plume_ai::TranslationGlossaryItem>` (filtering empty `source`) and call `client.translate_with_options(&p.subject, &p.body, &lang, p.tone.as_deref(), &glossary_items).await`.
- **`apple/Sources/PlumeClient/PlumeClient+AI.swift`**:
  - Extend `aiTranslateText` with backward-compatible default parameters:
    ```swift
    public func aiTranslateText(
        subject: String,
        body: String,
        targetLanguage: String,
        tone: String? = nil,
        glossary: [TranslationGlossaryParam]? = nil
    ) async throws -> AiTranslateResult
    ```
  - Encode `tone` only when non-empty and `glossary` when provided and non-empty (so older callers send the exact minimal payload while glossary-aware callers transmit structured `TranslationGlossaryParam` entries).
- **`apple/Sources/PlumeReaderUI/Views/GlossaryAiSandboxSheetView.swift`**:
  - Update `runComparison()` in Live AI mode:
    - For `withGlossaryCall`: pass `targetLanguage: lang.aiLanguageCode` and `glossary: currentEntries.map(\.asRpcParam)` directly to `client.aiTranslateText(...)`.
    - For `baselineCall`: pass `targetLanguage: lang.aiLanguageCode` with `glossary: nil`.
  - Keep `--demo` offline comparison and `GlossaryAiEngine.evaluateTermPreservation(...)` unchanged.

### 2. Chunked `[SEG N]` Wide-CSV Header Translation
- **`apple/Sources/PlumeAttachmentsKit/CsvAiAnalystEngine.swift`**:
  - Add `public static let headerTranslationBatchSize: Int = 24`.
  - Add `public struct CsvHeaderSegmentationBatch: Sendable, Equatable` (`public let startIndex: Int`, `public let count: Int`, `public let body: String`).
  - Add `public static func buildHeaderSegmentationBatches(headers: [String], batchSize: Int = headerTranslationBatchSize) -> [CsvHeaderSegmentationBatch]`:
    - Splits `headers` into slices of at most `max(1, batchSize)` items, encoding each batch with local `[SEG 0]..[SEG count-1]` markers via `buildHeaderSegmentationBody(headers: slice)`.
  - Add `public static func mergeBatchedHeaderTranslations(_ batchResults: [(startIndex: Int, count: Int, translatedBody: String)], report: CsvExplorationReport) -> [CsvAiHeaderTranslation]`:
    - Decodes each batch's local `[SEG i]` map via `decodeTranslatedSegments(translatedBody, expectedCount: count)` and writes into global column slot `startIndex + i`.
    - Produces the full ordered `[CsvAiHeaderTranslation]` array for `0..<report.columnCount`, falling back cleanly to the original header name for any omitted column.
  - Keep `buildHeaderSegmentationBody` and `parseHeaderTranslations` intact for compatibility (stay strictly `<= 800` lines).
- **`apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView+AiAnalyst.swift`**:
  - Update `runHeaderTranslation` Live AI path to iterate sequentially over `CsvAiAnalystEngine.buildHeaderSegmentationBatches(headers: report.headers)`, checking `try Task.checkCancellation()` between batches, calling `store.client.aiTranslateText(subject: report.filename, body: batch.body, targetLanguage: lang)`, and merging all batches via `CsvAiAnalystEngine.mergeBatchedHeaderTranslations(...)` before updating state and SQLite cache.

### 3. Single-Message Bilingual Export (`.md` / `.txt`) in Local Archive Inspector
- **`apple/Sources/PlumeAttachmentsKit/LocalArchiveAiEngine+SingleMessageExport.swift` (new sibling file; keeps 783-line `LocalArchiveAiEngine.swift` untouched)**:
  - Define `public enum LocalArchiveSingleExportFormat: String, Sendable, CaseIterable { case markdown, plainText }` with `fileExtension` (`"md"` / `"txt"`).
  - Add `LocalArchiveAiEngine.suggestedSingleMessageExportFilename(message: LocalArchiveMessage, targetLanguage: TranslationTargetLanguage, format: LocalArchiveSingleExportFormat) -> String` (sanitizing unsafe filename characters).
  - Add `LocalArchiveAiEngine.formatSingleMessageExport(message: LocalArchiveMessage, translation: LocalArchiveMessageAiTranslation, layout: LocalArchiveTranslationLayout, format: LocalArchiveSingleExportFormat, localeCode: String) -> String`:
    - Includes message metadata (Subject / Translated Subject, From, To, Date, Target Language), Executive Summary bullets (when present), and body paragraphs rendered according to `layout` (`.bilingual`, `.translatedOnly`, `.originalOnly`) in clean Markdown or Plain Text.
- **`apple/Sources/PlumeAttachmentsKit/LocalArchiveAiL10n.swift`**:
  - Add symmetric EN & ZH-Hans keys (`local_archive_ai.drawer.export_menu`, `local_archive_ai.drawer.export_md`, `local_archive_ai.drawer.export_txt`, `local_archive_ai.drawer.export_saved`, `local_archive_ai.drawer.export_failed`).
- **`apple/Sources/PlumeAttachmentsUI/Views/LocalArchiveAiDrawerView.swift`** & **`apple/Sources/PlumeApp/Views/LocalArchiveInspectorSheetView+AiHistorian.swift`**:
  - Add `package let onExportTranslation: ((LocalArchiveSingleExportFormat) -> Void)?` (default `nil` so callers stay source-compatible) to `LocalArchiveAiDrawerView`, rendering a compact `Menu` button (`square.and.arrow.up`) next to Copy in `controlSubBar` with `.md` and `.txt` options when `onExportTranslation != nil`.
  - Wire `onExportTranslation` in `LocalArchiveInspectorSheetView+AiHistorian.swift` to open `NSSavePanel` with suggested filename and `UTType.plainText`, write UTF-8 contents atomically, and display toast feedback.

### 4. Token-Aware Sieve Block Extraction in `SieveAiArchitectEngine`
- **`apple/Sources/PlumeTriageKit/SieveAiArchitectEngine.swift`**:
  - Replace the naive brace-counting loop in `extractRuleBlocks(from:)` with a lightweight RFC 5228 token-aware line/character scanner:
    - Track lexer state across lines: `inBlockComment` (`/* ... */`), `inQuotedString` (`"..."` honoring `\\` and `\"` escapes), and `inTextLiteral` (triggered by a `text:` token at end of line outside strings/comments and terminated by a line equal to `.` with optional leading/trailing `\r`).
    - Skip `# ...` line comments outside strings/block-comments/text-literals.
    - Only count `{` and `}` when in normal code state (outside strings, comments, and `text:` literals).
    - Record the exact top-level `{` offset to split `condition` and `body` cleanly even if the condition contains quoted `{` characters.

## Non-Goals & Redlines
- Rust `#![forbid(unsafe_code)]`; zero third-party Swift packages.
- Keep every modified and newly created `.rs` / `.swift` file strictly `<= 800` lines (do NOT modify `LocalArchiveAiEngine.swift`).
- Preserve 100% EN / ZH-Hans L10n key parity.
- Zero-compile fast-dev mode: do not write unit tests or run `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`.
