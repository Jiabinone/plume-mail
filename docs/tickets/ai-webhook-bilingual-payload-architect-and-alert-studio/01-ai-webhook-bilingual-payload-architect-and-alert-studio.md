# Ticket 01: AI Bilingual Webhook Architect, Smart Alert Localizer & PII-Safe Payload Studio

## Goal
Implement the AI Bilingual Webhook Architect, Smart Alert Localizer & Privacy/PII-Safe Payload Studio across `PlumeProductivityKit` and `PlumeProductivityUI`, integrated cleanly into `WebhookNotifierStudioSheetView`.

## Owned Paths (Strictly Bounded)
- Create `apple/Sources/PlumeProductivityKit/WebhookAiArchitectModels.swift`
- Create `apple/Sources/PlumeProductivityKit/WebhookAiArchitectEngine.swift`
- Create `apple/Sources/PlumeProductivityKit/WebhookAiArchitectL10n.swift`
- Edit `apple/Sources/PlumeProductivityUI/Views/WebhookNotifierStudioSheetView.swift` (minimal hook ≤ 12 lines; keep total ≤ 776 lines)
- Create `apple/Sources/PlumeProductivityUI/Views/WebhookNotifierStudioSheetView+AiArchitect.swift`
- Create `apple/Sources/PlumeProductivityUI/Views/WebhookAiAuditorDrawerView.swift`
- Create `apple/Sources/PlumeProductivityUI/Views/WebhookAiArchitectSheetView.swift`

## Implementation Checklist
1. **Domain Models (`WebhookAiArchitectModels.swift`)**:
   - Define `Codable, Sendable, Equatable` types with explicit `public init`: `WebhookAiAlertLanguage`, `WebhookAiAlertFormat`, `WebhookAiRiskSeverity`, `WebhookAiPrivacyFinding`, `WebhookAiRuleAuditReport`, `WebhookAiCompiledRuleDraft`, `WebhookAiLocalizedAlertPreview`.
2. **Pure AI & Audit Engine (`WebhookAiArchitectEngine.swift`)**:
   - `auditRule(_:sampleText:localeCode:isDemo:)`: Scores 0–100, flags unmasked OTPs, insecure HTTP, missing HMAC secret on `genericJson`, zero cooldown flood risk, and broad raw snippet exposure; detects & redacts OTP/API token/IBAN/card patterns in sample text.
   - `applyPrivacyHardening(to:)`: Returns a hardened `WebhookRule` applying safe mitigations.
   - `compileDraftLocally(prompt:localeCode:)` & `applyCompiledDraft(_:to:)`: Compiles EN/ZH natural-language intent into a ready-to-apply `WebhookRule` draft.
   - `renderChannelPayloadJson(channel:headline:body:originalSubject:sender:redactedPiiCount:format:)`: Generates clean formatted JSON for Slack, Discord, Bark, ntfy, and Generic JSON.
   - `cacheKey(...)` and rich EN/ZH `--demo` fixtures (`demoSampleEmail`, `demoAuditReport`, `demoLocalizedPreview`, `demoCompiledDraft`).
3. **Localization (`WebhookAiArchitectL10n.swift`)**:
   - Complete EN and `zh-Hans` tables (`webhook.ai.*`) with strict key parity.
4. **UI Integration (`PlumeProductivityUI`)**:
   - In `WebhookNotifierStudioSheetView.swift`: expose `selectedRule`, `selectedRuleId`, `locale`, `isDemoActive`, `palette`, `previewEventKind` as `internal`, add `@State var showAiArchitectSheet: Bool = false`, mount `aiArchitectHeaderButton`, `webhookAiAuditorDrawer(rule: rule)`, and `.sheet(isPresented: $showAiArchitectSheet) { webhookAiArchitectSheet }`.
   - In `WebhookNotifierStudioSheetView+AiArchitect.swift`: wire `webhookStore.upsertRule(...)` for both **Auto-Harden Rule** and **Apply Compiled Rule Draft**, plus sheet presentation.
   - In `WebhookAiAuditorDrawerView.swift`: compact Atelier inline card showing privacy score, top findings, 1-click **Auto-Harden**, and **AI Bilingual Architect** trigger.
   - In `WebhookAiArchitectSheetView.swift`: 3-tab Atelier studio (`NL Rule Compiler`, `Bilingual Alert Localizer`, `Privacy & PII Audit`) wired to real `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` + SQLite cache (`getTranslationCache`/`setTranslationCache`), active glossary terms, live visual alert card preview + sanitized JSON payload + Copy actions, and instant `--demo` fixtures.

## Fast Zero-Compile Mode Rules (MANDATORY)
- **DO NOT** write any unit test files in this non-verification round.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Carefully self-check Swift 6 imports (`PlumeModels`, `PlumeAppCore`, `PlumeProductivityKit`, `PlumeClient`), access control, exact `WebhookRule` / `WebhookNotifierStore` / `PlumeAPIClient` signatures, EN/ZH key parity, and keep every file strictly ≤ 800 lines before committing.
