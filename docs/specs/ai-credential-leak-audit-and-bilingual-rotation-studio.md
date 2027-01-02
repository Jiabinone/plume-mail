# AI Credential Leak Blast-Radius Auditor & Bilingual Rotation/Notice Studio

## 1. Problem & Opportunity
`CredentialLeakRadarSheetView` scans local email threads for exposed API keys, AWS/Stripe/OpenAI tokens, database URLs, JWTs, SSH/private keys, and plaintext passwords using local regex detectors. However, once secrets are flagged, users still face three critical bottlenecks:
1. **Alert Fatigue vs Real Risk**: Regex hits mix real production keys with documentation examples, expired staging tokens, and placeholder strings—users don't immediately know which ones carry P0 blast radius.
2. **Action Gap**: Users need provider-specific rotation & revocation steps (what console/CLI command to run, which audit logs to inspect) explained clearly in their working language.
3. **Cross-Language Incident Communication**: Alerting an overseas vendor, external contractor, or colleague who accidentally emailed a credential—without accidentally echoing the leaked secret back over email—is delicate and error-prone.

This feature adds a **Zero-Raw-Secret AI Blast-Radius Auditor, Bilingual Rotation Playbook Generator, and Safe Cross-Language Incident Notice Studio** to `CredentialLeakRadarSheetView`.

## 2. Security & Privacy Architecture (Zero-Raw-Secret Guarantee)
- **Deterministic Pre-AI Secret Shield (`CredentialLeakAiEngine.buildRedactedAuditPayload`)**:
  - **NEVER** transmits raw credentials, unmasked tokens, or raw email bodies to any AI endpoint.
  - Only sends: finding ID, `category`, `severity`, `providerLabel`, deterministic short hash prefix (`fingerprint.prefix(8)`), `maskedPreview` (already masked), sender domain, email date, and a short context excerpt strictly scrubbed through `CredentialLeakEngine` patterns + high-entropy token redaction (`[REDACTED_SECRET]`).
- **Mandatory Outbound Zero-Secret-Echo Guard (`CredentialLeakAiEngine.verifyZeroSecretEcho`)**:
  - Scans every AI-generated rotation playbook and outbound incident email (subject + body) against both the finding's token patterns and `CredentialLeakEngine` detectors to confirm **zero raw secret or high-entropy credential-like string** leaked into the draft.
  - Displays a prominent green **"Zero-Secret-Echo Verified"** shield pill; if any suspicious token pattern appears, blocks one-click Copy / Open in Compose until redacted or explicitly cleaned via a one-click **"Scrub Echoed Tokens"** button.

## 3. User Experience & Capabilities

### 3.1 AI Blast-Radius & False-Positive Audit Drawer (`CredentialLeakAiAuditDrawerView`)
- **Entry Point**: Compact Atelier sparkle toggle button (`AI Risk Audit` / `AI 风险鉴证`) in `CredentialLeakRadarSheetView`'s header bar.
- **Structured AI Output (`CredentialLeakAiAuditReport`)**:
  - **Overall Exposure Verdict**: `criticalExposure`, `elevatedRisk`, `mostlyNoise`, `clean`.
  - **Executive Security Summary**: Plain-language overview in user's chosen language (7 `TranslationTargetLanguage` options).
  - **Per-Finding AI Assessments (`CredentialLeakAiFindingAssessment`)** keyed by `fingerprint`:
    - **Classification**: `likelyLiveCredential`, `needsVerification`, `likelyPlaceholder` (with confidence score `0.0...1.0`).
    - **Urgency Tier**: `immediateP0`, `urgent24h`, `standardReview`.
    - **Blast Radius Explanation**: Specific scope/impact in plain EN/ZH (e.g., cloud billing/IAM takeover, payment webhook forgery, DB exfiltration).
    - **Provider Rotation Playbook**: 3–4 ordered concrete steps (revoke key, rotate secret, inspect access logs, purge email).
  - **Row-Level Integration**: Each finding card in `CredentialLeakRadarSheetView` gains compact AI classification/urgency badges and a one-line blast-radius rationale when an AI audit is active, plus a **"Rotation & Notice"** sparkle action button.
  - **One-Click Noise Triage**: Optional **"Dismiss AI-Flagged Placeholders"** button that marks `likelyPlaceholder` active findings as `.dismissed` via `leakStore` (fully reversible from the Dismissed tab).
  - **Caching & Glossary**: Caches serialized report in SQLite KV (`cred_ai_audit:<fnv1a>:<lang>:<glossaryFp>`, 12h TTL; never persists demo fixtures) and respects `TranslationGlossaryStore.shared`.

