# Spec: Compose Cross-Cultural Diplomatic Tone Ladder & Negotiation Bilingual Studio

## Problem & Motivation
The hardest cross-language emails to write in real business workflows are delicate pushbacks: politely declining a request, pushing back on scope or pricing, negotiating a deadline extension, chasing an overdue invoice/response, delivering an accountable apology, or setting firm boundaries. Generic polish or literal translation frequently creates severe cultural friction — e.g., translating direct Chinese/English imperatives into Japanese without Keigo cushion phrases (`クッション言葉`), using overly casual English with German `Sie` enterprise counterparts, or sounding passive-aggressive in UK/US executive threads.

## Goals
1. **Deterministic + AI Cultural Landmine Detector (`PlumeComposeKit`)**:
   - Pre-scan the user's current compose draft (subject + body) to flag high-friction or culturally blunt phrases (imperatives like "You must / ASAP / Why didn't you", abrupt "No / Impossible", accusatory phrasing, missing softening lead-ins) with localized cultural risk explanations and safer alternatives.
2. **4-Rung Cross-Cultural Diplomatic Tone Ladder (`PlumeComposeKit` + `ai.complete_text`)**:
   - Allow the user to pick:
     - **Negotiation / Pushback Scenario**: Polite Decline (`politeDecline`), Scope/Price Pushback (`scopePricePushback`), Deadline Extension (`deadlineExtension`), Overdue Follow-Up (`overdueChase`), Accountable Apology (`accountableApology`), Firm Boundary (`firmBoundary`).
     - **Target Language & Cultural Etiquette Profile**:
       - `enUS` (English · US Direct-Warm)
       - `enUK` (English · UK Understated Diplomatic)
       - `jaKeigo` (日本語 · Business Keigo & Cushion Phrases)
       - `deSie` (Deutsch · Formal Sie Sachlich)
       - `frSoutenu` (Français · Soutenu Diplomatique)
       - `koHonorific` (한국어 · Business 존댓말)
       - `zhHans` (简体中文 · 高情商职场外交)
   - In a single `ai.complete_text` (Responses API) call with active `TranslationGlossaryStore` locked terms injected, synthesize **all 4 calibrated firmness rungs** simultaneously:
     - **Rung 1 — Warm & Cushioning (柔和缓冲)**: Maximizes relationship preservation and face-saving.
     - **Rung 2 — Balanced Diplomatic (平衡得体)**: Clear stance with culturally native softening (recommended default).
     - **Rung 3 — Firm & Principled (坚定明确)**: Unambiguous boundary/terms while staying strictly professional.
     - **Rung 4 — Formal Executive Escalation (正式升级)**: Contract/SLA-anchored formal record suitable for CC'd leadership.
   - Each rung includes: localized `subject`, `body`, **Native Back-Translation (`backTranslation`)** so the user verifies exact nuance before sending, `culturalRationale` (explaining key etiquette markers used), and deterministic **Fact-Guard** (verifying zero drift on numbers, currencies, dates, percentages, emails, and order/ticket IDs).
3. **Interactive Atelier Compose Studio UI (`PlumeComposeUI` + `ComposeWindowView+Toolbar.swift`)**:
   - Add a compact `ComposeDiplomaticLadderButtonView` pill to `ComposeWindowView+Toolbar.swift` (`secondaryActionButtons(tier:)`, ≤ 6 lines added).
   - Sheet (`ComposeDiplomaticLadderStudioSheetView`, ~980×680) featuring:
     - Top scenario & cultural-profile selectors + privacy host badge (enforces local-only AI privacy guard with Open AI Settings fallback).
     - Interactive **4-Rung Firmness Ladder Selector** (visual stepper/cards from Warm Cushioning → Formal Escalation) with instant switching and side-by-side Target Draft + Native Back-Translation comparison.
     - **Cultural Landmines Drawer/Banner** highlighting risky phrases in the original draft and how the chosen rung neutralizes them.
     - **Fact-Guard Verification Strip** + one-click apply actions: **Apply Body**, **Apply Subject & Body**, **Append Bilingual Reference**, and **Copy**.
     - Complete `--demo` mode with rich realistic scenarios (Tokyo vendor price pushback in Japanese Keigo, Berlin enterprise deadline extension in German Sie, US/UK scope decline in English) and custom draft adaptation.

## Non-Goals
- Does not modify `ComposeWindowView.swift`, `ComposeWindowView+Polish.swift`, `ComposeWindowView+Translation.swift`, or `AppStore+Events.swift`.
- Zero third-party Swift dependencies.

## Architecture & Module Boundaries
- **`PlumeComposeKit`** (depends only on `PlumeModels`):
  - `ComposeDiplomaticLadderModels.swift`: `DiplomaticScenario`, `DiplomaticCulturalProfile`, `DiplomaticFirmnessRung` (1..4), `CulturalLandmineFinding`, `DiplomaticLadderRungDraft`, `DiplomaticFactGuardSummary`, `DiplomaticLadderReport`.
  - `ComposeDiplomaticLadderL10n.swift`: complete EN + ZH-Hans symmetric localization catalog.
  - `ComposeDiplomaticLadderEngine.swift`: deterministic cultural landmine pre-scanner, Responses API JSON prompt builder (with `TranslationGlossaryEntry` injection & cultural rules per locale), resilient JSON parser, deterministic Fact-Guard parity checker, bilingual reference formatter, and `--demo` fixtures.
- **`PlumeComposeUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeComposeKit`):
  - `ComposeDiplomaticLadderButtonView.swift`: toolbar trigger button + sheet presenter that wires apply callbacks directly to `store.composeState`.
  - `ComposeDiplomaticLadderStudioSheetView.swift`: complete interactive 4-rung diplomatic tone ladder & back-translation workbench.
- **`PlumeApp`**:
  - `ComposeWindowView+Toolbar.swift`: wire `ComposeDiplomaticLadderButtonView` into `secondaryActionButtons(tier:)`.
