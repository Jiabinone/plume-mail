# AI Multilingual Signature Harvester, Cultural Title Normalizer & Bilingual CRM Outreach Studio

## 1. Problem & User Value

`SignatureHarvesterSheetView` currently relies solely on deterministic regex extraction (`SignatureHarvesterEngine`) to parse email signatures into `HarvestedContactCard` items. In real cross-border correspondence (Japanese, Chinese, Korean, German, French, Spanish, and bilingual English signatures), regex struggles with:

- Mixed-script names and dual titles (e.g., `株式会社〇〇 営業本部 部長 / VP of Enterprise Sales`, `Rechtsanwältin · Partner, IP & Commercial`),
- Departmental hierarchies, office city/country cues, IANA timezone inference, and non-US messaging handles (WeChat, LINE, WhatsApp, LinkedIn, phone extensions),
- Distinguishing genuine role promotions or company moves from existing `ContactAutocompleteStore` records,
- Writing a culturally appropriate native-language "Nice to meet you / Contact saved / Follow-up" note with accurate honorifics (Japanese keigo, German *Sie*, Chinese business formality) and back-translation verification.

This feature adds a native, zero-dependency **AI Multilingual Signature Harvester & Bilingual CRM Studio** directly inside `SignatureHarvesterSheetView` without disturbing existing regex harvesting, bulk merge, or vCard/CSV export flows.

## 2. Core Capabilities

### 2.1 Pure-Swift Domain Engine (`PlumeProductivityKit`)
- **`SignatureHarvesterAiModels.swift`**:
  - `SignatureAiSeniorityTier` (`executive`, `director`, `manager`, `specialist`, `unknown`)
  - `SignatureAiFormalityLevel` (`formal`, `business`, `casual`)
  - `SignatureAiDeltaKind` (`newTitle`, `roleChanged`, `companyChanged`, `newPhone`, `newHandle`, `timezoneDiscovered`)
  - `SignatureAiFieldDelta`: structured diff comparing existing `HarvestedContactCard` / `ContactAutocompleteStore` record vs AI-enriched bilingual fields (`fieldLabel`, `previousValue`, `proposedValue`, `kind`)
  - `SignatureAiEnrichedProfile`: native display name, romanized/English display name, original job title, localized ZH/EN job title, seniority tier, organization + translated department, direct phones, messaging handles (`wechatId`, `otherHandles`), office location & inferred IANA timezone, detected source language (`TranslationTargetLanguage`), recommended formality & greeting honorific, bilingual role/context summary, `deltas: [SignatureAiFieldDelta]`, `factGuard: SignatureAiFactGuardReport`, `reasoningSummary`, `isDemoFallback`
  - `SignatureAiPortfolioAudit`: batch portfolio snapshot across harvested cards (multilingual count, missing-title/enrichable count, seniority distribution, top priority candidates, bilingual summary)
  - `SignatureAiIntroDraft`: `targetLanguage`, `formality`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `culturalNotes: [String]`, `factGuard: SignatureAiFactGuardReport`, `isDemoFallback`
  - `SignatureAiFactGuardReport`: deterministic token-preservation audit verifying email address, phone digits, URLs/domains, and company/title tokens are never hallucinated or corrupted.
- **`SignatureHarvesterAiL10n.swift`**:
  - Complete EN and `zh-Hans` string tables with strict 1:1 key parity (`string(_:localeCode:)` and `format(_:localeCode:_:)`) under `sig_ai.*` prefix.
- **`SignatureHarvesterAiEngine.swift`**:
  - Local portfolio profiling (`auditPortfolio(cards:bodiesByMessageId:localeCode:)`), language/script detection via `NaturalLanguage`, and CRM delta computation against existing card fields.
  - Strict JSON-output prompt builders (`buildEnrichmentPrompt(...)`, `buildIntroPrompt(...)`) supporting `TranslationGlossaryStore` term locking so brand/company/product names are never mistranslated.
  - Resilient JSON parser handling fenced code blocks, leading prose, or partial objects with graceful fallback.
  - Deterministic Fact Guard verifier (`verifyFactGuard(sourceText:email:proposedPhones:proposedText:)`).
  - FNV-1a 64-bit 6-hour SQLite KV cache key/codec (`sig_ai_enrich_v1_<hash>`, `sig_ai_intro_v1_<hash>`).
  - Markdown bilingual CRM card exporter (`exportBilingualMarkdown(card:profile:localeCode:)`).
  - High-fidelity deterministic `--demo` showcase profiles and bilingual intro drafts for multilingual demo signatures (Japanese VP, German Legal Counsel, Chinese Partner, US Engineering Lead).

