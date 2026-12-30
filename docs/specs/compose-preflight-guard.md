# Compose Pre-flight Send Guard

## Problem Statement

Sending an email with a forgotten attachment, accidentally replying to external domains with internal material, blasting a large recipient list, or pasting an API key / private key / credit card number into the body is one of the most costly mistakes for heavy email users. While Plume Mail already provides a post-send Undo Window, catching high-risk mistakes *before* enqueueing the message prevents embarrassment and accidental data leaks altogether.

## Solution

Add a deterministic, zero-latency **Compose Pre-flight Send Guard** inside `ComposeWindowView` backed by a pure-Swift analyzer (`ComposePreflightGuard`) and persisted user policy (`ComposePreflightPolicy`).

As the user writes, Plume evaluates five local, privacy-preserving checks (no cloud calls, no third-party dependencies):
1. **Forgotten Attachment**: Detects EN/ZH attachment intent phrases (e.g., "attached", "see attached", "attachment", "附件", "见附件", "随信附上") while stripping quoted reply lines (`> ...`) and email signatures (`-- \n...`) to eliminate false positives, and suppresses the warning when at least one attachment is present.
2. **Sensitive Secret / PII Leak**: Detects common leaked secrets (OpenAI/Anthropic/GitHub/AWS API keys, PEM private key blocks, Bearer/JWT tokens, Luhn-valid credit card numbers, Chinese Resident ID numbers with checksum validation) and displays a *redacted* preview snippet so secrets are never echoed in full.
3. **External Domain Recipients**: Compares the selected sender account's corporate/custom domain against `To`/`Cc`/`Bcc` recipient domains (ignoring freemail-to-freemail pairs by default, and supporting RFC 5322 `"Name" <user@domain>` parsing) and flags external domains clearly.
4. **Large Recipient Group**: Warns when total unique `To + Cc + Bcc` recipients reach or exceed a configurable threshold (default `5`).
5. **Empty Subject**: Soft reminder when sending with a blank subject line.

Findings appear as a compact, non-intrusive pre-flight badge in the compose footer (preserving the 660px single-row footer bar alongside Markdown and Draft Recovery controls) with a quick rules settings popover to toggle individual checks. Clicking **Send** (`⌘↩`) or confirming **Schedule Send** when any enabled warning is active opens a clean **Pre-flight Guard Confirmation Sheet** offering targeted recovery actions (*Attach File* when forgotten attachment is triggered, *Back to Edit*, or *Send Anyway*).

## User Stories

1. As a busy professional, I want Plume to warn me if my email body mentions "attached" or "见附件" when I haven't attached any files, so that I stop sending awkward follow-up emails.
2. As a user replying to a long thread, I want forgotten-attachment detection to ignore quoted reply text (`> ...`) and my signature block, so that I don't get false warnings from what the other person wrote.
3. As an engineer or finance user, I want Plume to catch accidentally pasted API keys, private keys, JWTs, credit card numbers, or Chinese Resident IDs before sending, so that I don't leak sensitive credentials over email.
4. As a corporate user, I want Plume to flag when I am emailing recipients outside my sender account's organization domain, so that I don't accidentally send internal drafts externally.
5. As a user replying to a large group, I want a warning when my email addresses 5 or more recipients, so that I avoid accidental Reply-All blasts.
6. As a user who wants control over noise, I want to toggle individual pre-flight checks on or off and adjust the recipient threshold right from the compose window, with preferences persisted across launches (and isolated in `--demo` mode so real preferences stay untouched).
7. As a bilingual user, I want all pre-flight warnings, rule names, buttons, and tooltips rendered cleanly in both English and Simplified Chinese (`en` and `zh-Hans`) without layout clipping at default 660px compose window width.

## Implementation Decisions

- **Pure-Swift Analyzer & Persisted Policy (`PlumeModels`)**:
  - Create `ComposePreflightGuard` with a pure function `evaluate(input: ComposePreflightInput, policy: ComposePreflightPolicy) -> [ComposePreflightWarning]` for deterministic, zero-I/O unit testing.
  - Define `ComposePreflightSeverity` (`critical` for secrets, `warning` for forgotten attachment / external domain / large group, `info` for empty subject) and `ComposePreflightKind`.
  - Redaction rule: sensitive match previews must show at most the first 4 and last 2 characters (`sk-a••••9f`), or pure `••••` for short tokens, and never echo full secrets.
  - Persist `ComposePreflightPolicy` as JSON in `UserDefaults` under key `plume.compose.preflight.policy` (clamping `largeRecipientThreshold` to `2...50`, with in-memory isolation when running in `--demo` mode).
  - Implement a self-contained EN/ZH localization helper (`ComposePreflightL10n`) keyed by `localeCode` (`zh-Hans` / `en`) with a unit test guaranteeing 100% key and format-placeholder parity.
- **SwiftUI Compose Integration (`PlumeApp`)**:
  - Create `ComposePreflightView` containing:
    - A compact footer status button/pill showing a subtle shield icon when clean and a compact warning count pill tinted by highest severity when warnings exist (strictly single-line, no wrapping or overflow at 660px width).
    - A Pre-flight Rules popover allowing users to toggle each check and adjust the large-recipient threshold with instant persistence.
    - A Pre-flight Confirmation Sheet shown when clicking Send / Schedule Send while active warnings exist, listing each warning with severity badge, redacted detail, and targeted quick action (*Attach File* when forgotten attachment is triggered, *Back to Edit*, or *Send Anyway*).
  - Wire into `ComposeWindowView` so both immediate Send (`⌘↩`) and Scheduled Send pass through the pre-flight gate, respecting `accessibilityReduceMotion` and working out-of-the-box in `--demo` mode.

## Testing Decisions

- **Swift Unit Tests (`ComposePreflightTests`)**:
  - Forgotten attachment detection for EN & ZH phrases; verify quoted lines (`> attached`) and signature blocks (`-- \nattached`) do NOT trigger false positives; verify presence of an attachment suppresses the warning.
  - Secret/PII detection for `sk-...`, `ghp_...`, `AKIA...`, PEM private keys, JWT/Bearer tokens, Luhn-valid vs invalid card numbers, and valid vs invalid Chinese Resident IDs; verify preview strings are always redacted and never contain raw secrets.
  - External domain detection: corporate sender -> external recipient triggers warning; same corporate domain does not; freemail sender -> freemail recipient does not; RFC 5322 quoted display names parse cleanly.
  - Large recipient count threshold boundary (`4` vs `5` recipients, deduplicating repeated addresses) and empty subject check.
  - `ComposePreflightPolicy` `UserDefaults` save/load round-trip, threshold clamping, and 100% EN/ZH `ComposePreflightL10n` key & placeholder parity.
- **Visual QA**: Verify the compose window footer warning badge, rules popover, and pre-send guard sheet in `--demo` mode across Light/Dark and EN/ZH using the Zero-Hijack Peekaboo combo + `decision-gate` (`ui-qa`).

## Out of Scope

- Cloud/LLM-based tone or DLP scanning (all checks run 100% locally in <1ms).
- Attachment binary content scanning (e.g., OCR inside PDFs or unzipping archives).
- Server-side SMTP gateway enforcement.

## Further Notes

- Zero third-party Swift dependencies; pure Swift Foundation + SwiftUI only.
- Keep the compose footer uncluttered when there are zero warnings so the 660px default window remains balanced and legible.
