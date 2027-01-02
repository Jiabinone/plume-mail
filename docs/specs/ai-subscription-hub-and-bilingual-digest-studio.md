# AI Subscription Portfolio Auditor & Bilingual Magazine Digest Studio

## 1. Goal & User Value

While `SubscriptionFeedView` previously gained single-article bilingual reading (`newsletter-feed-bilingual-ai-reader`), two major high-value surfaces in `PlumeReaderUI` remain completely untouched by AI and translation:

1. **`SubscriptionDigestIssueSheetView`** (the magazine-style compiled Digest Issue sheet): currently stitches raw newsletter snippets in their original mixed languages with no cross-issue executive synthesis, no bilingual edition mode, and no cross-source trend comparison.
2. **`SubscriptionHubView`** (the subscription management hub): currently lets users manually eyeball sender counts and bulk-unsubscribe, with no AI signal-to-noise audit, no topic-overlap detection, and no polite cross-language downgrade/unsubscribe draft generator for human-curated mailing lists.

This feature brings a unified **AI Subscription Portfolio Auditor & Bilingual Magazine Digest Studio** to both views without touching `SubscriptionFeedView` or any in-flight files.

## 2. Architecture & Module Boundaries

- **Pure-Swift Domain Kit (`PlumeReaderKit`, depends only on `PlumeModels` + `Foundation` + `NaturalLanguage`)**:
  - `SubscriptionDigestAiModels.swift`:
    - `DigestAiEditionMode`: `.bilingualParallel`, `.targetExecutiveOnly`, `.trendSynthesis`
    - `DigestAiTone`: `.editorialBrief`, `.executiveMemo`, `.casualCurated`
    - `DigestAiArticleTakeaway`: articleId, sourceTitle, translatedTitle, sourceLanguage, executiveTakeawayBilingual, keyMetrics, signalScore
    - `DigestAiCrossSourceTrend`: id, themeTitleBilingual, consensusOrTensionBilingual, citedArticleIds, signalKind (`.consensus`, `.divergence`, `.emerging`)
    - `DigestAiFactGuard`: checkedCount, preservedCount, missingTokens, isClean
    - `DigestAiEditionResult`: issueWindow, targetLanguage, editionMode, tone, leadHeadlineSource, leadHeadlineTranslated, executiveLeadBilingual, trends, articleTakeaways, factGuard, appliedGlossaryCount, usedLiveAi, generatedAt
    - `SubscriptionPortfolioVerdict`: `.keepActive`, `.moveToDigest`, `.unsubscribeCandidate`
    - `SubscriptionPortfolioAiItem`: senderAddr, senderName, detectedLanguage, signalScore (0...100), noiseScore (0...100), verdict, topicCluster, rationaleBilingual, overlapPeerName
    - `SubscriptionPortfolioAiAuditResult`: items, totalSenders, keepCount, digestCount, unsubscribeCount, estimatedWeeklyMinutesSaved, executiveNoteBilingual, usedLiveAi, generatedAt
    - `SubscriptionOptOutDraftResult`: senderAddr, targetLanguage, goal (`.unsubscribePolite`, `.switchToWeeklyDigest`, `.updateTopicPrefs`), subject, body, backTranslation, usedLiveAi
    - 6-hour TTL `SubscriptionDigestAiCacheEnvelope<T: Codable & Sendable>`
  - `SubscriptionDigestAiL10n.swift`: Complete symmetric EN + ZH-Hans localization tables (`subs_ai.*` keys).
  - `SubscriptionDigestAiEngine.swift`:
    - Prompt builders for: (a) Bilingual Magazine Edition Compilation (lead story + cross-source trends + per-article bilingual takeaways), (b) Subscription Portfolio Signal-to-Noise Audit, (c) Cross-Language Polite Opt-Out / Frequency-Change Note with back-translation.
    - Resilient JSON/Markdown parser with graceful partial-field recovery.
    - Deterministic Fact Guard verifying numbers, percentages, currencies, dates, and URLs across original digest articles vs. compiled bilingual edition.
    - Active Glossary injection (`TranslationGlossaryEntry` + `TranslationGlossaryParam`) so technical/brand terms stay locked across multi-newsletter translation.
    - Bilingual Magazine Markdown exporter (`renderBilingualMarkdown(issue:edition:localeCode:)`) & Team Reading Brief Compose formatter.
    - FNV-1a 64-bit cache key builder (`subs_digest_ai_v1:*`, `subs_portfolio_ai_v1:*`, `subs_optout_ai_v1:*`) + 6h TTL serialization.
    - Rich realistic `--demo` bilingual outputs covering international tech/AI/finance newsletters (EN, JA, DE, ZH) so `--demo` immediately showcases multi-language magazine synthesis and portfolio pruning.
