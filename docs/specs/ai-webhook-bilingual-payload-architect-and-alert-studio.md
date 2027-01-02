# Spec: AI Bilingual Webhook Architect, Smart Alert Localizer & PII-Safe Payload Studio

## 1. Problem & Product Value
`WebhookNotifierStudioSheetView` enables forwarding email events (`new_message`, `vip_message`, `otp_detected`) to Slack, Discord, Bark, ntfy, or Generic JSON webhooks. For global teams and security-conscious operators, three practical pain points limit its daily power:
1. **Manual filter & rule setup**: Translating a plain-language alerting policy (e.g., *"Alert our Slack channel in English + Chinese whenever a Japanese supplier or VIP mentions customs delay or invoice > $10k, while masking OTPs and bank numbers"*) into exact channel, event, sender-domain, keyword, and cooldown fields is tedious.
2. **Foreign-language alerts land untranslated in team chat**: When an urgent Japanese/German/French email fires a Slack/Discord/Bark/ntfy webhook, teammates only see a raw foreign subject line with no bilingual executive summary or action cue.
3. **Accidental secret / PII leakage to third-party webhooks**: Enabling `includeSnippet` or disabling `maskOtpCode` or using insecure HTTP / missing HMAC signing secret on `genericJson` can leak OTP codes, API tokens, IBANs, or confidential contract clauses into chat channels.

## 2. Architecture & Module Boundaries
- **Pure Domain Kit (`PlumeProductivityKit`)** — Foundation + `NaturalLanguage` + `PlumeModels` only, zero third-party deps, strict Swift 6 `Sendable`:
  - `WebhookAiArchitectModels.swift`:
    - `WebhookAiAlertLanguage`: `.en`, `.zhHans`, `.ja`, `.ko`, `.de`, `.fr`, `.es` (mapped to `TranslationTargetLanguage`).
    - `WebhookAiAlertFormat`: `.targetOnly`, `.bilingualStacked` (`Target Headline/Summary + Original Subject`).
    - `WebhookAiRiskSeverity`: `.low`, `.medium`, `.high`, `.critical`.
    - `WebhookAiPrivacyFinding`: `id`, `severity`, `code`, `title`, `detail`, `recommendedAction`, `canAutoFix: Bool`.
    - `WebhookAiRuleAuditReport`: `ruleId`, `score` (0–100), `overallSeverity`, `headline`, `findings: [WebhookAiPrivacyFinding]`, `safeRedactedSampleSnippet`, `recommendedCooldownSeconds`, `isDemo`.
    - `WebhookAiCompiledRuleDraft`: `ruleName`, `channel: WebhookChannelKind`, `events: Set<WebhookEventKind>`, `senderDomainFilter`, `subjectKeywordFilter`, `includeSnippet`, `maskOtpCode`, `cooldownSeconds`, `bilingualSummary`, `rationale`, `appliedPresetHint`.
    - `WebhookAiLocalizedAlertPreview`: `channel: WebhookChannelKind`, `targetLanguage`, `format`, `sourceLanguage`, `localizedHeadline`, `localizedBody`, `originalSubject`, `redactedPiiCount`, `renderedPayloadJson`, `glossaryAppliedCount`, `usedLiveAi`, `fromCache`, `isDemo`.
  - `WebhookAiArchitectEngine.swift`:
    - **Privacy & Secret-Leak Auditor (`auditRule`)**: Deterministic static + content security audit checking:
      - `includeSnippet == true` without `maskOtpCode == true` (Critical if `otpDetected` enabled).
      - `allowInsecureLocalHttp == true` or non-HTTPS endpoint URL.
      - `genericJson` with empty `signingSecret` (missing HMAC-SHA256 integrity).
      - `cooldownSeconds == 0` on `newMessage` (webhook flood / rate-limit risk).
      - Empty filters on `newMessage` + `includeSnippet == true` (broad PII exfiltration surface).
      - Sample email secret/PII scanner (redacts 6-digit OTPs, `sk-`/`ghp_`/`Bearer` tokens, IBAN/card patterns, and produces `safeRedactedSampleSnippet`).
    - **Auto-Fix Generator (`applyPrivacyHardening(to:)`)**: Pure transform returning a hardened `WebhookRule` (sets `maskOtpCode = true`, disables `allowInsecureLocalHttp` for non-localhost, raises cooldown to safe minimum, disables raw snippet when OTP-only).
    - **Natural-Language Rule Compiler (`compileDraftLocally` & `mergeAiCompiledDraft`)**: Parses EN/ZH natural-language intent into a structured `WebhookAiCompiledRuleDraft` (detecting channel keywords like Slack/Discord/Bark/ntfy/n8n/JSON, event triggers like VIP/OTP/new mail, domains like `.jp`/supplier domains, subject keywords, and privacy constraints), enhanced by live AI translation/refinement when connected.
    - **Bilingual Channel Payload Renderer (`renderChannelPayloadJson`)**: Produces valid, formatted JSON payloads matching `WebhookChannelKind` (Slack Block Kit blocks, Discord rich embed, Bark title/body/group, ntfy JSON topic/title/message/tags, or Generic JSON with bilingual `localized_summary` + `source_subject` + `redacted_pii_count`).
    - **SQLite Cache Key (`cacheKey`)**: `webhook_ai_architect:v1:<hash(rule+sample+lang+format+glossary)>`.
    - **Rich `--demo` Fixtures (`demoSampleEmail`, `demoAuditReport`, `demoLocalizedPreview`, `demoCompiledDraft`)**: Complete EN/ZH demo scenarios (e.g., urgent Tokyo customs invoice email → bilingual Slack Block Kit alert with redacted bank/OTP preview).
  - `WebhookAiArchitectL10n.swift`: Complete EN / `zh-Hans` localization dictionary (`webhook.ai.*`), 100% key parity.

