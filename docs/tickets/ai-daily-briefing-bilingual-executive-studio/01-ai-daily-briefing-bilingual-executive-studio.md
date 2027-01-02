# Ticket: ai-daily-briefing-bilingual-executive-studio-01

## Goal
Implement the **Daily Briefing Bilingual Executive Translation & Team Handover Studio** inside `InboxBriefingSheet`, allowing users to translate their Daily Briefing into 7 languages side-by-side with Fact Guard verification and synthesize handled/remaining items into cross-language Team Standup, Executive Rollup, Shift Handover, or Client Update emails with Back-Translation Verification and 1-click Compose handoff.

## Strict Fast-Dev Constraints (MUST FOLLOW)
- **Zero-Compile / Zero-Test Mode**: Do **NOT** write unit tests and do **NOT** run `cargo check`, `cargo test`, `swift build`, `swift test`, or `scripts/check-file-lines.sh`.
- Self-verify with static inspection and `wc -l` that every new/modified file is strictly **≤ 800 lines** (especially `InboxBriefingSheet.swift` which starts at 727 lines — keep additions ≤ 25 lines so it stays ≤ 755 lines!), Swift 6 concurrency-safe (`Sendable`, `@MainActor`, explicit imports), and has **100% EN/ZH-Hans L10n key parity**.
- Never write any real API key or secret into any file.
- Only touch files listed in `owned_paths`.

## Owned Paths
- `apple/Sources/PlumeProductivityKit/DailyBriefingAiBilingualModels.swift` (create)
- `apple/Sources/PlumeProductivityKit/DailyBriefingAiBilingualEngine.swift` (create)
- `apple/Sources/PlumeProductivityKit/DailyBriefingAiBilingualL10n.swift` (create)
- `apple/Sources/PlumeProductivityUI/Views/DailyBriefingAiBilingualDrawerView.swift` (create)
- `apple/Sources/PlumeProductivityUI/Views/DailyBriefingAiHandoverSheetView.swift` (create)
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet+BilingualStudio.swift` (create)
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet.swift` (modify — ultra-minimal hook ≤ 25 lines!)

