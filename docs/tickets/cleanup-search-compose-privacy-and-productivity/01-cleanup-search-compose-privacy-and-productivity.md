# Ticket: Remote OR-Search, Compose, Privacy & Productivity Cleanup (`cleanup-search-compose-privacy-and-productivity-01`)

## Objective
Digest 10 queued cleanup items (`[1, 3, 6, 12, 13, 17, 18, 21, 24, 26]`) across Rust remote search crates (`plume-imap`, `plume-gmail`, `plume-graph`) and Compose / Privacy / Productivity Swift modules.

## Owned Paths (Strictly Stay Within)
- `crates/plume-imap/src/sync.rs`
- `crates/plume-gmail/src/sync.rs`
- `crates/plume-graph/src/lib.rs`
- `crates/plume-graph/src/search.rs` (new)
- `apple/Sources/PlumeComposeKit/ComposeCrossLangEngine+NumberMatching.swift`
- `apple/Sources/PlumeComposeKit/DraftEvolutionAiEngine.swift`
- `apple/Sources/PlumeComposeKit/MailMergeAiL10n.swift`
- `apple/Sources/PlumeComposeKit/SignatureAiLocalizerEngine.swift`
- `apple/Sources/PlumeComposeKit/SignatureAiLocalizerL10n.swift`
- `apple/Sources/PlumeComposeKit/ComposeDeliverabilityAiEngine.swift`
- `apple/Sources/PlumeComposeKit/ComposeDeliverabilityAiL10n.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeAiStudioSheetView.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeAiStudioSheetView+BackTranslation.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeDeliverabilityAiCoachSheetView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+SignatureHint.swift` (new)
- `apple/Sources/PlumePrivacyKit/BounceAiForensicsEngine.swift`
- `apple/Sources/PlumePrivacyKit/BounceAiForensicsEngine+Templates.swift` (new)
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarRowViews.swift`
- `apple/Sources/PlumePrivacyUI/Views/TrackerRadarSheetView.swift`
- `apple/Sources/PlumeProductivityKit/DailyBriefingAiBilingualEngine+Recovery.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/RecurringAiMultilingualSheetView.swift`
- `apple/Sources/PlumeProductivityUI/Views/RecurringEmailsStudioSheetView+AiStrategist.swift`
- `apple/Sources/PlumeApp/Views/InboxBriefingSheet+BilingualStudio.swift`

## Implementation Checklist
1. **`[1]` Remote Provider OR-Group Search (`crates/plume-imap/src/sync.rs`, `crates/plume-gmail/src/sync.rs`, `crates/plume-graph/src/search.rs`, `crates/plume-graph/src/lib.rs`)**:
   - Add pure helper functions splitting whitespace tokens while honoring quoted phrases and converting `a|b|c` OR-groups into:
     - IMAP non-Gmail: RFC 3501 nested `OR TEXT "a" (OR TEXT "b" TEXT "c")` (joining multiple top-level groups with spaces); Gmail `X-GM-RAW`: `(a OR b OR c)`.
     - Gmail REST: `(a OR b OR c)` in `q`.
     - Graph REST (`crates/plume-graph/src/search.rs`, declared as `mod search;` in `crates/plume-graph/src/lib.rs` to stay ≤ 800 lines): KQL `("a" OR "b" OR "c")` inside `$search`.
2. **`[3]` & `[21]` Chinese Numeral Idiom Disambiguation & Draft Evolution Bidirectional Guard (`ComposeCrossLangEngine+NumberMatching.swift`, `DraftEvolutionAiEngine.swift`)**:
   - In `ComposeCrossLangEngine+NumberMatching.swift`, filter single-character Chinese numeral matches that occur inside common non-numeric idioms (`一起`, `一定`, `一般`, `一直`, `一样`, `一切`, `一致`, `一下`, `一些`, `一边`, `万一`, `不一`, `唯一`, `统一`, `不二`, `独一无二`, `三番五次`, `五花八门`, `七上八下`, `十全十美`, `百忙`, `千万`) unless adjacent to numeric/quantifier characters, keeping `matchesSpelledNumber(token:in:)` signature unchanged.
   - In `DraftEvolutionAiEngine.swift`, ensure spelled numbers in source also match Arabic digits in target alongside the existing `ComposeCrossLangEngine.matchesSpelledNumber` call.
3. **`[6]` Mail Merge Debounced Auto-Refresh Back-Translation (`ComposeMailMergeAiStudioSheetView.swift`, `ComposeMailMergeAiStudioSheetView+BackTranslation.swift`, `MailMergeAiL10n.swift`)**:
   - Add `autoRefreshBackTranslation` toggle + 1.2s debounced refresh task in the new extension (keeping `ComposeMailMergeAiStudioSheetView.swift` ≤ 800 lines), canceling cleanly on re-edit, language switch, and `onDisappear`.
4. **`[12]` Recurring Multilingual Cache-First Switching (`RecurringAiMultilingualSheetView.swift`, `RecurringEmailsStudioSheetView+AiStrategist.swift`)**:
   - Add `onOptionChanged: () -> Void` (defaulting to `onRegenerate` if omitted) wired to `generateMultilingualVariant(forceRefresh: false)` on `targetLanguage` / `tone` changes, while keeping the Regenerate button wired to `forceRefresh: true`.
5. **`[13]` Bounce/NDR 7-Language Native Offline Templates (`BounceAiForensicsEngine.swift`, `BounceAiForensicsEngine+Templates.swift`)**:
   - Move `composeLocalizedTemplate` into `BounceAiForensicsEngine+Templates.swift` and write idiomatic native templates for `.ja`, `.ko`, `.fr`, `.de`, `.es` across all 4 `BounceAiOutreachIntent` cases.
6. **`[17]` Compose Localized Signature Selection Hint (`SignatureAiLocalizerEngine.swift`, `SignatureAiLocalizerL10n.swift`, `ComposeWindowView+Header.swift`, `ComposeWindowView+SignatureHint.swift`)**:
   - Add `suggestedLocalizedProfile(forText:profiles:activeSignatureText:)` in `SignatureAiLocalizerEngine.swift` matching detected language against saved `SignatureProfile` entries.
   - Render a subtle one-click suggestion chip in `ComposeWindowView+SignatureHint.swift` (mounted in `ComposeWindowView+Header.swift`) that swaps the signature via `ComposeSignatureHelper.swapSignature(in:from:to:)`.
7. **`[18]` Tracker Radar Vendor Row Quick Opt-Out (`TrackerRadarRowViews.swift`, `TrackerRadarSheetView.swift`)**:
   - Add optional `onQuickOptOut: ((TrackerVendorRollup) -> Void)? = nil` button on `TrackerRadarVendorRowView` matching `TrackerRadarHostRowView`'s quick Opt-Out pill style, and wire it in `TrackerRadarSheetView.swift`.
8. **`[24]` Compose Deliverability Short-Link Replacement Helper (`ComposeDeliverabilityAiEngine.swift`, `ComposeDeliverabilityAiL10n.swift`, `ComposeDeliverabilityAiCoachSheetView.swift`)**:
   - Add `detectedShortLinks(in:)` and `replacingShortLink(_:with:in:)` helpers in `ComposeDeliverabilityAiEngine.swift`.
   - When the active variant retains a short link, show a compact inline replacement field + Apply button in `ComposeDeliverabilityAiCoachSheetView.swift` that swaps the short link for the user's primary-domain URL and recomputes the live deliverability score.
9. **`[26]` Daily Briefing Missing `[SEG N]` Automatic Retry (`DailyBriefingAiBilingualEngine+Recovery.swift`, `InboxBriefingSheet+BilingualStudio.swift`)**:
   - Add `missingSegmentIndices(in:expectedCount:)`, `buildRetryPayload(briefing:encoded:missingIndices:)`, and `mergeRecoveredSegments(...)` in `DailyBriefingAiBilingualEngine+Recovery.swift`.
   - In `InboxBriefingSheet+BilingualStudio.swift`, when live `aiTranslateText` returns with missing `[SEG N]` markers, execute one targeted `aiTranslateText` retry for only those omitted indices and merge before persisting to SQLite KV cache.

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Respect Rust `#![forbid(unsafe_code)]`, verify EN/ZH key parity, and ensure every touched `.rs` and `.swift` file stays strictly **≤ 800 lines**.
- Do not add boilerplate `deferred_notes`.
