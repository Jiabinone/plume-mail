# Ticket: ai-thread-bilingual-fact-drift-and-contradiction-auditor-studio-01

## Objective
Implement the **Thread AI Bilingual Fact-Drift, Contradiction & Scope-Creep Auditor Studio** end-to-end across `PlumeReaderKit`, `PlumeReaderUI`, and `MessageDetailView+Toolbar.swift`.

## Strict Fast-Mode & Hygiene Constraints
- **极速零编译模式**：严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`。专注一次写出高质量、可编译、符合 Swift 6 严格并发的生产代码。
- **文件行数红线**：每个新建 `.swift` 文件严格控制在 220–600 行（严禁超过 800 行）；`MessageDetailView+Toolbar.swift` 仅新增 ≤ 8 行入口代码。
- **零第三方依赖**：仅使用 Apple 原生框架及现有 `PlumeModels` / `PlumeClient` / `PlumeAppCore` / `PlumeReaderKit` / `PlumeReaderUI`。
- **严禁写入真实 API Key**：所有 AI 请求统一走 `store.client.aiCompleteText(...)`。

## Owned Paths (Do Not Edit Outside These Files)
1. `apple/Sources/PlumeReaderKit/ThreadFactDriftAuditorModels.swift` (new)
2. `apple/Sources/PlumeReaderKit/ThreadFactDriftAuditorL10n.swift` (new)
3. `apple/Sources/PlumeReaderKit/ThreadFactDriftAuditorEngine.swift` (new)
4. `apple/Sources/PlumeReaderUI/Views/ThreadFactDriftAuditorButtonView.swift` (new)
5. `apple/Sources/PlumeReaderUI/Views/ThreadFactDriftAuditorCardsView.swift` (new)
6. `apple/Sources/PlumeReaderUI/Views/ThreadFactDriftAuditorStudioSheetView.swift` (new)
7. `apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift` (edit: add toolbar button in `detailActionSharing(_:)`)

## Implementation Plan

### 1. `PlumeReaderKit` Models, Localization & Engine (`public`, `Sendable`)
- **`ThreadFactDriftAuditorModels.swift`**:
  - `public enum FactDriftCategory: String, CaseIterable, Codable, Sendable, Identifiable` — `all`, `priceTerms`, `dateDeadline`, `scopeDeliverable`, `ownershipDecision`, `quantitySpec`, `policyCondition` (with SF Symbol icon names).
  - `public enum FactDriftSeverity: String, Codable, Sendable, Comparable` — `critical`, `warning`, `watch`.
  - `public enum FactDriftAuditScope: String, CaseIterable, Codable, Sendable, Identifiable` — `fullThread`, `singleMessage`.
  - `public enum FactDriftVerdict: String, Codable, Sendable` — `consistent`, `minorDrift`, `contradictionDetected`.
  - `public struct FactDriftEvidenceQuote: Codable, Sendable, Equatable` — `messageTag` (e.g. `"M1"`), `senderName`, `timestampLabel`, `originalQuote`, `translatedQuote`.
  - `public struct FactDriftFinding: Codable, Sendable, Identifiable, Equatable` — `id`, `title`, `category`, `severity`, `earlier`, `later`, `bilingualImpact`, `clarificationQuestion`, `clarificationPointTarget`, `clarificationPointNative`.
  - `public struct ThreadFactDriftReport: Codable, Sendable, Equatable` — `consistencyScore` (`0...100`), `verdict`, `scope`, `analyzedMessageCount`, `executiveSummary`, `findings`, `clarificationOpeningTarget`, `clarificationOpeningNative`, `clarificationClosingTarget`, `clarificationClosingNative`, `generatedAt`, `isDemoData`.
  - `public struct FactDriftLocalCandidateSummary: Sendable, Equatable` — `candidateCount`, `currencyShifts`, `dateShifts`, `hasMultiMessageThread`.
  - `@MainActor public final class ThreadFactDriftAuditorCache`: `public static let shared`, bounded in-memory dictionary keyed by cache key `(messageId, scope, outputLocaleCode, replyTargetCode)`, with `report(forKey:)`, `store(_:forKey:)`, `hasAnyReport(forMessageId:)`.
- **`ThreadFactDriftAuditorL10n.swift`**:
  - Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) tables covering toolbar tooltips, header, scope pills, verdict labels, category filters, severity chips, earlier/later evidence labels, clarification preview, privacy/AI-disabled states, error/fallback banners, and toast messages.
- **`ThreadFactDriftAuditorEngine.swift`**:
  - `localPreScan(detail: MessageDetail, threadMessages: [MessageSummary]) -> FactDriftLocalCandidateSummary`: Lightweight regex/token scan detecting differing currency amounts (`$`, `€`, `£`, `¥`, `USD`, `EUR`, `JPY`, `CNY`), percentages, and ISO/month dates across messages or between subject and body.
  - `buildAuditPrompts(...) -> (system: String, prompt: String)`: Builds a crisp JSON-schema system prompt + chronological `[M1]..[Mn]` transcript (body text stripped/bounded to stay fast and focused) instructing Responses API to detect factual shifts, silent term/price/date edits, dropped deliverables, and internal contradictions, returning bilingual evidence quotes and clarification talking points.
  - `parseAiResponse(...) -> ThreadFactDriftReport?`: Strips optional markdown code fences, decodes tolerant JSON (handling snake_case / camelCase variants safely), clamps score `0...100`, computes verdict if omitted.
  - `composeClarificationReply(...)` & `formatMarkdownLedger(...)`: Produces ready-to-send bilingual clarification email (with numbered discrepancy citations) and clean Markdown audit table.
  - `demoReport(...)`: Rich bilingual demo audit (e.g., silent price increase + delivery date slip + warranty reduction in a cross-language thread) localized cleanly to EN / `zh-Hans`.

### 2. `PlumeReaderUI` Views (`package`, Plume Atelier design)
- **`ThreadFactDriftAuditorButtonView.swift`**:
  - Follows the exact pattern of `BilingualJargonDecoderButtonView.swift` (`PlumeIconButton` + subtle indicator dot when local drift candidates > 0 or cached report exists + `.accessibilityIdentifier("reader.toolbar.threadFactDriftAuditor")` + `.sheet(isPresented: $showStudio)`).
- **`ThreadFactDriftAuditorCardsView.swift`**:
  - Consistency Score Card (0–100 score pill, verdict badge, analyzed message count, executive summary, critical/warning/watch counters).
  - Finding Card with selection checkbox, category + severity badges, two-column/stacked **Earlier Statement (`[M1]`) vs Later Statement (`[M4]`)** comparison boxes showing original quote + translated quote, bilingual impact note, and clarification question.
  - Interactive Clarification Draft Preview Card showing target-language draft + collapsible/toggleable native back-translation preview.
- **`ThreadFactDriftAuditorStudioSheetView.swift`**:
  - `820×620` modal sheet with clean header bar, scope segmented control (`Full Thread` / `Current Message`), explanation output language & reply target language pickers, live "Run AI Audit" / "Re-Audit" button, category filter bar, privacy cloud-guard notice when needed, scrollable finding cards, and bottom action bar (`Copy Bilingual Audit Ledger`, `Draft Reply`, `Draft Reply All`).
  - Calls `try await store.client.aiCompleteText(system: promptPair.system, prompt: promptPair.prompt, scenario: "analysis", outputLanguage: outputLocaleCode, responseFormat: "json")` on live mode, with graceful fallback error banner and clean `Task` cancellation on `onDisappear` / `onExitCommand`.
  - Reply handoff uses `store.prepareReply(detail: detail, replyAll: replyAll)` + `ReplyTemplateRenderer.insertRendered(draft, into: store.composeState.body)` + `store.showActionToast(...)` + `dismiss()` + `onOpenCompose()`.

### 3. `PlumeApp` Integration
- **`apple/Sources/PlumeApp/Views/MessageDetailView+Toolbar.swift`**:
  - In `detailActionSharing(_ detail: MessageDetail)`, add `ThreadFactDriftAuditorButtonView(store: store, detail: detail, onOpenCompose: { openWindow(id: "compose") })` right next to `BilingualJargonDecoderButtonView`.

## Acceptance Criteria (Verified in Next QA Round)
- Reader toolbar shows the Fact-Drift Auditor button with localized tooltip and subtle candidate indicator dot.
- Clicking opens the `820×620` studio sheet; in `--demo` mode it immediately presents a realistic bilingual contradiction/drift audit report in both `--lang zh-Hans` and `--lang en` (light & dark mode).
- With live AI configured, clicking Run/Re-Audit invokes `ai.complete_text` (Responses API) and renders structured side-by-side earlier-vs-later findings.
- Selecting/deselecting findings dynamically updates the clarification reply preview; clicking Draft Reply / Draft Reply All opens Compose with the formatted bilingual clarification text; Copy Audit Ledger copies clean Markdown with toast confirmation.
