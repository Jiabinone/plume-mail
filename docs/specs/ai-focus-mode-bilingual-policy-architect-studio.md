# Focus Mode AI Bilingual Policy Architect, Cross-Language Breakthrough Simulator & Status Composer Studio

## Problem & Product Value
Plume Mail's `FocusModePopoverView` currently offers manual quiet-hours pickers and static VIP/OTP switches, while `FocusHeldTriageSectionView` handles *post-focus* catch-up of already-held notifications. However, cross-language professionals entering Deep Focus face two unsolved pre-focus and during-focus pain points:
1. **Policy Intent vs Static Switches**: Users think semantically (*"Block newsletters and FYI threads after 20:00 and all weekend, but always break through for Tokyo contract deadlines, production outage alerts, or urgent finance approvals in any language"*), yet manual switches cannot verify whether an urgent foreign-language escalation from a non-VIP sender would be dangerously suppressed.
2. **Cross-Timezone Stakeholder Expectations**: Overseas colleagues and clients need a concise, culturally appropriate bilingual notice stating when you are in Focus and when they can expect a reply—with exact timezone-safe return windows.

This feature equips `FocusModePopoverView` (inside `PlumeTriageUI` + `PlumeTriageKit`) with an **AI Bilingual Focus Policy Architect, Live Cross-Language Breakthrough Simulator & Return-Window Status Composer Studio**.

## Architecture & Module Boundaries
- **`PlumeTriageKit` (`public` APIs, depends only on `PlumeModels`)**:
  - `FocusPolicyAiModels.swift`:
    - `FocusAiPersonaPreset`: `.deepCoding`, `.crossBorderDealSprint`, `.afterHoursTimezoneShield`, `.travelLowBandwidth`.
    - `FocusAiSemanticRule`: `id`, `kind` (`.breakthrough` / `.suppress`), `topicTitleEn: String`, `topicTitleZh: String`, `matchedKeywords: [String]`, `rationale: String`.
    - `FocusAiPolicyBlueprint`: `summaryBilingual: String`, `recommendedPreset: FocusSessionPreset`, `quietHoursEnabled: Bool`, `quietStartMinute: Int`, `quietEndMinute: Int`, `quietWeekendsAllDay: Bool`, `allowVipBreakthrough: Bool`, `allowOtpBreakthrough: Bool`, `hideUnreadBadgesInFocus: Bool`, `semanticRules: [FocusAiSemanticRule]`, `riskWarnings: [String]`, `source: FocusPolicyAiSource` (`.ai`, `.localHeuristic`, `.demo`).
    - `FocusBreakthroughDecision`: `.breakThrough`, `.holdSafely`, `.edgeCaseAlert` (high-urgency foreign email from non-VIP sender that static rules would hold!).
    - `FocusBreakthroughSimItem`: `id` (`messageId`), `senderName`, `senderAddress`, `originalSubject`, `detectedLanguage`, `translatedSubject`, `decision: FocusBreakthroughDecision`, `urgencyScore: Int` (0–100), `reasonBilingual: String`, `wouldStaticRulesMissIt: Bool`.
    - `FocusBreakthroughSimulationReport`: `totalAudited`, `breakThroughCount`, `heldCount`, `edgeCaseRiskCount`, `executiveBrief: String`, `items: [FocusBreakthroughSimItem]`, `source: FocusPolicyAiSource`.
    - `FocusBilingualStatusNotice`: `targetLanguage: TranslationTargetLanguage`, `returnWindowLabel: String`, `emailAutoHoldTarget: String`, `emailAutoHoldBackTranslation: String`, `chatStatusTarget: String`, `chatStatusBackTranslation: String`, `timeFactGuardPassed: Bool`, `preservedTimeTokens: [String]`.
    - `FocusConfigSnapshot`: lightweight undo snapshot of `FocusModeConfig` before applying an AI blueprint.
  - `FocusPolicyAiL10n.swift`:
    - Full EN (`en`) and Simplified Chinese (`zh-Hans`) lookup tables with 100% key parity covering the popover entry card, 3 studio tabs (Policy Architect, Breakthrough Simulator, Bilingual Status), persona chips, decision badges, undo banners, and time-fact guard statuses.
  - `FocusPolicyAiEngine.swift`:
    - `buildPolicyPrompt(naturalLanguageGoal: String, currentConfig: FocusModeConfig, localeCode: String) -> (system: String, user: String)` & `parsePolicyResponse(...) -> FocusAiPolicyBlueprint` (validating clamped `0...1439` minute bounds and safe defaults).
    - `buildSimulationPrompt(messages: [MessageSummary], blueprint: FocusAiPolicyBlueprint?, currentConfig: FocusModeConfig, vipEmails: Set<String>, targetLanguage: TranslationTargetLanguage, localeCode: String) -> (system: String, user: String)` & `parseSimulationResponse(...) -> FocusBreakthroughSimulationReport`.
    - `localHeuristicSimulation(...)`: zero-latency deterministic pre-scanner checking VIP status, OTP indicators, urgency markers across EN/ZH/JA/DE, and quiet-hours state.
    - `buildStatusComposerPrompt(sessionPreset: FocusSessionPreset, returnWindowLabel: String, targetLanguage: TranslationTargetLanguage, userLocaleCode: String, customNote: String) -> (system: String, user: String)` & `parseStatusResponse(...)` with deterministic time-token preservation guard (`HH:MM`, timezone abbreviations like `UTC+8`/`JST`/`PST`/`CET`).
    - Rich `--demo` fixtures (`demoPolicyBlueprint`, `demoSimulationReport`, `demoStatusNotice`) showcasing cross-language EN/JA/DE/ZH messages including a realistic non-VIP urgent foreign-language edge-case alert so `--demo` delivers immediate end-to-end polish.
