# Reader Code, JSON, Diff & Stack-Trace Inspector

## Problem Statement

Plume Mail's core audience includes software engineers, founders, and technical operators who constantly receive CI/CD failure logs, Sentry stack traces, GitHub diffs, JSON webhook payloads, SQL queries, YAML configs, and shell snippets by email. Reading these payloads inside a narrow sanitized `WKWebView` or plain text pane causes awkward wrapping, no line numbers, unreadable minified JSON, and buried root-cause error lines.

## Solution

Add a zero-token, zero-dependency **Code, JSON, Diff & Stack-Trace Inspector** directly inside `MessageDetailView`, following the exact pattern of `MessageDetailView+TableExtractor.swift`:

1. **Deterministic Local Extractor (`CodeInspectorEngine`)**: Pure-Swift analyzer that extracts structured blocks from `textBody` and/or sanitized `htmlBody` (`<pre><code>`, fenced Markdown ```` ```lang ````, minified/pretty JSON objects & arrays, unified git diffs `diff --git` / `@@ ... @@`, SQL/YAML/shell blocks, and multi-language stack traces for Rust, Swift, Python, JavaScript/TypeScript, and Java/Go).
2. **Inline Reader Pill (`MessageDetailView+CodeInspector.swift`)**: Displays a subtle, single-line pill strip (e.g. `2 code blocks · JSON · Diff` / `2 个代码块 · JSON · Diff`) only when at least one block is detected (or in `--demo` mode with `PLUME_DEMO_CODE_INSPECTOR=1` / matching CI-like demo messages), adding zero clutter to ordinary prose emails.
3. **Atelier Inspector Sheet (`CodeInspectorSheetView`)**: Clean 820×560 sheet with block selector sidebar/tabs, detected language badge, line count & byte size, monospace viewer with line numbers, syntax-tone styling (diff `+`/`-`/`@@`, error/panic/exception frame highlights, JSON keys/strings/numbers/booleans), live **Search / Filter** bar, **Pretty-Print / Minify** toggle for JSON blocks, **Copy Clean** button, and **Save to File** (`NSSavePanel` with safe suggested filename extension).
4. **Full EN/ZH-Hans Localization Parity (`CodeInspectorL10n`)**: Self-contained bilingual strings verified by unit tests.

## User Stories

1. As an engineer receiving a minified JSON webhook failure alert, I want Plume Mail to surface a subtle pill and let me open a formatted, line-numbered JSON viewer with one click, so I can read payloads without pasting them into an external editor.
2. As an operator triaging a CI/CD or Sentry email, I want stack traces and error lines automatically detected and visually highlighted, with quick search/filter, so I can spot the root-cause frame immediately.
3. As a reviewer receiving a unified diff patch by email, I want added (`+`), removed (`-`), and hunk (`@@`) lines color-coded with clear contrast in both Light and Dark modes.
4. As a privacy-focused user, I want all code detection, JSON formatting, and file export to execute 100% locally in pure Swift with zero third-party packages and zero LLM calls.
5. As a bilingual user, I want every pill, badge, button, empty state, and tooltip rendered cleanly in both English and Simplified Chinese.

## Implementation Decisions

- **Pure-Swift Models & Engine (`PlumeModels`)**:
  - `CodeInspectorModels.swift`:
    - `CodeBlockKind`: `json`, `diff`, `stackTrace`, `sql`, `yaml`, `shell`, `code`
    - `ExtractedCodeBlock`: `id`, `kind`, `title`, `languageLabel`, `rawContent`, `lineCount`, `byteSize`, `errorLineIndices: [Int]`, `hasErrorSignal: Bool`, `isValidJson: Bool`
    - `CodeBlockSummary`: aggregate counts (`totalCount`, `kinds`, `hasErrors`, `totalLines`)
  - `CodeInspectorEngine.swift`:
    - `extract(textBody: String, htmlBody: String?, maxBlocks: Int = 24) -> [ExtractedCodeBlock]`
    - Safe parsing bounds (cap single block preview/processing at 256 KiB and cap JSON pretty-print via `JSONSerialization` with `.prettyPrinted, .sortedKeys, .withoutEscapingSlashes`) so huge logs never freeze the main thread.
    - Deduplicate overlapping detections (e.g., fenced JSON inside `textBody` vs `<pre><code>` in `htmlBody`).
    - Provide `demoBlocks(localeCode: String) -> [ExtractedCodeBlock]` and `suggestedFilename(for:)` (sanitizing path separators).
    - Helper `matchesSearch(_ content: String, query: String) -> [Int]` returning matching 0-based line indices.
  - `CodeInspectorL10n.swift`: self-contained EN / `zh-Hans` dictionary with parity check support.
- **SwiftUI Reader Integration (`PlumeApp`)**:
  - `MessageDetailView+CodeInspector.swift`: mirrors `MessageDetailView+TableExtractor.swift` (`extractedCodeBlocks(for:effectiveHtml:)`, `codeInspectorStrip(_:effectiveHtml:)`, `codeInspectorSheetContent(_:effectiveHtml:)`).
  - `MessageDetailView.swift` (currently 666 lines — keep delta ≤ 12 lines): add `@State var showCodeInspectorSheet: Bool = false`, reset on message switch, mount `codeInspectorStrip(...)` right below `emailTablesStrip(...)`, and attach `.sheet(isPresented: $showCodeInspectorSheet)`.
  - `CodeInspectorSheetView.swift`: Plume Atelier-styled sheet using `plumePalette`, `PlumeMetrics`, `PlumeTypography`, `PlumeMotion.adaptive`, and `accessibilityReduceMotion`. Uses native SwiftUI `Text`/`ScrollView`/`LazyVStack` (zero `WKWebView` overhead, zero third-party deps).
- **Demo Coverage**:
  - When `--demo` is active and either `PLUME_DEMO_CODE_INSPECTOR=1` is set or a demo email matches CI/GitHub/Sentry/deploy alert content (or includes real extractable blocks), show realistic JSON, Unified Diff, and Rust/Swift Stack Trace blocks cleanly.

## Testing Decisions

- `apple/Tests/PlumeModelsTests/CodeInspectorTests.swift`:
  - Fenced code block extraction (with and without language hint).
  - HTML `<pre><code>` decoding (including HTML entity unescaping `&lt;`, `&gt;`, `&amp;`, `&quot;`).
  - Minified JSON detection, pretty-print/minify round-trip, and invalid JSON fallback without crash.
  - Unified diff detection (`diff --git`, `---`/`+++`, `@@ ... @@`).
  - Stack-trace detection across Rust (`panicked at`), Swift (`Fatal error:`), Python (`Traceback`), JS (`at foo (`), and line-index highlighting.
  - Deduplication between `textBody` and `htmlBody`, max-block cap, and 256 KiB safety guard.
  - Filename sanitization (`../` and `/` stripped).
  - Search line filtering and 100% EN/ZH `CodeInspectorL10n` key & placeholder parity.

## Out of Scope

- Executing or evaluating extracted scripts/commands.
- Cloud/AI code explanation inside this ticket (remains owned by AI actions).
- Syntax highlighting via external libraries or regex engines.
