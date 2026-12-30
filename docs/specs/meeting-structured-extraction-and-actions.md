# Local Zero-Token Meeting & Schedule Extraction Cards (Video Links, Meeting IDs, Passcodes & One-Click ICS Export)

## Problem Statement

Plume Mail's local Structured Entity Extraction Cards already surface bills/invoices, parcel tracking numbers, and flight/train itineraries with zero AI tokens. However, a huge share of daily work emails are **meeting invitations and schedule notices** containing Zoom, Google Meet, Microsoft Teams, Webex, Tencent Meeting (腾讯会议), Feishu/Lark (飞书会议), or DingTalk links, meeting IDs, passcodes, and scheduled times—often **without** an attached RFC 5545 `.ics` file. Users have to scan through long email threads to copy a meeting ID, passcode, or join link, or manually create a calendar event.

## Solution

Extend Plume Mail's deterministic, zero-token local extraction engine and Atelier card UI with a **Meeting & Schedule** entity type (`StructuredEntityKind.meeting`):
- **Deterministic Local Meeting Extractor**: Recognize verified HTTPS video-conferencing links (Zoom, Google Meet, Microsoft Teams, Webex, Tencent Meeting, Feishu/Lark, DingTalk), 9–11 digit meeting IDs (e.g., `腾讯会议：123-456-789` / `Meeting ID: 987 6543 2100`), passcodes/PINs, scheduled date/time windows (EN & ZH), and meeting locations from plain text or HTML fallback.
- **Anti-Phishing & Anti-False-Positive Gating**: Strictly allow only verified HTTPS meeting hosts (rejecting `http://`, `javascript:`, punycode/lookalike domains, and marketing/newsletter unsubscribe links), and require corroborating meeting signals (verified platform link OR meeting keyword + meeting ID/schedule) so ordinary emails never trigger noisy cards.
- **One-Click Copy & Local `.ics` Export**: Render a refined Atelier Meeting Card in `StructuredEntityCardView` displaying platform badge, title/time/location, meeting ID & passcode pills with one-click copy + instant visual feedback, safe "Open Link" / "Copy Link", and a pure-Swift local RFC 5545 `MeetingICSGenerator` so users can save a `.ics` calendar file even when the email had no calendar attachment.

## User Stories

1. As a busy professional receiving Zoom, Google Meet, Teams, Tencent Meeting, or Feishu links in plain emails, I want a structured Meeting Card at the top of the message showing the platform, time, meeting ID, and passcode at a glance.
2. As a user joining a call in 30 seconds, I want one-click Copy buttons for the Meeting Link, Meeting ID, and Passcode with immediate "Copied" confirmation so I do not have to highlight text carefully.
3. As a user receiving a meeting email without an `.ics` attachment, I want a one-click "Export .ics" action on the Meeting Card that generates a valid RFC 5545 `.ics` file locally so I can add it to Apple Calendar immediately.
4. As a security-conscious user, I want the Meeting Card to strictly validate HTTPS meeting URLs against a verified platform host allowlist so phishing or spoofed lookalike links are never promoted as trusted join buttons.
5. As a user receiving newsletters or promotional webinars, I want false-positive gating so generic marketing emails do not clutter my reader with bogus meeting cards.
6. As a user in `--demo` mode, I want the existing demo meeting email (`Q1 产品架构评审会 / Q1 Architecture Review` with Zoom link & schedule) to immediately showcase the Meeting Card in both Light/Dark and EN/ZH.
7. As a bilingual user, I want all platform labels, field names, copy confirmations, and ICS export labels to have 100% EN/ZH localization parity in `StructuredEntityL10n`.

## Implementation Decisions

- **Domain Models & Extractor (`StructuredEntityExtractor`)**:
  - Add `.meeting` to `StructuredEntityKind` and define `MeetingPlatform` (`zoom`, `googleMeet`, `microsoftTeams`, `webex`, `tencentMeeting`, `feishu`, `dingTalk`, `generic`) and `MeetingEntity` (`platform`, `title`, `meetingUrl`, `meetingCode`, `passcode`, `scheduledTimeText`, `location`).
  - Implement strict host allowlist validation (`MeetingURLValidator`): require `https` scheme, reject userinfo (`user@host`), reject punycode (`xn--`), and match exact or subdomain suffix against verified conferencing domains (`zoom.us`, `meet.google.com`, `teams.microsoft.com`, `teams.live.com`, `webex.com`, `meeting.tencent.com`, `voovmeeting.com`, `vc.feishu.cn`, `vc.larksuite.com`, `meeting.dingtalk.com`).
  - Extract meeting IDs (e.g., Zoom `/j/98765432100`, Tencent `123-456-789` / `会议号：...`, `Meeting ID: ...`), passcodes (`密码`/`Passcode`/`PIN`), time ranges (EN & ZH full-width `：` / `–` / `-`), and locations with bounded input scanning (preserving existing large-HTML truncation safety).
  - Add `MeetingICSGenerator` (pure Foundation, zero third-party deps) producing RFC 5545 compliant `VCALENDAR` / `VEVENT` text with proper CRLF line endings, RFC 5545 text escaping (`\\`, `\,`, `\;`, `\n`), and 75-octet line folding.
  - Extend `StructuredEntityL10n` with all Meeting Card keys in both EN and ZH (100% key and format-specifier parity).
- **Atelier Card UI (`StructuredEntityCardView`)**:
  - Add rendering for `.meeting(MeetingEntity)` matching the exact Atelier visual grammar of Bill, Parcel, and Travel cards (soft tinted platform icon badge, title/time/location metadata, monospaced Meeting ID & Passcode chips with one-click copy + instant checkmark feedback, and "Copy Link" / "Save .ics" action via `NSSavePanel`).
  - Respect `accessibilityReduceMotion` and existing collapse/hide `StructuredEntityPreferences`.

## Testing Decisions

- **Swift Unit Tests (`MeetingEntityExtractionTests`)**:
  - Test extraction across Zoom, Google Meet, Microsoft Teams, Tencent Meeting (CN with full-width punctuation `：` / `–`), Feishu, and plain-text meeting ID + passcode emails.
  - Test HTML-only fallback extraction and large-body bounding.
  - Test security/anti-spoofing rejection (`http://zoom.us/...`, `https://zoom.us.evil.com/j/123`, `https://xn--zoom-9ja.us/j/123`, `javascript:alert(1)`, `https://user@zoom.us/j/123`).
  - Test anti-false-positive gating (ordinary newsletters, order receipts, OTP codes produce zero meeting entities).
  - Test `MeetingICSGenerator` output validity (CRLF endings, escaped special chars, required `BEGIN:VCALENDAR` / `BEGIN:VEVENT` / `UID` / `DTSTAMP` / `SUMMARY` / `URL` fields).
  - Test `StructuredEntityL10n` 100% EN/ZH parity across all existing and new keys.
- **Visual QA**:
  - Zero-Hijack Peekaboo capture of the Meeting Entity Card on the `--demo` meeting email across Light/Dark & EN/ZH, scored by `decision-gate` (`ui-qa`).

## Out of Scope

- Writing directly into macOS EventKit calendars via TCC prompts (one-click `.ics` export opens/saves cleanly without requiring extra macOS Calendar privacy permissions).
- Remote AI/LLM extraction (strictly 0-token local deterministic extraction).

## Further Notes

- Zero third-party Swift dependencies (`apple/Package.swift` unchanged).
- `MessageDetailView` already invokes `StructuredEntityExtractor.extract(from:)` and renders `StructuredEntityCardView`, so no edits to `MessageDetailView.swift`, `AppStore.swift`, or `Localizable.strings` are required.
