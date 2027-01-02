# AI Mailbox Security & Domain Trust Posture Strategist and Bilingual IT/Vendor Compliance Studio

## Background & Problem
`PrivacyPolicyDashboardView` (`Settings → Privacy`, `PlumePrivacyUI`) aggregates three independent local security datasets:
1. `SecurityAuditReport` (overall score `0..100`, grade `A`–`F`, `authFailureCount`, `punycodeCount`, `highRiskCount`, `blockedDomainHits`, `suspiciousDomainHits`, and up to 30 `SecurityAuditFinding` entries),
2. `PrivacyShieldStats` (`totalTrackersBlocked`, `messagesScanned`, `topTrackerHosts`), and
3. `DomainTrustPolicy` rules (`trusted`, `suspicious`, `blocked` domains).

While `TrackerRadarSheetView` audits tracker pixels and `AiSecurityForensicSheetView` inspects a single message's headers, users currently have **no holistic mailbox-level AI security posture strategist**:
- Policy contradictions go unnoticed (e.g., a domain currently marked `trusted` while generating SPF/DKIM/DMARC `authFailureCount` or punycode alerts in `SecurityAuditReport`, or repeated high-risk sender domains that still lack a `blocked`/`suspicious` trust policy).
- Non-technical users and cross-border teams struggle to translate technical mail-auth findings (`SPF fail`, `DKIM mismatch`, `DMARC none`, `IDN punycode lookalike`) into plain bilingual action plans or formal cross-language vendor/IT notices.

## Goals
1. **AI Mailbox Security & Domain Trust Posture Strategist Drawer (`SecurityPostureAiDrawerView`)**:
   - Collapsible Atelier AI card placed directly inside `PrivacyPolicyDashboardView` (between `SecurityAuditCardView` and `privacyShieldOverviewCard`, immediately visible on `--open-settings privacy`), cached in SQLite KV (`security_posture_ai:<fnv1a>:<lang>`) with 24h TTL.
   - Cross-correlates `SecurityAuditReport` + `DomainTrustPolicy` list + `PrivacyShieldStats` via Plume's live Responses API (`/responses`) path (`store.client.aiDraftReply` with `aiTranslateText` fallback when mailbox has no anchor message) to produce:
     - **Bilingual Executive Posture Summary & Priority Grade**: plain-language diagnosis of mailbox authentication health, spoofing/punycode exposure, and trust-policy hygiene, with optional EN/ZH bilingual toggle.
     - **Policy Contradiction & Hardening Recommendations**: highlights concrete gaps (e.g. `trusted` domain with auth failures, unblocked repeat high-risk domains, stale `suspicious` entries) with **one-click Apply Policy (`Block` / `Mark Suspicious` / `Trust`)** and **Apply All Recommended Blocks** buttons wired directly to `PrivacyPolicyDashboardView`'s existing `applyAuditRemediation(domain:level:)`!
     - **Plain-Language Technical Risk Glossary Chips**: decodes observed technical categories (`SPF/DKIM/DMARC`, `Punycode/Homograph`, `Spoofed Sender`, `Policy Conflict`) in crisp bilingual prose.
2. **Bilingual IT Escalation, Vendor DMARC Fix & Compliance Attestation Studio (`SecurityPostureAiComplianceSheetView`, `820×600`)**:
   - Dedicated modal studio supporting 3 real-world cross-language security communication intents (`vendorAuthFixRequest` asking an overseas supplier/partner to fix broken SPF/DKIM/DMARC records, `itSecurityIncidentBrief` escalating spoofed/punycode domains to corporate IT/SOC, and `executiveComplianceAttestation` summarizing local mailbox privacy & zero-tracking posture for audits/leadership), across all 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) and 3 tones (`formal`, `urgent`, `collaborative`).
   - Generates editable Subject + Body via Responses API (cached via SQLite KV `security_compliance_ai:<fnv1a>:<lang>:<intent>:<tone>`), plus **Live Back-Translation Verification** into the user's UI language.
   - **Zero-Leak Domain & Finding Fact Guard**: deterministically verifies that (a) the targeted domain(s), audit grade/score, and observed finding counts are preserved accurately, AND (b) private user `DomainTrustPolicy.note` comments or unrelated internal mailbox subjects are **never leaked** into outbound vendor/IT notices!
   - One-click **Copy Bilingual Report** and **Open in Compose** (`store.prepareNewCompose()`, populating `store.composeState.to`, `subject`, `body`, `suggestedTranslateLanguage`, and calling `openWindow(id: "compose")`).
