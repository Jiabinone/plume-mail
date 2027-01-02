# AI Screener First-Contact Decoder & Bilingual Gatekeeper Studio

## 1. Problem & Product Goal
Plume Mail's Sender Screener (`ScreenerSheetView`) guards the user's primary inbox from unknown senders. Today, `ScreenerBatchEngine` relies purely on static regex heuristics (`personal`, `newsletterBulk`, `automatedNoReply`, `receiptBilling`), and foreign-language first-contact emails show raw untranslated subjects and snippets. Users reviewing 10–30 unknown senders must open emails one by one to distinguish high-value cross-border partnerships or client inquiries from generic cold sales pitches, automated SaaS notices, or subtle spoofing lures.

This feature equips `ScreenerSheetView` with an **AI Screener First-Contact Decoder & Bilingual Gatekeeper Studio** that batch-decodes unknown senders via Responses API (`ai.draft_reply`), translates foreign subjects/snippets inline with SQLite caching (`translation.cache_get`/`cache_set`), surfaces structured semantic intent + recommended gate verdicts + confidence scores, enables safe one-click batch application of AI recommendations, and provides an **AI Polite Decline** generator in the sender's native language with mother-tongue back-translation.

## 2. User Experience & Core Flows

### 2.1 AI Gatekeeper Strip inside `ScreenerSheetView` (Pending Tab)
Inserted cleanly above the pending candidate list (via `ScreenerAiGatekeeperStripView.swift`):
- **Primary Action Button**: **"AI Decode Pending"** (`sparkles`) — analyzes up to 12 visible pending candidates in one structured AI batch call (automatically skipping already-cached verdicts unless **"Refresh"** is clicked).
- **Status & Cache Pills**: Shows progress indicator while decoding, live/demo/cached state pill, and count summary (`e.g., 2 Inbox · 3 Feed · 2 Block`).
- **AI Verdict Quick-Filter Chips** (visible once verdicts exist): `All` / `AI: Allow Inbox` / `AI: Route Feed` / `AI: Block`.
- **Safe One-Click Batch Actions**:
  - **"Apply AI Feed/Block (N)"** button (with explicit confirmation popover showing affected senders) calling `store.applyScreenerBatchDecision` separately for `approvedFeed` and `screenedOut` groups—never mutating silently without user confirmation.

### 2.2 Per-Sender Inline Bilingual & Intent Card (`ScreenerAiVerdictBadgeView.swift`)
Rendered directly inside each pending `ScreenerCandidateCardView` / `ScreenerDomainGroupCard` row when a verdict is available:
- **Semantic Intent Pill**:
  - `highValueIntro` (High-Value Intro / 高价值引荐)
  - `warmBusiness` (Business Inquiry / 商务沟通)
  - `coldSalesPitch` (Cold Sales Pitch / 冷推销)
  - `newsletterPromo` (Newsletter & Promo / 订阅促销)
  - `billingOps` (Billing & Ops / 账单通知)
  - `suspiciousSpoof` (Suspicious / 可疑伪造)
