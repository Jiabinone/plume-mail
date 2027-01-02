# AI Tracker Surveillance Bilingual Auditor & Cross-Language Privacy Opt-Out Studio

## Background & Problem
`TrackerRadarSheetView` (`Settings → Privacy → Tracker Radar`) attributes blocked remote tracking pixels to vendor networks (`ESP`, `Marketing Automation`, `Sales Spy Pixel`, `Analytics / Ad Retargeting`) and shows an A–F exposure grade. However, users still struggle to act on raw hostnames like `open.salesloft.com` or `liadm.com`:
1. They cannot immediately tell **what behavioral profiling data** (read timestamps, IP geolocation, device fingerprint, cross-sender ad retargeting) a cluster of blocked trackers is harvesting, or which domains warrant strict `blocked` vs `suspicious` vs benign `trusted` transactional allowlist policies.
2. When dealing with international SaaS vendors, ad-tech brokers, or overseas sales reps, users lack a fast way to draft legally grounded, culturally calibrated **cross-language privacy opt-out / anti-tracking objection emails** (GDPR Art. 21, CCPA/CPRA, PIPL, or polite vendor opt-out) with live back-translation verification.

## Goals
1. **AI Surveillance Risk Bilingual Forensic Auditor (`TrackerRadarAiAuditorDrawerView`)**:
   - Collapsible Atelier AI drawer inside `TrackerRadarSheetView` analyzing the active `TrackerRadarReport` (top blocked hosts, vendor rollups, category breakdown, and existing `DomainTrustPolicy` entries).
   - Uses Plume's real Responses API client path (`store.client.aiDraftReply` with `aiTranslateText` fallback when mailbox has no anchor messages) + SQLite KV cache (`tracker_radar_ai:<fnv1a>:<lang>`) to produce:
     - **Bilingual Executive Surveillance Brief** (plain-language risk diagnosis & behavioral profiling breakdown in user's selected output language, with optional EN/ZH bilingual toggle).
     - **Top Profiling Vectors**: structured cards explaining *what* is being tracked (e.g., Sales Open-Rate Spy Pixels, Cross-Site Ad Retargeting, Bulk Marketing Telemetry) and severity.
     - **Actionable One-Click Domain Policy Recommendations**: maps specific high-risk tracker hosts/domains to recommended `DomainTrustLevel` (`.blocked`, `.suspicious`, `.trusted`) with rationale and an **Apply Policy** / **Apply All High-Risk Blocks** action wired directly to `TrackerRadarSheetView`'s existing `onApplyDomainPolicy(domain, level)` callback!
     - **Vendor-Specific Privacy Advisories** with a direct **Draft Opt-Out Notice** button that opens `TrackerRadarAiOptOutSheetView` pre-targeted to that vendor/host.
2. **Cross-Language Privacy Opt-Out & Tracking Objection Studio (`TrackerRadarAiOptOutSheetView`)**:
   - Dedicated modal sheet (`820×580`) allowing the user to pick any vendor/host from the radar report, select a **Regulatory Framework / Tone** (`gdprArt21Objection`, `ccpaCpraOptOut`, `piplConsentWithdrawal`, `politeTrackingRemoval`), and pick any of the 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`).
   - Generates a formal, ready-to-send Subject + Body via Responses API (cached in SQLite KV `tracker_optout_ai:<fnv1a>:<lang>:<framework>`), plus **Live Back-Translation Verification** into the user's UI language so the user knows the exact legal phrasing before sending.
   - **Host & Evidence Fact Guard**: deterministically verifies that the targeted vendor name, exact tracker hostname(s), and observed hit/message counts are faithfully cited without hallucinated domains.
   - One-click **Copy Subject & Body** or **Open in Compose** (`store.prepareNewCompose()`, populating `store.composeState.to`, `subject`, `body`, `suggestedTranslateLanguage`, and opening `openWindow(id: "compose")`).
3. **Offline `--demo` & AI-Disabled Support**:
   - In `--demo` mode (or when viewing demo radar data), runs deterministic rich bilingual forensic audit & multi-language opt-out templates with zero network calls.
   - Outside `--demo` when cloud AI is disabled, provides a deterministic heuristic audit + policy recommendations + template opt-out fallback alongside an inline Settings → AI CTA.

## Architecture & Module Boundaries
- **`PlumePrivacyKit` (Pure Swift, `public`, `Sendable`)**:
  - `TrackerRadarAiModels.swift`: `TrackerOptOutFramework`, `TrackerAiProfilingVector`, `TrackerAiPolicyRecommendation`, `TrackerAiAuditReport`, `TrackerAiOptOutDraft`, `TrackerAiEvidenceGuardReport`.
  - `TrackerRadarAiEngine.swift`: FNV-1a cache key builders, compact radar digest builder (bounded to top 16 hosts / top 10 vendors), Responses API JSON prompt builders (audit & opt-out draft), tolerant JSON/fence extractor, `verifyEvidencePreservation(host:vendorName:blockedCount:subject:body:)`, deterministic `heuristicAudit(report:localeCode:)` and `heuristicOptOutDraft(...)`, and rich `--demo` fixtures.
  - `TrackerRadarAiL10n.swift`: Complete `en` and `zh-Hans` string tables with 100% key parity.
- **`PlumePrivacyUI` (SwiftUI, `package` / internal)**:
  - `TrackerRadarSheetView.swift`: Minimal additions—add **AI Privacy Auditor** and **Opt-Out Studio** trigger buttons in `headerBar` / `footerBar`, render collapsible `TrackerRadarAiAuditorDrawerView`, and present `TrackerRadarAiOptOutSheetView` sheet. Keep well under 520 lines.
  - `TrackerRadarSheetView+AiAuditor.swift`: Orchestrates AI audit execution, SQLite KV cache lookup/write, one-click & batch `onApplyDomainPolicy` application with busy-state feedback, and opening the opt-out studio pre-scoped to any selected host/vendor.
  - `TrackerRadarAiAuditorDrawerView.swift`: Compact Atelier drawer showing bilingual surveillance summary, profiling vector cards, one-click policy recommendation rows (with applied checkmark state), and quick opt-out triggers.
  - `TrackerRadarAiOptOutSheetView.swift`: Dual-pane 820×580 studio with host/vendor selector, regulatory framework picker, 7-language target selector, editable Subject/Body, live Back-Translation Verification panel, Evidence Fact Guard status strip, Copy, and Open in Compose handoff.

## Constraints & Redlines
- Zero third-party Swift dependencies.
- Every `.swift` file ≤ 800 lines.
- No hardcoded API keys or secrets.
- Full EN & ZH-Hans L10n parity, Light/Dark Atelier theme tokens, and `PlumeMotion` reduced-motion support.