3. **Offline `--demo` & AI-Disabled Support**:
   - In `--demo` mode (including when `auditReport` has sparse/empty findings), supplies realistic deterministic bilingual security posture audits, policy contradiction examples, and 7-language vendor DMARC / IT escalation drafts with zero network calls.
   - Outside `--demo` when cloud AI is disabled, runs a deterministic local contradiction & hardening analyzer (`heuristicAudit`) + template compliance drafts alongside an inline Settings → AI CTA.

## Architecture & Module Boundaries
- **`PlumePrivacyKit` (Pure Swift, `public`, `Sendable`)**:
  - `SecurityPostureAiModels.swift`: `SecurityPostureAiUrgency`, `SecurityPostureAiActionKind`, `SecurityPostureAiPolicyAction`, `SecurityPostureAiConflict`, `SecurityPostureAiReport`, `SecurityComplianceIntent`, `SecurityComplianceTone`, `SecurityComplianceDraft`, `SecurityComplianceFactGuardItem`, `SecurityComplianceFactGuardReport`.
  - `SecurityPostureAiEngine.swift`: FNV-1a 64-bit stable fingerprint & SQLite KV cache key builders + 24h TTL envelope, bounded posture digest builder (audit score/grade/summary + top 12 findings + up to 20 domain trust policies + privacy stats—deliberately excluding private `policy.note` strings from outbound draft prompts), Responses API strict-JSON prompt builders, tolerant JSON/fence parser, `detectPolicyContradictions(report:policies:)`, `verifyZeroLeakFactGuard(targetDomains:report:privateNotes:subject:body:)`, deterministic `heuristicAudit(...)` & `heuristicComplianceDraft(...)`, and rich `--demo` fixtures.
  - `SecurityPostureAiL10n.swift`: Complete `en` and `zh-Hans` dictionaries with 100% key parity.
- **`PlumePrivacyUI` (SwiftUI, `package` / internal)**:
  - `PrivacyPolicyDashboardView.swift` (currently 658 lines — keep ≤ 715 lines): Add `@Environment(\.openWindow) var openWindow`, promote `auditReport`, `stats`, `policies`, `busyDomains`, `isDemoActive`, `effectiveStats`, `applyAuditRemediation(domain:level:)` to internal access for `+AiStrategist.swift`, add minimal `@State` hooks for the AI posture strategist & compliance sheet, render `aiSecurityPostureSection` inside the top-level `VStack`, and attach `.sheet(isPresented: $showAiComplianceSheet)`.
  - `PrivacyPolicyDashboardView+AiStrategist.swift`: Orchestrates AI posture analysis, SQLite KV cache lookup/write, live Responses API invocation (`aiDraftReply` with `aiTranslateText` fallback), one-click & batch domain remediation via `applyAuditRemediation`, and Compose handoff (`store.prepareNewCompose()` + `openWindow(id: "compose")`).
  - `SecurityPostureAiDrawerView.swift`: Compact Atelier `SettingsSectionCard`-aligned drawer showing AI posture header, bilingual executive summary (with EN/ZH toggle), Policy Contradiction alert strip, 1-click Domain Hardening rows (showing busy spinner & applied checkmark state), Refresh, and **Compliance & Vendor Studio** trigger.
  - `SecurityPostureAiComplianceSheetView.swift`: Dual-pane 820×600 studio with intent/tone pickers, domain target selector (from findings or policies), 7-language `TranslationTargetLanguage` picker, editable Subject/Body, live Back-Translation Verification panel, Zero-Leak Domain Fact Guard strip (verifying required facts AND zero private-note leakage), Copy Bilingual Report, and Open in Compose.

## Constraints & Redlines
- Zero third-party Swift dependencies.
- Every `.swift` file **≤ 800 lines**.
- Swift 6 strict concurrency (`Sendable`, `@MainActor`).
- No hardcoded API keys or secrets.
- Full EN & ZH-Hans L10n parity, Light/Dark Atelier tokens, and `PlumeMotion` reduced-motion support.
