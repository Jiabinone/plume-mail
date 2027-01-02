# Ticket: Reader AI Bilingual Jargon, Acronym & Domain Term Decoder Studio

- **ID**: `ai-reader-bilingual-jargon-and-acronym-decoder-studio-01`
- **Spec**: `docs/specs/ai-reader-bilingual-jargon-and-acronym-decoder-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeReaderKit/BilingualJargonDecoderModels.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualJargonDecoderL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualJargonDecoderEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualJargonDecoderButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualJargonDecoderCardsView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualJargonDecoderStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift` (modify)

## Fast-Dev Mode Rules (Mandatory)
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收由每 3 轮的验收轮统一集中执行）。
- 严禁写入任何真实 API Key；每个新增/修改的 `.swift` 文件严格保持 **≤ 800 行**（建议单文件 300–650 行），严禁引入第三方依赖，严禁修改 `PlumeModels` 或 `PlumeAppCore`，严格使用 Swift 6 `package` 访问修饰符与 `Sendable`，保证 EN 与 `zh-Hans` 本地化字典键 100% 对称。

## Implementation Plan

### 1. `PlumeReaderKit` — Models, L10n & Engine
1. **`BilingualJargonDecoderModels.swift`**:
   - `package enum JargonDomainCategory: String, CaseIterable, Identifiable, Codable, Sendable` (`all`, `legal`, `finance`, `engineering`, `logistics`, `business`, `regional`).
   - `package enum JargonComplexityLevel: String, Codable, Sendable` (`ambiguous`, `specialist`, `standard`).
   - `package struct DecodedJargonEntry: Identifiable, Equatable, Codable, Sendable`:
     - `id: String`, `term: String`, `expansion: String`, `domain: JargonDomainCategory`, `complexity: JargonComplexityLevel`, `nativeExplanation: String`, `contextualImplication: String`, `disambiguationNote: String?`, `preferredTranslation: String`, `preserveOriginalInGlossary: Bool`, `clarificationQuestionTarget: String?`, `clarificationQuestionNative: String?`, `occurrenceCount: Int`, `isFromAi: Bool`.
   - `package struct BilingualJargonReport: Equatable, Codable, Sendable`:
     - `messageId: String`, `outputLocaleCode: String`, `detectedSourceLanguage: String`, `summaryNote: String`, `entries: [DecodedJargonEntry]`, `isAiEnriched: Bool`, `generatedAt: Date`.
   - `@MainActor package final class BilingualJargonDecoderCache`: singleton `shared` caching `[String: BilingualJargonReport]` keyed by `"\(messageId)|\(outputLocaleCode)"` with `report(forMessageId:outputLocaleCode:)`, `store(_:)`, `hasCachedReport(forMessageId:outputLocaleCode:)`.
2. **`BilingualJargonDecoderL10n.swift`**:
   - `package enum BilingualJargonDecoderL10n` with 100% symmetric `en` and `zh-Hans` tables (`string(_:localeCode:)` and `format(_:localeCode:_:)`), covering toolbar tooltips, badge counts, KPI labels, domain filter tabs, search placeholder, glossary lock states (`Lock to Glossary` / `Locked` / `Lock All Unlocked`), clarification reply composer actions, markdown copy feedback, AI run/refresh/error states, and `--demo` banner.
3. **`BilingualJargonDecoderEngine.swift`**:
   - `extractSourceText(from detail: MessageDetail) -> String`: combines `detail.summary.subject` and plain body (using `detail.textBody` or HTML tag stripping fallback).
   - `detectLocalCandidateCount(in detail: MessageDetail) -> Int` and `localPreScan(detail: MessageDetail, outputLocaleCode: String) -> BilingualJargonReport`:
     - Regex-extracts uppercase acronyms (`\b[A-Z][A-Z0-9&/\-]{1,6}\b` excluding common English stop-words like `THE`, `AND`, `FOR`, `RE`, `FW`, `FWD`, `FYI`, `UTC`, `PDF`, `HTTP`, `HTTPS`), regulatory/standard codes (`ISO\s*\d+`, `SOC\s*2(?:\s*Type\s*II?)?`, `RFC\s*\d+`, `Net\s*\d+`, `GDPR`, `HIPAA`, `INCOTERMS`, `FOB`, `CIF`, `DDP`), and CJK/European corporate jargon (`稟議`, `検収`, `相見積`, `御中`, `GmbH`, `SARL`, `K.K.`).
     - Consults a curated built-in dictionary of ~30 high-frequency cross-border business/tech/legal/trade terms (marking multi-meaning ones like `PO`, `PM`, `CS`, `DR`, `AP`, `AR`, `SLA`, `DPA`, `MSA`, `SOW`, `L/C`, `FOB`, `CIF` with `complexity: .ambiguous` or `.specialist`) so even offline / local scan gives instant, accurate bilingual definitions.
   - `isTermLockedInGlossary(_ term: String) -> Bool` and `lockTermToGlossary(_ entry: DecodedJargonEntry) -> Bool` using `TranslationGlossaryStore.shared.entries` and `TranslationGlossaryStore.shared.addEntry(source: entry.term, target: entry.preferredTranslation, preserveOriginal: entry.preserveOriginalInGlossary, note: entry.expansion)`.
   - `buildAiPrompt(detail: MessageDetail, localReport: BilingualJargonReport, outputLocaleCode: String, glossaryEntries: [TranslationGlossaryEntry]) -> (system: String, user: String)`:
     - Instructs strict JSON output (`detectedSourceLanguage`, `summaryNote`, `entries[]`) grounded in the email context and existing glossary.
   - `parseAiResponse(_ rawText: String, detail: MessageDetail, fallback: BilingualJargonReport, outputLocaleCode: String) -> BilingualJargonReport?`:
     - Strips markdown fences, extracts outermost `{...}`, decodes defensively, preserves local occurrence counts, sets `isAiEnriched = true`.
   - `buildClarificationReplyBody(selectedEntries: [DecodedJargonEntry], detail: MessageDetail, localeCode: String) -> String` and `exportMarkdownCheatSheet(report: BilingualJargonReport, detail: MessageDetail, localeCode: String) -> String`.
   - `buildDemoReport(detail: MessageDetail, outputLocaleCode: String) -> BilingualJargonReport`: realistic 6-term cross-border report (`SOC 2 Type II`, `DPA`, `PO`, `FOB Shenzhen`, `Net 45`, `SLA 99.95%`) with bilingual explanations, disambiguation notes, and polite clarification questions.