### 3.2 Cross-Language Security Notice & Rotation Studio (`CredentialLeakAiNoticeSheetView`)
- **Entry Point**: Per-finding **"Rotation & Notice"** button on each row or from the AI Audit Drawer.
- **Two-Panel / Tabbed Atelier Layout**:
  - **Rotation Playbook Strip**: Displays the finding's masked preview, category, blast-radius note, and interactive checkable rotation steps (plus one-click **"Mark Finding as Rotated"** synced directly back to `leakStore`).
  - **Bilingual Incident Notice Composer**:
    - **Intents** (`CredentialLeakNoticeIntent`): `senderRevokeAlert`, `vendorKeyRevocation`, `secOpsEscalation`, `colleagueSafeChannelReminder`.
    - **Tones** (`CredentialLeakNoticeTone`): `urgentDirect`, `professionalCalm`, `formalCompliance`.
    - **Target Language**: 7 `TranslationTargetLanguage` choices with auto-detection from sender/subject cues.
    - Generates concise, zero-secret incident email via Responses API (`store.client.aiDraftReply` anchored to `finding.messageId` or first mailbox message, with `aiTranslateText` fallback when empty) + **Back-Translation Verification** (`aiTranslateText`) + **Zero-Secret-Echo Guard**.
    - Actions: Copy Draft, **Scrub Any Flagged Token**, **Open in Compose** (`store.prepareNewCompose()` + `openWindow(id: "compose")`), and Copy Playbook Markdown.

### 3.3 Offline `--demo` Showcase
- Seamlessly integrates with `CredentialLeakEngine.demoShowcaseFindings`, providing realistic EN/ZH-Hans blast-radius verdicts (e.g., live AWS/OpenAI key vs staging placeholder), provider-specific rotation checklists, bilingual incident notices, back-translations, and verified Zero-Secret-Echo badges offline.

## 4. Architecture & Module Boundaries
- **Pure Domain Layer (`PlumePrivacyKit`, depends only on `PlumeModels`)**:
  - `CredentialLeakAiModels.swift`: Sendable/Codable models for audit report, finding assessments, rotation steps, notice intents/tones/drafts, Zero-Secret-Echo verification result, and cache envelope.
  - `CredentialLeakAiEngine.swift`: Pre-AI Secret Redaction Shield, FNV-1a cache key & TTL helper, Responses API prompt builders (with Glossary), fault-tolerant JSON parser + deterministic heuristic fallback, Zero-Secret-Echo Guard + auto-scrubber, Markdown playbook exporter, and `--demo` fixtures.
  - `CredentialLeakAiL10n.swift`: Complete EN & ZH-Hans string tables with 100% key parity.
- **UI Layer (`PlumePrivacyUI`)**:
  - `CredentialLeakRadarSheetView.swift` (currently 645 lines): Minimal wiring (<= 55 lines added: `@State` hooks, header AI Audit toggle, collapsible drawer slot, per-row AI verdict pills & "Rotation & Notice" button, `.sheet(item: $activeNoticeFinding)` binding) keeping file <= 710 lines.
  - `CredentialLeakRadarSheetView+AiAudit.swift`: Live Responses API orchestration, SQLite caching, Glossary injection, batch placeholder dismissal, and status sync.
  - `CredentialLeakAiAuditDrawerView.swift`: Compact Plume Atelier collapsible audit card with Zero-Raw-Secret Shield badge, overall risk banner, language switcher, filterable P0/placeholder breakdown, Copy Markdown, and disabled-AI Settings CTA.
  - `CredentialLeakAiNoticeSheetView.swift`: 760x580 modal studio combining interactive rotation checklist, cross-language notice generator, Back-Translation Verification, Zero-Secret-Echo Guard, and Open in Compose.

## 5. Non-Goals & Redlines
- Do NOT touch `TrackersHub*`, `ServiceFootprint*`, `CredentialLeakEngine.swift`, `PlumeModels`, `PlumeAppCore`, or Rust crates.
- NEVER transmit raw unmasked credentials to AI; NEVER include real API keys in code or fixtures (use clearly synthetic demo prefixes like `demo_key_redacted_...`).
- Every file strictly <= 800 lines; Swift 6 strict concurrency; zero third-party packages.
