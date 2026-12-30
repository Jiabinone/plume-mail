# 01: Zero-JS In-Message Find (⌘F) & Collapsible Quoted Thread History

**What to build:** Native, zero-JavaScript In-Message Find (`⌘F` / `⌘G` / `⇧⌘G` / `Esc`) with live match counter, Case-Sensitive toggle, and active-match highlighting across both plain-text and sandboxed HTML emails, plus automatic collapsible quoted reply history (`••• Show/Hide quoted text`) that auto-expands when a Find match resides inside quoted text — with zero third-party dependencies and 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths (Strict Boundary)
Only create or modify files within these paths:
- `apple/Sources/PlumeModels/ReaderFindAndQuoteModels.swift`
- `apple/Sources/PlumeModels/ReaderFindAndQuoteL10n.swift`
- `apple/Sources/PlumeApp/Views/MessageFindBarView.swift`
- `apple/Sources/PlumeApp/Views/EmailWebView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`
- `apple/Tests/PlumeModelsTests/ReaderFindAndQuoteTests.swift`

## Acceptance Criteria

- [ ] **Pure-Swift Find & Quote Engine (`ReaderFindAndQuoteModels.swift`)**: `PlainTextQuoteSplitter` cleanly separates trailing English/Chinese/Outlook/chevron quoted blocks without collapsing emails whose main body would be empty; `HtmlQuoteCollapser` wraps recognized quote blocks in zero-JS HTML5 `<details class="plume-quoted-block"><summary>…</summary>…</details>` (with `open` when expanded); `MessageFindEngine` performs Unicode/CJK-safe plain-text matching and HTML text-node `<mark>` highlighting without ever corrupting HTML tags, attributes, links, or entities, capped safely at 500 matches.
- [ ] **Inline Find Bar (`MessageFindBarView.swift`)**: Compact Plume Atelier find bar renders cleanly in Light & Dark modes with search input, live `current / total` or `No matches` indicator, Case-Sensitive (`Aa`) toggle, Previous/Next buttons, and Dismiss control, honoring `accessibilityReduceMotion`.
- [ ] **Zero-JS HTML Reader Integration (`EmailWebView.swift`)**: Keeps `allowsContentJavaScript = false` strictly enforced; renders `.plume-find-hit`, `.plume-find-active`, and `.plume-quoted-block` / `.plume-quoted-toggle` cleanly in both Dark Reader 2.0 and Light Paper modes; scrolls to active matches via native `WKWebView.find(_:configuration:)`.
- [ ] **Message Detail Wiring (`MessageDetailView.swift`)**: Wires `⌘F` (open/focus Find bar), `⌘G` / `⇧⌘G` (next/previous match), `Esc` (close & clear), and a header Find action button; renders collapsible `•••` quoted-text toggle for plain-text emails and auto-expands quoted text when a Find match falls inside quoted content; resets match state cleanly when switching messages.
- [ ] **EN/ZH Parity & Quality Gates**: `ReaderFindAndQuoteL10n` has 100% EN/ZH key & placeholder parity tested in `ReaderFindAndQuoteTests.swift`; `swift test --package-path apple`, `bash scripts/build-macos-app.sh --fast --install`, and Zero-Hijack UI QA (`decision-gate` `ui-qa`) pass across Light/Dark & EN/ZH.