- **Productivity UI (`PlumeProductivityUI`)** — SwiftUI + `PlumeAppCore` + `PlumeProductivityKit`, zero changes to `PlumeApp`:
  - `WebhookNotifierStudioSheetView.swift` (minimal hook ≤ 12 lines added -> ~772 lines, safely under 800!):
    - Change needed properties (`selectedRule`, `selectedRuleId`, `locale`, `isDemoActive`, `palette`, `previewEventKind`) from `private` to `internal` so `+AiArchitect.swift` can access them cleanly.
    - Add `@State var showAiArchitectSheet: Bool = false`.
    - Insert `aiArchitectHeaderButton` in `headerBar`, `webhookAiAuditorDrawer(rule: rule)` at the top of `ruleEditorPane(rule:)`, and `.sheet(isPresented: $showAiArchitectSheet) { webhookAiArchitectSheet }`.
  - `WebhookNotifierStudioSheetView+AiArchitect.swift`:
    - Implements `aiArchitectHeaderButton`, `webhookAiAuditorDrawer(rule:)`, `applyHardenedRule(_:)`, `applyCompiledDraft(_:)` (inserts or updates rule in `webhookStore` and selects it!), and `webhookAiArchitectSheet`.
  - `WebhookAiAuditorDrawerView.swift`:
    - Compact inline Atelier security & localization card inside the rule editor:
      - Shows Privacy/Leak Audit score badge (e.g., `92/100 Safe` / `54/100 High Risk`), top 1–2 finding pills, 1-click **"Auto-Harden Rule"** button (when fixable risks exist), and **"AI Bilingual Architect"** button to open the full studio sheet.
  - `WebhookAiArchitectSheetView.swift`:
    - Atelier studio sheet (`820×600`) with 3 tabs:
      1. **NL Rule Compiler**: Prompt field (EN/ZH) + 3 curated bilingual quick-prompt chips ("VIP Japanese Supplier Delay → Slack", "High-Risk OTP Masked → Bark", "Invoice/Contract Alert → Discord") + live AI compilation + compiled rule diff preview card + 1-click **"Create Rule from Draft"** / **"Apply to Selected Rule"**.
      2. **Bilingual Alert Localizer**: Pick a recent real mailbox message from `store.messages` (or curated multilingual demo email), choose Channel (`Slack` / `Discord` / `Bark` / `ntfy` / `Generic JSON`), Target Alert Language (`EN`, `ZH`, `JA`, `KO`, `DE`, `FR`, `ES`), Format (`Target Only` / `Bilingual Stacked`), and Glossary Lock. Calls real `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` + SQLite cache (`getTranslationCache` / `setTranslationCache`), rendering both a **Visual Chat Alert Card Preview** (how it reads in Slack/Discord/Bark/ntfy) and the **Sanitized JSON Payload** with 1-click **Copy JSON** & **Copy Summary**.
      3. **Privacy & PII Leak Audit**: Full security findings list for the active rule with severity badges, bilingual risk explanations, redacted vs raw snippet comparison, and 1-click **"Apply All Safe Mitigations"**.

## 3. Hard Redlines & Constraints
- Zero third-party Swift dependencies.
- Keep `WebhookNotifierStudioSheetView.swift` ≤ 776 lines and every new `.swift` file ≤ 800 lines.
- Do NOT touch `ScheduledOutboxAi*` or any other in-flight files in `PlumeProductivityKit`/`PlumeProductivityUI`.
- Complete EN / `zh-Hans` bilingual key parity in `WebhookAiArchitectL10n.swift`.
- Strict Swift 6 concurrency (`Sendable`, `@MainActor`), no fake buttons or hardcoded API keys.