- **`PlumeTriageUI` (`package`/internal views within `PlumeTriageUI`)**:
  - `FocusModePopoverView.swift` (~15 lines added to existing 537 lines):
    - Add `@State var showAiPolicyStudio: Bool = false` and `@State var showAiQuickDrawer: Bool = false` and embed `aiPolicyArchitectEntryStrip` cleanly between `presetsSection` and `heldDigestSection`, plus `.sheet(isPresented: $showAiPolicyStudio)` presenting `FocusPolicyAiStudioSheetView`.
  - `FocusModePopoverView+AiPolicy.swift`:
    - Renders the compact AI Policy Architect entry card inside the 368px popover (showing live breakthrough risk indicator if unread non-VIP urgent items exist, quick toggle for `FocusPolicyAiDrawerView`, and "Open AI Policy Studio" CTA).
  - `FocusPolicyAiDrawerView.swift`:
    - Compact inline collapsible assistant panel inside `FocusModePopoverView` offering 1-tap persona preset compile, instant mini breakthrough preview, and one-click Apply + Undo to `FocusModeController`.
  - `FocusPolicyAiStudioSheetView.swift`:
    - Full-featured 3-tab Studio Sheet (`~880×600`):
      - **Tab 1 — Bilingual Policy Architect**: natural-language policy editor (EN/ZH/JA), 4 quick persona chips, AI-compiled schedule/toggle diff preview vs current `FocusModeConfig`, semantic topic rules list, one-click **"Apply Policy to Focus Mode"** + **"Revert Previous Config"** undo.
      - **Tab 2 — Cross-Language Breakthrough Simulator**: audits up to 20 recent/unread `store.messages`, filter pills (`All` / `Break Through` / `Edge-Case Alerts` / `Held Safely`), bilingual subject + rationale cards, one-click **"Promote Sender to VIP"** (updates `store.setSenderVip(...)` or sender preferences cleanly) and **"Open Message"** (`onOpenMessage`).
      - **Tab 3 — Bilingual Focus Status Composer**: target language picker (`en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`), return-window selector, generated Email Auto-Hold Note & Chat Status Line side-by-side with User-Language Back-Translation, deterministic Time-Fact Guard badge, **"Copy Status"**, and **"Draft Reply with Notice"**.

## Real AI & Privacy Contract
- All live AI operations call `store.client.aiCompleteText(system:..., prompt:..., scenario: "triage" / "compose", outputLanguage:..., responseFormat: "json")` via Responses API (`/responses`), inheriting scenario routing and observability telemetry.
- Zero overlap with `PlumeApp`, `PlumeReader*`, `PlumeCompose*`, `PlumeProductivity*`, `PlumeAttachments*`, `PlumePrivacy*`, or Rust files.
- Zero third-party Swift packages; zero `unsafe` code.
