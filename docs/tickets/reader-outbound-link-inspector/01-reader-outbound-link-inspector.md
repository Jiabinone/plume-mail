# Ticket: Outbound Link Inspector & Clean-Copy Drawer (`reader-outbound-link-inspector-01`)

## Objective
Build a zero-network, local outbound link auditor and tracking-parameter stripper in `PlumeModels`, and expose it as a compact capsule + popover drawer in the message reader (`MessageDetailView+Outline.swift` + `MessageLinkInspectorPopoverView.swift`).

## Owned Paths
- `apple/Sources/PlumeModels/MessageLinkInspectorEngine.swift` (new)
- `apple/Sources/PlumeModels/MessageLinkInspectorL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageLinkInspectorPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Outline.swift` (edit)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift` (edit — minimal `@State` + reset on message change)
- `apple/Tests/PlumeModelsTests/MessageLinkInspectorEngineTests.swift` (new)
- `docs/specs/reader-outbound-link-inspector.md`
- `docs/tickets/reader-outbound-link-inspector/01-reader-outbound-link-inspector.md`

## Implementation Checklist
1. **Engine (`MessageLinkInspectorEngine.swift`)**
   - Implement HTML `<a href>` extractor (decoding common HTML entities and stripping nested tags from anchor text) and plain-text `http(s)://` fallback extractor.
   - Ignore `mailto:`, `tel:`, `cid:`, `javascript:`, and `#fragment` links.
   - Implement `cleanUrl(_:)` stripping tracking parameters (`utm_*`, `fbclid`, `gclid`, `dclid`, `msclkid`, `mc_cid`, `mc_eid`, `mkt_tok`, `igshid`, `vero_id`, `vero_conv`, `_hsenc`, `_hsmi`, `hsctatracking`, `spm`, `si`, `ref_src`, `ref_url`, `yclid`, `wickedid`, `oly_anon_id`, `oly_enc_id`) while preserving non-tracking query items and fragments.
   - Classify risk levels: `.high` (mismatched display host or `xn--` Punycode host, also merging any `detail.security.mismatchedLinks`), `.caution` (known URL shorteners or non-localhost `http://`), `.clean`.
   - Deduplicate links by normalized clean URL (tracking `occurrenceCount`), sort by risk severity then order of appearance, and provide `exportMarkdown(summary:subject:localeCode:)`.
2. **Localization (`MessageLinkInspectorL10n.swift`)**
   - Complete EN and ZH-Hans strings for capsule label, popover title, filter tabs, risk reason badges, tracker count badges, copy/open buttons, copied toast, and empty filter state.
3. **Reader Integration (`MessageDetailView.swift` & `MessageDetailView+Outline.swift`)**
   - Add `@State var showLinkInspectorPopover: Bool = false` to `MessageDetailView` and reset it in `.onChange(of: store.selectedDetail?.summary.id)`.
   - In `MessageDetailView+Outline.swift`, compute `MessageLinkInspectorEngine.analyze(...)` and render the link inspector capsule alongside the outline capsule in the same metadata `HStack`. Render the strip if either outline or links are present.
   - Wire `onOpenLink` so `.high` risk links set `pendingSuspiciousLink` instead of opening directly, while `.caution`/`.clean` links open the sanitized `cleanUrl` via `NSWorkspace.shared.open`.
4. **Popover View (`MessageLinkInspectorPopoverView.swift`)**
   - Build an Atelier-styled 420pt popover using `PlumePalette`, `PlumeTypography`, `PlumeMetrics`, and `PlumeMotion`.
   - Include summary chips, filter bar (`All` / `Risky` / `Tracked`), link list rows with `Copy Clean URL` and `Open`, and header `Copy All (MD)` action.
5. **Unit Tests (`MessageLinkInspectorEngineTests.swift`)**
   - Cover HTML + plain-text extraction, deduplication, tracking parameter stripping while keeping meaningful query params, mismatched host detection, Punycode detection, shortener + HTTP caution detection, Markdown export format, and EN/ZH L10n key parity.

## Acceptance Criteria
- All files remain strictly within `AGENTS.md` line limits (production ≤ 800 lines, tests ≤ 1,000 lines).
- Zero third-party Swift packages added.
- `swift test --package-path apple --disable-xctest --filter MessageLinkInspectorEngineTests` passes.
- `bash scripts/check-file-lines.sh` passes.
- Works cleanly in `--demo --view unified_inbox` in both EN/ZH-Hans and Light/Dark modes.
