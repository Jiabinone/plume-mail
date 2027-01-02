# AI Security & BEC/Phishing Forensic Explainer Studio

## Problem & Motivation
Plume Mail's local Security Shield already detects SPF/DKIM/DMARC failures, Reply-To mismatches, mismatched display-vs-target links, punycode/homograph domains, and tracker hosts. However, when a user receives a suspicious foreign-language email (such as an English PayPal credential lure, a BEC invoice/wire-change request, or a fake overseas logistics alert), static technical pills alone do not explain:
1. *What* the attacker is actually trying to trick the user into doing (social engineering intent & psychological triggers) in the user's own language.
2. *Which exact phrases* in the foreign email are manipulative, with instant plain-language translation.
3. *How* to verify the request safely out-of-band without replying to the attacker or clicking a poisoned link.

## Product Solution
Add an end-to-end **AI Security & BEC/Phishing Forensic Explainer Studio** accessible directly from both `securityWarningBanner` and `securityShieldPopoverContent` in `MessageDetailView+Security.swift`:
- **Two Always-Discoverable Entry Points**:
  1. Prominent compact **"AI Forensic Audit" / "AI 鉴证拆解"** pill inside the header of `securityWarningBanner` (immediately visible on high/caution risk emails such as the seeded phishing demo message).
  2. **"AI Forensic Audit" / "AI 鉴证拆解"** button inside `securityShieldPopoverContent` so users can audit *any* email on demand, including clean external emails or subtle BEC wire/payment requests that pass SPF/DKIM.
- **Real AI Forensic Analysis + Cross-Language Scam Decoding**:
  - Calls daemon AI (`store.client.aiDraftReply` with a strict structured JSON forensic prompt over Responses API + SQLite `translation.cache_get`/`set` keyed by `sec_forensic:<msgId>:<uiLocale>`) feeding in sender/Reply-To headers, SPF/DKIM/DMARC status, mismatched links, punycode signals, domain policy, and sanitized email text.
  - Produces a structured **Bilingual Forensic Report**:
    - **Executive Verdict & Risk Score (0–100)**: `safe`, `caution`, `likelyPhishing`, `highRiskBec` with a crisp plain-language summary in the user's UI language (`zh-Hans` or `en`).
    - **Social Engineering Tactic Dissection**: Tags detected tactics (Authority Impersonation, Artificial Urgency, Link/Domain Spoofing, Payment/Bank Redirect, Credential Harvesting, Attachment Lure) paired with **Exact Quoted Evidence Snippets + Instant Translation** into the user's UI language.
    - **Plain-Language Technical Signal Translator**: Converts cryptic auth/header evidence (`SPF fail`, `Reply-To mismatch`, `Display host ≠ target host`, `Punycode`) into human-readable impact statements.
    - **Safe Action Checklist & Copyable Out-of-Band Verification Script**: Concrete step-by-step defensive advice + a ready-to-copy bilingual message for confirming via Slack/Teams/Phone/SMS without replying to the suspicious email.
- **Direct Security Action Closure**:
  - One-click **Mark Domain Suspicious**, **Block Domain**, or **Trust Domain** buttons inside the sheet footer wired directly to the existing domain security policy RPC (`store.client.setDomainSecurityPolicy` + detail reload).
  - One-click **Copy Forensic Report (Markdown)** and **Copy Out-of-Band Check Script**.

## Architecture & Module Boundaries
- **`PlumePrivacyKit`** (depends only on `PlumeModels`):
  - `AiSecurityForensicModels.swift`: `AiForensicVerdict`, `AiSocialEngineeringTactic`, `AiForensicEvidenceQuote`, `AiTechnicalSignalExplanation`, `AiSecurityForensicReport`.
  - `AiSecurityForensicEngine.swift`: Structured forensic prompt builder (injecting `MessageDetail.security` signals, mismatched links, auth results, and truncated body), resilient JSON / code-fence parser, deterministic baseline technical-signal translator (so even fallback mode provides clear explanations), SQLite cache key helper, Markdown report serializer, and rich `--demo` offline fixtures (distinct reports for high-risk phishing like PayPal lure, caution external email, and verified safe email in both `en` and `zh-Hans`).
  - `AiSecurityForensicL10n.swift`: Complete `en` and `zh-Hans` localization tables with 100% key parity.
- **`PlumePrivacyUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumePrivacyKit`):
  - `AiSecurityForensicTriggerView.swift`: Self-contained trigger button (supporting `.bannerPill` and `.popoverRow` styles) owning `@State private var showSheet = false` and presenting `AiSecurityForensicSheetView` so `MessageDetailView.swift` needs zero new stored properties.
  - `AiSecurityForensicSheetView.swift`: 780×580 Atelier forensic sheet with verdict hero card & score ring/meter, tactic cards with quoted foreign phrase + translation, technical signal plain-language cards, safe verification checklist + copyable out-of-band script card, and domain policy action footer.
- **`PlumeApp`**:
  - `MessageDetailView+Security.swift`: Imports `PlumePrivacyUI` and `PlumePrivacyKit`, places `AiSecurityForensicTriggerView` in `securityWarningBanner` header and `securityShieldPopoverContent`.

## Offline `--demo` & Graceful Degradation
- Under `--demo`, inspects `detail.security` and message content to produce deterministic, realistic forensic breakdowns (e.g., dissecting the PayPal mismatched-link phishing message with English quote + Chinese translation + out-of-band check script) without touching UserDefaults or network.
- Outside `--demo`, if AI is disabled or fails, displays a clean localized fallback combining deterministic local technical-signal explanations with a Retry button.

## Hard Constraints
- Zero third-party Swift packages.
- All production files strictly ≤ 800 lines (`MessageDetailView+Security.swift` is 581 lines; keep additions minimal ≤ 45 lines).
- Fast-dev mode: no unit tests written or executed; verify with `bash scripts/check-file-lines.sh` and fast `swift build`.
