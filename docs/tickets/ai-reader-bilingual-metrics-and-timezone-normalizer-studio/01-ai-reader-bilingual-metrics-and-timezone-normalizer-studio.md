# Ticket: Reader AI Bilingual Metrics, Currency, Date & Timezone Normalizer Studio

- **ID**: `ai-reader-bilingual-metrics-and-timezone-normalizer-studio-01`
- **Spec**: `docs/specs/ai-reader-bilingual-metrics-and-timezone-normalizer-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeReaderKit/BilingualMetricsNormalizerModels.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualMetricsNormalizerL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/BilingualMetricsNormalizerEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualMetricsNormalizerButtonView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualMetricsNormalizerCardsView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/BilingualMetricsNormalizerStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift` (modify)

## Fast-Dev Mode Rules (Mandatory)
- **严禁编写任何单元测试文件，严禁运行 `cargo test`、`swift test`、`cargo check`、`swift build` 或 `scripts/check-file-lines.sh`**（编译、行数检查与实景 AI/UI 验收由验收轮统一集中执行）。
- 严格自检：每个新增与修改的 `.swift` 文件务必保持 **≤ 800 行**（建议单文件控制在 350–650 行），严禁引入第三方依赖，严禁在 `PlumeModels` / `PlumeAppCore` 添加 `@_exported import`，严格使用 Swift 6 `package` 访问控制与 `Sendable` 类型，保证 EN / `zh-Hans` 双语键 100% 对称。

## Implementation Plan

### 1. `PlumeReaderKit` — Models, Localization & Engine
1. **`BilingualMetricsNormalizerModels.swift`**:
   - Define `package enum MetricNormalizerCategory: String, CaseIterable, Identifiable, Codable, Sendable` (`all`, `dateTimezone`, `moneyFiscal`, `unitQuantity`, `translationDrift`).
   - Define `package enum MetricDriftSeverity: String, Codable, Sendable` (`verified`, `warning`, `critical`).
   - Define `package struct NormalizedMetricItem: Identifiable, Equatable, Codable, Sendable` containing `id`, `category`, `originalExcerpt`, `normalizedValue`, `secondaryDisplay` (e.g., ISO-8601 / metric equivalent / sender-locale explanation), `bilingualExplanation`, `disambiguationNote`, `severity`, `isAmbiguous`, `sourceOrigin` (`local` vs `ai`).
   - Define `package struct TranslationDriftFinding: Identifiable, Equatable, Codable, Sendable` containing `id`, `originalToken`, `translatedToken`, `issueSummary`, `suggestedFix`, `severity`.
   - Define `package struct BilingualConfirmationDraft: Equatable, Codable, Sendable` containing `targetLanguageCode`, `targetLanguageText`, `nativeLanguageText`, `combinedBilingualText`.
   - Define `package struct BilingualMetricsNormalizerReport: Equatable, Codable, Sendable` containing `summaryBanner`, `senderLocaleInference`, `localTimezoneIdentifier`, `items`, `driftFindings`, `confirmationDraft`, `isAiEnriched`, `generatedAt`.
2. **`BilingualMetricsNormalizerL10n.swift`**:
   - Provide `package enum BilingualMetricsNormalizerL10n` with complete `en` and `zh-Hans` string tables covering toolbar tooltips, KPI labels, category tabs, severity pills, empty states, AI analysis status/error states, confirmation snippet actions, and demo notice. Double-check identical key sets in both dictionaries.
