# Outbound Link AI Bilingual Destination Auditor, Tracker-Param Decoder & Safe-Click Clearance Studio

## Background & Problem
Plume Mail's Reader Outbound Link Inspector (`MessageLinkInspectorPopoverView`) already extracts all HTTP(S) links, strips tracking parameters, and flags static heuristics (`mismatchedDisplayHost`, `punycodeHost`, `urlShortener`, `insecureHttp`). However, when a user receives a foreign-language vendor invoice, login alert, or partnership email packed with 5–12 obfuscated redirect links and cryptic query parameters (`mc_eid`, `mkt_tok`, `redirect_uri`, base64 tokens), static badges cannot explain **what each link actually leads to**, **whether the anchor text misrepresents the destination**, **what personal data the query parameters expose**, or **how to politely verify a suspicious link with the sender in the sender's own language**—all without ever making a risky network request to the untrusted URL.

## Goals
1. **Zero-Network Privacy-Safe Link Forensics Engine (`PlumeReaderKit`)**:
   - Never fetches, resolves, or pings external URLs. Purely inspects `MessageLinkAuditSummary`, sender domain, subject, and body excerpt locally + via Plume's configured AI engine.
   - Deep local signal extraction per link:
     - Sender-domain vs. link-host brand/domain mismatch detection
     - Nested redirect parameter extraction (`redirect`, `url`, `next`, `continue`, `return_to`, `target`, `dest`)
     - Query parameter PII / identity leak classifier (detects email literals, base64/hex identity hashes, `mc_eid`, `mkt_tok`, `uid`, `token`, `session`, `utm_*`)
     - Sensitive action-path classifier (`/login`, `/signin`, `/oauth`, `/verify`, `/reset`, `/billing`, `/invoice`, `/download`)
     - Punycode / IDN homograph & non-HTTPS warnings
2. **Inline AI Forensic Strip in `MessageLinkInspectorPopoverView` + Full Bilingual Clearance Sheet (`LinkInspectorAiAuditSheetView`)**:
   - Adds a compact AI Auditor trigger pill & inline `LinkInspectorAiDrawerView` inside `MessageLinkInspectorPopoverView` showing:
     - Overall clearance verdict (`Safe to Open`, `Verify First`, `Suspicious`, `Do Not Click`)
     - Top red flag & privacy-exposure count in the user's UI language
     - One-click launch into `LinkInspectorAiAuditSheetView`
   - Inside `LinkInspectorAiAuditSheetView`:
     - **Live AI Semantic Audit** (calling `store.client.aiDraftReply` / `store.client.aiTranslateText` via Responses API with active `TranslationGlossaryStore` entries and 6h SQLite KV cache `link_audit_ai_v1:<fnv1a64>`):
       - Per-link **Clearance Verdict**, **Destination & Intent Summary**, **Anchor-vs-Target Alignment Check**, **Query Parameter Privacy Explanation**, and **Safe Alternative Action** (e.g., "Visit `billing.example.com` directly in your browser instead of clicking the redirect link").
     - **Side-by-Side Bilingual Mode**: switchable target translation language so international teams can read link safety verdicts in both UI language and a collaborator's language.
     - **Cross-Language Out-of-Band Verification Reply Composer**:
       - Generates a polite, culturally-calibrated reply in the sender's language (auto-detected from subject/body via `NaturalLanguage`, overridable) asking the sender to confirm the suspicious/ambiguous link via an official domain—**strictly defanging/redacting raw suspicious URLs (`hxxps://...`) so the reply never echoes clickable phishing links!**
       - Includes **Back-Translation into UI language**, **Fact Guard** (preserving domain names, invoice/reference numbers, amounts, and glossary terms), one-click **Open in Compose**, and **Copy Bilingual Security Report (Markdown)** for IT/SecOps.
3. **Rich `--demo` Showcase & EN/ZH Localization Parity**:
   - Complete EN & ZH-Hans strings in `LinkInspectorAiL10n`.
   - Rich multilingual `--demo` fixtures so opening the Link Inspector in `--demo --view unified_inbox` immediately presents vivid bilingual link forensic breakdowns and safe verification drafts.

## Architecture & Module Boundaries
- **`PlumeReaderKit`** (depends only on `PlumeModels`):
  - `LinkInspectorAiModels.swift`: `LinkClearanceVerdict`, `LinkPiiExposureKind`, `LinkLocalForensicSignal`, `LinkAiItemAudit`, `LinkAuditBilingualReport`, `LinkVerificationReplyTone`, `LinkVerificationDraftResult`, `LinkFactGuardReport`, `LinkInspectorAiCacheEnvelope`.
  - `LinkInspectorAiL10n.swift`: Full EN & ZH-Hans dictionary and formatting helpers.
  - `LinkInspectorAiEngine.swift`: Pure Foundation + `NaturalLanguage` local link forensics, URL defanging (`hxxps://`), FNV-1a cache key & 6h TTL coding, Responses API prompt builders, resilient JSON/text parsers, Fact Guard verifier, Markdown security report builder, and `--demo` fixtures.
- **`PlumeReaderUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`):
  - `LinkInspectorAiDrawerView.swift`: Compact inline AI safety summary card rendered inside the popover.
  - `LinkInspectorAiAuditSheetView.swift`: Full 780x620 Atelier forensic sheet with per-link bilingual audit cards, parameter leak pills, side-by-side translation toggle, and cross-language sender verification reply lab.
  - `MessageLinkInspectorPopoverView+AiAuditor.swift`: Extension adding AI Auditor trigger pill, inline drawer section, and sheet presentation.
  - `MessageLinkInspectorPopoverView.swift`: Minimal ≤ 25-line hook adding optional defaulted properties (`store: AppStore? = nil`, `messageId: String = ""`, `senderAddress: String = ""`, `bodyExcerpt: String = ""`, `onOpenVerificationCompose: ((String, String) -> Void)? = nil`) and mounting the AI trigger & drawer.
- **`PlumeApp`**:
  - `MessageDetailView+Outline.swift`: Minimal ≤ 10-line update passing `store: store`, `messageId: detail.summary.id`, `senderAddress: detail.summary.from.address`, `bodyExcerpt: String(detail.textBody.prefix(2000))`, and `onOpenVerificationCompose` (opens Compose window pre-filled as reply to sender with signature) into `MessageLinkInspectorPopoverView`.

## Non-Goals & Redlines
- **Zero external HTTP requests** to inspected URLs (strictly privacy-safe offline + AI text analysis).
- No third-party Swift packages; no Rust changes required.
- Keep every file ≤ 800 lines (`MessageLinkInspectorPopoverView.swift` ~525 lines, `MessageDetailView+Outline.swift` ~275 lines, every new file ≤ 720 lines).
- Do not overlap with `AiSecurityForensicSheetView` or `TrackerRadarSheetView`.
