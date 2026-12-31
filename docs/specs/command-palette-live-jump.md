# Universal Command Palette Live Jump (`⌘K`)

## Problem Statement
Plume's `⌘K` Command Palette currently lists only static actions, selection actions, and built-in smart views. Power users accustomed to Superhuman / Raycast / Linear expect `⌘K` to be a single universal launcher where typing a sender's name, email subject, custom color label, or saved smart view immediately jumps to that target — and where their most frequently used commands appear right at the top when opening `⌘K` with an empty query.

## Goals & Non-Goals
- **Goals**:
  - **Prefix Scope Filters**: Support intuitive single-character prefix modes parsed cleanly in `PlumeModels`:
    - `>` — Commands & Actions only
    - `#` — Custom Labels & Saved Smart Views only
    - `@` — Messages & Senders only
    - *(no prefix)* — Unified search across Commands, Labels/Saved Views, and Live Messages
  - **Instant Label & Saved Smart View Jumping**: Dynamically include matching `store.labels` (with color swatch) and `store.savedSearches` (with icon/query preview) so users can jump straight to any label or saved view via `⌘K`.
  - **Live Message Jump (0ms Local + Debounced FTS5 Search)**:
    - When query (or `@` query) has ≥ 2 characters, immediately match loaded `store.messages` in memory (0ms) AND trigger a debounced (160ms, cancellation-safe via `Task`) FTS5 search via existing `store.client.searchMessages(query:limit: 8)`, deduplicating by `message.id`.
    - Selecting a message jumps directly to it (`store.selectMessage(msg)` / updating selection cleanly) and closes the palette.
  - **MRU Recent Commands**: Track up to 5 recently executed static/selection command IDs (persisted in `UserDefaults` in normal mode; kept strictly in-memory in `--demo` mode so real preferences are never touched) and display a compact "Recent / 最近使用" section when the query is empty.
  - **Scope Hint Chips & Clean Atelier Aesthetics**: Add a sleek, minimal scope indicator strip (`>` Commands · `#` Labels/Views · `@` Messages) in the palette header/footer with full EN/ZH localization and 0ms keyboard navigation (`↑`/`↓`/`↩`/`ESC`).
- **Non-Goals**:
  - Touching `PlumeApp.swift`, `MessageListView.swift`, `PlumeClient`, or Rust daemon code (uses existing `store.client.searchMessages` and `AppStore` properties).

## Architecture & File Layout
1. `apple/Sources/PlumeModels/CommandPaletteJumpModels.swift` *(new)*:
   - `CommandPaletteScope: Equatable, Sendable` (`.all`, `.commands`, `.labelsAndViews`, `.messages`).
   - `CommandPaletteParsedQuery: Equatable, Sendable` with `parse(_ raw: String) -> CommandPaletteParsedQuery` handling leading `>`, `#`, `@` prefixes and trimmed term.
   - `CommandPaletteMruStore`: pure value/helper struct managing an ordered ring of up to 5 command IDs (`record(_ id: String, existing: [String]) -> [String]`, `UserDefaults` load/save gated by `isDemoMode`).
   - `CommandPaletteMessageMatcher`: pure deterministic local matcher + deduplicating merger (`merge(local: [MessageSummary], remote: [MessageSummary], limit: Int) -> [MessageSummary]`) so ranking and deduplication are 100% unit-tested.
2. `apple/Sources/PlumeModels/CommandPaletteJumpL10n.swift` *(new)*:
   - Complete EN/ZH dictionary + `string(_ key:localeCode:)` helper with parity keys for:
     - `palette.section.recent`, `palette.section.labels_views`, `palette.section.messages`
     - `palette.scope.all`, `palette.scope.commands`, `palette.scope.labels`, `palette.scope.messages`
     - `palette.live.searching`, `palette.live.hint`
3. `apple/Sources/PlumeApp/Views/CommandPaletteView+LiveJump.swift` *(new)*:
   - Extension on `CommandPaletteView` building `recentItems`, `labelAndSavedViewItems`, and `liveMessageItems`, plus debounced FTS5 search trigger (`scheduleLiveMessageSearch(for:)`) and message jump handler.
4. `apple/Sources/PlumeApp/Views/CommandPaletteView.swift` & `CommandPaletteView+Items.swift`:
   - Add `.recent`, `.labelOrView`, `.message` cases to `PaletteGroup`.
   - Add `@State var liveSearchResults: [MessageSummary] = []`, `@State var isSearchingMessages: Bool = false`, `@State var liveSearchTask: Task<Void, Never>? = nil`, `@State var recentCommandIds: [String] = []`.
   - Render the new sections cleanly inside the existing `ScrollViewReader` + compact scope prefix pills in the footer bar; record executed command IDs into MRU.
   - Keep `CommandPaletteView.swift` (~420 lines) and `CommandPaletteView+Items.swift` (~665 lines) well under the 800-line redline.
5. `apple/Tests/PlumeModelsTests/CommandPaletteJumpTests.swift` *(new)*:
   - Unit tests for prefix parsing (`>`, `#`, `@`, whitespace, Chinese terms), MRU deduplication & 5-item cap, local message matching, remote merge deduplication, and EN/ZH localization key parity.

## Acceptance Criteria
1. Typing `>` filters to commands only; `#` filters to custom labels & saved smart views; `@` filters to live messages.
2. Typing ≥ 2 characters with no prefix or `@` shows matching emails (0ms local + debounced FTS5 remote merge) and pressing Return opens the selected email immediately.
3. Executing a command records it into MRU so reopening `⌘K` with an empty query surfaces it under "Recent / 最近使用" (in-memory only in `--demo`).
4. Zero third-party dependencies; all files ≤ 800 lines; `swift test --package-path apple --disable-xctest` and `bash scripts/build-macos-app.sh --fast --install` pass.
5. Visual QA via Zero-Hijack combo + `decision-gate` passes in light/dark & EN/ZH modes.
