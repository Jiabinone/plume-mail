# 01: Local Zero-Token Meeting & Schedule Extraction Cards (Video Links, Meeting IDs, Passcodes & One-Click ICS Export)

**What to build:** Extend Plume Mail's zero-token local Structured Entity Extraction engine and Atelier card UI to extract meetings and video calls (Zoom, Google Meet, Microsoft Teams, Webex, Tencent Meeting, Feishu/Lark, DingTalk) with verified HTTPS anti-spoofing validation, one-click Copy Link / Meeting ID / Passcode, and pure-local RFC 5545 `.ics` export—working immediately in `--demo` mode across Light/Dark & EN/ZH.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `StructuredEntityExtractor` adds `StructuredEntityKind.meeting`, `MeetingPlatform`, and `MeetingEntity`, extracting verified video-conferencing URLs, meeting IDs, passcodes, scheduled time ranges, and locations from EN/ZH plain-text and HTML-fallback bodies (including full-width CJK punctuation `：` / `–`).
- [ ] `MeetingURLValidator` strictly enforces HTTPS and a verified conferencing host allowlist while rejecting `http://`, `javascript:`, userinfo (`@`), punycode (`xn--`), and spoofed lookalike domains, with false-positive gating for non-meeting emails.
- [ ] `MeetingICSGenerator` generates RFC 5545 compliant `VCALENDAR`/`VEVENT` payloads locally (CRLF line endings, proper character escaping, line folding) with zero external dependencies.
- [ ] `StructuredEntityCardView` renders the Atelier Meeting Card with platform icon/badge, schedule/location metadata, one-click Copy Link / Copy Meeting ID / Copy Passcode with instant feedback, and one-click "Save .ics" export, honoring `StructuredEntityPreferences` and `accessibilityReduceMotion`.
- [ ] `StructuredEntityL10n` maintains 100% EN/ZH key and format-specifier parity across all existing and new meeting keys.
- [ ] Swift unit tests (`MeetingEntityExtractionTests`) cover all platforms, security/spoofing rejections, false-positive gating, RFC 5545 ICS generation, and EN/ZH L10n parity; Zero-Hijack visual QA (`decision-gate` `ui-qa`) passes on the `--demo` meeting email across Light/Dark & EN/ZH.
