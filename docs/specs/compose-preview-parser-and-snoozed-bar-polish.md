# Spec: Compose Live Preview Parser Hardening & Snoozed Bar Narrow-Width Polish

- **Slug**: `compose-preview-parser-and-snoozed-bar-polish`
- **Type**: Cleanup & UI/Logic Hardening (`is_cleanup: true`)
- **Targets**: Closes `CLOSING_CLEANUP_QUEUE` UI QA #2 follow-ups (`02_snoozed_en_light.png`, `04_compose_en_dark.png`, and post-fix verification).

## 1. Background & Problem Statement

During UI QA Batch #2, two visual issues were caught and hot-patched in commit `5568324`:
1. **Compose Split Preview cold-start blank frame (`04_compose_en_dark.png`)**: An inline `InstantNativeMarkdownPreview` (~240 lines) was added directly inside `ComposeMarkdownPreviewView.swift` (growing it to 471 lines) so the right pane renders immediately before `WKWebView` finishes cold-start. However:
   - Its block-level Markdown parser lives privately inside a SwiftUI `View` with **zero unit test coverage**.
   - It contains a real parsing bug: when a paragraph is immediately followed by an ordered list item (`1. Step`) or a thematic break (`---`, `***`, `___`) without a blank line, the paragraph loop fails to break and merges the list/rule into the preceding paragraph.
   - Fenced code blocks discard their language info string (e.g., ````swift`), and switching light/dark appearance does not reset/guard `isWebViewReady` smoothly against transient WebView reload flashes.
2. **Snoozed Wake-Up Timeline narrow-column truncation (`02_snoozed_en_light.png`)**: `SnoozedQueueBarView.swift` was updated to wrap the pill bar in `ViewThatFits` with a horizontal `ScrollView` fallback so `"Tomorrow"` and `"This Week"` never ellipsis-truncate at 300px English column width. However:
   - The horizontal `ScrollView` fallback lacks a `ScrollViewReader`, so selecting an off-screen bucket pill (`This Week`, `Later`) or changing filter programmatically does not scroll the active pill into view.
   - At narrow widths, there is no subtle trailing/leading scroll affordance or explicit scroll-to-selection behavior to guarantee zero clipping of the active pill.

## 2. Goals & Non-Goals

### Goals
- Extract a pure-Swift, `Sendable`, zero-dependency `ComposeMarkdownPreviewParser` and `ComposeMarkdownPreviewBlock` into `PlumeModels` with comprehensive Swift Testing unit tests.
- Fix the paragraph boundary bug for ordered list items (`^\d+\. `) and thematic breaks (`---`, `***`, `___`), plus capture optional fenced code block language tags.
- Slim `ComposeMarkdownPreviewView.swift` (from ~471 lines down to ≤ 280 lines) by consuming `ComposeMarkdownPreviewParser.parse(_:)`, rendering optional subtle language labels on code blocks, and keeping `InstantNativeMarkdownPreview` visible as a seamless fallback during cold-start or appearance transitions until `WKWebView` finishes loading.
- Harden `SnoozedQueueBarView.swift`'s horizontal `ScrollView` fallback with `ScrollViewReader` auto-scrolling to the active `SnoozedQueueFilter` (respecting `accessibilityReduceMotion`), ensuring zero ellipsis truncation on `"Tomorrow"` / `"This Week"` at 300px English width and clean layout in both EN and ZH-Hans across Light and Dark modes.

### Non-Goals
- Do **not** modify `ComposeWindowView+Toolbar.swift`, `PlumeApp.swift`, or `L10n` files (out of scope and avoids overlap with other work).
- Do **not** replace `WKWebView` (`SandboxedMarkdownWebView`) or `MarkdownEmailRenderer` — `ComposeMarkdownPreviewParser` strictly powers the instant native first-frame preview before `WKWebView` finishes loading.

## 3. Detailed Design

### 3.1 `apple/Sources/PlumeModels/ComposeMarkdownPreviewParser.swift`
Create a pure-Swift module with no AppKit/SwiftUI dependencies:

```swift
public enum ComposeMarkdownPreviewBlock: Equatable, Sendable, Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case listItem(id: Int, marker: String, text: String)
    case blockquote(id: Int, text: String)
    case codeBlock(id: Int, language: String?, code: String)
    case horizontalRule(id: Int)
}

