# Ticket 01: Unified Inbox Middle-Pane Filter Strip & Triage Bar Zero-Clip Responsive Fit

## Goal
Resolve Fast QA #6 cleanup item `[4]` (and track release-gate reminder `[1]` per fast-dev policy) by guaranteeing zero clipping of the trailing item count (`'16'`) and filter strip controls across all Unified Inbox column widths (`300pt–440pt`), locales (`en` / `zh-Hans`), and translation states.

## Owned Paths (Strict — Do Not Modify Other Files)
- `apple/Sources/PlumeApp/Views/MessageListView.swift`
- `apple/Sources/PlumeApp/Views/MessageListView+Toolbar.swift`
- `apple/Sources/PlumeApp/Views/MessageListView+Filter.swift`
- `apple/Sources/PlumeTriageUI/Views/ListTranslationControlView.swift`

## Implementation Checklist
1. **`MessageListView.swift`**:
   - Remove the obsolete `@State var filterBarWidth: CGFloat = 316` property once `MessageListView+Toolbar.swift` uses true content-measured `ViewThatFits`.
2. **`MessageListView+Toolbar.swift`**:
   - Replace the hardcoded `filterBarWidth < 372 / 296 / 264` + `onGeometryChange` branch inside `searchAndFilterHeader` with a 5-tier `ViewThatFits(in: .horizontal)` calling a dedicated helper:
     ```swift
     ViewThatFits(in: .horizontal) {
         filterAndCountRow(compactUnread: false, compactFilter: false, compactTranslate: false, fullCount: true)
         filterAndCountRow(compactUnread: false, compactFilter: false, compactTranslate: true, fullCount: true)
         filterAndCountRow(compactUnread: false, compactFilter: false, compactTranslate: true, fullCount: false)
         filterAndCountRow(compactUnread: false, compactFilter: true, compactTranslate: true, fullCount: false)
         filterAndCountRow(compactUnread: true, compactFilter: true, compactTranslate: true, fullCount: false)
     }
     ```
   - Implement `filterAndCountRow(compactUnread:compactFilter:compactTranslate:fullCount:)`:
     - Left `HStack(spacing: PlumeMetrics.space1)` wrapping `filterTools(...)` with `.fixedSize(horizontal: true, vertical: false)`.
     - `Spacer(minLength: 6)` between tools and trailing count.
     - Trailing count `Text(fullCount ? fullCountText : String(count))` with `.plumeFont(PlumeTypography.timestamp)`, `.monospacedDigit()`, `.foregroundStyle(palette.inkSecondary)`, `.lineLimit(1)`, `.fixedSize(horizontal: true, vertical: false)`, `.padding(.trailing, 2)`, `.layoutPriority(1)`, `.help(fullCountText)`, and `.accessibilityLabel(fullCountText)`.
   - Harden `triageTabs(includeOtherCounts:)` inside `inboxTriageFilterBar`:
     - Add `.fixedSize(horizontal: true, vertical: false)` on the inner content `HStack` of each tab when `includeOtherCounts == true` so `ViewThatFits(in: .horizontal)` reliably falls back to `includeOtherCounts: false` before any tab badge clips on narrow panes.
3. **`MessageListView+Filter.swift`**:
   - Verify `quickFilterMenuButton(compact:)` maintains `.frame(width: 24, height: 22)` in compact mode, `.fixedSize(horizontal: true, vertical: false)`, and full `.help(...)` / `.accessibilityLabel(...)` parity.
4. **`ListTranslationControlView.swift`**:
   - Add `.fixedSize(horizontal: true, vertical: false)` on the outer split-capsule `HStack` so parent `ViewThatFits(in: .horizontal)` measures its exact rendered width in both idle and translating states.
   - In `toggleLabel(showsText:hasWarning:)`, tighten spacing to `compact ? 3 : 4` when translating so compact mode stays tidy without jitter.

## Fast-Dev Mode Guardrails (Mandatory)
- **Do NOT write unit tests** and **do NOT run** `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this pass (full `scripts/test-all.sh` runs at the release gate per `AGENTS.md`).
- Manually verify Swift syntax, `package` visibility, EN/ZH behavior, and file line counts (all 4 touched files strictly ≤ 800 lines).
