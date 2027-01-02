# AI Notification Rules Bilingual Noise Auditor & Natural-Language Matrix Architect Studio

## 1. Problem & User Value

`NotificationRulesSettingsCard` and `NotificationRulesStudioSheetView` (Settings → General → Notification Rules Matrix) let users configure per-category delivery modes (`primary`, `vip`, `updates`, `newsletters`, `promotions`, `otp`), lock-screen privacy redaction (`full`, `senderAndSubject`, `minimal`), per-account overrides (`inherit`, `primaryAndVip`, `vipOnly`, `off`), and exact-email / `@domain` exception rules (`always` / `muted`).

Cross-language professionals still hit three high-friction problems:
1. **Intent-to-Matrix Friction**: Translating everyday Chinese or English alert goals (e.g., *"只对 VIP 客户和 @stripe.com 账单邮件响铃，新闻通讯和促销彻底静音，锁屏不显示正文以防偷窥"*) into the right combination of 6 category modes, privacy level, account overrides, and sender/domain exceptions takes many manual clicks.
2. **Hidden Alert Fatigue & Blind Spots**: Users rarely notice when `promotions`/`newsletters` are still audible, when `contentPrivacy == .full` exposes OTP codes or confidential previews on the lock screen, when an account override (`.off`) silently suppresses VIP alerts, or when sender exceptions contradict category policies.
3. **Bilingual Focus & Alert Policy Clarity**: Teams and multilingual users want a concise ZH/EN Notification Hygiene Policy Brief summarizing who can interrupt them and what is redacted on screen.

This feature embeds a zero-dependency **AI Notification Rules Bilingual Noise Auditor & NL Matrix Architect Studio** into `NotificationRulesSettingsCard` and `NotificationRulesStudioSheetView`.

## 2. Core Capabilities

### 2.1 Pure-Swift Domain Engine (`PlumeTriageKit`)
- **`NotificationRulesAiModels.swift`**:
  - `NotificationAiRiskSeverity`: `calm`, `caution`, `noisyOrLeaky`
  - `NotificationAiFindingKind`: `noisyMarketingOrNewsletter`, `lockScreenOtpLeak`, `vipSilencedByAccountOverride`, `primaryMutedWithoutVipGuard`, `disabledExceptionClutter`, `contradictorySenderOverride`
  - `NotificationAiPatchAction`: concrete 1-click remediation patch (`silencePromotionsAndNewsletters`, `hardenLockScreenPrivacy`, `restoreVipAudible`, `promoteAccountOverrideToPrimaryAndVip`, `pruneDisabledExceptions`) with localized title, bilingual ZH/EN rationale, and deterministic `apply(to: NotificationRulesConfig) -> NotificationRulesConfig`.
  - `NotificationAiFinding`: `id`, `severity`, `kind`, `titleZh`, `titleEn`, `detailZh`, `detailEn`, `recommendedPatch: NotificationAiPatchAction?`
  - `NotificationAiAuditReport`: `calmScore` (0–100), `overallSeverity`, `audibleCategoryCount`, `silencedCategoryCount`, `activeExceptionCount`, `findings: [NotificationAiFinding]`, `executiveSummaryZh`, `executiveSummaryEn`, `isDemoFallback`
  - `NotificationAiCompiledPatch`: proposed `NotificationRulesConfig` diff (`categoryChanges: [NotificationRuleCategory: NotificationDeliveryMode]`, `contentPrivacy: NotificationContentPrivacy?`, `accountOverrides: [String: AccountNotificationMode]`, `senderRulesToUpsert: [SenderNotificationRule]`, `plainSummaryZh`, `plainSummaryEn`, `impactNoteZh`, `impactNoteEn`, `safetyWarnings: [String]`, `factGuard: NotificationAiFactGuardReport`, `reasoningSummary`, `isDemoFallback`)
  - `NotificationAiFactGuardReport`: deterministic verifier ensuring every explicit email/`@domain`, category keyword, and privacy constraint mentioned in the user's ZH/EN prompt is accurately reflected in the compiled patch.
  - `NotificationAiIntentPreset`: 4 curated bilingual quick-intent presets (Deep Focus VIP-Only, Privacy-Hardened Lock Screen, Finance & Billing Exception Guard, Calm Zero-Promo Inbox).
