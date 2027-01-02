# AI Bounce/NDR Bilingual Forensics & Recovery Studio

## 1. Problem & Opportunity
When an outbound email bounces, mail servers return cryptic English-only RFC 3464 / RFC 3463 DSN diagnostics (`550 5.7.26 Unauthenticated email from example.com is not accepted due to domain's DMARC policy`, `550 5.1.1 User unknown`, `452 4.2.2 Over quota`, `552 5.3.4 Message size exceeds fixed maximum`, `421 4.7.0 Greylisted`). Today `BounceDiagnosticCardView` (inline in the reader) and `BounceRecoverySheetView` (cross-mailbox recovery radar) parse raw status codes deterministically, but users still struggle to understand *who* is at fault (sender DNS/SPF/DKIM/DMARC vs. recipient typo vs. remote mailbox quota vs. blocklist), what exact fix to run, and how to write a clear cross-language escalation to IT/Postmaster or an alternative-channel outreach note to the recipient.

## 2. Goals
1. **AI Bounce/NDR Bilingual Forensic Decoder (`BounceAiForensicsDrawerView`)** integrated into `BounceRecoverySheetView` and accessible directly from inline `BounceDiagnosticCardView`:
   - Supports all 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), 2 explanation perspectives (`plainLanguageUser`, `mailAdminDns`), and `TranslationGlossaryStore` glossary injection.
   - Calls live Responses API via `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` (anchored to the bounce message ID or first mailbox message, with `aiTranslateText` fallback), backed by SQLite KV caching (`bounce_ai_forensic:<fnv1a64>`, 7-day TTL, skipping demo samples).
   - Produces structured bilingual forensics:
     - Root-Cause Owner (`recipientInvalid`, `recipientQuota`, `senderAuthDmarc`, `senderReputationBlocklist`, `messageSizeOrAttachment`, `transientGreylistServer`) + Retryability verdict (`doNotRetrySuppress`, `retryAfterDelay`, `fixDnsThenRetry`, `verifyAddressAndResend`).
     - Plain-language explanation in target language + optional bilingual counterpart summary.
     - Ranked recovery checklist (`stepTitle`, `actionDetail`, `commandOrDnsRecord: String?`) with one-click copy for DNS/SPF/DKIM/DMARC lookup commands (`dig TXT _dmarc...`) or suggested address typo fixes.
     - Batch/mailbox-level pattern summary when invoked inside `BounceRecoverySheetView` across multiple bounce items (e.g., spotting domain-wide DMARC misconfiguration vs. isolated invalid addresses).
2. **AI Bilingual Recovery Outreach & IT Escalation Studio (`BounceAiOutreachSheetView`)**:
   - Accessible from BOTH inline `BounceDiagnosticCardView` (in `MessageDetailView`) AND `BounceRecoverySheetView`!
   - Generates localized recovery emails/messages in 4 operational modes:
     - `recipientVerifyAlternate` (Verify Email / Alternate Contact Outreach — e.g. via colleague or secondary address)
     - `postmasterDnsEscalation` (IT / Postmaster SPF·DKIM·DMARC & Blocklist Escalation Ticket)
     - `resendReducedSize` (Resend Notice with Cloud Link / Reduced Attachment)
     - `internalOpsIncidentSummary` (Bilingual Ops / Team Delivery Incident Summary)
   - **SMTP & Recipient Fact Guard (`verifyBounceFactPreservation`)**: verifies exact SMTP status code (`550`), RFC 3463 enhanced code (`5.7.26`), remote MTA hostname, failed recipient address, and original subject survive intact in escalation drafts; flags any missing forensic token with one-click insert.
   - **Mother-Tongue Back-Translation Verification**: displays a verified back-translation in the user's UI locale alongside the editable target-language draft.
   - **One-Click Compose Handoff & Copy**: pre-fills `store.composeState` and opens Compose (`openWindow(id: "compose")`), or copies Markdown/plain text for Slack/ticket escalation.
3. **Offline `--demo` Showcase & Full EN/ZH-Hans Parity**:
   - Rich deterministic offline forensic reports & bilingual outreach templates for `--demo` bounce items (`hardBounce`, `policyBlock`, `mailboxFull`, `softBounce`) in both `zh-Hans` and `en`.
   - Zero third-party Swift dependencies; every `.swift` file ≤ 800 lines.

## 3. Architecture & Data Flow
- **`PlumePrivacyKit` (pure logic, zero SwiftUI)**:
  - `BounceAiForensicsModels.swift`: `BounceAiAudience`, `BounceAiRootCauseOwner`, `BounceAiRetryVerdict`, `BounceAiOutreachIntent`, `BounceAiRecoveryStep`, `BounceAiForensicReport`, `BounceAiFactGuardResult`, `BounceAiOutreachDraft`, `BounceAiCacheEnvelope`.
  - `BounceAiForensicsL10n.swift`: 1:1 symmetric `en` / `zh-Hans` localization dictionary (`bounce_ai.*`).
  - `BounceAiForensicsEngine.swift`:
    - Deterministic FNV-1a 64-bit cache key (`bounce_ai_forensic:<hash>`).
    - Deterministic RFC 3463 + SMTP diagnostic classifier & DNS command generator (`dig TXT _dmarc.<domain>`, typo domain detector like `gmial.com` → `gmail.com`).
    - Strict-JSON prompt builders (with `TranslationGlossaryStore` glossary injection) + tolerant JSON parser with deterministic fallback.
    - `verifyBounceFactPreservation(item:draftText:intent:)` guarding SMTP codes, enhanced codes, MTA host, and failed recipient.
    - `buildForensicMarkdown(item:report:localeCode:)`.
    - Rich `--demo` bilingual fixtures for single-item & batch bounce diagnosis and all 4 outreach intents.
- **`PlumePrivacyUI` (reusable views across Reader + Recovery Hub)**:
  - `BounceAiForensicsDrawerView.swift`: `package struct` collapsible Atelier forensic drawer displaying root-cause owner pill, retryability badge, bilingual explanation, copyable DNS/CLI remediation steps, and "Draft Bilingual Outreach / Escalation" CTA.
  - `BounceAiOutreachSheetView.swift`: `package struct` 720×560 sheet supporting 4 intents, 7 target languages, editable Subject/Body, Mother-Tongue Back-Translation pane, Forensic Fact Guard badges, Copy, and Open in Compose.
  - `BounceDiagnosticCardView.swift` (323 lines) + `BounceDiagnosticCardView+AiForensics.swift`: adds a compact `AI Forensic Decode` / `AI Recovery Draft` pill button in `actionRow`, inline expandable forensic summary strip, and `.sheet` presenting `BounceAiOutreachSheetView`.
- **`PlumeApp` integration**:
  - `BounceRecoverySheetView.swift` (707 lines — keep surgical edits ≤ 35 lines → ≤ 742 lines!) + `BounceRecoverySheetView+AiForensics.swift`: adds `AI Forensics` sparkles toggle in `headerBar`, mounts `BounceAiForensicsDrawerView` for the selected/top bounce item (plus batch pattern digest), and presents `BounceAiOutreachSheetView` as a `.sheet`.

## 4. Non-Goals & Constraints
- Do not touch `CredentialLeak*` files (in-flight) or `BounceRecoveryEngine.swift` / `BounceRecoveryModels.swift`.
- Keep every `.swift` file ≤ 800 lines (`BounceRecoverySheetView.swift` ≤ 750 lines).
