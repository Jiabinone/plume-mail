# Ticket: ai-subscription-hub-and-bilingual-digest-studio-01

## Objective

Implement the **AI Subscription Portfolio Auditor & Bilingual Magazine Digest Studio** inside `PlumeReaderKit` and `PlumeReaderUI`, enhancing both `SubscriptionDigestIssueSheetView` and `SubscriptionHubView` per `docs/specs/ai-subscription-hub-and-bilingual-digest-studio.md`.

## Owned Paths (Strict — Do Not Modify Any Other Files)

- Create: `apple/Sources/PlumeReaderKit/SubscriptionDigestAiModels.swift`
- Create: `apple/Sources/PlumeReaderKit/SubscriptionDigestAiL10n.swift`
- Create: `apple/Sources/PlumeReaderKit/SubscriptionDigestAiEngine.swift`
- Create: `apple/Sources/PlumeReaderUI/Views/SubscriptionDigestAiDrawerView.swift`
- Create: `apple/Sources/PlumeReaderUI/Views/SubscriptionPortfolioAiAuditSheetView.swift`
- Modify: `apple/Sources/PlumeReaderUI/Views/SubscriptionDigestIssueSheetView.swift` (slim hook ≤ 25 lines; stay well under 800 lines)
- Create: `apple/Sources/PlumeReaderUI/Views/SubscriptionDigestIssueSheetView+AiEditor.swift`
- Modify: `apple/Sources/PlumeReaderUI/Views/SubscriptionHubView.swift` (slim hook ≤ 25 lines; stay well under 800 lines)
- Create: `apple/Sources/PlumeReaderUI/Views/SubscriptionHubView+AiPortfolio.swift`
- Docs (pre-managed): `docs/specs/ai-subscription-hub-and-bilingual-digest-studio.md`, `docs/tickets/ai-subscription-hub-and-bilingual-digest-studio/01-ai-subscription-hub-and-bilingual-digest-studio.md`

## Implementation Checklist

1. **Models (`PlumeReaderKit/SubscriptionDigestAiModels.swift`)**:
   - Define `Sendable`, `Codable`, `Equatable` models for:
     - `DigestAiEditionMode` (`.bilingualParallel`, `.targetExecutiveOnly`, `.trendSynthesis`)
     - `DigestAiTone` (`.editorialBrief`, `.executiveMemo`, `.casualCurated`)
     - `DigestAiArticleTakeaway`, `DigestAiCrossSourceTrend`, `DigestAiFactGuard`, `DigestAiEditionResult`
     - `SubscriptionPortfolioVerdict` (`.keepActive`, `.moveToDigest`, `.unsubscribeCandidate`), `SubscriptionPortfolioAiItem`, `SubscriptionPortfolioAiAuditResult`
     - `SubscriptionOptOutGoal` (`.unsubscribePolite`, `.switchToWeeklyDigest`, `.updateTopicPrefs`), `SubscriptionOptOutDraftResult`
     - 6-hour TTL `SubscriptionDigestAiCacheEnvelope<T: Codable & Sendable>`

2. **Localization (`PlumeReaderKit/SubscriptionDigestAiL10n.swift`)**:
   - Complete EN and ZH-Hans key-symmetric localization (`public enum SubscriptionDigestAiL10n`) covering editorial desk controls, trend signals, Fact Guard pills, portfolio verdicts, time-saved KPIs, opt-out goals, and toast feedback.

3. **Engine (`PlumeReaderKit/SubscriptionDigestAiEngine.swift`)**:
   - Prompt builders + resilient JSON/markdown parsers for: (a) Bilingual Magazine Edition, (b) Subscription Portfolio Signal-to-Noise Audit, (c) Cross-Language Polite Opt-Out / Frequency-Change Draft with back-translation.
   - Deterministic Fact Guard (numbers, percentages, currencies, dates, URLs), active Glossary prompt rules + `TranslationGlossaryParam`, FNV-1a 64-bit cache keys + 6h TTL encode/decode.
   - Bilingual Magazine Markdown renderer (`renderBilingualMarkdown`) and Team Brief formatter for Compose handoff.
   - High-fidelity deterministic `--demo` generator producing multi-language (EN/JA/DE/ZH) magazine synthesis and subscription portfolio recommendations.

4. **Digest Issue AI Editorial Desk (`PlumeReaderUI`)**:
   - `SubscriptionDigestAiDrawerView.swift`: Atelier collapsible editorial panel inside `SubscriptionDigestIssueSheetView` with language/mode/tone selectors, Glossary & Fact Guard badges, Bilingual Lead Story, Cross-Newsletter Trend & Divergence Radar, Per-Article Bilingual Takeaways (with `Jump to Article`), `Copy Bilingual Markdown`, and `Share Brief in Compose`.
   - `SubscriptionDigestIssueSheetView.swift` + `SubscriptionDigestIssueSheetView+AiEditor.swift`: Add a slim `AI Bilingual Edition` toggle button in the masthead/controls and host the drawer + live AI call (`aiTranslateText`) + SQLite KV cache + task cancellation inside the extension.

5. **Subscription Hub AI Portfolio Auditor (`PlumeReaderUI`)**:
   - `SubscriptionPortfolioAiAuditSheetView.swift`: Atelier sheet (`800x580`) with KPI strip, filterable verdict tabs (`All`, `Keep`, `Digest`, `Unsubscribe`), per-sender signal/noise meter + topic overlap + bilingual rationale, `Select Unsubscribe Candidates` bulk handoff button, and an embedded **Cross-Language Opt-Out / Frequency Note Composer** with live back-translation & `Open in Compose` / `Copy`.
   - `SubscriptionHubView.swift` + `SubscriptionHubView+AiPortfolio.swift`: Add a slim `AI Portfolio Audit` button and `.sheet` wiring that hands selected unsubscribe-candidate addresses into `SubscriptionHubView`'s existing bulk-selection state (`scope.selectedAddresses`, entering manage/select mode cleanly).

## Guardrails & Zero-Compile Fast Dev Mode

- **Zero-Compile Mode (Mandatory)**: Do **NOT** write unit tests and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Focus on clean, Swift 6 concurrency-safe, immediately compilable production code and commit directly.
- Keep every `.swift` file **strictly ≤ 800 lines** (watch `SubscriptionHubView.swift` currently at 746 lines — keep edits in it ≤ 25 lines and place all new views/helpers in `SubscriptionHubView+AiPortfolio.swift`!).
- Zero third-party Swift packages; no fake/placeholder buttons; never hardcode API keys; exact EN/ZH-Hans L10n parity and rich `--demo` data.