public enum ComposeMarkdownPreviewParser {
    public static func parse(_ raw: String) -> [ComposeMarkdownPreviewBlock]
}
```

Parsing rules:
- Normalize `\r\n` and `\r` to `\n`.
- Skip blank/whitespace-only lines between blocks.
- **Fenced code blocks**: line trimmed starts with ```` ``` ````; extract optional language identifier (trimmed remainder after ```` ``` ````, `nil` if empty); collect verbatim lines until closing ```` ``` ```` or EOF (safe termination on unclosed fence).
- **Horizontal rules**: trimmed line equals `---`, `***`, or `___`.
- **Headings**: trimmed line starts with `# `, `## `, or `### ` (levels 1, 2, 3).
- **Blockquotes**: consecutive lines whose trimmed text starts with `>`; strip leading `>` and optional single space, join with `\n`.
- **Unordered list items**: trimmed line starts with `- ` or `* ` -> marker `"•"`.
- **Ordered list items**: helper `parseOrderedListPrefix(_ trimmed: String) -> (marker: String, content: String)?` matching one or more ASCII digits followed by `". "` (e.g., `"1. First"` -> `("1.", "First")`).
- **Paragraphs**: collect consecutive non-empty lines, **stopping** before any line that starts a fenced code block, heading (`# ` / `## ` / `### `), blockquote (`>`), unordered list (`- ` / `* `), ordered list (`parseOrderedListPrefix != nil`), or horizontal rule (`---`/`***`/`___`).
- Monotonic sequential `id`s starting from `0` so SwiftUI `ForEach` identity is deterministic.

### 3.2 `apple/Sources/PlumeApp/Views/ComposeMarkdownPreviewView.swift`
- Replace private `PreviewBlock` and `parseBlocks(_:)` with `ComposeMarkdownPreviewParser.parse(markdown)`.
- In `InstantNativeMarkdownPreview`, render `.codeBlock(id:language:code:)` with an optional muted monospaced language header caption when `language` is non-empty.
- On `.onChange(of: palette.isDark)`, set `isWebViewReady = false` so the instant native preview (which immediately adopts the new `palette`) covers `WKWebView` while `loadHTMLImmediately` re-renders the new theme HTML, eliminating any light/dark reload flash.
- Keep `ComposeMarkdownPreviewView.swift` clean and well below 300 lines.

### 3.3 `apple/Sources/PlumeApp/Views/SnoozedQueueBarView.swift`
- In `filterSegmentedBar`'s `ScrollView(.horizontal, showsIndicators: false)` fallback branch:
  - Wrap the `ScrollView` in `ScrollViewReader { proxy in ... }`.
  - Attach `.id(item)` to each `filterPillButton(for: item, stretch: false)`.
  - On `.onAppear` and `.onChange(of: filter)` call `proxy.scrollTo(filter, anchor: .center)` wrapped in `PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion)` so the active bucket pill is always centered and visible in narrow 300px columns.
  - Keep `.fixedSize(horizontal: true, vertical: false)` on pill text and badges so `"Tomorrow"` and `"This Week"` never truncate with `"..."`.

### 3.4 Unit Tests (`apple/Tests/PlumeModelsTests/ComposeMarkdownPreviewParserTests.swift`)
Using Swift Testing (`import Testing`, `@testable import PlumeModels`), verify:
1. Empty / whitespace-only input returns `[]`.
2. Headings H1–H3 (`#`, `##`, `###`) and non-heading `#hashtag` treated as paragraph.
3. Unordered (`- `, `* `) and ordered (`1. `, `12. `) list items.
4. Paragraph immediately followed by ordered list item (`1. ...`) or horizontal rule (`---`, `***`, `___`) splits cleanly into distinct blocks (regression test for the boundary bug).
5. Multi-line blockquotes (`> a\n> b`) merge into one blockquote block.
6. Fenced code blocks with language tag (````swift`), without language tag, and unclosed fence at EOF.
7. CRLF (`\r\n`) and CR (`\r`) line ending normalization.
8. Bilingual (EN + ZH-Hans) mixed compose email sample produces deterministic sequential IDs and expected block sequence.

## 4. Verification Plan
1. `swift test --package-path apple --disable-xctest --filter ComposeMarkdownPreviewParserTests`
2. `swift build --package-path apple` (verify `PlumeModels` + `PlumeApp` compile cleanly with zero warnings)
3. `bash scripts/check-file-lines.sh` (all files within redlines; `ComposeMarkdownPreviewView.swift` reduced significantly)
4. Post-merge UI QA views (Zero-Hijack Peekaboo + `decision-gate` `ui-qa`):
   - `--demo --view snoozed --lang en --appearance light`
   - `--demo --view snoozed --lang zh-Hans --appearance dark`
   - `--demo --open-compose --lang en --appearance dark`
   - `--demo --open-compose --lang zh-Hans --appearance light`
