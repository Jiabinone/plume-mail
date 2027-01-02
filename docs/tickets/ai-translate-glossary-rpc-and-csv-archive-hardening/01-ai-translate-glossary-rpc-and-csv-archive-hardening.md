# Ticket: `ai-translate-glossary-rpc-and-csv-archive-hardening-01`

## Goal
Digest four high-value AI/translation cleanup items from `CLOSING_CLEANUP_QUEUE` per [spec](../../specs/ai-translate-glossary-rpc-and-csv-archive-hardening.md):
1. Add structured `tone` and `glossary` support to `ai.translate_text` (Rust + Swift `PlumeClient`) and wire `GlossaryAiSandboxSheetView` to pass structured `TranslationGlossaryParam` entries directly.
2. Chunk wide CSV/TSV header translations into sequential 24-column `[SEG N]` batches in `CsvAiAnalystEngine` + `CsvDataExplorerSheetView+AiAnalyst`.
3. Add direct single-message `.md` / `.txt` bilingual translation export in `LocalArchiveAiDrawerView` + `LocalArchiveInspectorSheetView+AiHistorian` via a new `LocalArchiveAiEngine+SingleMessageExport.swift` sibling file.
4. Upgrade `SieveAiArchitectEngine.extractRuleBlocks(from:)` to a token-aware scanner that ignores `{` / `}` inside quoted strings, `#` / `/* */` comments, and RFC 5228 `text:` multiline literals.

## Owned Paths (Strictly Scoped)
- `crates/plume-ai/src/tasks.rs`
- `crates/plume-ai/src/translation.rs`
- `crates/plume-daemon/src/rpc/ai_polish_translate.rs`
- `apple/Sources/PlumeClient/PlumeClient+AI.swift`
- `apple/Sources/PlumeReaderUI/Views/GlossaryAiSandboxSheetView.swift`
- `apple/Sources/PlumeAttachmentsKit/CsvAiAnalystEngine.swift`
- `apple/Sources/PlumeAttachmentsUI/Views/CsvDataExplorerSheetView+AiAnalyst.swift`
- `apple/Sources/PlumeAttachmentsKit/LocalArchiveAiEngine+SingleMessageExport.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/LocalArchiveAiL10n.swift`
- `apple/Sources/PlumeAttachmentsUI/Views/LocalArchiveAiDrawerView.swift`
- `apple/Sources/PlumeApp/Views/LocalArchiveInspectorSheetView+AiHistorian.swift`
- `apple/Sources/PlumeTriageKit/SieveAiArchitectEngine.swift`

## Implementation Steps
1. **Rust `ai.translate_text` structured glossary & tone (`crates/plume-ai` + `crates/plume-daemon`)**:
   - In `crates/plume-ai/src/translation.rs`, change `fn describe_translation_tone` and `fn build_glossary_prompt_section` to `pub(crate) fn`.
   - In `crates/plume-ai/src/tasks.rs`, add `pub async fn translate_with_options(&self, subject: &str, body: &str, target_language: &str, tone: Option<&str>, glossary: &[TranslationGlossaryItem]) -> Result<(String, String)>` appending `describe_translation_tone` (when non-empty) and `build_glossary_prompt_section` (when non-empty) to the system prompt, and have `translate(...)` delegate to `translate_with_options(..., None, &[])`.
   - In `crates/plume-daemon/src/rpc/ai_polish_translate.rs`, add `#[serde(default)] tone: Option<String>` and `#[serde(default)] glossary: Vec<TranslationGlossaryParam>` to `AiTranslateTextParams`, convert entries to `plume_ai::TranslationGlossaryItem`, and call `client.translate_with_options(...)`.
2. **Swift `PlumeClient+AI.swift` & `GlossaryAiSandboxSheetView.swift`**:
   - Add default-valued `tone: String? = nil, glossary: [TranslationGlossaryParam]? = nil` parameters to `PlumeAPIClient.aiTranslateText(...)` (omitting empty/nil fields in the encoded payload or keeping clean optional encoding matching `#[serde(default)]`).
   - Update `GlossaryAiSandboxSheetView.runComparison()` to call `client.aiTranslateText(subject: "Glossary Sandbox", body: trimmed, targetLanguage: lang.aiLanguageCode, glossary: currentEntries.map(\.asRpcParam))` for the glossary run and `targetLanguage: lang.aiLanguageCode` (no glossary) for the baseline run.
3. **Chunked Wide-CSV Header Translation**:
   - In `CsvAiAnalystEngine.swift` (staying strictly `<= 800` lines), add `headerTranslationBatchSize = 24`, `CsvHeaderSegmentationBatch`, `buildHeaderSegmentationBatches(headers:batchSize:)`, and `mergeBatchedHeaderTranslations(_:report:)`.
   - In `CsvDataExplorerSheetView+AiAnalyst.swift`, update `runHeaderTranslation` to translate each batch sequentially via `store.client.aiTranslateText(...)` (respecting `Task.checkCancellation()`) and merge results before caching.
4. **Local Archive Single-Message `.md` / `.txt` Export**:
   - Create `apple/Sources/PlumeAttachmentsKit/LocalArchiveAiEngine+SingleMessageExport.swift` (do NOT edit 783-line `LocalArchiveAiEngine.swift`) with `LocalArchiveSingleExportFormat`, `suggestedSingleMessageExportFilename(...)`, and `formatSingleMessageExport(...)`.
   - Add symmetric EN & ZH-Hans keys in `LocalArchiveAiL10n.swift`.
   - Add optional `onExportTranslation: ((LocalArchiveSingleExportFormat) -> Void)? = nil` and a compact `.md` / `.txt` `Menu` button in `LocalArchiveAiDrawerView.swift`.
   - Wire `NSSavePanel` file saving + toast feedback in `LocalArchiveInspectorSheetView+AiHistorian.swift`.
5. **Token-Aware Sieve Block Splitter**:
   - Update `SieveAiArchitectEngine.extractRuleBlocks(from:)` so `{` / `}` inside `"..."` strings (handling `\"`/`\\`), `#` line comments, `/* ... */` comments, and RFC 5228 `text:` multiline literals are ignored when matching block depth and splitting `condition` from `body`.

## Verification & Delivery Rules (Zero-Compile Fast-Dev Mode)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this turn.
- Visually/statically verify:
  - Every modified/new `.rs` and `.swift` file is `<= 800` lines (`wc -l` only).
  - Zero `unsafe` in Rust; zero third-party Swift imports; Swift 6 `Sendable` / `@MainActor` cleanliness.
  - 100% EN / ZH-Hans L10n key symmetry in `LocalArchiveAiL10n.swift`.
  - Backward compatibility of all modified method signatures (`translate`, `aiTranslateText`, `LocalArchiveAiDrawerView.init`).
- Commit cleanly on the assigned branch once implementation is verified statically.