- **UI Kit (`PlumeReaderUI`, depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`)**:
  - `SubscriptionDigestAiDrawerView.swift`:
    - Collapsible/expanded Atelier **AI Bilingual Editorial Desk** embedded cleanly inside `SubscriptionDigestIssueSheetView`.
    - Controls: Target language selector (`EN / ZH / JA / DE / FR / ES / KO`), Edition Mode (`Bilingual Parallel`, `Target Executive`, `Trend Radar`), Tone (`Editorial`, `Executive`, `Curated`), Glossary badge, Fact Guard pill, Generate / Refresh / Cancel buttons.
    - Displays: Bilingual Lead Story card, Cross-Newsletter Trend & Divergence Radar pills, Per-Article Bilingual Takeaway list (with `Jump to Article` callback), and quick actions (`Copy Bilingual Magazine Markdown`, `Share Brief in Compose`).
  - `SubscriptionDigestIssueSheetView.swift` + `SubscriptionDigestIssueSheetView+AiEditor.swift`:
    - Adds a compact `AI Bilingual Edition` trigger pill in the Digest Issue masthead/controls bar and mounts `SubscriptionDigestAiDrawerView` cleanly via the extension without inflating `SubscriptionDigestIssueSheetView.swift` (keeps it well below 800 lines).
    - Uses `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` + SQLite KV cache (`getTranslationCache`/`setTranslationCache`) + `openWindow(id: "compose")` for sharing the bilingual brief.
  - `SubscriptionPortfolioAiAuditSheetView.swift`:
    - Dedicated Atelier sheet (`800x580`) opened from `SubscriptionHubView` presenting the **AI Subscription Portfolio Signal-to-Noise Auditor**:
      - Top KPI strip: `Keep Active`, `Roll to Weekly Digest`, `Unsubscribe Candidates`, `Est. Weekly Time Saved`.
      - Filterable sender audit cards with signal/noise meter, detected language badge, topic cluster & overlap alert, and bilingual rationale.
      - Batch action button: `Select Unsubscribe Candidates in Hub` (hands selected addresses back to `SubscriptionHubView` bulk selection so existing safe bulk-unsubscribe/archive flow executes!).
      - Right-side / expandable **Cross-Language Opt-Out & Frequency Note Composer**: For any sender, drafts a polite unsubscribe or "switch to weekly digest" message in the sender's language with side-by-side back-translation and one-click `Open in Compose` / `Copy`.
  - `SubscriptionHubView.swift` + `SubscriptionHubView+AiPortfolio.swift`:
    - Adds a compact `AI Portfolio Audit` trigger button in `SubscriptionHubView`'s header/toolbar area (≤ 25 lines touched in `SubscriptionHubView.swift`), wiring the `.sheet` to `SubscriptionPortfolioAiAuditSheetView` and callback to apply candidate bulk selection.

## 3. Live AI & Caching Contract

- Live mode (`!isDemoActive && store.aiConfig.enabled`) invokes `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` routed through Rust `plume-ai` Responses API `/responses`, preserving active glossary entries and caching serialized JSON envelopes via `getTranslationCache`/`setTranslationCache` (6h TTL, FNV-1a hashed with `glossaryFingerprint`).
- Supports in-flight cancellation (`Task` cancel on dismiss, language change, or Cancel button).
- `--demo` or unconfigured AI provides instant, rich, realistic multilingual demo audits and magazine editions with a clear Demo badge.

## 4. Visual & File-Size Guardrails

- Pure Atelier styling using `plumePalette`, `PlumeTypography`, `PlumeMetrics`, and `PlumeMotion.adaptive`.
- Every `.swift` file stays strictly **≤ 800 lines** (`SubscriptionDigestIssueSheetView.swift` ~715 lines, `SubscriptionHubView.swift` ~770 lines, all new files ≤ 650 lines).
