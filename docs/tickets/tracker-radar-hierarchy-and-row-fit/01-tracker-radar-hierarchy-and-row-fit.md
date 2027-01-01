# Ticket: tracker-radar-hierarchy-and-row-fit-01

## Objective
Fix horizontal crowding, badge/action collisions, and category legend wrapping in `TrackerRadarSheetView` (`780 × 580`) across English and Chinese locales by introducing crisp two-tier host/vendor row cards, a wrapping `PlumeFlowLayout` category legend, and protected single-line controls, while splitting the 769-line sheet safely below the 800-line redline.

## Owned Paths
- `apple/Sources/PlumePrivacyKit/TrackerRadarL10n.swift`
- `apple/Sources/PlumePrivacyKit/TrackerRadarPresentationModel.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarSheetView.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarControlsView.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarRowViews.swift`
- `apple/Tests/PlumePrivacyKitTests/TrackerRadarPresentationTests.swift`

## Implementation Checklist
1. **Add Pure Presentation Helper** (`PlumePrivacyKit/TrackerRadarPresentationModel.swift`):
   - Implement `TrackerRadarRowPresentation` for exact vs inherited policy badge formatting + full-domain tooltip, trust-policy action states (`Block`, `Suspicious`, `Trust`, `canRemoveExactPolicy`), and sorted category legend descriptors.
2. **Symmetric Localization** (`PlumePrivacyKit/TrackerRadarL10n.swift`):
   - Add symmetric EN/ZH key(s) if needed (e.g., compact inherited badge label `"tracker_radar.row.policy_inherited_short"` EN `"Inherited"` / ZH `"继承策略"`), keeping all existing keys intact.
3. **Extract Controls & Legend View** (`PlumePrivacyUI/Views/TrackerRadarControlsView.swift`):
   - Move `categoryDistributionStrip` and `controlsBar` here.
   - Render category legend pills inside `PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5)` with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)` so 4–5 categories never break vertically or crush the section title.
   - Protect `viewModeTabs` and active category clear chip with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`.
4. **Extract Two-Tier Row Views** (`PlumePrivacyUI/Views/TrackerRadarRowViews.swift`):
   - `TrackerRadarHostRowView`: Row 1 shows monospaced hostname (middle truncation, generous width) + hit summary + copy button; Row 2 pairs `PlumeFlowLayout` attribution/policy badges with non-truncating `Block`/`Suspicious`/`Trust`/remove action buttons via `ViewThatFits(in: .horizontal)`; Row 3 shows `hitShareBar`.
   - `TrackerRadarVendorRowView`: Row 1 shows icon + vendor name + right-aligned stats + chevron; Row 2 shows `PlumeFlowLayout` category/risk badges + `hitShareBar`.
5. **Refactor `TrackerRadarSheetView.swift`**:
   - Delegate to the extracted subviews (reducing `TrackerRadarSheetView.swift` from 769 lines to ≤ 400 lines), protect header/footer buttons with `.lineLimit(1).fixedSize(horizontal: true, vertical: false)`, and add generous bottom scroll inset.
6. **Unit Tests** (`apple/Tests/PlumePrivacyKitTests/TrackerRadarPresentationTests.swift`):
   - Test exact vs inherited policy badge & tooltip output, action enabled/active states, sorted category legend computation, and EN/ZH localization parity in `TrackerRadarL10n`.

## Verification
- `bash scripts/check-file-lines.sh`
- `bash scripts/test-all.sh --swift-only --filter PlumePrivacyKitTests`
- `bash scripts/build-macos-app.sh --fast --install`
- Zero-Hijack UI QA via `--demo --lang zh-Hans --open-settings privacy`, `--demo --lang en --open-settings privacy`, and dark mode (clicking `Radar Studio` / `追踪雷达` via background peekaboo AX click) + `decision-gate` (`ui-qa`).
