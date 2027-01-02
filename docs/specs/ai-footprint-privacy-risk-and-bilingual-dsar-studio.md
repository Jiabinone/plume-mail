# AI Service Footprint Privacy Risk Auditor & Bilingual DSAR Studio

## 1. Problem & Opportunity
Plume Mail's `ServiceFootprintAtlasSheetView` discovers third-party accounts registered across the user's email aliases (`ServiceFootprintEngine`), showing category pills, plus-alias reuse, password-reset/security signals, and manual `keep` / `migrate` / `close` status toggles. However, users staring at dozens of global accounts across US, EU, Japanese, and Chinese platforms still struggle to take action:
1. **No AI Risk Prioritization**: Users don't know which dormant accounts pose the highest identity-theft or data-broker exposure (e.g., primary-email concentration on finance/AI/cloud services with password-reset activity vs harmless newsletters).
2. **Cross-Language Legal Friction**: Actually closing an old account or requesting GDPR Art. 17 erasure / GDPR Art. 15 data export / CCPA deletion / PIPL deletion / APPI disclosure from an overseas vendor requires writing a legally precise, properly addressed formal email in the vendor's language — and verifying every legal clause before sending.

## 2. Product Goals
1. **AI Privacy Exposure & Attack-Surface Auditor**: Add a collapsible Atelier AI Risk Auditor card (`ServiceFootprintAiRiskCardView`) inside `ServiceFootprintAtlasSheetView` powered by Responses API (`store.client.aiDraftReply`) + SQLite caching (`footprint_ai:<fingerprint>:<lang>`). Given up to 24 discovered `ServiceAccountRecord` items and alias concentration stats, AI returns:
   - **Bilingual Executive Exposure Brief**: Plain-language summary of account sprawl, primary-address concentration risk, and top cleanup priorities in the user's UI language.
   - **Per-Service Risk Assessment**: Risk level (`critical`, `high`, `moderate`, `low`), concise localized rationale, inferred legal jurisdiction (`gdpr`, `ccpa`, `pipl`, `appi`, `general`), and recommended action (`close`, `migrate`, `keep`).
   - **Safe Batch-Mark Recommendations**: Explicit user-confirmed one-click button (e.g. "Mark 3 High-Risk Dormant Services as Close") that updates `ServiceFootprintStore` status overrides safely without sending any external emails automatically.
2. **AI Cross-Language DSAR / Account-Deletion Legal Letter Studio (`ServiceFootprintAiDsarSheetView`)**: Each service card gains a compact ✨ "AI DSAR" button opening a 780×580 bilingual legal request studio featuring:
   - **4 Statutory Request Types**: `erasureDeletion` (Account Deletion & Data Erasure), `dataPortability` (Data Access & Export), `marketingOptOut` (Marketing & Data-Broker Opt-Out), `aliasMigration` (Email Migration & Security Update).
   - **5 Legal Frameworks**: `auto`, `gdpr` (EU/UK GDPR Art. 15/17/20), `ccpa` (California CCPA/CPRA), `pipl` (China PIPL), `appi` (Japan APPI).
   - **Cross-Language Drafting + Suggested Recipient**: Auto-suggests recipient address (`privacy@<domain>` / `dpo@<domain>` / `support@<domain>`) and vendor language (`en`, `zh-Hans`, `ja`, `de`, `fr`, `es`, `ko`) with manual override.
   - **Back-Translation Verification & Identity Fact Guard**: Side-by-side back-translation into the user's UI language (`store.client.aiTranslateText`) plus deterministic **Identity Fact Guard** verifying that the exact registered email/alias and service domain appear verbatim in the drafted letter (preventing hallucinated email addresses or domains).
   - **One-Click Execution**: Copy Formal Letter OR **Open in Compose** directly via `@Environment(\.openWindow)` (`store.prepareNewCompose()` prefilled with `to`, `subject`, `body` + `openWindow(id: "compose")`).
3. **Rich `--demo` Offline Fixtures & Heuristic Fallback**: Realistic bilingual risk audits and statutory GDPR/CCPA/PIPL/APPI letters in both EN and `zh-Hans` when AI is disabled in `--demo`, and clean local exposure scoring + Settings CTA when AI is disabled outside demo.

## 3. Architecture & File Layout
Strictly scoped to `PlumePrivacyKit` and `PlumePrivacyUI` with zero overlap against any other ticket:

- `apple/Sources/PlumePrivacyKit/ServiceFootprintAiModels.swift`
  - `FootprintAiRiskLevel` (`critical`, `high`, `moderate`, `low`), `FootprintJurisdiction` (`auto`, `gdpr`, `ccpa`, `pipl`, `appi`, `general`), `FootprintDsarRequestKind` (`erasureDeletion`, `dataPortability`, `marketingOptOut`, `aliasMigration`).
  - `ServiceFootprintAiServiceAssessment` (`serviceDomain`, `riskLevel`, `recommendedStatus: ServiceMigrationStatus`, `jurisdiction`, `rationale`, `suggestedRecipientEmail`).
  - `ServiceFootprintAiAuditReport` (`targetLanguage`, `executiveBrief`, `overallScore`, `assessmentsByDomain`, `fromCache`, `isDemo`, `isHeuristicFallback`, `generatedAtTs`).
  - `ServiceFootprintAiDsarDraft` (`serviceDomain`, `registeredAlias`, `recipientEmail`, `requestKind`, `jurisdiction`, `targetLanguage`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `verifiedFacts: [String]`, `missingFacts: [String]`, `isDemo`).
- `apple/Sources/PlumePrivacyKit/ServiceFootprintAiL10n.swift`
  - Complete EN / `zh-Hans` localization dictionary (`footprint_ai.*`) with exact 1:1 key parity.
- `apple/Sources/PlumePrivacyKit/ServiceFootprintAiEngine.swift`
  - Deterministic FNV-1a cache key builder (`footprint_ai:<hash>:<lang>`) + JSON cache codec.
  - Service portfolio digest builder (up to 24 services + alias concentration metadata), Responses API risk audit prompt builder & tolerant JSON parser.
  - DSAR formal legal letter prompt builder (tailored by jurisdiction statutory citations + request kind + target language + registered alias), tolerant parser, recipient guesser (`privacy@<domain>` / `dpo@<domain>`), deterministic `verifyIdentityFacts(draft:registeredAlias:serviceDomain:)`, Markdown privacy audit exporter, and rich EN/ZH `--demo` & local heuristic fallback generators.
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAtlasSheetView.swift`
  - Minimal surgical wiring (keep ≤ 775 lines; extract helper export/format methods into `+AiDsar.swift` if needed to preserve comfortable headroom): add `@Environment(\.openSettings)` & `@Environment(\.openWindow)`, AI audit `@State` properties, header ✨ "AI Risk Audit" toggle button, collapsible `aiRiskAuditCardSlot` in content area, inline AI risk pill + ✨ "AI DSAR" button on `serviceRowCard`, and `.sheet(item: $activeDsarRecord)`.
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAtlasSheetView+AiDsar.swift`
  - SQLite cache load/save (`translation.cache_get`/`cache_set`), `runAiPrivacyAudit(forceRefresh:)` calling `store.client.aiDraftReply` (anchor = first valid `latestMessageId` in `store.messages` or `store.messages.first?.id`), confirmed batch status application (`updateStatus` for recommended `close`/`migrate` domains), and Compose launch helper.
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAiRiskCardView.swift`
  - Collapsible Atelier card showing exposure score badge, bilingual executive brief, risk filter pills (`All`, `Critical/High`), safe one-click batch-mark CTA with confirmation, Copy Audit Markdown, Refresh, and AI Settings CTA when AI is disabled outside demo.
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintAiDsarSheetView.swift`
  - 780×580 studio sheet with DSAR request-type segmented pills, jurisdiction framework picker, target language picker, editable recipient email (`privacy@<domain>`), registered alias selector (if multiple aliases used on that domain), live side-by-side Formal Letter + Back-Translation Verification panes, Identity Fact Guard pill, Copy Letter, and "Open in Compose".

## 4. Real AI & Demo Contract
- **Real AI (`store.settings.ai.enabled == true`)**: Calls `store.client.aiDraftReply` (Responses API `/responses`) and `store.client.aiTranslateText` for back-translation verification. Respects `TranslationGlossaryStore.shared.enabledEntries`.
- **Demo Mode**: Provides rich realistic EN/ZH risk assessments and statutory GDPR/CCPA/PIPL/APPI letters offline when AI is disabled; when AI is enabled in `--demo`, invokes real AI first and gracefully falls back on error.
