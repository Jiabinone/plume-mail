# Detached Pop-Out Reader Window (`⇧⌘O`) & Reader Comfort Themes

## Problem Statement

Heavy email users frequently need to keep a reference email (a specification, invoice, travel itinerary, or long thread) open side-by-side while drafting a reply or triaging the rest of the inbox. Currently, Plume Mail only provides the main split window and a single compose window — there is no way to pop out an email into an independent macOS window. Additionally, while HTML Dark Reader 2.0 adapts commercial emails for dark mode, users reading long newsletters or plain-text digests have no quick **Reader Comfort Surface** (System Default, Warm Paper, Sepia, Midnight) to tailor reading ergonomics without changing system appearance.

## Solution

Deliver a pure-SwiftUI, zero-dependency **Detached Reader Window** and **Reader Comfort Themes** experience:

1. **Detached Pop-Out Reader Window (`⇧⌘O`)**: Register a native macOS `WindowGroup(for: DetachedMessageTarget.self)` scene (`id: "detached-reader"`) so any selected message can be popped out via the reader toolbar button (`arrow.up.forward.square`) or `Mail → Open in Separate Window` (`⇧⌘O`). Each detached window displays the message header, sender/recipient metadata, security status badge, sandboxed `EmailWebView` content, and quick triage/reply toolbar actions (Reply, Reply All, Forward, Archive, Star, Comfort Theme, Zoom, Print).
2. **Reader Comfort Themes (`ReaderSurfaceTheme`)**: Provide 4 curated reading surfaces — **System Default** (preserves 100% of existing HTML Dark Reader 2.0 behavior), **Warm Paper** (soft `#FAF6EE` paper tone with `#26231F` ink), **Sepia** (eye-comfort `#F4ECD8` with `#3B2F23` ink), and **Midnight** (deep `#121417` OLED-friendly dark surface with `#E6E8EC` ink). Persisted via `UserDefaults` (and kept in-memory-only during `--demo` runs so real user preferences stay untouched).
3. **Shortcuts & Localization**: Register `⇧⌘O` in `ShortcutsCatalog` and ship self-contained 100% EN/ZH parity via `DetachedReaderL10n`.

## User Stories

1. As a heavy email user, I want to pop any email out into its own macOS window (`⇧⌘O` or toolbar button) so I can reference it side-by-side while composing a reply or triaging my inbox.
2. As a multi-tasking user, I want to open multiple reference emails in separate windows simultaneously without losing my place in the main list.
3. As a user in a detached reader window, I want quick access to Reply, Reply All, Forward, Star, Archive, Print, Zoom, and Comfort Theme without switching back to the main window.
4. As a reader of long newsletters or late-night emails, I want to switch the reader surface between System Default, Warm Paper, Sepia, and Midnight with one click in the reader toolbar.
5. As a user who prefers Plume's existing HTML Dark Reader 2.0, I want System Default to remain the default and preserve all existing dark-reader heuristics untouched.
6. As a user with Reduce Motion enabled, I want all popover and theme transitions to respect `accessibilityReduceMotion`.

## Implementation Decisions

- **Domain Models & Persistence (`ReaderSurfaceTheme.swift`, `DetachedReaderL10n.swift`)**:
  - `ReaderSurfaceTheme: String, CaseIterable, Identifiable, Sendable, Codable` with cases `.system`, `.warmPaper`, `.sepia`, `.midnight`.
  - Strict parser `parseStrict(code:)` and fallback `resolve(code:)`, plus deterministic CSS variable/style block generator `cssOverrideBlock()` (returns empty string for `.system` so default HTML Dark Reader 2.0 behavior is 100% unchanged).
  - `@MainActor @Observable final class ReaderComfortStore` holding `surfaceTheme: ReaderSurfaceTheme` backed by `UserDefaults` key `plume.readerSurfaceTheme`, with in-memory isolation when launched with `--demo` or `PLUME_DEMO=1`.
  - `DetachedMessageTarget: Hashable, Codable, Sendable` containing `messageId: String`, `accountId: String`, and `subjectHint: String`.
  - `DetachedReaderL10n` providing 100% EN/ZH parity with automated unit test coverage.
- **Native Multi-Window Scene (`PlumeApp.swift`, `AppStore+ReaderWindow.swift`, `DetachedReaderWindowView.swift`)**:
  - Add `WindowGroup(id: "detached-reader", for: DetachedMessageTarget.self)` with sensible default size (`760 × 680`) and unified toolbar style.
  - Add `Mail → Open in Separate Window` (`⇧⌘O`) command in `PlumeApp.swift` (disabled when no message is selected or when editing text input).
  - `DetachedReaderWindowView` fetches/loads the `MessageDetail` via `AppStore+ReaderWindow` (reusing cached detail if already selected, otherwise calling `store.client.getMessage(id:)` with cancellable `.task(id:)`), renders a clean Plume Atelier header + `EmailWebView` + toolbar actions, and handles loading/deleted/error states gracefully.
- **HTML Reader & Detail Toolbar (`EmailWebView.swift`, `MessageDetailView.swift`)**:
  - Pass `surfaceTheme: ReaderSurfaceTheme` into `EmailWebView`; when `.system`, render identically to today; when `.warmPaper`, `.sepia`, or `.midnight`, inject a clean, scoped CSS override into the sandboxed HTML wrapper (still zero JS and full `WKContentRuleList` tracker blocking).
  - Add a compact Comfort Theme switcher menu/popover (`paintpalette` / `book.pages`) and Pop-Out Window button (`arrow.up.forward.square`) to the `MessageDetailView` reader toolbar.
- **Shortcuts Catalog (`ShortcutsCatalog.swift`)**:
  - Add `⇧⌘O` under navigation/reading shortcuts with localized EN/ZH labels.

## Testing Decisions

- **Swift Unit Tests (`DetachedReaderAndThemeTests.swift`)**:
  - `ReaderSurfaceTheme` strict parsing, fallback resolution, swatch hex metadata, and `cssOverrideBlock()` output (asserting `.system` returns empty string and non-system themes produce valid, XSS-free CSS).
  - `ReaderComfortStore` persistence & `--demo` non-persistence isolation.
  - `DetachedMessageTarget` `Codable` / `Hashable` round-trip.
  - `DetachedReaderL10n` 100% EN/ZH key and format-specifier parity.
  - `ShortcutsCatalog` includes `⇧⌘O` entry.
- **Visual UI QA**:
  - Verify `MessageDetailView` toolbar (Pop-Out button + Comfort Theme switcher) and Comfort Theme rendering in Light/Dark and EN/ZH via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) in `--demo` mode.

## Out of Scope

- In-message text find (`⌘F`) or collapsible quoted-thread folding.
- Rust daemon/store changes or custom user-defined CSS editors.
- Persisting detached window geometry across daemon restarts.
