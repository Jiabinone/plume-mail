# Ticket: `ai-starred-pinboard-bilingual-review-studio-01`

## Objective
Implement the **Starred Pinboard AI Bilingual Action Review & Resolution Studio** for `--view starred`, giving cross-language users a responsive Atelier triage strip and a full bilingual AI review sheet backed by `ai.complete_text` and real star-mutation / compose-handoff actions.

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeTriageKit/StarredPinboardAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/StarredPinboardAiL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/StarredPinboardAiEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/StarredPinboardAiBarView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/StarredPinboardAiCardsView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/StarredPinboardAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView+StarredAi.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (edit: ≤ 10 lines)

## Implementation Checklist
1. **Models & L10n (`PlumeTriageKit`)**:
   - Define `StarredPinboardBucket` (`actionNeeded`, `awaitingReply`, `referenceVault`, `resolvedUnstar`), `StarredPinboardFocus` (`actionTriage`, `executiveDigest`, `staleCleanup`), `StarredStalenessTier` (`fresh`, `aging`, `staleOver14d`), `StarredPinboardQuickMetrics`, `StarredPinboardItemReview`, `StarredPinboardReviewReport`, and `StarredPinboardAiState`.
   - Implement symmetric EN + ZH-Hans localization tables in `StarredPinboardAiL10n.swift` with `string(_:localeCode:)` and `format(_:localeCode:_:)`.
2. **Engine (`StarredPinboardAiEngine.swift`)**:
   - Provide fast local metrics calculation (`computeMetrics(messages:uiLocale:)`) detecting foreign-language messages via lightweight script/heuristic detection and counting stale (`> 14 days`) starred items.
   - Build structured system/user prompts targeting `store.client.aiCompleteText` (passing scenario/language instructions and strict JSON schema output with resilient code-fence stripping & partial fallback).
   - Provide high-craft deterministic bilingual `--demo` fallback (`buildDemoReport(...)`) producing realistic multilingual (EN/JA/DE/ZH) starred takeaways, resolved unstar recommendations, and follow-up reply seeds in both `zh-Hans` and `en`.
   - Provide `renderMarkdownDigest(_:localeCode:)` for 1-click Markdown export.
3. **UI Components (`PlumeTriageUI`)**:
   - `StarredPinboardAiBarView.swift`: compact Atelier card strip matching `NeedsReplySlaBarView` / `DraftsTriageBarView` visual tokens (`PlumeMetrics`, `PlumePalette`, `PlumeTypography`), using `ViewThatFits` so it fits narrow list widths cleanly without clipping.
   - `StarredPinboardAiCardsView.swift`: executive summary card, bucket filter pill bar with counts, and interactive item cards (language pill, bilingual takeaway, staleness badge, next-step callout, unstar selection toggle, Jump / Reply buttons).
   - `StarredPinboardAiStudioSheetView.swift`: modal studio sheet (`width: 720, height: 600`) with target language selector, focus selector, re-analyze button, live loading/error states, batch "Unstar Selected (N)" primary action, and "Copy Bilingual Digest" button.
4. **App Integration (`PlumeApp`)**:
   - Add `MessageListView+StarredAi.swift` providing `isStarredView`, `starredPinboardAiBar`, and sheet callbacks (real `store.toggleStar` batch loop, message selection jump, and compose window launch with `suggestedTranslateLanguage` + seeded reply body).
   - Add minimal hook (≤ 10 lines) in `MessageListView.swift` to render `starredPinboardAiBar` when `isStarredView && !store.messages.isEmpty` and attach the studio sheet state.

## Constraints (Fast Zero-Compile Dev Mode)
- **DO NOT** write unit tests or run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-verification round.
- Keep every newly created file ≤ 550 lines and `MessageListView.swift` strictly ≤ 800 lines.
- Use explicit imports (`import PlumeModels`, `import PlumeAppCore`, `import PlumeTriageKit`, `import PlumeTriageUI`) and `package` access where cross-target visibility is required.
- Ensure every button performs a real action (zero stubs/placeholders) and EN/ZH-Hans keys are 100% symmetric.
- Compilation, file-size redline verification, and live AI/UI QA (`--view starred`) will run automatically in the scheduled verification round.
