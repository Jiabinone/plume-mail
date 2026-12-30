# 01: Clipboard & Drag-Drop Inline Images in Compose (Rich Inline Image Paste, Gallery Strip & Markdown/HTML Embedding)

**What to build:** End-to-end privacy-first inline image embedding in macOS Compose: pasting screenshots (`⌘V`), dropping image files, or picking images via the Markdown toolbar sanitizes/downscales images and strips EXIF metadata locally, persists them per compose session in `PLUME_HOME`, displays a compact Atelier thumbnail gallery strip with alt-text editing, renders them immediately inside the sandboxed Live Preview, and emits safe HTML + clean plain-text fallback on send.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `ComposeInlineImageModels` in `PlumeModels` implements `ComposeInlineImage`, `InlineImageSanitizer` (ImageIO downscaling to ≤ 1600px, EXIF/GPS metadata stripping, 2 MiB per-image / 6 MiB total budgets), `PLUME_HOME`-isolated `InlineImageDraftStore`, and self-contained `ComposeInlineImageL10n` (100% EN/ZH parity).
- [ ] `MarkdownEmailRenderer` safely resolves `![alt](plume-inline://<id>)` tokens into sanitized `data:image/{png,jpeg,gif,webp};base64,...` `<img>` tags with escaped `alt` attributes (strictly blocking `image/svg+xml`, `javascript:`, remote `http(s)://`, and malformed IDs) and provides `plainTextFallback(markdown:inlineImages:)` to rewrite tokens cleanly.
- [ ] `ComposeMarkdownToolbarView` adds an "Insert Inline Image" button (`photo.badge.plus`) and `ComposeMarkdownPreviewView` renders embedded inline images locally while keeping all remote network requests blocked and JavaScript disabled.
- [ ] `ComposeInlineImageStripView` displays a compact Atelier thumbnail strip with dimensions/size badges, alt-text edit popover, re-insert token action, and remove action (Reduce Motion compliant).
- [ ] `ComposeWindowView` upgrades clipboard `⌘V` image paste and Markdown-mode image drag-and-drop to embed inline images at the cursor (auto-switching to Markdown mode when pasting an image), persists/clears them across draft recovery and send, and wires resolved `htmlBody` into `performSend`.
- [ ] Swift unit tests (`ComposeInlineImageTests`) cover sanitization, EXIF stripping, size budgets, draft store persistence, XSS/scheme guards, and 100% EN/ZH L10n parity; Zero-Hijack visual QA (`decision-gate` `ui-qa`) passes across Light/Dark & EN/ZH.