- **Recommended Decision + Confidence Badge**: e.g., `AI: Inbox · 92%` / `AI: Feed · 88%` / `AI: Block · 95%`, with quick one-click **"Accept AI"** micro-button applying that exact decision.
- **Bilingual Translated Subject & Core Ask**: When the sender wrote in a foreign language (different from the user's UI/target language), displays a subtle bilingual box with the translated subject + 1-line core ask summary, respecting `TranslationGlossaryStore.shared`.
- **1-Line Rationale & Risk Note**: Explains *why* AI gave that recommendation (e.g., "Mentions Q2 roadmap collaboration; matches company domain" or "Template outreach with calendar booking pitch").
- **"Polite Decline" Action**: Available on `coldSalesPitch` / `warmBusiness` / `highValueIntro` cards to open `ScreenerAiPoliteDeclineSheetView`.

### 2.3 Cross-Language AI Polite Decline Sheet (`ScreenerAiPoliteDeclineSheetView.swift`)
- Compact native sheet (580×440) launched from a candidate's AI verdict strip:
  - Choose decline reason preset (`Not a Fit Right Now`, `No Budget / Bandwidth`, `Already Have a Solution`, `Unsubscribe & Do Not Contact`) + optional 1-line custom note.
  - Auto-detects sender's language (`EN / ZH / JA / DE / FR / ES / KO`) and generates a concise, culturally respectful reply in the **sender's language** via `ai.draft_reply` (or `--demo` fixture).
  - Shows **Mother-Tongue Back-Translation** right below the editable reply so the user verifies politeness & accuracy.
  - Actions: **"Open in Compose & Block"** (populates `store.composeState` with `to`, `subject`, `body`, opens `"compose"` window, and optionally marks sender as `screenedOut`) or **"Copy Reply"**.

## 3. Architecture & Data Contracts

### 3.1 `PlumeTriageKit` (Pure Swift, `Sendable`, Zero UI Imports)
- `ScreenerAiGatekeeperModels.swift`:
  - `ScreenerAiIntent` (`highValueIntro`, `warmBusiness`, `coldSalesPitch`, `newsletterPromo`, `billingOps`, `suspiciousSpoof`).
  - `ScreenerAiVerdictFilter` (`all`, `recommendedInbox`, `recommendedFeed`, `recommendedBlock`).
  - `ScreenerAiSenderVerdict` (`Codable`, `Sendable`, `Equatable`): `senderAddress`, `latestMessageId`, `detectedLanguage`, `semanticIntent`, `recommendedDecision` (`ScreenerDecision`), `confidence` (`Int`, 0...100), `translatedSubject`, `coreAsk`, `rationale`, `fromCache`.
  - `ScreenerPoliteDeclinePreset` (`notAFit`, `noBandwidth`, `existingVendor`, `doNotContact`).
  - `ScreenerPoliteDeclineDraft` (`Codable`, `Sendable`): `targetLanguage`, `subject`, `body`, `backTranslation`, `toneNote`.
- `ScreenerAiGatekeeperEngine.swift`:
  - `cacheKey(candidate:targetLanguage:glossaryFingerprint:)` -> `"screener_ai:\(candidate.senderAddress.lowercased()):\(candidate.latestMessageId):\(targetLanguage.rawValue):\(glossaryFingerprint)"`.
  - `buildBatchDecodePrompt(candidates:targetLanguage:glossaryEntries:)` -> structured JSON array prompt returning per-sender verdict objects keyed by `sender_address`, explicitly enforcing glossary terms and concise bilingual output.
  - `parseBatchDecodeResponse(rawText:candidates:targetLanguage:localeCode:)` -> resilient JSON array/object parser matching candidates by normalized `sender_address` (with deterministic fallback for any omitted item).
  - `buildPoliteDeclinePrompt(candidate:verdict:preset:customNote:targetLanguage:nativeLanguage:)` & `parsePoliteDeclineResponse(...)`.
  - `detectCandidateLanguage(_ candidate: ScreenerCandidate) -> TranslationTargetLanguage` via `NaturalLanguage.NLLanguageRecognizer`.
  - `heuristicFallbackVerdict(for:localeCode:)` (for AI-disabled mode) and `demoVerdict(for:targetLanguage:localeCode:)` + `demoPoliteDecline(for:preset:targetLanguage:localeCode:)` (rich bilingual `--demo` fixtures).
  - `filterCandidates(_:verdicts:aiFilter:)` and `safeBatchTargets(from:verdicts:)` returning grouped Feed and Block candidates.
- `ScreenerAiGatekeeperL10n.swift`:
  - Complete `en` and `zh-Hans` dictionary with 100% key symmetry.

### 3.2 `PlumeTriageUI`
- `ScreenerAiGatekeeperStripView.swift` (≤ 280 lines): AI decode trigger, verdict filter chips, summary counts, confirmation popover for batch-apply AI Feed/Block, and AI-disabled hint banner.
- `ScreenerAiVerdictBadgeView.swift` (≤ 250 lines): Compact inline card showing semantic intent, confidence pill, bilingual translated subject + core ask, rationale line, "Accept AI" pill, and "Polite Decline" trigger.
- `ScreenerAiPoliteDeclineSheetView.swift` (≤ 360 lines): Cross-language polite decline composer + back-translation verification + Compose handoff.
- `ScreenerSheetView+AiGatekeeper.swift` (≤ 260 lines): Orchestrates SQLite cache hydration, batch `ai.draft_reply` call (using anchor `candidate.latestMessageId`), state management, and safe batch apply.
- Minimal wiring in `ScreenerSheetView.swift` (~25 lines) and `ScreenerDomainGroupView.swift` (~35 lines), keeping both comfortably under 700 lines.

## 4. Privacy & Safety Invariants
- Never execute live AI requests when `store.settings.ai.enabled == false` (render `--demo` fixtures in demo mode or heuristic fallback + "Enable AI" hint otherwise).
- Batch applying AI verdicts ALWAYS requires explicit user click + confirmation showing exact sender counts; AI never auto-blocks or auto-approves unknown senders.
- Polite decline drafts always open in Compose or copy to clipboard—never auto-sent.
- Zero third-party dependencies; all files ≤ 800 lines; full Swift 6 `Sendable` compliance.
