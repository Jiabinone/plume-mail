# Compose Outbound Link Privacy Sanitizer

## Problem Statement

Heavy email users frequently paste URLs from X, YouTube, Amazon, LinkedIn, Substack, or search results that carry noisy tracking parameters (`?utm_source=...&fbclid=...&gclid=...&igsh=...&si=...&mc_eid=...`). While Plume Mail already strips tracking parameters when *reading* incoming emails (`MessageLinkInspectorEngine.cleanUrl(_:)`), outgoing drafts written in `ComposeWindowView` have no live outbound link scanner to strip tracking clutter, flag insecure `http://` or Punycode/IDN links, or automatically sanitize URLs before sending.

## Solution

Add a lightweight, zero-dependency **Compose Outbound Link Privacy Sanitizer** that **reuses `MessageLinkInspectorEngine.cleanUrl(_:)`** (read-only reuse, zero duplicated tracking-param list):

1. **Pure-Swift Scanner & Rewriter (`OutboundLinkSanitizerEngine`)**:
   - Extracts `http://` and `https://` URLs from plain-text or Markdown compose bodies while properly trimming trailing prose punctuation (`.`, `,`, `)`, `]`, `;`, Chinese punctuation `。`, `，`, `）`).
   - Calls `MessageLinkInspectorEngine.cleanUrl(_:)` on each unique URL to detect stripped tracking parameters.
   - Flags additional outbound risks: `insecureHttp` (`http://` scheme), `punycodeHost` (`xn--` host labels), and `excessiveLength` (`> 140` chars).
   - Provides deterministic whole-body replacement (`sanitizeAll(in:)`) that replaces ONLY exact tracked URL occurrences while preserving Markdown link syntax (`[label](url)`), surrounding whitespace, and signature blocks.
   - Provides `convertToMarkdownLink(url:in:)` for tidying long bare URLs in Markdown mode, plus `demoSample(localeCode:)` for immediate `--demo` verification.
2. **Non-Intrusive Conditional Compose Bar (`ComposeLinkSanitizerBarView`)**:
   - Mounts directly above `ComposeSlashSnippetBarView` inside `ComposeWindowView` — **zero extra height on clean emails and zero crowding inside the 660px footer toolbar**.
   - Appears whenever at least one tracked or risky outbound URL is detected, showing a compact pill summary (e.g. `2 tracking links · 1 http` / `2 条追踪链接 · 1 条明文 http`), a **Clean All** button (with undo snapshot support), and an **Inspect** popover listing each URL with before/after diff, risk badges, per-link Clean / Copy Clean actions, and a persisted **Auto-clean tracking params on send** toggle (isolated in `--demo` mode).
3. **Auto-Clean on Send (`ComposeWindowView+EditorAndActions.swift`)**:
   - When the user enables `autoCleanOnSend` (default `false` or opt-in toggle persisted via `UserDefaults` key `plume.compose.link_sanitizer.auto_clean`, isolated in `--demo`), `performSend(sendAt:)` silently sanitizes tracked URLs in `store.composeState.body` right before rendering Markdown HTML and calling `store.sendComposedEmail(...)`.

## User Stories

1. As a privacy-conscious writer, I want Plume Mail to notice when I paste a URL with `utm_source`, `fbclid`, `gclid`, or `si` tracking parameters into my draft and offer a one-click **Clean All** button, so my recipients receive clean links.
2. As a user who wants hands-off protection, I want an optional **Auto-clean on send** toggle inside the link inspector popover that strips tracking params automatically when I send.
3. As a sender sharing sensitive documentation, I want to be alerted if I accidentally pasted an insecure `http://` link or a Punycode `xn--` domain before hitting Send.
4. As a user composing with a narrow 660px window, I want zero layout crowding in the footer toolbar and zero extra vertical chrome when my draft has only clean URLs.
5. As a bilingual user, I want 100% EN/ZH-Hans localization parity across all badges, popover labels, risk descriptions, and undo feedback.

## Implementation Decisions

- **Pure-Swift Models & Engine (`PlumeModels`)**:
  - `OutboundLinkSanitizerModels.swift`:
    - `OutboundComposeLinkRisk`: `trackingParams`, `insecureHttp`, `punycodeHost`, `excessiveLength`
    - `OutboundComposeLinkItem`: `id`, `rawUrl`, `cleanUrl`, `host`, `strippedParams: [String]`, `risks: [OutboundComposeLinkRisk]`, `occurrenceCount: Int`
    - `OutboundLinkAuditReport`: `items`, `trackedCount`, `totalStrippedParams`, `insecureCount`, `punycodeCount`, `shouldDisplay`
    - `OutboundLinkSanitizerPreferences`: `autoCleanOnSend` persisted in `UserDefaults` (with in-memory isolation when `isDemoMode` is true)
  - `OutboundLinkSanitizerEngine.swift`:
    - Reuses `MessageLinkInspectorEngine.cleanUrl(_:)` directly without duplicating parameter rules.
    - Handles both bare URLs and Markdown `[text](url)` targets without corrupting closing `)` delimiters or trailing punctuation.
    - `sanitizeAll(in body: String) -> (body: String, replacedCount: Int, removedParams: Int)`
    - `sanitizeSingle(rawUrl: String, cleanUrl: String, in body: String) -> (body: String, replacedCount: Int)`
    - `demoSample(localeCode: String) -> String`
  - `OutboundLinkSanitizerL10n.swift`: self-contained EN / `zh-Hans` strings with parity tests.
- **SwiftUI Compose Integration (`PlumeApp`)**:
  - `ComposeLinkSanitizerBarView.swift`: sleek conditional strip + popover + inline undo button after **Clean All** + Light/Dark Atelier tokens + `accessibilityReduceMotion`.
  - `ComposeWindowView.swift` (currently 700 lines — keep delta ≤ 22 lines): mount `ComposeLinkSanitizerBarView` in bottom banners stack, add `@State var lastLinkSanitizeUndo: String?`, and support `PLUME_DEMO_LINK_SANITIZER=1` demo seeding under `--demo`.
  - `ComposeWindowView+EditorAndActions.swift` (currently 534 lines — keep delta ≤ 12 lines): apply auto-clean before Markdown rendering when `autoCleanOnSend` is enabled.

## Testing Decisions

- `apple/Tests/PlumeModelsTests/OutboundLinkSanitizerTests.swift`:
  - Strips `utm_*`, `fbclid`, `gclid`, `si`, etc. via `MessageLinkInspectorEngine.cleanUrl(_:)` reuse.
  - Preserves trailing prose punctuation (`.`, `,`, `)`, `。`, `，`) and balanced Markdown `[text](url)` links.
  - Detects `http://` insecure scheme, `xn--` Punycode host, and `>140`-char URLs.
  - Handles duplicate URLs (accurate `occurrenceCount`) and clean drafts (`shouldDisplay == false`).
  - `sanitizeAll` and `sanitizeSingle` leave non-matching text untouched and handle empty bodies cleanly.
  - Preferences round-trip & demo isolation.
  - 100% EN/ZH `OutboundLinkSanitizerL10n` key & format-placeholder parity.

## Out of Scope

- Live network HEAD requests to expand shortened URLs (offline/privacy-first invariant).
- Rewriting links inside incoming received emails (handled by `MessageLinkInspectorEngine`).
- Modifying the 660px footer toolbar layout (`ComposeWindowView+Toolbar.swift` stays untouched).
