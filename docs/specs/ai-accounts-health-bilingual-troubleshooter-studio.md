# Accounts Health & Multi-Provider Auth AI Bilingual Troubleshooter Studio

## Problem Statement
Settings → Accounts (`SettingsView+Accounts.swift`) manages all connected email accounts across Gmail OAuth, Microsoft Graph, iCloud IMAP/SMTP, Fastmail JMAP, QQ/163, and custom enterprise servers. While Plume Mail has a Sync & Storage Doctor in Settings → Connection and Sync Activity Forensics for sync logs, users in Settings → Accounts still lack an account-centric AI troubleshooter for:
1. Auditing multi-account authentication & configuration hygiene (OAuth2 vs. legacy password IMAP, disabled accounts, missing signatures, custom proxy routing, provider-specific pitfalls);
2. Decoding cryptic provider login/protocol errors (`AUTHENTICATIONFAILED`, `XOAUTH2 expired`, `AADSTS65001`, `STARTTLS handshake`, `QQ/163 IMAP 授权码失效`, port `993`/`465`/`587` conflicts) into clear EN/ZH step-by-step repair checklists;
3. Drafting a **zero-secret-leakage bilingual IT / Mail Admin support ticket** in EN/ZH/JA/KO/FR/DE/ES ready to copy or launch in Compose.

## Goals
- Create a pure-Swift multi-account auth posture analyzer, provider error decoder, and zero-secret IT ticket generator in `PlumePrivacyKit` (`AccountHealthAiModels.swift`, `AccountHealthAiEngine.swift`, `AccountHealthAiL10n.swift`).
- Mount a clean `AccountHealthAiSettingsCardView(store: store)` in `AccountsSettingsTab` (`SettingsView+Accounts.swift`, keeping the diff to ≤ 10 lines so the file stays ≤ 740 lines).
- Power deep bilingual diagnosis, provider repair playbooks, and cross-language IT tickets through `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")` with a rich deterministic local/demo analyzer so `--demo` and offline mode work immediately and realistically.
- Enforce a deterministic **Secret & Credential Leak Guard** (`AccountHealthAiEngine.evaluateSecretGuard`) that detects and strips passwords, OAuth Bearer tokens, app-specific passwords, and API keys (`sk-`, `ghp_`, `eyJ...`, `password=...`, etc.) before any AI prompt or outgoing IT escalation email is copied or handed to Compose.

## Design
### 1. Domain Kit (`PlumePrivacyKit`)
- **`AccountHealthAiModels.swift`**:
  - `AccountHealthRiskSeverity`: `.healthy`, `.advisory`, `.warning`, `.critical`.
  - `AccountHealthFinding`: `id`, `accountId`, `accountDisplayName`, `emailAddress`, `providerLabel`, `protocolBadge` (humanized display string — never raw `imap_smtp` token!), `severity`, `title`, `summary`, `recommendedSteps: [String]`.
  - `AccountErrorPreset`: `.imapAuthFailed`, `.oauthTokenExpired`, `.graphAdminConsent`, `.qqAuthCodeInvalid`, `.starttlsPortMismatch`, `.proxyTimeout` with realistic raw error snippets users can one-click load or replace with pasted errors.
  - `AccountErrorDiagnosis`: `errorCategory`, `plainExplanation`, `providerPortalSteps: [String]`, `recommendedPortsAndTls`, `confidenceNote`, `source` (`.ai` / `.localFallback`).
  - `AccountItTicketLanguage`: `.en`, `.zhHans`, `.ja`, `.ko`, `.fr`, `.de`, `.es` with `translationTargetLanguage: TranslationTargetLanguage` mapping.
  - `AccountSecretLeakGuardResult`: `detectedPatterns: [String]`, `isClean: Bool`.
  - `AccountItEscalationDraft`: `language`, `subject`, `body`, `redactedSummaryTable`, `secretGuard: AccountSecretLeakGuardResult`, `source`.
  - `AccountHealthAuditReport`: `overallScore: Int` (0–100), `healthyCount`, `attentionCount`, `findings: [AccountHealthFinding]`, `executiveSummary`, `source`.
