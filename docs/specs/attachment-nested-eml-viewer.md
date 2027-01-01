# Nested `.eml` (`message/rfc822`) Attachment Safe Viewer & Extractor

## Problem Statement

Enterprise teams, legal counsel, finance, and customer support routinely forward prior emails or entire evidence threads as `.eml` (`message/rfc822`) attachments. In Plume Mail's Attachments Hub, PDF, ZIP, image, and CSV attachments each have dedicated safe inspectors, while `.eml` attachments still fall back to raw download or macOS QuickLook — which often renders raw MIME headers poorly, does not surface blocked tracking pixels or `Reply-To` spoofing cues, and offers no safe way to extract nested attachments or copy a clean summary.

## Solution

Add a zero-dependency **Nested `.eml` Safe Viewer & Extractor** sheet triggered directly from `AttachmentsHubView+Detail.swift` whenever an attachment is `.eml`, `message/rfc822`, or `message/rfc2822`. Rather than duplicating RFC 5322/MIME parsing logic, it **directly reuses `LocalArchiveParser.parse(data:fileName:maxFileBytes:maxMessages:localeCode:)`** (without modifying `LocalArchiveParser.swift`) and layers nested-EML security telemetry, recursion-depth protection, safe nested attachment export, searchable header/raw inspection, and `--demo` fallback data on top.

## Key Requirements

1. **Zero-Dependency Models & Engine (`PlumeModels`)**:
   - `NestedEmlViewerModels.swift`:
     - `NestedEmlViewTab`: `preview`, `headers`, `attachments`, `rawSource`.
     - `NestedEmlHeaderEntry`: `id`, `name`, `value`, `isSecurityRelevant: Bool`.
     - `NestedEmlSecuritySummary`: `blockedRemoteImageCount`, `blockedScriptCount`, `replyToMismatch: Bool`, `replyToAddress: String?`, `authResultsSnippet: String?`, `suspiciousHostHints: [String]`, `hasRiskSignals: Bool`.
     - `NestedEmlInspection`: `fileName`, `depth`, `maxDepth`, `sizeBytes`, `isTruncated`, `warnings`, `message: LocalArchiveMessage`, `headers: [NestedEmlHeaderEntry]`, `security: NestedEmlSecuritySummary`.
     - `NestedEmlError`: typed errors (`emptyData`, `maxDepthExceeded`, `parseFailed`).
   - `NestedEmlViewerEngine.swift`:
     - `isNestedEmlAttachment(filename: String, contentType: String) -> Bool` (matches `.eml` extension or `message/rfc822` / `message/rfc2822` MIME types, case-insensitive).
     - `maxNestingDepth = 3` and `maxParseBytes = 16 * 1024 * 1024` (guards against MIME bomb / deeply recursive `.eml`-in-`.eml` payloads).
     - `inspect(data: Data, fileName: String, depth: Int = 0, localeCode: String = "en") throws -> NestedEmlInspection`:
       - Enforces `depth <= maxNestingDepth` and non-empty bytes.
       - Calls `LocalArchiveParser.parse(data: data, fileName: fileName, maxFileBytes: maxParseBytes, maxMessages: 1, localeCode: localeCode)`.
       - Extracts unfolded RFC 5322 headers from `message.rawSource`, marking security-relevant headers (`Authentication-Results`, `Received-SPF`, `DKIM-Signature`, `DMARC`, `ARC-*`, `Return-Path`, `Reply-To`, `X-Spam-*`).
       - Evaluates `NestedEmlSecuritySummary` (reusing `blockedRemoteImageCount` / `blockedScriptCount` from `LocalArchiveMessage`, detecting `From` vs `Reply-To` domain mismatch, extracting `Authentication-Results` snippet, and flagging punycode / `xn--` host hints in sender/links).
     - `inspectNestedAttachment(_ attachment: LocalArchiveAttachment, parentDepth: Int, localeCode: String) throws -> NestedEmlInspection` (allows safely drilling into an `.eml` inside an `.eml` up to `maxNestingDepth`).
     - `buildMarkdownSummary(_ inspection: NestedEmlInspection, localeCode: String) -> String` (clean shareable summary with metadata, privacy telemetry, body excerpt, and nested attachment list).
     - `makeDemoEml() -> Data` (realistic UTF-8 RFC 5322 multipart `.eml` containing headers, `Authentication-Results`, `Reply-To` mismatch warning demo, a blocked remote tracking pixel `<img>`, readable plain-text body, and an embedded small CSV/text attachment).
2. **Localization (`NestedEmlViewerL10n.swift`)**:
   - 100% key and format-specifier parity between `en` and `zh-Hans` covering hub button, sheet title, tabs, privacy/security badges, depth indicator, search placeholder, empty/error states, export/copy confirmations, and demo banner.
3. **SwiftUI Sheet & Attachments Hub Integration**:
   - `NestedEmlViewerSheetView.swift` (`820×580` Atelier sheet):
     - Loads attachment bytes via existing `store.client.downloadAttachment(messageId: item.messageId, partId: item.partId)` and gracefully falls back to `NestedEmlViewerEngine.makeDemoEml()` in `--demo` mode with a clear demo banner when live bytes are unavailable.
     - Displays crisp header card (Subject, From, To, Cc, Date, Size, Nesting depth badge when `depth > 0`) + privacy/security telemetry strip (blocked remote images, blocked scripts, `Reply-To` mismatch warning, auth snippet).
     - Segmented tabs:
       - **Clean Preview**: Safe plain-text/sanitized preview body (never renders remote images or executes JS) with selectable text.
       - **Headers**: Searchable key-value header list highlighting security/auth headers with one-click copy per value.
       - **Attachments**: Lists nested attachments with safe sanitized filenames (`safeFilename`), size, MIME type, single-file Save via `NSSavePanel`, and an inline **"Inspect Nested .eml"** button when a nested attachment is itself `.eml` and `depth < maxNestingDepth`.
       - **Raw Source**: Searchable monospace raw RFC 5322 viewer with Copy Raw button.
     - Footer/Header actions: Copy Markdown Summary, Export `.eml` (`NSSavePanel`), Back button when drilled into a nested `.eml`, and Close (`Esc`).
   - `AttachmentsHubView+Detail.swift` (currently 718 lines — keep `<= 800`, add ~20 lines only):
     - Add `@State private var nestedEmlTarget: IndexedAttachmentItem?` and `.sheet(item: $nestedEmlTarget)`.
     - Add `"Inspect .eml"` pill button inside `AttachmentFlowLayout` gated by `NestedEmlViewerEngine.isNestedEmlAttachment(filename: item.filename, contentType: item.contentType)`.
4. **Testing (`NestedEmlViewerTests.swift`)**:
   - Extension & MIME detection (`.eml`, `message/rfc822`, `message/rfc2822`, negative cases).
   - Parsing via `LocalArchiveParser` including folded headers, UTF-8/RFC 2047 subject, blocked tracker/script counts, and nested attachment extraction.
   - `Reply-To` domain mismatch & punycode hint detection.
   - Recursion depth guard (`depth == maxNestingDepth + 1` throws `maxDepthExceeded`).
   - `makeDemoEml()` round-trip parse and Markdown summary output.
   - 100% EN/ZH-Hans localization key/placeholder parity.

## Out of Scope

- Modifying `LocalArchiveParser.swift` or `LocalArchiveModels.swift`.
- Rendering remote HTML/images inside nested `.eml` attachments (strictly safe text/sanitized preview).
- Supporting proprietary Outlook binary `.msg` (OLE2/CFBF) format in this ticket.