### 2. `PlumeReaderUI` — Trigger Button, Cards & Studio Sheet
1. **`BilingualJargonDecoderButtonView.swift`**:
   - Follows exact `SubtextIntentXrayButtonView` conventions: `PlumeIconButton` (`systemImage: "character.book.closed"`) with top-trailing indicator dot when `isCached` (AI accent) or `candidateCount > 0` (warning accent), `.accessibilityIdentifier("reader.toolbar.bilingualJargonDecoder")`, opening `BilingualJargonDecoderStudioSheetView` via `.sheet(isPresented: $showStudio)` with `.environment(\.plumePalette, palette)`.
2. **`BilingualJargonDecoderCardsView.swift`**:
   - `JargonDecodedTermCardView`: Atelier `PlumeGlassCard` displaying term pill + full expansion + domain badge + complexity/ambiguous badge + occurrence count; plain native explanation; contextual implication box; optional disambiguation callout; footer actions:
     - **Lock to Glossary / Locked** toggle button (updates `TranslationGlossaryStore.shared` immediately with visual confirmation);
     - **Select for Clarification** checkbox/pill (when `clarificationQuestionTarget` exists);
     - **Copy Term Note** button.
   - `JargonClarificationTrayView`: bottom bar when 1+ terms are selected for clarification, previewing the target-language + native clarification questions with **"Draft Clarification Reply"** button.
3. **`BilingualJargonDecoderStudioSheetView.swift`**:
   - Modal sheet (`frame(width: 780, height: 600)`) with:
     - Header: title, source language badge, locked-in-glossary count badge, **`Run Deep AI Decode` / `Refresh`** button (`ProgressView` + cancellation on dismiss), **`Lock All Unlocked`** button, **`Copy Cheat-Sheet`** button, close button.
     - KPI strip: Total Terms, Ambiguous Alerts, Locked in Glossary, Mode pill (`Local Scan` / `AI Decoded` / `Demo Preview`).
     - Domain filter capsule bar (`All`, `Legal`, `Finance`, `Engineering`, `Logistics`, `Business`, `Regional`) + compact search field.
     - Scrollable list of `JargonDecodedTermCardView` + bottom `JargonClarificationTrayView`.
     - Real AI path: calls `TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)` then `store.client.aiCompleteText(system: prompt.system, prompt: prompt.user, scenario: "analysis", outputLanguage: aiLangCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)`. In `--demo` or when `!store.settings.ai.enabled`, serves `buildDemoReport` (or `localPreScan`) cleanly while still allowing real AI when `store.settings.ai.enabled` is true.
     - Reply callback: populates `store.prepareReply(detail: detail, replyAll: false)`, prepends the clarification body, and calls `onOpenCompose()`.

### 3. `PlumeApp` — Minimal Hook in `MessageDetailView+Toolbar.swift`
- In `detailActionSharing(_ detail: MessageDetail)` right after `SubtextIntentXrayButtonView(...)`, add:
  ```swift
  BilingualJargonDecoderButtonView(
      store: store,
      detail: detail,
      onOpenCompose: { openWindow(id: "compose") }
  )
  ```
- Keep `MessageDetailView+Toolbar.swift` well under 800 lines (~441 lines).

## Acceptance Criteria (Code-Review Ready; Defer Compile/Test to QA Round)
- All 6 new files in `PlumeReaderKit` / `PlumeReaderUI` compile cleanly with explicit imports (`PlumeModels`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeClient`, `SwiftUI`), Swift 6 `package` visibility, `Sendable` conformance, and ≤ 800 lines per file.
- `MessageDetailView+Toolbar.swift` mounts `BilingualJargonDecoderButtonView` cleanly with zero changes to any occupied path.
- EN and `zh-Hans` keys in `BilingualJargonDecoderL10n` are 100% identical with zero hardcoded user-facing text.
- Real AI invocation uses `store.client.aiCompleteText(..., glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)` with robust JSON parsing and graceful `--demo` fallback; glossary lock and clarification reply buttons are 100% wired.