- **`AccountHealthAiEngine.swift`**:
  - `humanizedProtocolLabel(_ protocolType: AccountProtocol, localeCode: String) -> String`: clean localized display (`IMAP / SMTP`, `Gmail API (OAuth)`, `Microsoft Graph`, `JMAP`) — never raw snake_case tokens.
  - `redactSecrets(in text: String) -> String` & `evaluateSecretGuard(in text: String) -> AccountSecretLeakGuardResult`: detects and scrubs common token/password/API-key patterns before sending error snippets to AI or handing IT drafts to Compose.
  - `buildDeterministicAudit(accounts: [AccountInfo], presets: [ProviderPreset], localeCode: String, isDemo: Bool) -> AccountHealthAuditReport`: analyzes account protocols, enabled state, signature completeness, proxy routing, and known provider auth nuances (in `--demo`, produces crisp, accurate multi-account posture insights matching the demo accounts).
  - `buildAuditPrompt(accounts:localeCode:)`, `parseAuditResponse(rawText:fallback:)`: strict JSON prompt & fence-tolerant parser for `ai.complete_text`.
  - `buildErrorDiagnosisPrompt(rawError:account:localeCode:)`, `parseErrorDiagnosisResponse(rawText:fallback:)`, `buildDeterministicErrorDiagnosis(rawError:account:localeCode:)`: always scrubs secrets from `rawError` BEFORE building the AI prompt!
  - `buildItTicketPrompt(report:diagnosis:targetLanguage:localeCode:)`, `parseItTicketResponse(rawText:fallback:)`, `buildDeterministicItTicket(report:diagnosis:targetLanguage:localeCode:)`: produces a structured bilingual IT support email with automatic `evaluateSecretGuard` check.
- **`AccountHealthAiL10n.swift`**: complete EN and ZH-Hans key dictionary (`acct_health_ai.*`) with 100% key parity.

### 2. Privacy UI (`PlumePrivacyUI` + tiny mount in `SettingsView+Accounts.swift`)
- **`AccountHealthAiSettingsCardView.swift`**:
  - `package struct AccountHealthAiSettingsCardView: View` using `SettingsSectionCard`, displaying an inline `AccountHealthAiDrawerView` summary (health score capsule, humanized protocol badges, top finding highlight, and buttons to run live AI Audit or open the full Troubleshooter Studio sheet).
  - Ensure all badge/card layouts wrap cleanly and look razor-sharp at 756px Settings width in both Light and Dark themes (high visual craft, crisp borders, zero raw protocol tokens, zero clipped pills).
- **`AccountHealthAiDrawerView.swift`**:
  - Compact inline Atelier summary card inside Settings → Accounts showing overall score ring/pill, healthy vs. attention counts, top actionable finding, and quick-launch chips ("Auth Audit", "Decode Error", "IT Ticket").
- **`AccountHealthAiStudioSheetView.swift`**:
  - `820 × 600` Atelier studio sheet with 3 tabs:
    1. **Auth & Posture Audit**: per-account findings cards with severity badge, humanized protocol label, plain bilingual explanation, and actionable checklist + "Run Live AI Audit" button (`store.client.aiCompleteText(...)`).
    2. **Error Code Bilingual Doctor**: account selector, quick-load preset error chips (`AUTHENTICATIONFAILED`, `XOAUTH2`, `AADSTS65001`, `QQ 授权码`, `STARTTLS`), free-text error paste editor (with automatic Secret Redaction badge), and live AI bilingual diagnosis card with exact portal steps & port/TLS specs.
    3. **IT Escalation Ticket**: language selector (`EN` / `ZH` / `JA` / `KO` / `FR` / `DE` / `ES`), live AI draft generation, Secret Leak Guard badge (with one-click "Scrub Secrets" if user manually typed a sensitive string), Copy Ticket, and "Open in Compose" (populating `store.composeState` cleanly and honoring `ComposeSignatureHelper`).
- **`SettingsView+Accounts.swift`**:
  - Mount `AccountHealthAiSettingsCardView(store: store)` right beneath the accounts list card inside `AccountsSettingsTab` (~5 lines added, total file ≤ 735 lines).

## Non-Goals
- Do not touch `StorageAndSyncHealthView*`, `SyncStorageAiDoctor*`, `SyncActivity*`, `AppStore.swift`, `Models.swift`, or any Rust crate.
- Never transmit raw passwords, OAuth tokens, or API keys in AI prompts or generated IT tickets.
- Fast-dev zero-compile mode: do not write unit tests or run build/test/line-check commands.
