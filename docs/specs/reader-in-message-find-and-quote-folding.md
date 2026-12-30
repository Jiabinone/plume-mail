# Zero-JS In-Message Find (⌘F) & Collapsible Quoted Thread History

## Problem Statement

Reading long emails, receipts, contracts, or multi-hop reply chains in Plume Mail's message detail pane has two daily friction points:

1. **No In-Message Find (`⌘F`)**: Pressing `⌘F` while reading a long newsletter, invoice, or technical thread does nothing. Users have no way to search for a keyword, order number, or clause inside the currently open message, see how many matches exist, or step through matches (`⌘G` / `⇧⌘G`).
2. **Uncollapsed Quoted Reply Clutter**: Reply chains often append dozens or hundreds of lines of redundant quoted text (`> On ... wrote:`, Gmail `.gmail_quote`, Outlook `#appendonsend` / `#divRplyFwdMsg`, or nested `<blockquote>` history). Without a clean collapsible toggle (`••• Show quoted text`), the reading pane becomes noisy and forces excessive scrolling.

## Solution

Deliver two native, zero-JavaScript, security-invariant-preserving reading upgrades in `MessageDetailView` and `EmailWebView`:

1. **In-Message Find Bar (`⌘F` / `⌘G` / `⇧⌘G` / `Esc`)**:
   - A compact Plume Atelier find bar docked at the top of the message body pane with instant search input, live match counter (`2 / 7` or `No matches`), Previous/Next navigation buttons, Case-Sensitive toggle, and Dismiss (`Esc`).
   - Highlights all matches and distinguishes the active match in **both** plain-text emails (via `AttributedString`) and HTML emails inside `EmailWebView` (via deterministic pure-Swift HTML text-node `<mark>` injection + native `WKWebView.find(_:configuration:)` scrolling — keeping `allowsContentJavaScript = false` strictly enforced!).
2. **Zero-JS Collapsible Quoted Thread History**:
   - Automatically detects quoted reply blocks in both plain-text bodies (trailing `On ... wrote:` / `在 ... 写道：` / `-----Original Message-----` / `>` quote blocks) and HTML bodies (`.gmail_quote`, `.yahoo_quoted`, `#divRplyFwdMsg`, trailing `<blockquote>` chains).
   - Collapses them by default behind a refined, keyboard-accessible `•••` pill (`Show quoted text` / `Hide quoted text`) — rendered natively in SwiftUI for plain-text emails and via pure HTML5 `<details class="plume-quoted-block"><summary>…</summary>…</details>` (requiring **zero JavaScript**) in `EmailWebView`.
   - When an active In-Message Find match lives inside collapsed quoted text, automatically expands the quoted block so matches are never hidden!

## User Stories

1. As a user reading a long invoice, legal contract, or technical thread, I want to press `⌘F` (or click a Find icon in the detail header) to open an inline Find bar for the current message.
2. As a user searching inside a message, I want to see the live match count (`current / total`) and step forward (`↩` / `⌘G`) and backward (`⇧↩` / `⇧⌘G`) through highlighted matches with smooth focus on the active match.
3. As a user done searching, I want pressing `Esc` or clicking the close button to dismiss the Find bar and clear all highlights immediately, and switching to a different message to reset the active match index cleanly.
4. As a user reading a reply chain, I want redundant quoted history to collapse cleanly behind a subtle `•••` toggle pill so I can read the new reply immediately without scrolling past 100 lines of repeated thread text.
5. As a user who wants to verify an earlier reply, I want clicking the `•••` toggle pill (or toggling "Expand Quoted Text") to smoothly reveal or hide the quoted history in both plain-text and HTML emails.
6. As a user searching with `⌘F` for a term that only appears inside collapsed quoted text, I want the quoted section to auto-expand so the match is immediately visible and navigable.
7. As a security-conscious user, I want all HTML find highlighting and quote collapsing to run strictly with `WKWebView` JavaScript disabled (`allowsContentJavaScript = false`) and without breaking HTML tags, attributes, links, or Dark Reader 2.0 styling.
8. As a bilingual user (EN / ZH-Hans), I want all Find bar placeholders, match counts, tooltips, and quoted-text toggle labels to have 100% EN/ZH localization parity.

## Implementation Decisions

