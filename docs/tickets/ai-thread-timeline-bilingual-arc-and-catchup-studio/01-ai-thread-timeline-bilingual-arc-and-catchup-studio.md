# Ticket 01: AI Thread Timeline Bilingual Narrative Arc, Inflection Radar & Catch-Up Studio

## Goal
Implement the complete AI Thread Timeline Bilingual Narrative Arc, Inflection Radar & Latecomer Catch-Up Studio across `PlumeReaderKit` and `PlumeReaderUI`, anchored seamlessly inside `ThreadTimelineView`.

## Owned Paths (Strictly Bounded)
- Create `apple/Sources/PlumeReaderKit/ThreadTimelineAiArcModels.swift`
- Create `apple/Sources/PlumeReaderKit/ThreadTimelineAiArcEngine.swift`
- Create `apple/Sources/PlumeReaderKit/ThreadTimelineAiArcL10n.swift`
- Edit `apple/Sources/PlumeReaderUI/Views/ThreadTimelineView.swift` (minimal hook ≤ 15 lines; keep total ≤ 710 lines)
- Create `apple/Sources/PlumeReaderUI/Views/ThreadTimelineView+AiArc.swift`
- Create `apple/Sources/PlumeReaderUI/Views/ThreadTimelineAiArcDrawerView.swift`
- Create `apple/Sources/PlumeReaderUI/Views/ThreadTimelineAiArcSheetView.swift`

## Implementation Checklist
1. **Domain Models (`ThreadTimelineAiArcModels.swift`)**:
   - Define `Codable, Sendable, Equatable` models: `ThreadTurnStance`, `ThreadInflectionKind`, `ThreadArcMomentum`, `ThreadArcTargetLanguage`, `ThreadArcTurnNode`, `ThreadArcChapter`, `ThreadArcInflectionPoint`, `ThreadArcFactGuardReport`, `ThreadArcCatchUpMemo`, `ThreadTimelineAiArcReport`.
   - Ensure all public types have explicit `public init(...)` for cross-target SwiftPM visibility (`PlumeReaderUI` imports `PlumeReaderKit`).
2. **Pure AI & Analysis Engine (`ThreadTimelineAiArcEngine.swift`)**:
   - Implement `analyzeLocally(messages:bodyTextById:targetLanguage:localeCode:glossaryCount:isDemo:)` with language detection (`NLLanguageRecognizer` + `EmailTranslationHelper`), response-gap calculation, stance classification, inflection detection (scope/terms/deadline/silence/language-switch/escalation), and chapter grouping.
   - Implement `verifyFactPreservation(sourceTexts:generatedText:)` to check currency amounts, dates, percentages, and reference numbers.
   - Implement `cacheKey(messages:targetLanguage:glossaryFingerprint:)`, `glossaryParams(from:)` helper using `TranslationGlossaryStore` / `TranslationGlossaryParam`, `mergeBatchAnalysis(...)`, `buildCatchUpSourceDraft(...)`, and `exportBilingualCatchUpMarkdown(memo:threadSubject:includeBackTranslation:localeCode:)`.
   - Implement rich bilingual `demoReport(targetLanguage:localeCode:)` with 5 multi-language turns (JA/DE/EN/ZH), 3 chapters, 3 inflection points, and verified bilingual catch-up memo.
3. **Bilingual Localization (`ThreadTimelineAiArcL10n.swift`)**:
   - Complete `en` and `zh-Hans` tables with identical keys (`thread.arc.*`), helper `string(_:localeCode:)` and `formatted(_:localeCode:_:)`.
4. **Reader UI Integration (`PlumeReaderUI`)**:
   - In `ThreadTimelineView.swift`: expose needed properties (`orderedMessages`, `filteredMessages`, `palette`, `reduceMotion`) as `internal` (not `private`) if accessed by `+AiArc.swift`, add `@State var showAiArcSheet: Bool = false`, mount `aiArcInlineStrip` in the expanded timeline, reset `showAiArcSheet = false` on thread change, and attach `.sheet(isPresented: $showAiArcSheet) { aiArcStudioSheet }`.
   - In `ThreadTimelineView+AiArc.swift`: implement `aiArcInlineStrip` and `aiArcStudioSheet` wiring `store.openThreadMessage(id:)` and Compose draft handoff.
   - In `ThreadTimelineAiArcDrawerView.swift`: build a compact, visually restrained Atelier bar showing detected language pills, momentum pill, inflection jump chips, and the **"AI Bilingual Arc"** button.
   - In `ThreadTimelineAiArcSheetView.swift`: build the 3-tab Atelier studio (`Narrative Arc`, `Inflection Radar`, `Catch-Up Memo`) wired to real `store.client.getTranslationCache`, `store.client.readMessage(id:allowRemote:false)`, `store.client.aiBatchAnalyze(...)`, `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`, and `store.client.setTranslationCache`, with live loading/error states, glossary-lock badge, Fact Guard verification pill, Copy Target / Copy Bilingual / Open in Compose actions, and `--demo` fast path.

## Fast Zero-Compile Mode Rules (MANDATORY)
- **DO NOT** write any unit test files in this non-verification round.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Carefully self-check Swift 6 imports (`PlumeModels`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeClient`), access modifiers (`public`/`package`/`internal`), exact existing `PlumeAPIClient` & `AppStore` method signatures, EN/ZH key parity, and keep every file strictly ≤ 800 lines before committing.