- **`NotificationRulesAiL10n.swift`**:
  - Complete `en` and `zh-Hans` dictionaries with strict 1:1 key parity under `notif_ai.*`.
- **`NotificationRulesAiEngine.swift`**:
  - Deterministic local noise/privacy auditor (`auditLocally(config:accounts:localeCode:)`): computes `calmScore` (0–100), checks audible `promotions`/`newsletters`, `.full` lock-screen exposure when `otp` is active, VIP silenced by `.off` account overrides, and stale disabled sender exceptions.
  - Prompt builders (`buildCompilePrompt(intent:currentConfig:accounts:glossary:outputLocale:)`, `buildAuditPrompt(config:accounts:localReport:glossary:outputLocale:)`) targeting strict JSON output via `store.client.aiTranslateText(...)` (Responses API compatible + Glossary locking).
  - Resilient JSON parser validating and normalizing all sender patterns via `SenderNotificationRule.normalizePattern`.
  - Deterministic Fact Guard verifier (`verifyFactGuard(prompt:patch:)`).
  - FNV-1a 64-bit 6-hour SQLite KV cache codec (`notif_rules_ai_compile_v1_<hash>`, `notif_rules_ai_audit_v1_<hash>`).
  - Bilingual ZH/EN Notification Hygiene Policy Markdown exporter (`exportBilingualPolicyBrief(config:accounts:audit:localeCode:)`).
  - High-fidelity deterministic `--demo` fallback so `--open-settings general` showcases realistic noise scoring, 1-click hardening, and natural-language compilation offline or in `--demo`.

### 2.2 Native SwiftUI Studio (`PlumeTriageUI`)
- **`NotificationRulesAiDrawerView.swift`**:
  - Compact collapsible inline drawer mounted inside `NotificationRulesSettingsCard` (visible directly on `--open-settings general`) and inside `NotificationRulesStudioSheetView`, displaying the Calm Score pill, active noise/privacy finding badge, top 1-click **"Apply Safe Patch"** button, and **"Open AI Matrix Architect"** CTA.
- **`NotificationRulesAiArchitectSheetView.swift`** (`840×600` modal sheet):
  - 3 segmented tabs:
    1. **NL → Bilingual Matrix Compiler**: Multiline ZH/EN natural-language rule composer + 4 curated bilingual quick-intent chips → invokes `store.client.aiTranslateText(...)` with 6h SQLite KV cache & Glossary locking → renders structured Matrix Diff Preview (category mode badges, lock-screen privacy change, account overrides, sender/domain exceptions), side-by-side ZH/EN plain-language explanation, Fact Guard badge, and 1-click **"Apply Patch to Matrix"** (mutates `rulesStore` cleanly).
    2. **Bilingual Noise & Privacy Auditor**: Lists all findings with ZH/EN side-by-side impact explanations and 1-click **"Apply Safe Patch"** buttons that immediately update `rulesStore` and recalculate the Calm Score.
    3. **Bilingual Alert Policy Brief**: Live preview of side-by-side ZH/EN Notification Hygiene Policy (Markdown) summarizing active categories, privacy redaction, account overrides, and sender exceptions, with 1-click Copy.
- **`NotificationRulesSectionView+AiArchitect.swift` & `NotificationRulesSectionView.swift`**:
  - Adds a compact AI Calm Score pill & sparkle trigger button in `NotificationRulesSettingsCard` (directly visible under `--open-settings general`) and in `NotificationRulesStudioSheetView`'s header bar.
  - **File-size hygiene**: `NotificationRulesSectionView.swift` is currently 745 lines; extract `liveRuleSimulatorCard` and `NotificationPillFlowLayout` (~170 lines) into `NotificationRulesSectionView+AiArchitect.swift` (changing private helpers/state referenced by the extension to `internal`) so `NotificationRulesSectionView.swift` drops to ~600 lines (well under the 800-line redline).

## 3. Privacy, Caching & Demo Isolation
- Reuses existing `PlumeAPIClient` AI RPCs (`aiTranslateText`, `getTranslationCache`, `setTranslationCache`) and `NotificationRulesStore` (which already enforces strict in-memory `--demo` isolation without mutating `UserDefaults`).
- Zero third-party dependencies; pure Swift 6 concurrency and strict EN/ZH localization parity.