## Implementation Checklist
1. **`PlumeProductivityKit/DailyBriefingAiBilingualModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
   - `BriefingBilingualDisplayMode` (`bilingual`, `translatedOnly`).
   - `BriefingTranslatedItem` (`id`, `messageId`, `senderName`, `originalSubject`, `originalSummary`, `translatedSummary`, `urgency: BriefingUrgency`).
   - `BriefingTranslatedSection` (`id`, `kind: BriefingSectionKind`, `originalTitle`, `translatedTitle`, `items: [BriefingTranslatedItem]`).
   - `BriefingFactGuardReport` (`checkedTokens: [String]`, `missingTokens: [String]`, `isClean: Bool`).
   - `BriefingBilingualTranslation` (`targetLanguage`, `originalHeadline`, `translatedHeadline`, `sections: [BriefingTranslatedSection]`, `factGuard: BriefingFactGuardReport`, `generatedAtTs: Int64`, `fromCache: Bool`, `isDemo: Bool`).
   - `BriefingHandoverFormat` (`dailyStandup`, `executiveRollup`, `shiftHandover`, `clientUpdate`), `BriefingHandoverTone` (`executiveCrisp`, `warmTeam`, `formalBoard`, `actionBullets`), `BriefingHandoverScope` (`allItems`, `remainingOnly`).
   - `BriefingHandoverDraft` (`format`, `tone`, `scope`, `targetLanguage`, `subject`, `body`, `backTranslation`, `keyCallouts: [String]`, `factGuard: BriefingFactGuardReport`, `generatedAtTs: Int64`, `fromCache: Bool`, `isDemo: Bool`).
   - `DailyBriefingAiCacheEnvelope<T: Codable & Sendable>` (12h TTL = `43_200` seconds) and `DailyBriefingBilingualStudioState` (single bundled `@State` struct holding drawer visibility, loading flags, targetLanguage, displayMode, active translation, error message, handover sheet visibility, format/tone/scope/guidance, active handover draft, copy feedback).

2. **`PlumeProductivityKit/DailyBriefingAiBilingualEngine.swift`**:
   - FNV-1a 64-bit deterministic cache key helpers (`briefing_bi:<hex>`, `briefing_ho:<hex>`) + 12h TTL codec.
   - `encodeBriefingSegments(briefing:)` and tolerant `parseBriefingTranslation(raw:briefing:targetLanguage:)` using `[SEG N]` markers to translate headline, section titles, and every item summary in a single `aiTranslateText` call (with graceful line fallback if an LLM omits markers).
   - `buildHandoverPrompt(briefing:handledIds:format:tone:scope:targetLanguage:uiLocale:userGuidance:glossaryLines:) -> String` and tolerant JSON parser `parseHandoverResponse(_:briefing:format:tone:scope:targetLanguage:)`.
   - `evaluateBriefingFactGuard(sourceBriefing:outputText:) -> BriefingFactGuardReport` verifying numeric amounts, dates, percentages, and key numbers.
   - `exportBilingualMarkdown(briefing:translation:handledIds:localeCode:) -> String`.
   - Rich offline `--demo` fixtures (`demoBilingualTranslation(for:targetLanguage:localeCode:)` and `demoHandoverDraft(for:handledIds:format:tone:scope:targetLanguage:localeCode:)`) covering EN/ZH-Hans and all 7 target languages / 4 formats.

3. **`PlumeProductivityKit/DailyBriefingAiBilingualL10n.swift`**:
   - Complete `en` and `zh-Hans` localization tables with 100% key parity for header button, companion drawer, display modes, Fact Guard, handover formats/tones/scopes, back-translation pane, and copy/compose actions.

4. **`PlumeProductivityUI/Views/DailyBriefingAiBilingualDrawerView.swift`**:
   - Collapsible Atelier `PlumeGlassCard` rendered inside `InboxBriefingSheet`'s briefing scroll view:
     - Top bar: Bilingual Studio title, 7-language Menu picker, `Bilingual` / `Translated` mode toggle, Regenerate button, and Close button.
     - Translated executive headline + Fact Guard badge + source cache/demo tag.
     - Compact section/item bilingual list highlighting urgent items and handled checkmarks.
     - Footer actions: **Copy Bilingual Markdown** (with checkmark feedback) and primary **Team Handover Studio** button.
     - Graceful AI-disabled state (outside `--demo`) with Settings -> AI CTA.

5. **`PlumeProductivityUI/Views/DailyBriefingAiHandoverSheetView.swift`**:
   - 820×580 Atelier sheet:
     - Format pills (`Daily Standup`, `Executive Rollup`, `Shift Handover`, `Client Update`), Scope toggle (`All Items` / `Remaining Only`), 7-language target picker, Tone picker, optional steering note field, and **Generate / Regenerate** CTA.
     - Result workspace: editable **Subject + Body** in target language, side-by-side **Back-Translation Verification** card, key callout bullets, Fact Guard status pill, **Copy Update**, and primary **Open in Compose** button.

6. **`PlumeApp/Views/InboxBriefingSheet+BilingualStudio.swift` & `InboxBriefingSheet.swift`**:
   - Keep `InboxBriefingSheet.swift` edits **strictly ≤ 25 lines** (727 -> ≤ 752 lines!):
     - Add `@Environment(\.openWindow) var openWindow` and `@State var bilingualStudioState = DailyBriefingBilingualStudioState()`.
     - Change `private var handledOutcomes` and `private var dismiss` to internal (drop `private`) so `+BilingualStudio.swift` can read them cleanly.
     - Insert `bilingualStudioHeaderButton` in `headerBar` (when `store.briefingMode == .briefing && store.dailyBriefing != nil`).
     - Insert `bilingualStudioInlineCard(for: briefing)` right below `briefingHeroCard(briefing)` inside `briefingTabContent`.
     - Attach `.sheet(isPresented: $bilingualStudioState.showHandoverSheet) { bilingualHandoverSheetView }` on the root view.
   - In `InboxBriefingSheet+BilingualStudio.swift`:
     - Handle SQLite KV cache lookup/write (`store.client.getTranslationCache`/`setTranslationCache`, skipping `--demo`).
     - Live AI translation via `store.client.aiTranslateText` with active Translation Glossary terms injected; live AI handover via `store.client.aiDraftReply` anchored to the first briefing item's `messageId` (falling back to `aiTranslateText` if no anchor ID exists).
     - Compose handoff: `store.prepareNewCompose()`, set `store.composeState.subject` & `store.composeState.body`, close sheets, and call `openWindow(id: "compose")`.

## Done Criteria (Zero-Compile Mode)
- All 7 owned files created/updated cleanly; every file verified `<= 800` lines via `wc -l` (`InboxBriefingSheet.swift` strictly `<= 760` lines).
- `DailyBriefingAiBilingualL10n` has 100% EN/ZH-Hans key parity.
- Works offline in `--demo` mode (zero network requests, zero `UserDefaults` writes) and uses real Responses API + 12h SQLite KV cache when AI is enabled.
- Strict Swift 6 concurrency & explicit imports; zero third-party packages.
