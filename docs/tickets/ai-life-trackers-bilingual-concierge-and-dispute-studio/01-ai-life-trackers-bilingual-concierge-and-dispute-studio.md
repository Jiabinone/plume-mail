# Ticket: ai-life-trackers-bilingual-concierge-and-dispute-studio-01

## Objective
Implement the **AI Life Trackers Bilingual Concierge & Cross-Language Support Studio** per `docs/specs/ai-life-trackers-bilingual-concierge-and-dispute-studio.md` inside `PlumePrivacyKit` and `PlumePrivacyUI`.

## Strict Fast-Dev / Zero-Compile Rules (MUST FOLLOW)
- **DO NOT** write unit tests or test files.
- **DO NOT** run `swift build`, `swift test`, `cargo check`, `cargo test`, `scripts/check-file-lines.sh`, or UI screenshot scripts (compilation, line checks, and verification are deferred to the consolidated verification round).
- Focus on clean, strict Swift 6 production code with explicit imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumePrivacyKit`), zero third-party dependencies, exact EN/ZH-Hans L10n key parity, rich `--demo` support, and every single file strictly ≤ 800 lines (soft target ≤ 760 lines).

## Owned Paths (Exclusive)
- `apple/Sources/PlumePrivacyKit/TrackersAiConciergeModels.swift` (new)
- `apple/Sources/PlumePrivacyKit/TrackersAiConciergeL10n.swift` (new)
- `apple/Sources/PlumePrivacyKit/TrackersAiConciergeEngine.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackersAiConciergeDrawerView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackersAiOutreachSheetView.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubSheetView+AiConcierge.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubSheetView.swift` (edit)
- `apple/Sources/PlumePrivacyUI/Views/TrackersHubCardView.swift` (edit)

## Implementation Checklist
1. **Domain Models (`TrackersAiConciergeModels.swift`)**:
   - Define `public` `Sendable`/`Codable` types: `TrackersAiLanguage` (`en`, `zhHans`, `ja`, `ko`, `de`, `fr`, `es`), `TrackersAiSupportIntent` (`trackOrExpedite`, `rescheduleOrModify`, `disputeOrRefund`, `requestInvoiceOrConfirm` + `defaultIntent(for: TrackersHubCategory)`), `TrackersAiTone` (`polite`, `firm`, `concise`, `formal`), `TrackersAiSeverity` (`urgent`, `attention`, `ok`), `TrackersAiActionItem`, `TrackersAiCardAnnotation`, `TrackersAiConciergeReport`, `TrackersAiOutreachDraft`, `TrackersAiOutreachRequest` (`Identifiable` pairing `item: TrackerHubItem` + `initialIntent: TrackersAiSupportIntent`).
2. **Localization (`TrackersAiConciergeL10n.swift`)**:
   - Complete EN and `zh-Hans` tables (`trackers_ai.*`) with verified 1:1 key parity.
3. **Engine (`TrackersAiConciergeEngine.swift`)**:
   - Compact tracker digest serializer (up to 24 active `TrackerHubItem` entries covering `StructuredEntity.parcel`, `.travel`, `.bill`, plus `primaryCopyValue`, `secondaryCopyField`, `subject`, `senderName`, `senderAddress`).
   - SQLite cache key/fingerprint helpers (`trackers_ai_concierge:<hash>:<lang>:<glossaryFp>`), JSON cache codec, Responses API prompt builders (injecting `TranslationGlossaryStore.shared.enabledEntries`), tolerant JSON parsers with fenced-block stripping and partial recovery.
   - `detectMerchantLanguage(for:)` using `EmailTranslationHelper.detectSourceLanguageIdentifier(for:)`, deterministic `verifyIdentifierPreservation(item:subject:body:)` verifying `item.primaryCopyValue` and `item.secondaryCopyField?.value` appear verbatim, Markdown concierge brief exporter, and rich `--demo` offline generators for both concierge briefing and multilingual carrier/airline/billing outreach drafts.
4. **AI Concierge Drawer (`TrackersAiConciergeDrawerView.swift`)**:
   - Collapsible Atelier card with target language selector, Analyze/Refresh button, cache/demo badges, Bilingual Executive Status Brief, Priority Action Queue (each with clickable ✨ Draft button), Multi-Currency Bill & Delay Risk Strip, Copy Brief button, and AI-disabled Open Settings CTA.
5. **Cross-Language Support Studio (`TrackersAiOutreachSheetView.swift`)**:
   - 780×580 sheet with tracker entity summary header, 4-intent support selector, 4-tone picker, merchant target-language picker, native-language detail note input, Generate/Regenerate button, editable Target Draft pane + Back-Translation Verification pane, deterministic Identifier Preservation pill, Copy Subject+Body, and **Open in Compose** (`store.prepareNewCompose()`, set `store.composeState.to = item.senderAddress`, `.subject`, `.body`, then `openWindow(id: "compose")`).
6. **Orchestration & Wiring (`TrackersHubSheetView+AiConcierge.swift`, `TrackersHubSheetView.swift`, `TrackersHubCardView.swift`)**:
   - Wire SQLite cache hydration/persistence, live `Responses API` execution (`store.client.aiDraftReply` + `store.client.aiTranslateText`, skipping demo cache entries when live AI is enabled), header ✨ AI Concierge toggle button, collapsible drawer placement, inline bilingual card annotation banner + ✨ AI Support footer button on `TrackersHubCardView`, and `.sheet(item: $activeAiOutreachRequest)`.

## Done Criteria (No Build/Test Execution)
- All 8 owned files implemented cleanly with zero placeholders, stubs, or fake buttons.
- Every single owned file is ≤ 800 lines.
- 100% EN / `zh-Hans` L10n key parity in `TrackersAiConciergeL10n.swift`.
- Complete live AI + SQLite cache + `--demo` offline parity.