# Compose Pre-flight Send Guard

## Problem Statement

Sending an email with a forgotten attachment, accidentally replying to external domains with internal material, blasting a large recipient list, or pasting an API key / private key / credit card number into the body is one of the most costly mistakes for heavy email users. While Plume Mail already provides a post-send Undo Window, catching high-risk mistakes *before* enqueueing the message prevents embarrassment and accidental data leaks altogether.

## Solution

Add a deterministic, zero-latency **Compose Pre-flight Send Guard** inside `ComposeWindowView` backed by a pure-Swift analyzer (`ComposePreflightGuard`) and `UserDefaults`-persisted user policy (`ComposePreflightPolicy`).

As the user writes, Plume evaluates five local, privacy-preserving checks (no cloud calls, no third-party dependencies):
1. **Forgotten Attachment**: Detects EN/ZH attachment intent phrases (e.g., "attached", "see attached", "附件", "见附件", "随信附上") while stripping quoted reply lines (`> ...`) and email signatures (`-- \n...`) to eliminate false positives.
2. **Sensitive Secret / PII Leak**: Detects common leaked secrets (OpenAI/Anthropic/GitHub/AWS API keys, PEM private key blocks, Bearer/JWT tokens, Luhn-valid credit card numbers, Chinese Resident ID numbers) and displays a *redacted* preview snippet so secrets are never echoed in full.
3. **External Domain Recipients**: Compares the selected sender account's corporate/custom domain against `To`/`Cc`/`Bcc` recipient domains (ignoring noisy freemail-to-freemail pairs by default) and flags external domains clearly.
4. **Large Recipient Group**: Warns when total `To + Cc + Bcc` recipients reach or exceed a configurable threshold (default `5`).
5. **Empty Subject**: Soft reminder when sending with a blank subject line.

Findings appear as a compact, non-intrusive pre-flight pill/strip in the compose footer (with a quick rules settings popover to toggle individual checks). Clicking **Send** or **Schedule Send** when any enabled warning is active opens a clean **Pre-flight Guard Confirmation Sheet** offering one-click recovery actions (e.g., *Attach File*, *Review & Edit*) or *Send Anyway*.

## User Stories

1. As a busy professional, I want Plume to warn me if my email body mentions "attached" or "见附件" when I haven't attached any files, so that I stop sending awkward follow-up emails.
2. As a user replying to a long thread, I want forgotten-attachment detection to ignore quoted reply text (`> ...`) and my signature block, so that I don't get false warnings from what the other person wrote.
3. As an engineer or finance user, I want Plume to catch accidentally pasted API keys, private keys, JWTs, or credit card numbers before sending, so that I don't leak sensitive credentials over email.
4. As a corporate user, I want Plume to flag when I am emailing recipients outside my sender account's organization domain, so that I don't accidentally send internal drafts externally.
5. As a user replying to a large group, I want a warning when my email addresses 5 or more recipients, so that I avoid accidental Reply-All blasts.
6. As a user who wants control over noise, I want to toggle individual pre-flight checks on or off right from the compose window and have my preferences persisted across launches.
7. As a bilingual user, I want all pre-flight warnings, rule names, buttons, and tooltips rendered cleanly in both English and Simplified Chinese (`en` and `zh-Hans`).

## Implementation Decisions

- **Pure-Swift Analyzer & Persisted Policy (`PlumeModels`)**:
  - Create `ComposePreflightGuard` with a pure function `evaluate(input: ComposePreflightInput, policy: ComposePreflightPolicy) -> [ComposePreflightWarning]` for deterministic, zero-I/O unit testing.
  - Define `ComposePreflightSeverity` (`critical` for secrets, `warning` for forgotten attachment / external domain / large group, `info` for empty subject) and `ComposePreflightKind`.
  - Persist `ComposePreflightPolicy` as JSON in `UserDefaults` under key `plume.compose.preflight.policy` (following the same lightweight local persistence pattern as `ReaderPreferences`), with sensible defaults (all checks enabled, `largeRecipientThreshold = 5`, freemail domains excluded from external-domain noise).
  - Implement a self-contained EN/ZH localization helper (`ComposePreflightL10n`) keyed by `localeCode` (`zh-Hans` / `en`) with a unit test guaranteeing 100% key parity and zero missing translations.
- **SwiftUI Compose Integration (`PlumeApp`)**:
  - Create `ComposePreflightView` containing:
    - A compact footer status badge/strip showing active warning count and highest severity tint (only visible when warnings exist, plus a subtle shield button to open the Pre-flight Rules popover).
    - A Pre-flight Rules popover allowing users to toggle each check and adjust the large-recipient threshold with instant persistence.
    - A Pre-flight Confirmation Sheet shown when clicking Send / Schedule Send while active warnings exist, listing each warning with severity badge, redacted detail, and targeted quick action (*Attach File* when forgotten attachment is triggered, *Back to Edit*, or *Send Anyway*).
  - Wire into `ComposeWindowView` so both immediate Send (`⌘↩`) and Scheduled Send pass through the pre-flight gate, and works immediately in `--demo` mode.

## Testing Decisions

- **Swift Unit Tests (`ComposePreflightTests`)**:
  - Forgotten attachment detection for EN & ZH phrases; verify quoted lines (`> attached`) and signature blocks (`-- \nattached`) do NOT trigger false positives; verify presence of an attachment suppresses the warning.
  - Secret/PII detection for `sk-...`, `ghp_...`, `AKIA...`, PEM private keys, Luhn-valid vs invalid card numbers; verify preview strings are always redacted.
  - External domain detection: corporate sender -> external recipient triggers warning; same corporate domain does not; freemail sender -> freemail recipient does not.
  - Large recipient count threshold boundary (`4` vs `5` recipients) and empty subject check.
  - `ComposePreflightPolicy` `UserDefaults` save/load round-trip and EN/ZH localization parity.
- **Visual QA**: Verify the compose window footer warning strip, rules popover, and pre-send guard sheet in `--demo` mode using the Zero-Hijack Peekaboo combo + `decision-gate` (`ui-qa`).

## Out of Scope

- Cloud/LLM-based tone or DLP scanning (all checks run 100% locally in <1ms).
- Attachment binary content scanning (e.g., OCR inside PDFs or unzipping archives).
- Server-side SMTP gateway enforcement.

## Further Notes

- Redacted previews for sensitive matches must show at most the first 4 and last 2 characters (e.g., `sk-a••••9f`) so secrets are never exposed in logs or screenshots.
- Keep the compose footer uncluttered when there are zero warnings (only a subtle shield toggle button).
