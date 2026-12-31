# Ticket 01: Compose Preview Parser Hardening & Snoozed Bar Narrow-Width Polish

- **ID**: `compose-preview-parser-and-snoozed-bar-polish-01`
- **Spec**: `docs/specs/compose-preview-parser-and-snoozed-bar-polish.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **Is Cleanup**: `true`

## Owned Paths (Strict)
- `apple/Sources/PlumeModels/ComposeMarkdownPreviewParser.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeMarkdownPreviewView.swift` (modify)
- `apple/Sources/PlumeApp/Views/SnoozedQueueBarView.swift` (modify)
- `apple/Tests/PlumeModelsTests/ComposeMarkdownPreviewParserTests.swift` (new)
- `docs/specs/compose-preview-parser-and-snoozed-bar-polish.md`
- `docs/tickets/compose-preview-parser-and-snoozed-bar-polish/01-compose-preview-parser-and-snoozed-bar-polish.md`

## Implementation Checklist

1. **Create `apple/Sources/PlumeModels/ComposeMarkdownPreviewParser.swift`**
   - Define `public enum ComposeMarkdownPreviewBlock: Equatable, Sendable, Identifiable` with `.heading(id:level:text:)`, `.paragraph(id:text:)`, `.listItem(id:marker:text:)`, `.blockquote(id:text:)`, `.codeBlock(id:language:code:)`, `.horizontalRule(id:)`.
   - Implement `public enum ComposeMarkdownPreviewParser { public static func parse(_ raw: String) -> [ComposeMarkdownPreviewBlock] }`.
   - Handle CRLF/CR normalization, fenced code blocks (with optional language tag & safe unclosed-fence handling), horizontal rules (`---`, `***`, `___`), H1–H3 headings (`# `, `## `, `### `), merged multi-line blockquotes, unordered lists (`- `, `* `), ordered lists (`^\d+\. `), and paragraphs.
   - Ensure paragraph collection stops cleanly before headings (`# ` / `## ` / `### `), fenced code blocks, blockquotes, unordered lists, **ordered lists**, and **horizontal rules** (and does **not** misclassify `#hashtag` without space as a heading).

2. **Refactor & harden `apple/Sources/PlumeApp/Views/ComposeMarkdownPreviewView.swift`**
   - Remove the private `PreviewBlock` enum and `parseBlocks(_:)` method from `InstantNativeMarkdownPreview`; call `ComposeMarkdownPreviewParser.parse(markdown)` instead.
   - Render optional muted language tag above `.codeBlock` body when `language` is non-nil/non-empty.
   - Add `.onChange(of: palette.isDark)` resetting `isWebViewReady = false` so theme switches immediately show the theme-aware native preview while `WKWebView` reloads HTML without flashing.
   - Verify file stays well under 300 lines (down from 471 lines).

3. **Polish `apple/Sources/PlumeApp/Views/SnoozedQueueBarView.swift`**
   - Wrap the horizontal `ScrollView` fallback inside `filterSegmentedBar` with `ScrollViewReader`.
   - Assign `.id(item)` to each pill in the scrollable row, and auto-scroll `proxy.scrollTo(filter, anchor: .center)` on `.onAppear` and `.onChange(of: filter)` using `PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion)`.
   - Confirm `"Tomorrow"` and `"This Week"` labels retain `.fixedSize(horizontal: true, vertical: false)` so 300px English columns never render `"Tom..."` or `"This..."`.

4. **Add comprehensive unit tests in `apple/Tests/PlumeModelsTests/ComposeMarkdownPreviewParserTests.swift`**
   - Use Swift Testing (`import Testing`, `@testable import PlumeModels`).
   - Cover empty/whitespace input, H1–H3 + `#hashtag` non-heading, unordered & ordered lists, paragraph-to-ordered-list and paragraph-to-horizontal-rule boundary breaks, multi-line blockquotes, fenced code blocks (with language, without language, unclosed at EOF), CRLF/CR normalization, and bilingual EN/ZH email body parsing.

## Acceptance Criteria
- [ ] `swift test --package-path apple --disable-xctest --filter ComposeMarkdownPreviewParserTests` passes 100%.
- [ ] `swift build --package-path apple` succeeds with zero errors.
- [ ] `bash scripts/check-file-lines.sh` passes (`ComposeMarkdownPreviewView.swift` ≤ 300 lines, all files within limits).
- [ ] No third-party Swift dependencies added; no edits outside `owned_paths`.
- [ ] Ready for post-merge Zero-Hijack UI QA on:
  - `--demo --view snoozed --lang en --appearance light`
  - `--demo --view snoozed --lang zh-Hans --appearance dark`
  - `--demo --open-compose --lang en --appearance dark`
  - `--demo --open-compose --lang zh-Hans --appearance light`
