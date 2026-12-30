# 01: Detached Pop-Out Reader Window (`⇧⌘O`) & Reader Comfort Themes

**What to build:** Native macOS pop-out reader windows (`WindowGroup(for: DetachedMessageTarget.self)` via `⇧⌘O` or toolbar button) so users can read any email side-by-side in a standalone window, paired with 4 Reader Comfort Themes (System Default / Warm Paper / Sepia / Midnight) applied cleanly to `EmailWebView` and persisted with `--demo` isolation.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

**Spec:** `docs/specs/detached-reader-window-and-comfort-themes.md`

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeModels/ReaderSurfaceTheme.swift`
- `apple/Sources/PlumeModels/DetachedReaderL10n.swift`
- `apple/Sources/PlumeModels/ShortcutsCatalog.swift`
- `apple/Sources/PlumeApp/State/AppStore+ReaderWindow.swift`
- `apple/Sources/PlumeApp/PlumeApp.swift`
- `apple/Sources/PlumeApp/Views/DetachedReaderWindowView.swift`
- `apple/Sources/PlumeApp/Views/EmailWebView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`
- `apple/Tests/PlumeAppTests/DetachedReaderAndThemeTests.swift`

## Acceptance Criteria
- [ ] `ReaderSurfaceTheme` defines `.system`, `.warmPaper`, `.sepia`, and `.midnight` with strict parsing, `UserDefaults` persistence (`plume.readerSurfaceTheme`, isolated in `--demo` mode), and scoped CSS overrides where `.system` leaves existing HTML Dark Reader 2.0 behavior 100% unchanged.
- [ ] `PlumeApp` registers `WindowGroup(id: "detached-reader", for: DetachedMessageTarget.self)` and `Mail → Open in Separate Window` (`⇧⌘O`), and `ShortcutsCatalog` documents `⇧⌘O`.
- [ ] `DetachedReaderWindowView` loads the target message via cancellable `.task(id:)`, renders sender/subject/date/security metadata and sandboxed `EmailWebView` with active `ReaderSurfaceTheme` & `ReaderZoom`, and provides working Reply / Reply All / Forward / Star / Archive / Comfort Theme / Print toolbar actions with clean loading & error states.
- [ ] `MessageDetailView` exposes the Pop-Out Window button (`arrow.up.forward.square`) and Comfort Theme switcher in the reader toolbar, respecting `accessibilityReduceMotion` and Plume Atelier styling.
- [ ] `DetachedReaderL10n` achieves 100% EN/ZH key and format-specifier parity; zero third-party Swift dependencies; all Swift unit tests pass (`swift test --package-path apple`).
- [ ] Main reader toolbar, Comfort Theme switching, and detached reader window pass Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) in Light/Dark and EN/ZH (`--demo` mode).
