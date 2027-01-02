# Ticket: ai-multilingual-mail-merge-localization-studio-01

## Objective
Implement the **AI Multilingual Mail Merge Localization & Cultural Verification Studio** per `docs/specs/ai-multilingual-mail-merge-localization-studio.md` inside `PlumeComposeKit` and `PlumeComposeUI`.

## Strict Fast-Dev / Zero-Compile Rules (MUST FOLLOW)
- **DO NOT** write unit tests or test files.
- **DO NOT** run `swift build`, `swift test`, `cargo check`, `cargo test`, `scripts/check-file-lines.sh`, or UI screenshot scripts (compilation, line checks, and verification are deferred to the consolidated verification round).
- Focus on clean, strict Swift 6 production code with explicit imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`), zero third-party dependencies, exact EN/ZH-Hans L10n key parity, rich `--demo` support, and every single file strictly ≤ 800 lines (soft target ≤ 760 lines).

## Owned Paths (Exclusive)
- `apple/Sources/PlumeComposeKit/MailMergeAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/MailMergeAiL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/MailMergeAiEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeSheetView+Actions.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeSheetView+AiLocalization.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeMailMergeSheetView.swift` (edit)

## Implementation Checklist
1. **Refactor `ComposeMailMergeSheetView.swift` for Line Headroom FIRST**:
   - Extract `applyNewRawCsv`, `importCsvFromDisk`, `loadDemoSample`, `applyDemoTemplate`, `insertPlaceholder`, `enqueueBatch`, `statusBadge`, `errorBanner`, `statusIndicator`, and `statusLabel` into `ComposeMailMergeSheetView+Actions.swift` (making required `@State` properties internal instead of `private` so extensions in the same module can access them).
   - Verify `ComposeMailMergeSheetView.swift` drops well below 680 lines before adding AI wiring.
2. **Domain Models (`MailMergeAiModels.swift`)**:
   - Define `public` `Sendable`/`Codable` types: `MailMergeAiLanguage` (`en`, `zhHans`, `ja`, `ko`, `de`, `fr`, `es` with `rpcLanguageCode`, `nativeLabel`, `shortCode`), `MailMergeAiTone` (`executive`, `warm`, `concise`, `formal`), `MailMergePlaceholderAudit` (`expectedKeys`, `missingKeys`, `unexpectedKeys`, `isValid`), `MailMergeLocalizedVariant` (`language`, `tone`, `localizedSubject`, `localizedBody`, `backTranslatedSubject`, `backTranslatedBody`, `placeholderAudit`, `glossaryAppliedCount`, `fromCache`, `isDemo`, `generatedAtTs`).
3. **Localization (`MailMergeAiL10n.swift`)**:
   - Add complete EN and `zh-Hans` tables (`merge_ai.*`) with verified 1:1 key parity.
4. **Core Engine (`MailMergeAiEngine.swift`)**:
   - `resolveRecipientLanguage(recipient:override:fallbackLanguage:)` inspecting CSV `language`/`lang`/`locale`/`preferred_language`/`语言` columns plus TLD/script heuristics.
   - `auditPlaceholders(sourceSubject:sourceBody:localizedSubject:localizedBody:)` using `MailMergeEngine.extractPlaceholders(from:)` to guarantee every `{{var}}` is preserved verbatim.
   - `cacheKey(subject:body:language:tone:glossaryFingerprint:)` + JSON cache encoder/decoder.
   - Responses API JSON prompt builder (explicitly forbidding translation/mutation of `{{...}}` placeholders and injecting `TranslationGlossaryStore.shared.enabledEntries`), tolerant JSON parser (fenced-block stripping & fallback recovery), `renderMultilingualBatch(...)` returning `[MailMergeRenderedMessage]` using each recipient's localized variant when available, multilingual demo CSV preset (`demoMultilingualCsv(localeCode:)`), and deterministic `--demo` variant + back-translation generator.
5. **AI Orchestration (`ComposeMailMergeSheetView+AiLocalization.swift`)**:
   - Wire `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo:localeCode:)`, SQLite cache read/write (`store.client.getTranslationCache` / `setTranslationCache`, skipping cached demo entries when live AI is enabled), live `Responses API` localization (`store.client.aiDraftReply` with anchor `store.messages.first?.id` or `store.client.aiTranslateText` fallback), back-translation via `store.client.aiTranslateText`, and deterministic `--demo` offline generation.
6. **Studio UI (`ComposeMailMergeAiStudioSheetView.swift`) & Sheet Wiring (`ComposeMailMergeSheetView.swift`)**:
   - Build the 820×600 Atelier studio sheet with tone picker, language rail with status pills, editable localized Subject/Body + Back-Translation Verification pane, `{{placeholder}}` integrity badge + Re-Localize button, per-recipient language override list, multilingual demo loader, and AI-disabled Settings CTA (`@Environment(\.openSettings)` setting `store.selectedSettingsTab = .ai`).
   - Wire header ✨ AI Multilingual trigger button, active localized-language badge, preview pane language pill, and localized `renderedMessages` dispatch in `ComposeMailMergeSheetView.swift`.

## Done Criteria (No Build/Test Execution)
- All 7 owned files implemented cleanly with zero placeholders, stubs, or fake buttons.
- Every single owned file is ≤ 800 lines (check line counts via `wc -l` only if needed; do NOT run `scripts/check-file-lines.sh`, `swift build`, or `swift test`).
- 100% EN / `zh-Hans` L10n key parity in `MailMergeAiL10n.swift`.
- Complete live AI + SQLite cache + `--demo` offline parity.