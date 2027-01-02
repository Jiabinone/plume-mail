# Spec: Unified Inbox Middle-Pane Filter Strip & Triage Bar Zero-Clip Responsive Fit

## 1. Background & Problem Statement
Fast QA #6 reported clipping in `Unified Inbox` (`unified_inbox_en_light.png`, `layout_overlap_or_clip = 0.326`):
- The middle pane of `MainSplitView` has `.navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 440)` (usable inner width `276pt–416pt` after `PlumeMetrics.space3` horizontal padding).
- Commit `7754d2f` introduced hardcoded width thresholds (`filterBarWidth < 372`, `< 296`, `< 264`) driven by `@State var filterBarWidth: CGFloat = 316` via `onGeometryChange`. However, hardcoded pixel breakpoints remain brittle across:
  1. Initial first-frame layout before `onGeometryChange` fires.
  2. English vs. Chinese button & count widths (`"Unread"` + `"Filter"` + `"16 items"` vs. `"未读"` + `"筛选"` + `"16 封邮件"`).
  3. Active inline translation progress (`"12/16"` inside `ListTranslationControlView`), which expands the pill width by ~35pt even when `compact: true`.
  4. Narrow column widths near `300–325pt`, where `compactFilter` (`< 296`) is still `false` while `Unread` + `Filter` + 3 icon buttons + `ListTranslationControlView` + trailing count exceed available width and clip the trailing count (`'16'`).
- In addition, `inboxTriageFilterBar` right above the filter strip uses `ViewThatFits(in: .horizontal)` around `triageTabs(includeOtherCounts: true)` and `triageTabs(includeOtherCounts: false)`, but inactive tab labels lack `.fixedSize(horizontal: true, vertical: false)` inside the `includeOtherCounts: true` variant, allowing SwiftUI to compress inactive badge digits rather than cleanly falling back to the icon-only variant.
- Cleanup note `[1]` (deferred unit tests from Fast QA #6 compile-only pass) is tracked per `AGENTS.md` fast-dev policy and scheduled for the release gate (`scripts/test-all.sh`); no unit test run is required during fast-dev passes.

## 2. Design & Functional Requirements

### 2.1 Content-Measured Cascading `ViewThatFits` Filter Strip (`MessageListView+Toolbar.swift`, `MessageListView+Filter.swift`, `MessageListView.swift`)
- Replace the hardcoded `filterBarWidth` thresholds and `onGeometryChange` state with a deterministic **5-tier cascading `ViewThatFits(in: .horizontal)`** that measures the **entire row** (left `filterTools` + `Spacer(minLength: 6)` + trailing count `Text`) using real SwiftUI intrinsic widths:
  1. Tier 1 (wide): `compactUnread: false, compactFilter: false, compactTranslate: false, fullCount: true`
  2. Tier 2 (medium-wide): `compactUnread: false, compactFilter: false, compactTranslate: true, fullCount: true`
  3. Tier 3 (medium): `compactUnread: false, compactFilter: false, compactTranslate: true, fullCount: false`
  4. Tier 4 (compact default ~320–340pt EN): `compactUnread: false, compactFilter: true, compactTranslate: true, fullCount: false`
  5. Tier 5 (narrow ~300pt or active translation progress): `compactUnread: true, compactFilter: true, compactTranslate: true, fullCount: false`
- Extract a clean helper `filterAndCountRow(compactUnread:compactFilter:compactTranslate:fullCount:)` in `MessageListView+Toolbar.swift`:
  - Wrap `filterTools(...)` inside `HStack(spacing: PlumeMetrics.space1)` with `.fixedSize(horizontal: true, vertical: false)` so `ViewThatFits` accurately measures its true width and never clips or squeezes buttons.
  - Place `Spacer(minLength: 6)` between the left tool strip and trailing count.
  - Render the trailing count (`fullCount ? fullCountText : String(count)`) with `.monospacedDigit()`, `.lineLimit(1)`, `.fixedSize(horizontal: true, vertical: false)`, `.padding(.trailing, 2)`, `.layoutPriority(1)`, `.help(fullCountText)`, and `.accessibilityLabel(fullCountText)`.
- Remove the now-redundant `@State var filterBarWidth: CGFloat = 316` from `MessageListView.swift` (keeping `MessageListView.swift` lean at ~762 lines).
- Ensure `quickFilterMenuButton(compact:)` in `MessageListView+Filter.swift` keeps consistent 24×22 capsule geometry, tooltip, and accessibility label in both compact and full modes.

### 2.2 Zero-Clip `inboxTriageFilterBar` Fallback (`MessageListView+Toolbar.swift`)
- In `triageTabs(includeOtherCounts:)`:
  - Keep `.fixedSize(horizontal: true, vertical: false)` on the inner `HStack` of each tab button when `includeOtherCounts == true` so `ViewThatFits(in: .horizontal)` immediately promotes the cleaner `includeOtherCounts: false` layout whenever all 6 tabs + counts would otherwise crowd or clip at 300–340pt.
  - Ensure active tab badge and title remain crisp, centered, and unobstructed at all column widths (`300pt–440pt`) in both EN and ZH.

### 2.3 Compact-Safe `ListTranslationControlView` (`ListTranslationControlView.swift`)
- When `compact == true` and `controller.isTranslating`:
  - Keep the progress pill compact (`spacing: 3`, concise `"\(controller.translatedCount)/\(controller.pendingCount)"` label or spinner-only when `pendingCount == 0`) with `.fixedSize(horizontal: true, vertical: false)` so it participates accurately in the parent `ViewThatFits` measurement and never causes horizontal overflow or jitter.
- Ensure the entire `ListTranslationControlView` capsule carries `.fixedSize(horizontal: true, vertical: false)` so parent `ViewThatFits` always gets an exact intrinsic width.

## 3. Non-Goals & Constraints
- Zero third-party Swift dependencies; pure SwiftUI.
- Fast-dev zero-compile mode: do **not** write unit tests or run `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh` in this pass (per `AGENTS.md`, full `scripts/test-all.sh` runs at the release gate, resolving note `[1]`).
- Keep all modified `.swift` files strictly ≤ 800 lines.
