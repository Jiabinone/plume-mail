# TempMail AI Bilingual Decoder, Tracker/Phishing Shield & Safe Alias Reply Studio

## 1. Problem & Opportunity
Users rely on Plume Mail's disposable TempMail hub (`--view tempmail`) primarily when signing up for overseas SaaS trials, international e-commerce, beta waitlists, and untrusted third-party vendors. Today, `TempMailMessagesDetailView` and `TempMessageCard` render only raw foreign plain-text subjects/bodies and a basic OTP pill:
- Users must manually copy foreign-language trial terms, billing warnings, or verification notices out of Plume to translate them.
- Hidden trial-to-paid auto-renewal clauses, third-party vendor spam leaks (when an alias created for Vendor A suddenly receives mail from Vendor B), and phishing/credential-harvesting lures go undetected.
- Users lack an actionable lifecycle verdict (**Keep for Trial**, **Keep for Receipt**, **Safe to Burn**, **Burn Immediately**) and a cross-language way to draft a polite opt-out / account-deletion notice matching the vendor's language.

## 2. Goals & Non-Goals
### Goals
1. **Per-Message Inline AI Bilingual Decoder (`TempMailAiDecoderDrawerView`)**:
   - Directly embedded inside each `TempMessageCard` (collapsed by default behind a sleek Atelier `AI 双语解码 / AI Bilingual Decode` pill to keep clean visual density).
   - Calls Plume's real daemon AI translation endpoint (`store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`) with user glossary entries (`TranslationGlossaryStore`) and structured prompt markers (`[SEG N]` / structured JSON envelope), plus 6-hour SQLite KV cache via `store.client.getTranslationCache` / `setTranslationCache`.
   - Displays source→target language badge, classification pill (`OTP`, `Trial Onboarding`, `Billing / Auto-Renew`, `Marketing`, `Security Alert`, `Phishing Risk`, `Support`), **Keep vs Burn** verdict badge, translated subject, executive bilingual summary, extracted action chips (trial end date, cancel/verify URL, OTP code), and switchable **Original / Bilingual / Translated Only** paragraph reader.
2. **Alias-Wide AI Privacy Shield & Lifecycle Strategist Sheet (`TempMailAiShieldSheetView`)**:
   - Launched from an Atelier `AI 护盾 / AI Shield` pill in `TempMailMessagesDetailView`'s alias header bar.
   - Audits all messages on the selected temporary alias as a unified dossier: detects domain mismatch / alias leakage (e.g., alias note mentions Vendor A while mail arrives from unrelated domains), aggregates auto-renewal traps & high-risk links, computes a 0–100 Alias Trust Score, and recommends **Keep**, **Extend**, or **Burn & Replace**.
   - Includes a **Cross-Language Opt-Out / Account Deletion Draft Studio**: generates an email matched to the vendor's detected language (with live back-translation verification in the user's UI language and numeric/code fact-guard checks), allowing 1-click Copy or Open in Compose, plus 1-click **Burn Alias & Create Clean Replacement**.
3. **100% `--demo` & Offline Resilience**:
   - Deterministic multilingual demo synthesis & local heuristic pre-scanner (auto-billing regexes, urgency/phishing keywords, OTP/link extraction, domain mismatch check) so `--demo --view tempmail` works smoothly without requiring live network credentials while real AI mode calls Responses API via the daemon.
4. **EN / ZH-Hans Full Parity & File Size Redlines**:
   - Complete EN/ZH localization in `TempMailAiDecoderL10n.swift` with 100% key symmetry.
   - `TempMailView.swift` stays well under 720 lines by placing all AI wiring in `TempMailView+AiDecoder.swift` and dedicated sibling view files.

### Non-Goals
- Sending emails automatically without explicit user review (outreach opens in Compose or copies to clipboard).
- Modifying Rust daemon RPC endpoints or `PlumeModels`/`PlumeAppCore` (reuses existing `ai.translate_text` and `translation.cache_get`/`set`).

