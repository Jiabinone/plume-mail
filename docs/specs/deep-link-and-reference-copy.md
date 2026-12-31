# `plume://` Deep Links, `mailto:` Handler & Rich Reference Copy (`deep-link-and-reference-copy`)

## Problem Statement
Power macOS users integrate email tightly with **Obsidian, Linear, Things 3, Notion, Bear, Raycast, Apple Notes, and Slack**. Today, Plume Mail cannot be linked back to from external notes/tasks, nor can it handle `plume://` or `mailto:` URLs from macOS LaunchServices. Adding a secure deep-link URL protocol and one-click rich reference copy bridges Plume Mail into every macOS knowledge & task workflow.

## Architecture & Scope

### 1. Pure Swift URL Protocol & Reference Formatter (`apple/Sources/PlumeModels/DeepLinkModels.swift`)
- Zero third-party dependencies.
- `PlumeDeepLink` (`Equatable`, `Sendable`):
  - `.message(id: String, accountId: String?)` — `plume://message/<id>[?account=<accountId>]`
  - `.search(query: String)` — `plume://search?q=<query>`
  - `.smartView(SmartView)` — `plume://view/<smart_view_raw>` (supports `unified_inbox`, `needs_reply`, `follow_up`, `snoozed`, `otp`, `starred`, `scheduled`, `drafts`, `sent`, `tempmail`)
  - `.compose(to: String, cc: String, bcc: String, subject: String, body: String)` — `plume://compose?...` AND RFC 6068 `mailto:alice@example.com?cc=...&bcc=...&subject=...&body=...`
- `PlumeDeepLinkParser`:
  - Strict parsing & sanitization: rejects unknown schemes, strips CR/LF and ASCII control characters from header fields (`to`, `cc`, `bcc`, `subject`, `id`), caps query/body lengths (`subject` ≤ 512 chars, `body` ≤ 32 KiB, `query` ≤ 512 chars), and cleanly decodes percent-encoded values.
- `PlumeDeepLinkBuilder`:
  - Builds canonical percent-encoded `plume://message/<id>` URLs.
- `MessageReferenceFormatter`:
  - Formats any message `(id, subject, senderName, receivedDateText)` into:
    1. `deepLink`: `plume://message/<id>`
    2. `markdownLink`: `[<escaped subject> — <escaped sender>](plume://message/<id>)` (safely escapes `[`, `]`, `(`, `)` and flattens newlines so Obsidian/Notion/Linear links never break).
    3. `taskSnippet`: `- [ ] <subject> (<sender>, <date>) — [Plume](plume://message/<id>)`

### 2. Self-Contained Localization (`apple/Sources/PlumeModels/DeepLinkL10n.swift`)
- Complete EN / ZH-Hans dictionary with 100% key and format-specifier parity.

### 3. Deep Link Router & macOS URL Scheme Registration
- `apple/Sources/PlumeApp/Services/DeepLinkRouter.swift` (`@MainActor`):
  - Handles incoming `URL` via `PlumeDeepLinkParser.parse(_:)`:
    - `.message(id, _)` → calls `store.openMessageById(id)`
    - `.search(query)` → sets `store.searchText = query` and triggers search reload
    - `.smartView(view)` → calls `store.selectSidebar(.smart(view))`
    - `.compose(to, cc, bcc, subject, body)` → calls `store.prepareNewCompose()`, fills draft fields, and opens the `compose` window.
  - Shows a clear localized toast if a deep link is invalid.
- `apple/Sources/PlumeApp/PlumeApp.swift`:
  - Wires `.onOpenURL { url in ... }` on the main scene to `DeepLinkRouter`.
  - Adds **Copy Deep Link** and **Copy Markdown Link (`⇧⌘C`)** items to the Mail menu.
- `scripts/build-macos-app.sh`:
  - Registers `CFBundleURLTypes` in the generated `Info.plist` for both `plume` and `mailto` URL schemes.

### 4. SwiftUI Message Detail Integration
- `apple/Sources/PlumeApp/Views/DeepLinkCopyMenuButton.swift`:
  - Crisp Plume Atelier icon menu button (`link` SF Symbol) offering:
    - Copy Deep Link (`plume://`)
    - Copy Markdown Link (Obsidian / Notion / Linear)
    - Copy Task Snippet (Markdown checklist)
  - Copies to `NSPasteboard.general` and calls `store.presentToast(...)` with localized confirmation.
- `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift`:
  - Places `DeepLinkCopyMenuButton` neatly in the detail header action cluster.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; no `try!`/`fatalError`/`as!` in non-test code.
- Production files ≤ 800 lines; test files ≤ 1000 lines.
- Reject CRLF / control-character injection in parsed URLs.
