# Markdown Rich Compose Mode, Formatting Toolbar & Live HTML Email Preview

## Problem Statement

Plume Mail's Rust send pipeline (`SendRequest.html_body` across SMTP, Gmail, Microsoft Graph, and JMAP) already supports multipart `text/plain` + `text/html` delivery, yet the macOS Compose window currently only sends plain text. Heavy technical and business email users frequently want to write structured emails with headings, bold/italic emphasis, bullet/numbered lists, blockquotes, links, and code blocks — and verify the rendered appearance before hitting Send — without bloated WYSIWYG editors or third-party Swift packages.

## Solution

Add a zero-dependency, keyboard-first **Markdown Rich Compose Mode** to the macOS Compose window:
- Build a pure Swift **Markdown-to-HTML Email Compiler** (`MarkdownEmailRenderer`) that safely escapes all user text, blocks dangerous URL schemes (`javascript:`, `data:`, `vbscript:`), and renders clean inline-styled email HTML (plus Light/Dark-adaptive live preview HTML).
- Provide a compact **Plain / Markdown** mode switcher (persisting the user's preferred default mode in `UserDefaults`) and, in Markdown mode, a sleek **Formatting Toolbar** (Bold, Italic, Code, Link, Bullet List, Quote, Heading, and Edit / Split / Preview view toggle) sized cleanly for the 660px Compose window width.
- Render a live sandboxed HTML preview (JavaScript disabled, remote network loads blocked) matching Plume Atelier typography and Light/Dark themes.
- Send multipart `text_body` (clean Markdown/plain text) + `html_body` (compiled email HTML) through the existing `send.enqueue` JSON-RPC endpoint while preserving Undo Send, Scheduled Send, Follow-up reminders, attachments, signatures, and offline draft recovery.

## User Stories

1. As a frequent email writer, I want to switch a compose window between Plain Text and Markdown mode, so that I can write clean structured emails with headings, lists, links, and emphasis.
2. As a user who prefers Markdown by default, I want Plume to remember my chosen compose format preference across sessions, so that new compose windows open in my preferred mode.
3. As a keyboard-focused user, I want formatting toolbar actions (Bold, Italic, Inline Code, Link, Bullet List, Quote, Heading) that cleanly wrap or insert Markdown syntax into my draft, so that I can format text quickly.
4. As a writer composing a formatted email, I want an instant Edit / Split / Preview toggle inside Compose, so that I can inspect the exact HTML layout before sending.
5. As a user switching macOS between Light and Dark mode, I want the Markdown HTML preview pane to adapt cleanly to the active appearance with crisp contrast, while the outgoing email HTML remains universally readable in all recipients' mail clients.
6. As a security-conscious user, I want the Markdown compiler to HTML-escape raw tags and reject dangerous link schemes (`javascript:`, `data:`, `vbscript:`), and the preview webview to disable JavaScript and block remote subresources, so that pasting untrusted text into Compose is completely safe.
7. As a recipient of an email sent from Plume's Markdown mode, I want to receive a standard multipart email containing both clean `text/plain` and inline-styled `text/html` parts, so that it renders nicely in both rich and plain-text mail clients.
8. As a user testing Plume in `--demo` mode, I want to open Compose, toggle Markdown mode, apply formatting, inspect the live HTML preview, and enqueue a rich send seamlessly.
9. As a bilingual user, I want all Markdown mode labels, toolbar tooltips, preview badges, and accessibility labels in both English and Simplified Chinese with 100% parity.

## Implementation Decisions

- **Pure Swift Markdown-to-HTML Compiler (`PlumeModels`)**:
  - Implement `MarkdownEmailRenderer` with zero third-party dependencies.
  - Supported block syntax: ATX headings (`#`, `##`, `###`), paragraphs, unordered lists (`- `, `* `), ordered lists (`1. `), blockquotes (`>`), fenced code blocks (` ``` `), and horizontal rules (`---` / `***`).
  - Supported inline syntax: `**bold**`, `*italic*`, `~~strikethrough~~`, `` `inline code` ``, and `[label](url)` where `url` is strictly validated to `http://`, `https://`, or `mailto:` (all other schemes render as escaped plain text, never clickable `href`).
  - Strict HTML entity escaping (`&`, `<`, `>`, `"`, `'`) on all text nodes and attribute values before wrapping in tags.
  - Provide two rendering targets:
    - `renderEmailHTML(markdown: String) -> String`: clean, self-contained inline-CSS HTML fragment/body safe for Gmail, Apple Mail, Outlook, and mobile clients (neutral light-safe styling, readable system font stack, clean blockquote & code styling).
    - `renderPreviewHTML(markdown: String, isDark: Bool) -> String`: full HTML document with Plume Atelier Light/Dark CSS tokens for crisp live preview inside `WKWebView`.
- **Formatting & Preference Helpers (`PlumeModels`)**:
  - Implement `MarkdownFormattingAction` and `MarkdownFormattingHelper.apply(_:to:)` (deterministic pure functions for inserting/wrapping Markdown syntax cleanly with newline handling for block constructs).
  - Implement `ComposeFormatMode` (`plain`, `markdown`), `ComposePreviewLayout` (`edit`, `split`, `preview`), and `ComposeFormatPreferenceStore` backed by `UserDefaults` (using an injectable suite for deterministic unit testing).
  - Implement self-contained `ComposeMarkdownL10n` with 100% EN/ZH key and format-specifier parity.
- **Rich HTML Send Client Extension (`PlumeClient`)**:
  - Add `PlumeAPIClient.enqueueRichSend(...)` in a dedicated extension file calling `send.enqueue` with `html_body: String?` alongside all existing fields (`account_id`, `idempotency_key`, `to`, `cc`, `bcc`, `subject`, `text_body`, `html_body`, `in_reply_to`, `references`, `attachments`, `undo_window_secs`, `send_at_ts`, `follow_up_after_secs`).
- **Compose Window Integration (`PlumeApp`)**:
  - Add `ComposeMarkdownToolbarView` displaying the compact `Plain` / `Markdown` switcher and, when Markdown is active, formatting action buttons plus `Edit` / `Split` / `Preview` segmented toggle — verified to fit cleanly at 660px window width with zero horizontal overflow or vertical label wrapping.
  - Add `ComposeMarkdownPreviewView` wrapping a hardened `WKWebView` (JavaScript disabled, `WKContentRuleList` blocking external `http`/`https` requests, transparent/palette-matched background, debounced updates).
  - Integrate into `ComposeWindowView`: when sending in Markdown mode with non-empty body, compile `htmlBody` via `MarkdownEmailRenderer.renderEmailHTML` and send via `enqueueRichSend` (updating outbox undo toast & counts cleanly); in Plain mode, preserve existing plain-text send path unchanged.

## Testing Decisions

- **Pure Swift Unit Tests (`MarkdownEmailRendererTests`)**:
  - Block & inline Markdown rendering: headings, nested/multiple paragraphs, bold/italic/strikethrough, inline code, fenced code blocks, ordered/unordered lists, blockquotes, horizontal rules, CJK text & Unicode punctuation.
  - Security & XSS hardening: verify `<script>`, `<img onerror=...>`, `javascript:alert(1)`, `data:text/html,...`, and attribute quote breakouts are strictly escaped or neutralized.
  - Formatting helper tests for every `MarkdownFormattingAction` on empty, single-line, and multiline inputs.
  - Preference store persistence round-trip using an isolated `UserDefaults` suite.
  - 100% EN/ZH localization parity test for `ComposeMarkdownL10n`.
- **Visual UI QA**:
  - Zero-Hijack Peekaboo capture of Compose window in Markdown + Split Preview mode across Light/Dark & EN/ZH at default 660px width, scored with `decision-gate` (`ui-qa`).

## Out of Scope

- Full WYSIWYG contentEditable rich-text editing or third-party Markdown libraries.
- Inline CID binary image embedding in MIME multipart/related (standard file attachments remain supported as-is).
- Markdown tables or LaTeX math rendering.

## Further Notes

- Keep all Compose toolbar controls crisp, compact, and aligned with Plume Atelier design tokens (`PlumeMetrics`, `PlumeTypography`, `PlumePalette`).
