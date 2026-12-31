# Compose Slash-Command Snippets & Interactive Template Variable Studio

## Background & Problem
Plume Mail supports saved Reply Templates (`ReplyTemplatesPopover`) with optional shortcuts and 4 automatic variables (`{{sender_name}}`, `{{subject}}`, `{{date}}`, `{{my_name}}`). However, in the full `ComposeWindowView`:
1. Typing `/shortcut` directly in the compose body does not trigger an inline slash-command snippet picker—users must break keyboard flow to click the Templates button.
2. Real-world reusable templates frequently contain custom placeholders such as `{{company}}`, `{{project}}`, `{{deadline}}`, or `{{amount}}`. Currently, custom `{{...}}` tokens remain raw in the email body after insertion, creating friction and risking accidental sends with unfilled placeholders.

## Goals
1. **Inline `/` Slash-Command Snippet Picker**: Detect an active `/token` at the end of the compose body (or before the trailing signature block) while strictly ignoring URLs (`https://...`) and filesystem paths (`/Users/...`), and show a sleek floating snippet suggestion bar with ranked template matches and one-click insertion.
2. **Interactive Custom Variable Fill Studio**: Whenever the compose body contains custom `{{variable}}` placeholders (excluding built-in auto-variables), allow users to fill every unique placeholder cleanly in a compact inline variable-fill bar right above the compose footer, updating the body in place.
3. **Unresolved Placeholder Safety Pill**: Display a subtle amber guard pill (`N unfilled placeholders`) whenever raw `{{...}}` tokens remain in the body, with one-click **"Fill Now"** to open the variable-fill bar so users never accidentally send raw template braces.

## Architecture & Module Breakdown

### 1. Pure-Swift Slash & Placeholder Engine (`apple/Sources/PlumeModels/ComposeSnippetEngine.swift`)
- `SlashSnippetQuery: Equatable, Sendable`: `token` (text after `/`), `range` (`Range<String.Index>` in body).
- `ComposeSnippetEngine`:
  - `static let builtInVariables: Set<String> = ["sender_name", "subject", "date", "my_name"]`
  - `static func detectTrailingSlashQuery(in body: String, signatureBlock: String = "") -> SlashSnippetQuery?`:
    - Inspects the editable body prefix (excluding trailing signature block if present).
    - Matches a trailing `/` followed by `0...24` word/hyphen/underscore/CJK chars preceded by start-of-string or whitespace (strictly rejecting `http://`, `https://`, `mailto:`, or `/path/subpath`).
  - `static func matchTemplates(query: String, templates: [ReplyTemplate], limit: Int = 5) -> [ReplyTemplate]`:
    - Deterministic ranking: exact shortcut match → shortcut prefix → title contains → body contains.
  - `static func applySlashCompletion(in body: String, query: SlashSnippetQuery, expandedText: String) -> String`:
    - Replaces only `query.range` with `expandedText`, preserving surrounding text and trailing signature.
  - `static func extractCustomPlaceholders(from body: String) -> [String]`:
    - Extracts ordered, deduplicated custom `{{key}}` placeholder names (trimmed, alphanumeric/underscore/hyphen/CJK, 1..40 chars), excluding `builtInVariables`.
  - `static func substitutePlaceholders(in body: String, values: [String: String]) -> String`:
    - Replaces non-empty values for `{{key}}` (case-insensitive key match, tolerant of optional inner whitespace like `{{ company }}`).
  - `static func unresolvedPlaceholders(in body: String) -> [String]`:
    - Returns all remaining `{{...}}` placeholder keys in the body for the safety guard pill.

### 2. EN/ZH Localization (`apple/Sources/PlumeModels/ComposeSnippetL10n.swift`)
- Complete EN and ZH-Hans localization strings for slash picker header, empty state, variable fill bar labels, Apply/Dismiss buttons, and unresolved placeholder guard pill, with 100% key parity verified by unit tests.

### 3. SwiftUI Floating Bar (`apple/Sources/PlumeApp/Views/ComposeSlashSnippetBarView.swift`)
- Renders cleanly above `footerToolbar` in `ComposeWindowView`:
  - **Slash Suggestions Strip**: Appears when `activeSlashQuery != nil` and not dismissed for that query; lists up to 5 ranked templates with `/shortcut` pill, title, and single-line preview; clicking inserts the template (expanding built-in variables via `ReplyTemplateExpander` first, then automatically opening the Variable Fill Strip if custom `{{...}}` placeholders remain!).
  - **Interactive Variable Fill Strip**: Shows labeled compact text fields for each unique custom placeholder in `store.composeState.body`, with **"Apply"** and **"Close"** actions.
  - **Unresolved Placeholder Guard Pill**: Compact amber banner when unresolved `{{...}}` tokens exist and the fill strip is collapsed, with one-click **"Fill Placeholders"** button.
- Minimal integration in `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (~20 lines added; stays ~553 lines, well under 800).

## Verification Plan
- Unit tests in `apple/Tests/PlumeModelsTests/ComposeSnippetEngineTests.swift` covering slash detection, URL/path rejection, signature preservation, template ranking, custom placeholder extraction, substitution with whitespace tolerance, unresolved detection, and EN/ZH L10n parity.
- Compile check via `swift build --package-path apple` and targeted test via `swift test --package-path apple --filter ComposeSnippetEngineTests --disable-xctest`.
- Visual QA on `--demo --open-compose` (Light/Dark × EN/ZH).