3. **`BilingualMetricsNormalizerEngine.swift`**:
   - Implement `package enum BilingualMetricsNormalizerEngine`:
     - `extractPlainSourceText(from detail: MessageDetail) -> String` (uses `detail.textBody` or falls back to `EmailTranslationHelper.extractParagraphs(...)`).
     - `localPreScan(detail: MessageDetail, activeTranslation: EmailTranslationResult?, localeCode: String, localTimeZone: TimeZone = .current) -> BilingualMetricsNormalizerReport`:
       - Regex-extracts ambiguous dates (`\b\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}\b`), fiscal periods (`\bQ[1-4]\s*FY\d{2,4}\b`, `Net\s+\d+`), time+timezone (`\b\d{1,2}(?::\d{2})?\s*(?:AM|PM|am|pm)?\s*(?:UTC|GMT|CET|CEST|EST|EDT|PST|PDT|CST|JST|KST|BST|SGT|IST)\b`), currencies (`(?:USD|EUR|GBP|JPY|CNY|RMB|CHF|AUD|CAD|SGD|HKD)\s?[\d,]+(?:\.\d+)?[kKmMbB]?`, `[$€£¥]\s?[\d,]+(?:\.\d+)?[kKmMbB]?`), and imperial/metric units (`lbs`, `oz`, `°F`, `°C`, `in`, `ft`, `miles`, `kg`, `km`).
       - Converts recognized timezones to `localTimeZone` (showing UTC offset & day-shift note) and converts imperial units to metric (and vice versa).
       - Compares numeric/currency tokens between original text and `activeTranslation` paragraphs (when matching `detail.summary.id`) to generate `TranslationDriftFinding` alerts if numbers or currency symbols are missing or altered.
     - `buildAiPrompt(detail: MessageDetail, activeTranslation: EmailTranslationResult?, localReport: BilingualMetricsNormalizerReport, outputLocaleCode: String) -> (system: String, prompt: String)`:
       - Instructs the model to return strict JSON matching `items`, `driftFindings`, `senderLocaleInference`, `summaryBanner`, and `confirmationDraft` (`targetLanguageText`, `nativeLanguageText`).
     - `parseAiResponse(_ rawText: String, fallback: BilingualMetricsNormalizerReport, localeCode: String) -> BilingualMetricsNormalizerReport?`:
       - Strips ```json fences, extracts outermost `{...}`, decodes defensively, merges with local timezone metadata, and sets `isAiEnriched = true`.
     - `buildDemoReport(detail: MessageDetail, localeCode: String, localTimeZone: TimeZone = .current) -> BilingualMetricsNormalizerReport`:
       - Returns a rich realistic cross-border demo report (e.g., ambiguous `04/03/2026` disambiguated by sender locale, `3:00 PM CET` converted to user's local timezone, `JPY 4,850,000` / `18.5 lbs` / `38°F` normalized, 1 critical numeric translation drift alert, and a ready-to-send bilingual confirmation snippet).

### 2. `PlumeReaderUI` — Trigger Button, Cards & Studio Sheet
1. **`BilingualMetricsNormalizerButtonView.swift`**:
   - Compact `PlumeIconButton` (`systemImage: "number.circle"` or `"calendar.badge.clock"`) sized `22` / `iconSize: 11.5` to match `TranslationSegmentRefinerButtonView` in `inlineTranslationCapsule`.
   - Computes a lightweight alert indicator (dot when local pre-scan finds ambiguity or drift).
   - Opens `BilingualMetricsNormalizerStudioSheetView` via `.sheet(isPresented: $showStudio)` with `.plumeThemeScope()`.
2. **`BilingualMetricsNormalizerCardsView.swift`**:
   - Clean Atelier-styled cards (`PlumeGlassCard`, `PlumeTypography`, `PlumeMetrics`, `palette`) for:
     - `MetricNormalizedItemCardView`: category pill, `Original` → `Normalized` arrow presentation, secondary ISO/conversion badge, bilingual disambiguation rationale, copy button.
     - `TranslationDriftCardView`: warning/critical accent bar, `Original Token` vs `Translated Token`, issue explanation, and suggested fix with copy button.
     - `BilingualConfirmationCardView`: dual-pane or stacked preview of sender-language & user-language confirmation snippet, with `Copy Bilingual`, `Copy Target`, and `Reply with Confirmation` buttons.
3. **`BilingualMetricsNormalizerStudioSheetView.swift`**:
   - Modal sheet (`minWidth: 700, minHeight: 540`) with:
     - Top header: title, sender locale inference badge, local timezone badge, and `Run Deep AI Audit` / `Re-analyze` button (`ProgressView` when loading, proper task cancellation on dismiss).
     - KPI strip: Total Normalized Facts, Ambiguity Alerts, Drift Findings, Mode badge (`Local Scan` / `AI Enriched` / `Demo Preview`).
     - Category filter capsule bar (`All`, `Dates & Timezones`, `Money & Fiscal`, `Units & Quantities`, `Translation Drift`).
     - Scrollable list of filtered cards + drift findings + bottom `BilingualConfirmationCardView`.
     - Real AI invocation: calls `TranslationGlossaryStore.shared.configureForDemoIfNeeded(...)`, then `store.client.aiCompleteText(system: ..., prompt: ..., scenario: "analysis", outputLanguage: store.effectiveLocaleCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)`. On `--demo` or when AI is disabled, gracefully serves `buildDemoReport(...)` with a subtle demo banner (still allows live AI when `store.settings.ai.enabled` and not demo-only).

### 3. `PlumeApp` — Minimal Integration in `MessageDetailView+Translation.swift`
- In `inlineTranslationCapsule(_ detail: MessageDetail)` (right next to `TranslationSegmentRefinerButtonView(store: store, detail: detail)`), mount:
  ```swift
  BilingualMetricsNormalizerButtonView(
      store: store,
      detail: detail,
      onOpenReplyWithSnippet: { snippet in
          store.prepareReply(detail: detail, replyAll: false)
          let trimmed = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
          if !trimmed.isEmpty {
              let existing = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
              store.composeState.body = existing.isEmpty ? trimmed : "\(trimmed)\n\n\(existing)"
          }
          openWindow(id: "compose")
      }
  )
  ```
- Verify `MessageDetailView+Translation.swift` remains well below 800 lines (currently 489 lines → ~505 lines).

## Acceptance Criteria (Code-Review Ready; Defer Compile/Test to QA Round)
- All 6 new Swift files exist in `PlumeReaderKit` / `PlumeReaderUI`, use explicit module imports and Swift 6 `package` visibility, and stay ≤ 800 lines.
- `MessageDetailView+Translation.swift` mounts the trigger button cleanly inside `inlineTranslationCapsule` without modifying `MessageDetailView+Toolbar.swift` or any other occupied path.
- EN and `zh-Hans` keys in `BilingualMetricsNormalizerL10n` are 100% symmetric with zero raw hardcoded user-facing strings.
- Real AI path calls `store.client.aiCompleteText(...)` with glossary params and robust JSON parsing; `--demo` mode displays rich multi-currency/timezone/drift demo data immediately with zero dead buttons.
