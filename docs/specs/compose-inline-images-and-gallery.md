# Clipboard & Drag-Drop Inline Images in Compose (Rich Inline Image Paste, Gallery Strip & Markdown/HTML Embedding)

## Problem Statement

When replying to bug reports, design reviews, invoices, or status updates, heavy email users constantly take screenshots (`⌃⇧⌘4`) and press `⌘V` expecting the image to appear **inline** inside the email body alongside their explanation. Today, Plume Mail's Markdown Compose mode supports headings, lists, links, and code blocks, but pasting or dropping an image only appends it as a detached file attachment—users cannot embed inline screenshots, preview them in place, edit alt text, strip EXIF privacy metadata, or manage embedded images before sending.

## Solution

Upgrade Plume Mail's native Compose window with a zero-dependency, privacy-first **Inline Image Embedding** pipeline:
- **Clipboard `⌘V` & Drag-Drop Inline Embedding**: Pasting an image from the clipboard (or inserting via the Markdown toolbar's image button / dropping image files in Markdown mode) sanitizes, downscales (bounded resolution & byte size), and **strips EXIF metadata** locally via Apple's native ImageIO/AppKit, then inserts a clean `![alt](plume-inline://<id>)` token at the cursor (automatically switching from Plain Text to Markdown mode when pasting an inline image).
- **Session-Scoped Persistence**: Store embedded inline images in a `PLUME_HOME`-isolated `InlineImageDraftStore` keyed by compose session so inline images survive accidental window close / crash recovery and are cleaned up on send or discard.
- **Inline Image Gallery Strip & Alt-Text Controls**: Display a compact Atelier thumbnail strip (`ComposeInlineImageStripView`) showing each embedded inline image's preview thumbnail, pixel dimensions, compressed size, alt-text editor, "Re-insert token", and "Remove" actions.
- **Sandboxed Live Preview & Safe HTML Emission**: Extend `MarkdownEmailRenderer` to resolve `![alt](plume-inline://<id>)` tokens into safe `<img src="data:image/...;base64,..." alt="..." style="max-width:100%;height:auto;border-radius:6px;display:block;margin:8px 0;">` tags for both `ComposeMarkdownPreviewView` (keeping all remote `http(s)` subresources blocked and JS disabled) and outgoing `htmlBody`, while keeping the plain-text fallback clean and readable (`[Image: alt]`).

## User Stories

1. As a macOS email user, I want to press `⌘V` with a screenshot on my clipboard inside Compose and have it embedded inline at my cursor so recipients see the image in context with my text.
2. As a privacy-conscious user, I want Plume Mail to automatically strip EXIF metadata (GPS location, camera serial, device model) and cap oversized Retina screenshots before embedding them inline.
3. As a user writing a structured update in Markdown mode, I want to click an "Insert Image" button in the Markdown toolbar or drag-and-drop PNG/JPEG/HEIC/WebP images directly into the editor to embed them inline.
4. As a user reviewing my draft, I want to see embedded inline images rendered immediately inside the sandboxed Live Preview pane without enabling JavaScript or remote network requests.
5. As a user managing multiple inline screenshots, I want a compact thumbnail gallery strip where I can inspect dimensions/size, edit alt text, jump/re-insert the Markdown token, or remove an unused inline image.
6. As a user whose recipient reads plain-text email, I want outgoing emails with inline images to produce both rich HTML (`htmlBody`) and a clean plain-text fallback (`[Image: alt]`) rather than raw `plume-inline://` internal tokens.
7. As a user recovering a draft after a restart, I want my session's inline images to persist in `PLUME_HOME` and restore cleanly alongside my draft text, then purge automatically once sent or discarded.
8. As a bilingual user, I want all toolbar tooltips, gallery labels, size/limit error notices, and alt-text dialogs to support 100% EN/ZH localization parity in Light and Dark mode.

## Implementation Decisions

- **Pure Models, Sanitizer & Persistence (`PlumeModels`)**:
  - Add `ComposeInlineImageModels` containing:
    - `ComposeInlineImage` (`id`, `filename`, `mimeType`, `base64Data`, `pixelWidth`, `pixelHeight`, `byteSize`, `altText`, `createdAt`).
    - `InlineImageSanitizer`: decodes PNG/JPEG/TIFF/HEIC/WebP via ImageIO (`CGImageSource`), enforces max pixel dimension (e.g. `1600px` longest edge), re-encodes to PNG or JPEG (`0.82` quality when opaque & large) via `CGImageDestination` with empty metadata properties (guaranteeing EXIF/GPS stripping), and enforces per-image (`2 MiB`) and per-message total (`6 MiB`) size budgets with descriptive localized error cases.
    - `InlineImageDraftStore`: `PLUME_HOME`-isolated JSON persistence for compose session inline images with bounded eviction and explicit `clear(sessionKey:)`.
    - `ComposeInlineImageL10n`: self-contained 100% EN/ZH localization enum verified by unit tests.
- **Markdown Renderer & Security Invariants (`MarkdownEmailRenderer`)**:
  - Extend `MarkdownEmailRenderer.renderEmailHTML(markdown:inlineImages:)` and `renderPreviewHTML(markdown:inlineImages:isDark:)` (preserving backward-compatible default `inlineImages: [:]` signatures).
  - Strictly resolve ONLY `plume-inline://<safe-id>` tokens (alphanumeric + `-`/`_` only, matching an entry in `inlineImages` whose `mimeType` is strictly `image/png`, `image/jpeg`, `image/gif`, or `image/webp`—explicitly rejecting `image/svg+xml`, `javascript:`, `data:`, and remote `http(s)://` image URLs to prevent XSS and tracking leaks).
  - Add `MarkdownEmailRenderer.plainTextFallback(markdown:inlineImages:)` to rewrite `![alt](plume-inline://<id>)` tokens into `[Image: alt]` (or localized fallback) for clean plain-text email parts.
- **Compose UI (`PlumeApp`)**:
  - `ComposeMarkdownToolbarView`: add an "Insert Inline Image" button (`photo.badge.plus`) triggering an image file picker (PNG/JPEG/HEIC/WebP/GIF) and callback.
  - `ComposeInlineImageStripView`: compact horizontal thumbnail strip with image preview, size/dimension pill, alt-text popover editor, "Insert" button, and "Remove" button, respecting `accessibilityReduceMotion`.
  - `ComposeWindowView`:
    - Upgrade `installImagePasteMonitor()` so pasting a clipboard image embeds it inline at the cursor (auto-switching to Markdown mode if currently in Plain Text mode), with clear error feedback if size limits are exceeded.
    - Support drag-and-drop of image files into Markdown mode as inline images (while keeping non-image files as standard file attachments).
    - Pass resolved `inlineImages` into `ComposeMarkdownPreviewView` and into `MarkdownEmailRenderer.renderEmailHTML(markdown:inlineImages:)` during `performSend`.
    - In `--demo` mode, provide a zero-setup demo inline image sample or toolbar trigger so visual QA can verify the thumbnail strip and sandboxed live preview cleanly.

## Testing Decisions

- **Swift Unit Tests (`ComposeInlineImageTests`)**:
  - Test `InlineImageSanitizer`: downscaling oversized images to ≤ 1600px, EXIF metadata stripping (round-tripped image contains no EXIF/GPS dictionaries), per-image & total-budget rejection, and corrupt/empty input rejection.
  - Test `InlineImageDraftStore`: save, reload, remove, and clear inside an isolated temporary `PLUME_HOME` directory.
  - Test `MarkdownEmailRenderer` with inline images: valid `plume-inline://` rendering, HTML attribute escaping on `alt` text (XSS prevention), rejection of `image/svg+xml` / `javascript:` / remote `https://` / path-traversal IDs, and `plainTextFallback` cleanup.
  - Test `ComposeInlineImageL10n` 100% EN/ZH key and placeholder parity.
- **Visual QA**:
  - Zero-Hijack Peekaboo capture of `ComposeWindowView` in Markdown mode with inline image toolbar button, gallery strip, and live preview across Light/Dark & EN/ZH, scored by `decision-gate` (`ui-qa`).

## Out of Scope

- Rich WYSIWYG drag-resizing handles inside `NSTextView` (inline images are authored as clean Markdown tokens with instant live preview and thumbnail strip management).
- Modifying Rust SMTP/daemon RPC schemas (HTML emails with sanitized `data:image/*` inline embeds flow cleanly through the existing `send.enqueue` `html_body` contract).

## Further Notes

- Zero third-party Swift dependencies (`apple/Package.swift` unchanged); use only native `Foundation`, `SwiftUI`, `AppKit`, `ImageIO`, and `UniformTypeIdentifiers`.
- Do not modify `AppStore.swift` or `Localizable.strings`; keep all state and localization self-contained in the Compose modules.