## 3. Architecture & Data Flow
### 3.1 `PlumeTriageKit` (Pure Swift `Sendable` Engine & Models)
- `TempMailAiDecoderModels.swift`:
  - `TempMailMessageClassification`: `verificationOtp`, `trialOnboarding`, `billingAutoRenew`, `marketingPromo`, `securityAlert`, `phishingSuspicious`, `supportReply`
  - `TempMailKeepOrBurnVerdict`: `keepForTrial`, `keepForReceipt`, `safeToBurn`, `burnImmediately`
  - `TempMailDisplayMode`: `original`, `bilingual`, `translated`
  - `TempMailRiskSeverity`: `low`, `medium`, `high`
  - `TempMailRiskSignal`: `id`, `severity`, `title`, `explanation`, `evidenceSnippet`
  - `TempMailExtractedAction`: `id`, `kind` (`verifyLink`, `cancelTrial`, `optOut`, `copyCode`, `deadline`), `label`, `value`
  - `TempMailBilingualParagraph`: `id`, `original`, `translated`
  - `TempMailAiDecodeResult`: `messageId`, `targetLanguage`, `detectedSourceLanguage`, `classification`, `trustScore`, `verdict`, `verdictReason`, `translatedSubject`, `bilingualSummary`, `riskSignals`, `extractedActions`, `paragraphs`, `fromCache`, `usedFallback`, `latencyMs`
  - `TempMailAliasAuditResult`: `aliasId`, `targetLanguage`, `trustScore`, `verdict`, `executiveBrief`, `leakSuspected`, `leakedDomains`, `keySignals`, `recommendedReplacementNote`, `fromCache`, `usedFallback`
  - `TempMailOutreachGoal`: `cancelTrial`, `deleteAccount`, `optOutMarketing`, `reportAbuse`
  - `TempMailOutreachDraft`: `goal`, `targetLanguage`, `subject`, `body`, `backTranslation`, `factGuardWarnings`
- `TempMailAiDecoderEngine.swift`:
  - FNV-1a 64-bit content fingerprinting & 6-hour `CacheEnvelope` codecs (`tempmail_ai_decode:<fp>:<lang>:<glossaryFp>` and `tempmail_ai_shield:<fp>:<lang>`).
  - Local heuristic analyzer (language detection heuristic for EN/ZH/JA/KO/DE/FR/ES, auto-renewal / billing date / phishing urgency / URL extractor / alias note vs sender domain leakage detector).
  - Prompt builders & fault-tolerant parsers for structured AI decode, `[SEG N]` paragraph bilingual translation (glossary-preserving), alias-wide shield audit, and cross-language opt-out/deletion draft + back-translation + numeric/email/code fact guard.
  - High-craft multilingual demo/offline fallback generator so `--demo --view tempmail` showcases rich EN/ZH bilingual outputs immediately.
- `TempMailAiDecoderL10n.swift`:
  - Complete EN and ZH-Hans lookup tables with identical key sets.

### 3.2 `PlumeTriageUI` (Native SwiftUI Atelier Views)
- `TempMailView.swift`: Minimal surgical hooks (~20 lines) to expose `AI Shield` button in `TempMailMessagesDetailView` alias bar and embed `TempMailAiDecoderDrawerView` inside `TempMessageCard`.
- `TempMailView+AiDecoder.swift`: Extension holding `@State`-driven helper actions, cache lookup/write via `store.client.getTranslationCache`/`setTranslationCache`, real `store.client.aiTranslateText` invocation with `TranslationGlossaryStore`, demo fallback, and Burn & Replace alias action.
- `TempMailAiDecoderDrawerView.swift`: Compact inline drawer inside `TempMessageCard` with target language menu (`TranslationTargetLanguage`), Glossary count pill, verdict & classification pills, risk signal chips, extracted action buttons (Copy code / Open clean URL), and Original / Bilingual / Translated segmented toggle.
- `TempMailAiShieldSheetView.swift`: Dedicated 740×540 Atelier sheet with two tabs:
  1. **Alias Privacy Shield**: Trust score ring/badge, vendor leakage detector, aggregated risk findings, Keep/Burn recommendation, and 1-click **Burn & Create Replacement Alias**.
  2. **Cross-Language Opt-Out / Delete Draft**: Goal picker (`Cancel Trial`, `Delete Account`, `Opt-Out Marketing`, `Report Abuse`), target language picker (auto-defaults to vendor's detected language), AI draft generator, live back-translation verification card, Fact-Guard warning badge if key numbers/addresses drifted, and Copy / Open in Compose actions.

## 4. Verification Plan (Deferred to Acceptance Round)
- Visual QA target: `--demo --view tempmail --lang zh-Hans` and `--lang en` in both light and dark appearances.
- Real AI verification: decode a foreign-language TempMail message via live Responses API endpoint and verify glossary retention, SQLite translation cache hit on second open, and bilingual opt-out draft + back-translation.
