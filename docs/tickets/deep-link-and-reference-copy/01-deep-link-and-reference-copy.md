# Ticket 01: `plume://` Deep Links, `mailto:` Handler & Rich Reference Copy

- **Ticket ID**: `deep-link-and-reference-copy-01`
- **Spec**: `docs/specs/deep-link-and-reference-copy.md`
- **Complexity**: `standard`
- **Needs UI QA**: `true`

## Owned Paths (Strictly Disjoint)
- `apple/Sources/PlumeModels/DeepLinkModels.swift`
- `apple/Sources/PlumeModels/DeepLinkL10n.swift`
- `apple/Sources/PlumeApp/Services/DeepLinkRouter.swift`
- `apple/Sources/PlumeApp/Views/DeepLinkCopyMenuButton.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift`
- `apple/Sources/PlumeApp/PlumeApp.swift`
- `scripts/build-macos-app.sh`
- `apple/Tests/PlumeModelsTests/DeepLinkTests.swift`

## Implementation Checklist
1. **Domain Models, Parser & Formatter (`PlumeModels`)**:
   - Create `DeepLinkModels.swift` implementing `PlumeDeepLink`, `PlumeDeepLinkParser` (both `plume://` and RFC 6068 `mailto:` with CRLF/control-char sanitization & length bounds), `PlumeDeepLinkBuilder`, and `MessageReferenceFormatter` (Deep Link, escaped Markdown Link, Task Snippet).
   - Create `DeepLinkL10n.swift` with complete EN / ZH-Hans strings and 100% key & placeholder parity.
2. **Router, Menu & URL Scheme Registration (`PlumeApp` + Build Script)**:
   - Create `DeepLinkRouter.swift` routing parsed deep links into `AppStore` (`openMessageById`, search, smart views, prefilled compose window) with safe error toast fallback.
   - Wire `.onOpenURL` and Mail menu items (**Copy Deep Link**, **Copy Markdown Link `⇧⌘C`**) in `PlumeApp.swift`.
   - Register `plume` and `mailto` `CFBundleURLTypes` in `scripts/build-macos-app.sh`'s `Info.plist` generation.
3. **Message Detail Header UI**:
   - Create `DeepLinkCopyMenuButton.swift` (Plume Atelier `link` icon menu with Copy Deep Link / Copy Markdown Link / Copy Task Snippet + toast confirmation).
   - Place `DeepLinkCopyMenuButton` in `MessageDetailView+Header.swift`.
4. **Unit Tests (`PlumeModelsTests`)**:
   - Create `DeepLinkTests.swift` covering all `plume://` routes, `mailto:` parsing (single/multiple recipients, percent-encoded subject/body), CRLF/control-char rejection, Markdown escaping of brackets/parentheses/newlines, builder-parser round-trips, and 100% EN/ZH L10n parity.

## Acceptance Criteria
- `swift test --package-path apple --disable-xctest` passes.
- `bash scripts/check-file-lines.sh` passes (every file ≤ 800 lines prod / ≤ 1000 lines test).
- `bash scripts/build-macos-app.sh --fast --install` succeeds and generated `Info.plist` contains `plume` and `mailto` `CFBundleURLTypes`.
- Zero-Hijack UI QA in `--demo` (light/dark × EN/ZH) confirms the `DeepLinkCopyMenuButton` in Message Detail header renders cleanly without layout crowding with `decision-gate` `ui-qa` PASS.
