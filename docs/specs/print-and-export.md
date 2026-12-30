## Problem Statement

Plume Mail renders emails beautifully inside the reading pane, yet users cannot print an email via `⌘P` or export it to portable archival formats (PDF, Markdown, or standard RFC 5322 `.eml`) for expense filing, legal records, knowledge bases, or sharing offline.

## Solution

Add a pure local **Print & Multi-Format Export** pipeline in the macOS client supporting:
1. **Print (`⌘P`)** via native macOS `NSPrintOperation`.
2. **Export as PDF** via `WKWebView.createPDF` over a sanitized light-paper printable document (ensuring crisp black-on-white typography even when exporting from Dark Mode).
3. **Export as Markdown** with clean YAML frontmatter metadata (subject, from, to, cc, date, account, labels), plain-text body (or HTML-stripped fallback), and optional thread messages.
4. **Export as `.eml`** as a standards-compliant RFC 5322 message with strict CRLF header-injection neutralization and UTF-8 text/HTML MIME parts.

## User Stories

1. As a user viewing an invoice or confirmation email, I want to click **Export → Save as PDF…** so that I get a crisp, light-paper printable PDF suitable for archiving or reimbursement.
2. As a user documenting discussions in Obsidian or Notion, I want to click **Export → Save as Markdown…** so that I get structured YAML frontmatter and clean readable content.
3. As a user archiving raw messages for legal or migration purposes, I want to click **Export → Save as `.eml`…** so that other email clients (Mail.app, Thunderbird) can open the exported file natively.
4. As a user, I want to press `⌘P` (or choose Print from the detail menu / Command Palette) to open the native macOS print dialog for the currently selected message.
5. As a user exporting emails with hostile subjects or sender names (containing `/`, `..`, `:`, newlines, or control characters), I want suggested filenames sanitized safely and `.eml` headers completely immune to CRLF header injection.
6. As a user in Dark Mode, I want printed and PDF-exported emails to automatically use a clean high-contrast light-paper stylesheet so ink isn't wasted and text stays legible.

## Implementation Decisions

- **Pure Helper (`PlumeModels/MessageExportHelper.swift`)**:
  - `sanitizeFilename(subject:extension:)`: strips path separators, control chars, `:`/`"`/`*`/`?`/`<`/`>`/`|`, collapses whitespace, guards `.`/`..`/empty, caps length to 120 chars, appends extension.
  - `sanitizeHeaderValue(_:)`: strips `\r`, `\n`, `\0` and trims to guarantee zero RFC 5322 header injection.
  - `renderMarkdown(detail:threadMessages:)`: YAML frontmatter (`subject`, `from`, `to`, `cc`, `date`, `message_id`, `labels` properly YAML-quoted), attachment list, clean body (falls back to simple tag-stripped HTML when `textBody` is blank), and optional thread chronology.
  - `renderEML(detail:)`: RFC 5322 headers (`From`, `To`, `Cc`, `Subject` encoded with RFC 2047 UTF-8 Base64 when non-ASCII, `Date` RFC 2822 UTC, `Message-ID`, `In-Reply-To`, `References`, `MIME-Version: 1.0`), producing `text/plain; charset=utf-8` (base64 transfer-encoded for universal ASCII/UTF-8 safety) or `multipart/alternative` when HTML is present.
  - `renderPrintableHTML(detail:)`: self-contained HTML5 document with crisp light-paper typography, header metadata block, attachment summary, and escaped plain-text / sanitized HTML body (`allowsContentJavaScript = false`).
- **macOS Service (`PlumeApp/Services/MessageExportService.swift`)**:
  - `@MainActor` coordinator using `NSSavePanel` for PDF/Markdown/`.eml`, offscreen `WKWebView` with `createPDF(configuration:)` (and fallback print operation / error toast on failure), and `NSPrintOperation` on a printable `WKWebView` or `NSTextView`.
  - Shows non-blocking success/error toasts via `AppStore`.
- **Entry Points**: Detail action bar `•••` / Export menu, `MessageListView` context menu, `CommandPaletteView`, and `PlumeApp.swift` Mail menu (`⌘P`).

## Testing Decisions

- **Swift helper seam**: Unit tests in `MessageExportTests` verifying filename sanitization (traversal, slashes, colons, empty, long Unicode truncation), CRLF header injection neutralization, RFC 2047 UTF-8 subject encoding, single-part vs `multipart/alternative` `.eml` structure, YAML frontmatter escaping and label inclusion in Markdown, and light-paper printable HTML escaping (preventing header XSS).

## Out of Scope

- Batch exporting an entire mailbox folder to `.mbox` zip archive.
- Embedding binary remote images or downloading uncached attachments into `.eml` archives.

## Further Notes

- Pure client-side implementation with zero Rust daemon or schema changes.
