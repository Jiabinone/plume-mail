# Ticket: Compose Slash-Command Snippets & Interactive Template Variable Studio

- **ID**: `compose-slash-snippets-and-variables-01`
- **Spec**: `docs/specs/compose-slash-snippets-and-variables.md`
- **Touches UI**: Yes (`--open-compose`)

## Scope
Add inline `/` slash-command template completion and an interactive custom `{{variable}}` fill studio to `ComposeWindowView`:
1. Add `apple/Sources/PlumeModels/ComposeSnippetEngine.swift` implementing:
   - `detectTrailingSlashQuery(in:signatureBlock:)` (detects `/token` at end of editable body while rejecting URLs like `https://...` and paths like `/Users/...`).
   - `matchTemplates(query:templates:limit:)` with deterministic relevance ranking.
   - `applySlashCompletion(in:query:expandedText:)` preserving surrounding text and trailing signature.
   - `extractCustomPlaceholders(from:)`, `substitutePlaceholders(in:values:)`, and `unresolvedPlaceholders(in:)`.
2. Add `apple/Sources/PlumeModels/ComposeSnippetL10n.swift` with full EN/ZH copy and key parity.
3. Add `apple/Sources/PlumeApp/Views/ComposeSlashSnippetBarView.swift` providing:
   - Floating slash-command suggestion bar when typing `/...` in the compose body.
   - Interactive inline custom variable fill bar when templates insert custom `{{key}}` placeholders.
   - Compact amber guard pill when raw `{{...}}` placeholders remain unresolved in the body.
4. Wire `ComposeSlashSnippetBarView` into `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` above `footerToolbar` (keep total lines well under 800).
5. Add comprehensive unit tests in `apple/Tests/PlumeModelsTests/ComposeSnippetEngineTests.swift`.

## Acceptance Criteria
- [ ] Typing `/<shortcut>` in the compose body surfaces matching reply templates without falsely triggering on URLs (`https://...`) or file paths (`/tmp/foo`).
- [ ] Selecting a slash match replaces only the `/<token>` span, expands built-in variables (`{{sender_name}}`, `{{subject}}`, `{{date}}`, `{{my_name}}`), preserves the trailing signature, and auto-opens the Variable Fill Strip if custom `{{...}}` placeholders exist.
- [ ] Filling custom placeholder fields and clicking Apply substitutes all matching `{{key}}` occurrences cleanly and clears the unresolved guard pill.
- [ ] Leaving raw `{{...}}` placeholders in the body shows a non-intrusive amber guard pill with one-click "Fill Placeholders".
- [ ] All EN/ZH localization keys have 100% parity; `swift test --package-path apple --filter ComposeSnippetEngineTests --disable-xctest` passes; `bash scripts/check-file-lines.sh` passes.