### 2.2 Native SwiftUI Studio (`PlumeProductivityUI`)
- **`SignatureHarvesterAiDrawerView.swift`**:
  - Compact collapsible inline AI intelligence drawer mounted inside `SignatureHarvesterSheetView` between `kpiStrip` and `controlsBar`.
  - Shows portfolio KPI pills (multilingual cards detected, role/title enrichment opportunities, seniority mix), 1-click **"AI Deep Parse Top Contacts"** / **"Open Bilingual CRM Studio"** trigger, and quick jump to the highlighted contact.
- **`SignatureHarvesterAiStudioSheetView.swift`** (`860×620` modal sheet):
  - Left rail: searchable list of harvested cards with detected script/language pill and AI-enriched checkmark badge.
  - Right workspace with 3 segmented tabs:
    1. **AI Bilingual Parser & Cultural Title Normalizer**: Displays raw signature snippet alongside AI-parsed bilingual card (native + romanized name, original + translated ZH/EN title, seniority & formality badges, office city + live local clock for inferred IANA timezone, messaging handles, glossary-locked tags, and collapsible AI reasoning summary). Calls `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` with SQLite 6h cache (`getTranslationCache` / `setTranslationCache`), plus optional live AI refresh.
    2. **CRM Delta Diff & 1-Click Enrich**: Visual before/after diff table comparing regex-harvested values against AI-enriched fields + Fact Guard pill (`Verified` / `Review Diff`). 1-click **"Apply AI Enrichment to Contact"** updates the `HarvestedContactCard` in `SignatureHarvesterStore` and merges normalized bilingual fields into `ContactAutocompleteStore`, invoking `onContactsChanged()`.
    3. **Culturally Calibrated Bilingual Intro Studio**: Target language picker (auto-defaulting to contact's detected language), formality/purpose selector (`Save Contact & Warm Intro` / `Post-Meeting Follow-Up` / `Role Update Congrats`), streaming/live AI generation + side-by-side ZH/EN back-translation verification, cultural etiquette tips, Fact Guard check, 1-click **"Open in Compose"** (`store.prepareNewCompose()`, populates `store.composeState.to/subject/body/suggestedTranslateLanguage`, calls `openWindow(id: "compose")`), and **"Copy Bilingual CRM Card (Markdown)"**.
- **`SignatureHarvesterSheetView+AiEnricher.swift` & `SignatureHarvesterSheetView.swift`**:
  - Adds a compact AI sparkle pill button in `headerBar` toggling `SignatureHarvesterAiDrawerView` and opening `SignatureHarvesterAiStudioSheetView`.
  - **File-size hygiene**: `SignatureHarvesterSheetView.swift` is currently 782 lines; extract `kpiStrip` + `kpiTile` + `feedbackBar` (~45 lines) into `SignatureHarvesterSheetView+AiEnricher.swift` so `SignatureHarvesterSheetView.swift` drops to ~755 lines (well below the 800-line redline).

## 3. Privacy, Caching & Demo Isolation
- All live AI calls reuse the user's configured `PlumeAPIClient` AI endpoint (`Responses API` compatible via `aiTranslateText`), include user Glossary params (`TranslationGlossaryStore.shared.rpcParams()`), and cache results in SQLite KV (`translation.cache_get` / `translation.cache_set`) with a 6-hour TTL.
- In `--demo` mode (or when AI is disabled), the studio remains 100% interactive with realistic multilingual signature profiles, CRM deltas, and bilingual intro drafts without mutating real `UserDefaults` or real contacts.
