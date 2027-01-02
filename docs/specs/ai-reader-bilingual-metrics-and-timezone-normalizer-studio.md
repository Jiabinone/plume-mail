# Reader AI Bilingual Metrics, Currency, Date & Timezone Normalizer Studio

## Background & Problem
Cross-border business emails frequently mix ambiguous regional dates (`04/03/2026` — US March 4 vs EU/UK April 3, `"next Thursday"`, `Q3 FY26`), foreign timezones (`3:00 PM CET`, `10:00 JST`, `9am PT`), multi-currency amounts (`JPY 4,850,000`, `€29,400`, `£12.5k`, `1.5 万`), and imperial/metric measurements (`18.5 lbs`, `38°F`, `24×16 in`). Standard translation leaves regional conventions ambiguous, forces manual timezone/unit conversion, and can silently introduce **numeric, currency, or date drift** (`million` ↔ `万`, dropped `Net 30`, swapped month/day).

## Goals
1. **Zero-Latency Local Deterministic Pre-Scanner & Fidelity Diff (`PlumeReaderKit`)**:
   - Extract structured metric items across 4 categories: `dateTimezone`, `moneyFiscal`, `unitQuantity`, and `translationDrift`.
   - Detect ambiguous numeric dates (`DD/MM` vs `MM/DD`), explicit timezone abbreviations (`CET`, `CEST`, `JST`, `PST`, `PDT`, `EST`, `EDT`, `BST`, `GMT`, `UTC`, `CST`, `SGT`, `KST`), multi-currency expressions, and imperial/metric units with deterministic local conversion (e.g., `°F` ↔ `°C`, `lbs` ↔ `kg`, `in`/`ft`/`mi` ↔ `cm`/`m`/`km`, local `TimeZone.current` conversion).
   - When an active `EmailTranslationResult` exists for the message (`store.activeTranslation?.messageId == detail.summary.id`), cross-check numbers, currencies, and dates between original and translated text to surface deterministic **Translation Drift Alerts** (`critical` / `warning` / `verified`).
2. **Real AI Contextual Disambiguation & Bilingual Normalization (`PlumeClient.aiCompleteText`)**:
   - Call `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)` with `scenario: "analysis"`, `responseFormat: "json"`, and `TranslationGlossaryStore.shared.rpcGlossaryParams` (hitting the configured Responses API `/responses` endpoint).
   - Use sender email domain, detected language, and surrounding email context to disambiguate ambiguous date formats, explain fiscal/payment terms (`Net 30`, `Q3 FY26`, `EOD`) in bilingual prose, audit subtle translation fidelity drift, and produce a **Bilingual Confirmation Snippet** (sender's language + user's language) confirming exact normalized numbers, dates, and local/remote times.
3. **Seamless Native macOS Atelier UI (`PlumeReaderUI` + `MessageDetailView+Translation.swift`)**:
   - Mount `BilingualMetricsNormalizerButtonView(store:detail:onOpenReplyWithSnippet:)` directly inside `inlineTranslationCapsule` in `MessageDetailView+Translation.swift` (next to `TranslationCompareTriggerButton` and `TranslationSegmentRefinerButtonView`).
   - Present `BilingualMetricsNormalizerStudioSheetView` with:
     - Header & KPI summary bar (Extracted Facts count, Ambiguity Alerts count, Translation Drift Status, Local Timezone badge).
     - Category filter pills (`All`, `Dates & Timezones`, `Money & Fiscal`, `Units & Quantities`, `Translation Drift`).
     - Interactive normalization cards (`BilingualMetricsNormalizerCardsView`) displaying `Original Excerpt` → `Normalized Local Value`, regional disambiguation rationale (bilingual), confidence/risk badge, and one-click copy per item.
     - Bottom **Bilingual Confirmation Reply Composer** card with `Copy Bilingual`, `Copy Target Language`, and `Open Reply in Compose` (calls `store.prepareReply(detail:replyAll:false)` and appends/prepends the confirmation snippet cleanly, then opens Compose).
   - Full `--demo` deterministic rich sample mode when `store.isDemoMode || store.launchDemoMode` or AI is unconfigured, with explicit button to trigger real AI analysis whenever AI is enabled.

## Architecture & Module Boundaries
- **`PlumeReaderKit`** (depends only on `PlumeModels`):
  - `BilingualMetricsNormalizerModels.swift`: `Sendable`, `Equatable`, `Codable`, `Identifiable` domain types (`MetricNormalizerCategory`, `MetricDriftSeverity`, `NormalizedMetricItem`, `TranslationDriftFinding`, `BilingualConfirmationDraft`, `BilingualMetricsNormalizerReport`, `MetricsNormalizerScanSummary`).
  - `BilingualMetricsNormalizerL10n.swift`: Complete EN & `zh-Hans` localization dictionary with 100% key parity (`string(_:localeCode:)` + `format(_:localeCode:_:)`).
  - `BilingualMetricsNormalizerEngine.swift`: Pure deterministic local regex/parser extractor, timezone/unit normalizer, original-vs-translation numeric/date drift auditor, AI prompt builder (`buildAiPrompt(...)`), resilient JSON parser (handles markdown code fences and partial JSON), and rich bilingual demo report builder (`buildDemoReport(...)`).
- **`PlumeReaderUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`):
  - `BilingualMetricsNormalizerButtonView.swift`: Compact `PlumeIconButton` trigger in `inlineTranslationCapsule` showing subtle amber badge dot when local pre-scan detects ambiguity or drift, presenting the studio sheet with `.plumeThemeScope()`.
  - `BilingualMetricsNormalizerCardsView.swift`: Reusable card components for normalized metrics, translation drift diffs, and the bilingual confirmation reply card.
  - `BilingualMetricsNormalizerStudioSheetView.swift`: Full sheet controller managing local pre-scan, live `aiCompleteText` async task cancellation, category filtering, copy-to-clipboard with `store.copyWithToast`, and reply-in-compose handoff.
- **`PlumeApp`**:
  - `MessageDetailView+Translation.swift`: Minimal (~8-line) integration inside `inlineTranslationCapsule` passing `store`, `detail`, and `onOpenReplyWithSnippet` closure (which invokes `store.prepareReply(detail: detail, replyAll: false)`, injects the snippet into `store.composeState.body`, and calls `openWindow(id: "compose")`).

## Non-Goals & Constraints
- Zero third-party Swift packages; Swift 6 strict concurrency (`Sendable`, `@MainActor`, `package` access).
- Every Swift file strictly ≤ 800 lines.
- No live FX API calls — currency references are clearly labeled as contextual notes/AI estimates, never binding exchange quotes.
