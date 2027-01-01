# [compose-outbound-link-sanitizer-01] Compose Outbound Link Privacy Sanitizer

- **Spec**: [compose-outbound-link-sanitizer.md](../../specs/compose-outbound-link-sanitizer.md)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`)
- **Blocking / Dependencies**: None (fully disjoint from in-flight, queued, and sibling tickets)

## Owned Paths
- `apple/Sources/PlumeModels/OutboundLinkSanitizerModels.swift` (new)
- `apple/Sources/PlumeModels/OutboundLinkSanitizerEngine.swift` (new)
- `apple/Sources/PlumeModels/OutboundLinkSanitizerL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeLinkSanitizerBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+EditorAndActions.swift` (minimal ≤ 12-line wiring)
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (minimal ≤ 22-line wiring)
- `apple/Tests/PlumeModelsTests/OutboundLinkSanitizerTests.swift` (new)

## Acceptance Criteria
1. Reuses `MessageLinkInspectorEngine.cleanUrl(_:)` directly (zero duplicated tracking parameter list) and preserves trailing punctuation & Markdown link syntax.
2. Detects tracking params, `http://` insecure URLs, `xn--` Punycode hosts, and overly long URLs; clean drafts show zero extra chrome (`shouldDisplay == false`).
3. `ComposeLinkSanitizerBarView` sits cleanly above `ComposeSlashSnippetBarView` without touching `ComposeWindowView+Toolbar.swift`, supports **Clean All** with Undo, individual link cleaning/copy, and persisted **Auto-clean on send** toggle (isolated in `--demo` mode).
4. `performSend(sendAt:)` applies auto-clean before Markdown-to-HTML rendering when enabled; supports `PLUME_DEMO_LINK_SANITIZER=1` under `--demo`.
5. `ComposeWindowView.swift` stays ≤ 730 lines (well under 800) and `ComposeWindowView+EditorAndActions.swift` stays ≤ 550 lines.
6. 100% EN/ZH-Hans L10n parity verified by `OutboundLinkSanitizerTests.swift`; zero third-party Swift deps.
