# Ticket: ai-renewal-negotiation-and-bilingual-cancellation-studio-01

## Objective
Implement the **AI SaaS Renewal Spend Coach & Cross-Language Cancellation/Negotiation Studio** per `docs/specs/ai-renewal-negotiation-and-bilingual-cancellation-studio.md` inside `PlumeReaderKit` and `PlumeReaderUI`.

## Strict Fast-Dev / Zero-Compile Rules (MUST FOLLOW)
- **DO NOT** write unit tests or test files.
- **DO NOT** run `swift build`, `swift test`, `cargo check`, `cargo test`, `scripts/check-file-lines.sh`, or UI screenshot scripts (compilation, line checks, and verification are deferred to the consolidated verification round).
- Focus on clean, strict Swift 6 production code with explicit imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`), zero third-party dependencies, exact EN/ZH-Hans L10n key parity, rich `--demo` support, and every single file strictly ≤ 800 lines (soft target ≤ 760 lines).

## Owned Paths (Exclusive)
- `apple/Sources/PlumeReaderKit/RenewalAiStudioModels.swift` (new)
- `apple/Sources/PlumeReaderKit/RenewalAiStudioL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/RenewalAiStudioEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/RenewalAiAuditDrawerView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/RenewalAiNegotiationSheetView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/RenewalRadarSheetView+AiStudio.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/RenewalRadarSheetView.swift` (edit)

## Implementation Checklist
1. **Domain Models (`RenewalAiStudioModels.swift`)**:
   - Define `public` `Sendable`/`Codable` types: `RenewalAiLanguage` (`en`, `zhHans`, `ja`, `ko`, `de`, `fr`, `es`), `RenewalAiPlaybookIntent` (`cancelBeforeRenewal`, `requestDiscount`, `downgradeSeats`, `disputeCharge`), `RenewalAiTone` (`firm`, `diplomatic`, `concise`, `formal`), `RenewalAiUrgencyTier` (`critical`, `high`, `normal`), `RenewalAiActionRecommendation`, `RenewalAiItemTranslation`, `RenewalAiAuditReport`, `RenewalAiNegotiationDraft`, `RenewalAiNegotiationRequest` (`Identifiable` pairing `item: RenewalRadarItem` + `initialIntent: RenewalAiPlaybookIntent`).
2. **Localization (`RenewalAiStudioL10n.swift`)**:
   - Complete EN and `zh-Hans` tables (`renewal_ai.*`) with verified 1:1 key parity.
3. **Engine (`RenewalAiStudioEngine.swift`)**:
   - Compact renewal-portfolio digest serializer (up to 24 non-cancelled `RenewalRadarItem` entries using exact properties `vendorName`, `planHint`, `amount`, `currency`, `cadence`, `formattedRenewalDate()`, `daysUntilRenewal`, `isDuplicateSuspect`, `sourceSubject`, `sourceSender`).
   - SQLite cache key/fingerprint helpers (`renewal_ai_audit:<hash>:<lang>:<glossaryFp>`), JSON cache codec, Responses API prompt builders (injecting `TranslationGlossaryStore.shared.enabledEntries`), tolerant JSON parsers with fenced-block stripping and partial recovery.
   - `detectVendorLanguage(for:)` using `EmailTranslationHelper.detectSourceLanguageIdentifier(for:)`, deterministic `verifyFactualPreservation(item:subject:body:)` checking vendor name, renewal date, and numeric billing amount, Markdown audit brief exporter, and rich `--demo` offline generators for both spend audit and multilingual negotiation drafts.
4. **AI Spend Coach Drawer (`RenewalAiAuditDrawerView.swift`)**:
   - Collapsible Atelier card with target language selector, Run/Refresh button, cache/demo badges, Executive Spend Summary, Estimated Annual Savings pill, ranked Action Cards (each with clickable ✨ Draft button), Auto-Renew Risk Alerts, Copy Brief button, and AI-disabled Open Settings CTA.
5. **Cross-Language Negotiation Studio (`RenewalAiNegotiationSheetView.swift`)**:
   - 780×580 sheet with vendor summary header, 4-intent playbook selector, 4-tone picker, vendor target-language picker, native-language leverage note input, Generate/Regenerate button, editable Target Draft pane + Back-Translation Verification pane, deterministic Factual Check pill, Copy Subject+Body, and **Open in Compose** (`store.prepareNewCompose()`, set `store.composeState.to`, `.subject`, `.body`, then `openWindow(id: "compose")`).
6. **Orchestration & Wiring (`RenewalRadarSheetView+AiStudio.swift` + `RenewalRadarSheetView.swift`)**:
   - Wire SQLite cache hydration/persistence, live `Responses API` execution (`store.client.aiDraftReply` + `store.client.aiTranslateText`, skipping demo cache entries when live AI is enabled), header ✨ AI Spend Coach toggle button, collapsible drawer placement, inline bilingual note & ✨ AI Negotiate button on `RenewalRadarRowCard`, and `.sheet(item: $activeAiNegotiationRequest)`.
   - Keep `RenewalRadarSheetView.swift` comfortably ≤ 750 lines (move any helper methods into `RenewalRadarSheetView+AiStudio.swift` if needed).

## Done Criteria (No Build/Test Execution)
- All 7 owned files implemented cleanly with zero placeholders, stubs, or fake buttons.
- Every single owned file is ≤ 800 lines.
- 100% EN / `zh-Hans` L10n key parity in `RenewalAiStudioL10n.swift`.
- Complete live AI + SQLite cache + `--demo` offline parity.