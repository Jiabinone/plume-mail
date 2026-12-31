# Spec: Compose Footer Toolbar Responsive Layout Polish

- **Slug**: `compose-footer-bar-responsive-layout`
- **Type**: Cleanup & UI Layout Polish (`is_cleanup: true`)
- **Targets**: Closes the remaining half of `CLOSING_CLEANUP_QUEUE` `[21]` (`04_compose_en_dark.png`: `且 660px 默认宽度下底部操作栏按钮排布略紧`), complementing `compose-preview-parser-and-snoozed-bar-polish-01` (which handles the live Markdown preview pane).

## 1. Problem Statement
In `ComposeWindowView+Toolbar.swift`, `footerToolbar` currently uses a 2-tier `ViewThatFits(in: .horizontal)` that only toggles `compactTemplates: false | true`. At the compose window's narrow/default widths (`580pt` minWidth, `660pt` QA width, `720pt` defaultSize), especially in English (`"Follow-up in 3d"`, `"Templates"`, `"Polish"`, `"Translate"`, `"Schedule"`, `"Send"`) or when secondary controls appear (Follow-up days picker, Schedule `DatePicker` + Confirm button, or AI streaming indicator), `polishMenu`, `translateMenu`, and `scheduleMenu` always keep full text labels and chevrons. This produces visually cramped spacing in the floating footer bar.

## 2. Goals & Non-Goals
### Goals
1. **Pure-Swift Footer Density Model (`apple/Sources/PlumeModels/ComposeFooterLayoutMode.swift`)**:
   - Define `ComposeFooterDensityTier: String, CaseIterable, Equatable, Sendable`:
     - `.regular`: all toolbar labels visible (`Templates`, `Polish`, `Translate`, `Schedule`, `Send`).
     - `.compactSecondary`: secondary authoring tools (`Templates`, `Polish`, `Translate`) render compact icon-only (or icon + tiny chevron) pills with full `.help(...)` and `.accessibilityLabel(...)`; `Schedule` and `Send` keep text labels.
     - `.compactAllSecondary`: `Templates`, `Polish`, `Translate`, and `Schedule` all render compact icon pills; `Send` always retains its text label + icon so the primary CTA stays unmistakable.
   - Provide deterministic pure helper properties (`showsTemplatesLabel`, `showsPolishLabel`, `showsTranslateLabel`, `showsScheduleLabel`, `itemSpacing`, `spacerMinLength`, and `recommendedTier(availableWidth:hasFollowUpPicker:hasSchedulePicker:isStreaming:)`) with full Swift Testing coverage.
2. **Responsive 3-Tier `ViewThatFits` Footer (`ComposeWindowView+Toolbar.swift`, `+Polish.swift`, `+Translation.swift`)**:
   - Parameterize `polishMenu(compact: Bool = false)` in `ComposeWindowView+Polish.swift` and `translateMenu(compact: Bool = false)` in `ComposeWindowView+Translation.swift` (keeping default `compact: false` so any existing references remain source-compatible).
   - Parameterize `scheduleMenu(compact: Bool = false)` in `ComposeWindowView+Toolbar.swift`.
   - Update `footerToolbar` in `ComposeWindowView+Toolbar.swift` to render `ViewThatFits(in: .horizontal)` across `.regular`, `.compactSecondary`, and `.compactAllSecondary` using `footerToolbarRow(tier:)`.
   - Ensure every compact pill preserves `.help(...)`, `.accessibilityLabel(...)`, `.fixedSize()`, and clear hover/press/active styling in both Light and Dark modes and EN / ZH-Hans locales.
3. **Unit Tests (`apple/Tests/PlumeModelsTests/ComposeFooterLayoutModeTests.swift`)**:
   - Verify all 3 tiers' label visibility flags, monotonic spacing/compactness progression, and `recommendedTier(...)` threshold behavior across 580pt, 660pt, 720pt, and 900pt widths with and without active follow-up/schedule/streaming overlays.

### Non-Goals
- Do **not** modify `ComposeMarkdownPreviewView.swift`, `ComposeSlashSnippetBarView.swift`, `ComposeWindowView.swift`, or any `L10n` files (existing localization keys `compose.polish.button`, `compose.translate.button`, `compose.schedule`, `compose.templates.help` are already present and complete).
- Do **not** change window `minWidth` or `defaultSize`.

## 3. File Line Budget
- `apple/Sources/PlumeModels/ComposeFooterLayoutMode.swift` (new, ~70 lines, <= 800)
- `apple/Tests/PlumeModelsTests/ComposeFooterLayoutModeTests.swift` (new, ~110 lines, <= 1,000)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (528 -> <= 560 lines, <= 800)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift` (546 -> <= 565 lines, <= 800)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Translation.swift` (673 -> <= 695 lines, <= 800)

## 4. Verification Plan
1. `swift test --package-path apple --disable-xctest --filter ComposeFooterLayoutModeTests`
2. `swift build --package-path apple`
3. `bash scripts/check-file-lines.sh`
4. Post-merge UI QA (Zero-Hijack Peekaboo + `decision-gate` `ui-qa`):
   - `--demo --open-compose --lang en --appearance dark`
   - `--demo --open-compose --lang zh-Hans --appearance light`
