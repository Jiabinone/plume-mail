# 01: Markdown Rich Compose Mode, Formatting Toolbar & Live HTML Email Preview

**What to build:** End-to-end zero-dependency Markdown Rich Compose mode in macOS Compose: a hardened pure-Swift Markdown-to-HTML email compiler, persistent Plain/Markdown mode preference, compact Plume Atelier formatting toolbar (Bold, Italic, Code, Link, List, Quote, Heading + Edit/Split/Preview toggle), sandboxed Light/Dark live HTML preview pane, and multipart `text_body` + `html_body` delivery through `send.enqueue` with 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

## Owned Paths (Strict Boundary)
Only create or modify files within these paths:
- `apple/Sources/PlumeModels/MarkdownEmailRenderer.swift`
- `apple/Sources/PlumeModels/ComposeMarkdownL10n.swift`
- `apple/Sources/PlumeClient/PlumeClient+MarkdownSend.swift`
- `apple/Sources/PlumeApp/Views/ComposeMarkdownToolbarView.swift`
- `apple/Sources/PlumeApp/Views/ComposeMarkdownPreviewView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`
- `apple/Tests/PlumeModelsTests/MarkdownEmailRendererTests.swift`

## Acceptance Criteria

- [ ] **Pure-Swift Markdown Compiler & XSS Hardening (`MarkdownEmailRenderer.swift`)**: Supports headings (`#`/`##`/`###`), paragraphs, bold, italic, strikethrough, inline code, fenced code blocks, bullet/numbered lists, blockquotes, horizontal rules, and safe links (`http://`, `https://`, `mailto:` only); strictly HTML-escapes raw HTML tags and rejects `javascript:`/`data:`/`vbscript:` URLs; outputs both email-safe inline-CSS HTML and Light/Dark-adaptive preview HTML.
- [ ] **Formatting Helper & Persistent Preference**: Pure `MarkdownFormattingHelper` supports all toolbar actions cleanly; `ComposeFormatPreferenceStore` persists Plain vs Markdown default across launches.
- [ ] **Rich HTML Send Plumbing (`PlumeClient+MarkdownSend.swift`)**: `PlumeAPIClient.enqueueRichSend(...)` sends `html_body` alongside `text_body` via `send.enqueue` without breaking undo send, scheduled send, follow-ups, attachments, or `--demo` mode.
- [ ] **Compose Toolbar & Sandboxed Live Preview (`ComposeWindowView` + subviews)**: Compact Plain/Markdown switcher, formatting toolbar, and Edit/Split/Preview toggle fit cleanly at 660px Compose width with zero overflow or wrapping; preview `WKWebView` has JavaScript disabled, blocks remote subresources, and adapts smoothly to Light & Dark mode.
- [ ] **EN/ZH Parity & Quality Gates**: `ComposeMarkdownL10n` has 100% EN/ZH key & placeholder parity tested in `MarkdownEmailRendererTests.swift`; `swift test --package-path apple`, `bash scripts/build-macos-app.sh --fast --install`, and Zero-Hijack UI QA (`decision-gate` `ui-qa`) pass across Light/Dark & EN/ZH.
