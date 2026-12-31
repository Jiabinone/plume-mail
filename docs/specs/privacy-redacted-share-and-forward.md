# Spec: Privacy Redacted Share & Safe Forward（隐私脱敏工作室）

## Problem Statement

Heavy email users frequently need to forward a thread to a teammate, paste an email excerpt into Slack/Linear/an AI assistant, or archive a Markdown snapshot — while manually hunting down and deleting sensitive PII and credentials (API keys, Bearer tokens, OTP verification codes, bank/credit card numbers, phone numbers, email addresses, ID numbers, and internal IPv4 addresses). Doing this manually is slow and error-prone, risking accidental data leaks.

## Solution

Add a 100% local, zero-dependency **PII & Secret Redaction Studio** accessible directly from the email detail Export & Share menu (`Redact & Share` / `脱敏分享与安全转发`):

1. **Deterministic Local Redaction Engine (`MessageRedactionEngine.swift`)**:
   - Scans subject and message text body locally (zero network / zero LLM calls) across 7 high-signal sensitive categories:
     1. `secret` — API keys & tokens (`sk-...`, `ghp_...`, `github_pat_...`, `AKIA...`, `xox[baprs]-...`, JWTs, `Bearer <token>`).
     2. `otpCode` — 4–8 digit verification codes appearing near EN/ZH OTP context (`code`, `OTP`, `验证码`, `动态码`, etc.).
     3. `paymentCard` — 13–19 digit card numbers validated with the Luhn checksum algorithm (eliminating order-number false positives).
     4. `phone` — Mainland China mobile (`+86 1[3-9]...`), US/North America, and international formatted phone numbers.
     5. `email` — RFC-style email addresses.
     6. `governmentId` — 18-digit CN Resident ID (with format validation) and US SSN (`XXX-XX-XXXX`).
     7. `ipAddress` — IPv4 addresses (`0-255` octet bounds).
   - Resolves overlapping matches deterministically (highest priority / longest span wins).
   - Supports 3 redaction styles: `.labeledTag` (`[REDACTED:PHONE]`), `.bullets` (`••••••••`), and `.partialLast4` (`••••1234` for cards/phones/IDs, fallback to labeled tag for secrets).
   - Supports per-category toggles and per-finding opt-out checkboxes.
   - Generates clean redacted plain text, redacted Markdown (with redacted header metadata), and safe-forward body text.
2. **Self-Contained Localization (`MessageRedactionL10n.swift`)**:
   - 100% EN / ZH-Hans parity for all categories, redaction styles, sheet labels, zero-finding safe state, and copy/export toasts.
3. **Plume Atelier Redaction Studio Sheet (`MessageRedactionSheetView.swift`)**:
   - Compact summary header showing total detected sensitive items and active redacted count.
   - Category toggle pills (with match badges) + redaction style segmented picker + `Redacted Preview | Highlighted Original` view toggle.
   - Scrollable preview pane + collapsible detected-items checklist (so users can uncheck a specific email/phone they want to keep visible).
   - 3 one-click output actions:
     - **Copy Redacted Markdown** (copies to `NSPasteboard` with toast confirmation)
     - **Export Redacted `.md`** (`NSSavePanel` writing UTF-8 `.md`)
     - **Safe Forward** (opens Plume's native Compose window pre-filled with `Fwd: <redacted subject>` and the redacted body via `store.openCompose(...)`).
4. **Minimal Integration (`MessageDetailView+Controls.swift`, `MessageDetailView+Header.swift`, `MessageDetailView+Redaction.swift`)**:
   - Adds a single `Redact & Share…` / `隐私脱敏分享…` menu item inside `PrintExportToolbarMenuButton` (`MessageDetailView+Controls.swift`, 462 lines) and presents `MessageRedactionSheetView` via a dedicated extension `MessageDetailView+Redaction.swift`, adding fewer than 15 lines to `MessageDetailView+Header.swift` (keeping it well under 800 lines).

## User Stories

1. As a privacy-conscious user forwarding an invoice or support email, I want Plume Mail to automatically detect and mask phone numbers, card numbers, emails, OTPs, and API keys locally so I never leak sensitive data.
2. As a developer sharing an error/alert email with a colleague or AI tool, I want to preview what will be redacted, toggle specific categories or individual items, and copy redacted Markdown in one click.
3. As a user needing to forward a sanitized email, I want a **Safe Forward** button that opens Plume's compose window pre-filled with the redacted content.

## Testing Decisions

- Unit test `MessageRedactionEngine` and `MessageRedactionL10n` in `apple/Tests/PlumeModelsTests/MessageRedactionEngineTests.swift`:
  - All 7 detector categories (including Luhn valid vs invalid card numbers, CN & US phones, API keys/JWTs, OTP context guard, overlap resolution).
  - All 3 masking styles (`.labeledTag`, `.bullets`, `.partialLast4`).
  - Category disabling and individual finding opt-out.
  - Redacted Markdown & Safe Forward formatting.
  - 100% EN/ZH localization parity.
- Visual QA via Zero-Hijack Peekaboo combo on `--view unified_inbox` (opening the Export menu / Redaction Studio sheet in Light & Dark, EN & ZH) scored with `decision-gate`.

## Out of Scope

- Image/PDF pixel-level OCR redaction (text/Markdown/Forward redaction only).
- Cloud/AI-based PII detection (must remain 100% offline deterministic).
