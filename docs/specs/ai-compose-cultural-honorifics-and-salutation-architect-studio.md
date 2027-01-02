# Compose AI Cross-Cultural Honorifics, Salutation & Closing Etiquette Studio

## 1. Problem & User Value
When writing cross-language business emails, grammar and vocabulary are only half the battle—**cultural honorifics, pronoun register, salutations, seasonal/relationship openers, and sign-off conventions** make or break credibility. Non-native senders regularly stumble over:
- Japanese Keigo (`敬語`: 丁寧語 / 尊敬語 / 謙譲語, `様` vs `さん`, `お世話になっております`, `何卒よろしくお願い申し上げます`),
- Korean speech levels (`합쇼체` / `해요체`, `님` / `귀하`),
- German `Sie` vs `du` consistency (`Sehr geehrte Frau/Herr ...` + `Mit freundlichen Grüßen`),
- French `vous` vs `tu` (`Madame, Monsieur` + `Bien cordialement` / `Veuillez agréer...`),
- Chinese formal business etiquette (`尊敬的`/`敬启`/`顺颂商祺`/`此致敬礼`, `您`/`你` consistency),
- English US vs UK executive & formal salutations/sign-offs.

This feature adds a **Cross-Cultural Honorifics, Salutation & Closing Etiquette Studio** directly accessible from the Compose Polish menu (`ComposeWindowView+Polish.swift`), using the same lightweight singleton-coordinator sheet host pattern as `ComposePolishAiStudioCoordinator` so `ComposeWindowView.swift` and `ComposeWindowView+Toolbar.swift` remain untouched.

## 2. Architecture & Module Placement
- **Domain Kit (`PlumeComposeKit`)**:
  - `ComposeHonorificsModels.swift`:
    - `ComposeEtiquetteCulture: String, CaseIterable, Identifiable, Sendable, Codable`: `ja` (Japanese Keigo), `ko` (Korean Honorifics), `de` (German Sie/du), `fr` (French vous/tu), `zhHans` (Simplified Chinese Formal), `zhHant` (Traditional Chinese Formal), `enUS` (US Business), `enGB` (UK Formal), `es` (Spanish usted/tú).
    - `ComposeRecipientHierarchy: String, CaseIterable, Identifiable, Sendable, Codable`: `executiveClient`, `firstContact`, `seniorInternal`, `peerColleague`, `vendorSupport`.
    - `ComposeHonorificDiagnostic`: deterministic local audit of current greeting/closing presence, pronoun consistency warnings (e.g., mixed `Sie`/`du`, `vous`/`tu`, `您`/`你`, informal `さん` in executive Japanese), and detected recipient name/domain hints.
    - `ComposeHonorificPackage`: 3 curated etiquette tiers (`ceremonialFormal`, `standardBusiness`, `warmProfessional`), each containing `salutation`, `culturalOpener`, `closingLine`, `signOff`, `honorificSystemBadge`, `bilingualBackTranslation`, and `culturalRationale`.
    - `ComposeHonorificsReport`: diagnostic score, etiquette findings/warnings, 3 packages, full honorific-harmonized body rewrite, and numeric/date Fact-Guard verification (`preservedFactCount`, `missingFacts`).
  - `ComposeHonorificsL10n.swift`: Complete symmetric EN (`en`) and Simplified Chinese (`zh-Hans`) localization tables.
  - `ComposeHonorificsEngine.swift`:
    - Auto-detection of default target culture from recipient email TLD / draft script / reply language (`detectRecommendedCulture`) and recipient display-name extraction from `To:` header (`extractPrimaryRecipientName`).
    - Deterministic local pronoun & salutation auditor (`runLocalDiagnostic`).
    - Smart greeting/closing applicator (`applyGreetingAndClosing(to body:salutation:opener:closing:signOff:signature:)`) that cleanly upgrades only the opening and closing wrapper while preserving the user's middle paragraphs and trailing email signature intact.
    - Deterministic numeric/date Fact-Guard verifying full draft harmonization never drops numbers, currencies, or dates.
    - Structured JSON prompt builder + tolerant parser for `ai.complete_text` (`scenario: "compose"`, `response_format: "json"`, with `TranslationGlossaryStore.shared.rpcGlossaryParams` injected).
    - High-craft deterministic `--demo` generator with authentic Japanese, Korean, German, French, Chinese, English, and Spanish etiquette packages when AI is off in demo mode.
- **UI Kit (`PlumeComposeUI`)**:
  - `ComposeHonorificsCardsView.swift`: Atelier cards for Local Pronoun & Etiquette Risk Banner, 3-tier Cultural Salutation/Opener/Closing Package Cards (with side-by-side bilingual back-translation, cultural rationale, and **Apply Greeting & Closing** button), and Full Honorific-Harmonized Draft Diff/Preview Card (with Fact-Guard badge and **Apply Full Harmonized Draft** button).
  - `ComposeHonorificsStudioSheetView.swift`: `780×670` studio sheet with Culture picker, Recipient Hierarchy pills, editable Recipient Name/Title context field, live AI analyze/regenerate button, privacy/local-only warning banner, and copy etiquette card button.
- **App Wiring (`PlumeApp`)**:
  - `ComposeWindowView+HonorificsAi.swift`: Self-contained `@MainActor @Observable ComposeHonorificsStudioCoordinator` with multi-host deduplication (`registerHost`/`unregisterHost`) + `.composeHonorificsAiStudioSheetHost(...)` modifier, handling real `store.client.aiCompleteText` calls, `--demo` fallback, and applying either greeting/closing-only or full harmonized draft back into `store.composeState.body` (preserving signatures and triggering autosave + toast).
  - `ComposeWindowView+Polish.swift`: Add a clean menu button in `polishMenu` ("Cultural Honorifics & Etiquette Studio...") and attach `.composeHonorificsAiStudioSheetHost(...)` right alongside `.composePolishAiStudioSheetHost(...)` (~25 lines added, keeping file well under 650 lines).

## 3. Non-Goals & Guardrails
- Zero overlap with `ComposeWindowView+Toolbar.swift` or `ComposeNativeProofreader*`.
- Zero third-party Swift dependencies; pure SwiftUI + Foundation.
- Every new/modified file strictly ≤ 800 lines; full EN/ZH localization parity; no hardcoded API keys or stub controls.