- **Pure-Swift Find & Quote Engine (`ReaderFindAndQuoteModels.swift`)**:
  - `PlainTextQuoteSplitter`: splits a plain-text email body into `(mainBody, quotedBody, quotedLineCount)` by recognizing standard reply attribution headers (English `On ... wrote:`, Chinese `在 ... 写道：`, `-----Original Message-----`, `From: ... Sent: ...`, and trailing `>`-prefixed quote blocks) while guarding against false positives when an entire email is a single quote (never collapses if `mainBody` would become empty!).
  - `HtmlQuoteCollapser`: safe, bounded pure-Swift HTML scanner that wraps recognized trailing quote containers (`.gmail_quote`, `.yahoo_quoted`, `#divRplyFwdMsg`, or trailing top-level `<blockquote>`) in native HTML5 `<details class="plume-quoted-block"><summary class="plume-quoted-toggle">…</summary>…</details>` (with `open` attribute set when `expandQuotes == true`). Never runs JavaScript and preserves all surrounding markup intact.
  - `MessageFindEngine`:
    - Plain-text matcher returning exact `Range<String.Index>` matches (case-insensitive by default, optional case-sensitive, Unicode & CJK safe, bounded to max 500 matches for responsiveness on huge emails).
    - Safe HTML text-node highlighter (`highlightHtmlTextNodes`) that scans HTML outside `<tag ...>`, `<style>...</style>`, and HTML entities (`&amp;`, `&#123;`), wrapping matched text runs in `<mark class="plume-find-hit">` and marking the active index with `<mark class="plume-find-hit plume-find-active" id="plume-find-active">` while returning the exact total match count.
- **Self-Contained Localization (`ReaderFindAndQuoteL10n.swift`)**:
  - Dedicated EN/ZH localization table covering Find bar placeholder, match counter (`%d / %d`, `No matches`), Previous/Next/Case-Sensitive/Close tooltips, and Quoted Text toggle (`Show quoted text (%d lines)` / `Hide quoted text`), verified 100% parity in unit tests.
- **Find Bar Subview (`MessageFindBarView.swift`)**:
  - Compact Plume Atelier bar (36pt height) with magnifying glass icon, focused `TextField`, match counter pill, Case-Sensitive (`Aa`) toggle, Previous (`chevron.up`) / Next (`chevron.down`) buttons, and Close (`xmark`) button; honors `accessibilityReduceMotion` and Light/Dark palettes.
- **HTML Reader & Detail Pane Integration (`EmailWebView.swift`, `MessageDetailView.swift`)**:
  - Extend `EmailWebView` with `findQuery: String`, `findCaseSensitive: Bool`, `activeFindIndex: Int`, and `expandQuotedText: Bool` (all defaulted so existing callers remain unaffected). Style `.plume-find-hit`, `.plume-find-active`, and `.plume-quoted-block` / `.plume-quoted-toggle` cleanly for both Light Paper and Dark Reader 2.0 modes. Use native `WKWebView.find(_:configuration:)` when stepping matches so the WebView scrolls directly to the active hit with `allowsContentJavaScript = false`.
  - Wire `⌘F` (toggle/focus Find bar), `⌘G` (next match), `⇧⌘G` (previous match), and `Esc` (close Find bar) in `MessageDetailView`, plus a subtle Find button in the message header action strip and collapsible quoted-text rendering for plain-text emails.

## Testing Decisions

- Unit test all pure domain logic in `apple/Tests/PlumeModelsTests/ReaderFindAndQuoteTests.swift`:
  - `PlainTextQuoteSplitter`: English `On ... wrote:`, Chinese `在 ... 写道：`, `-----Original Message-----`, `>` quote blocks, and safety guard when main body would be empty.
  - `HtmlQuoteCollapser`: `.gmail_quote`, `#divRplyFwdMsg`, trailing `<blockquote>`, `expandQuotes: true` sets `<details open>`, preserves safe HTML without corrupting tags or attributes, and leaves non-quoted HTML untouched.
  - `MessageFindEngine` (plain text & HTML text-node highlighting): case-insensitive & case-sensitive search, CJK queries, never corrupting HTML tag names/attributes/hrefs/entities (`&amp;`, `<a href="https://example.com/test">`), active match class assignment, match count accuracy, and 500-match cap.
  - `ReaderFindAndQuoteL10n` 100% EN/ZH key & placeholder parity.

## Out of Scope

- Regular-expression find mode or find-and-replace in the reader pane.
- Enabling JavaScript in `EmailWebView` (strictly forbidden by Plume Mail security invariants).

## Further Notes

- Zero third-party Swift dependencies.
- Visual QA must verify `MessageDetailView` (including the Find bar and collapsed/expanded quoted text) in Light & Dark modes across EN & ZH-Hans in `--demo` mode.
