# Security & Phishing Shield (SPF/DKIM/DMARC + Spoofing/Punycode + Link Mismatch Warning + Tracker Badge)

## Problem Statement

Email remains the #1 vector for credential phishing, brand impersonation, and invisible open-tracking. Plume Mail currently sanitizes HTML and blocks remote images by default, but users still cannot see whether an email passed SPF/DKIM/DMARC authentication, whether the sender is spoofing a trusted brand or using a Punycode/homograph domain, whether a link's visible URL contradicts its actual destination, or how many remote tracking pixels were neutralized.

## Solution

Build a local-first, deterministic **Security & Phishing Shield** spanning all four mail protocols, SQLite storage, and the macOS reading pane:

1. **Pure Deterministic Security Analyzer & Tracker Classification (`plume-core`)**: Parse RFC 8601 `Authentication-Results` headers (`SPF`, `DKIM`, `DMARC`), detect display-name spoofing (embedded mismatched email or brand impersonation), Reply-To domain mismatches, Punycode (`xn--`) and mixed-script homograph domains, and `<a href>` visible-URL vs destination-domain mismatches. Extend HTML sanitization to classify and count blocked tracking pixels and tracker domains.
2. **4-Protocol Sync & SQLite Persistence (`plume-imap`, `plume-gmail`, `plume-graph`, `plume-jmap`, `plume-store`, `plume-daemon`)**: Extract `Authentication-Results` and `Reply-To` across all four protocols during sync, persist lightweight auth/reply-to/risk columns idempotently in SQLite (`messages`), attach full `MessageSecurityReport` onto `MessageDetail`, and seed a realistic high-risk demo message in `--demo` mode.
3. **macOS Reading Pane Security Shield & Link Interception (`PlumeModels`, `PlumeApp`)**: Render a crisp, non-intrusive Atelier security warning banner for `caution`/`high` messages with SPF/DKIM/DMARC status chips and localized risk explanations, surface blocked tracker count badges inside the privacy bar, and intercept clicks on mismatched or Punycode links inside `EmailWebView` with an explicit confirmation alert comparing displayed vs actual target domains.

## User Stories

1. As an email reader, I want Plume Mail to parse `Authentication-Results` (`SPF`, `DKIM`, `DMARC`) across IMAP, Gmail API, Microsoft Graph, and JMAP, so that authentication failures are surfaced automatically regardless of provider.
2. As a user receiving an email claiming to be `"PayPal Security <alert@random.example>"` or `"ceo@acme.com <evil@attacker.xyz>"`, I want Plume Mail to flag display-name spoofing clearly without relying on any cloud API.
3. As a user receiving an email whose `Reply-To` points to a different domain (especially freemail from a corporate sender), I want a clear caution/high-risk signal before replying.
4. As a user receiving an email from a Punycode (`xn--`) or mixed Latin+Cyrillic/Greek homograph domain, I want an immediate high-risk phishing warning.
5. As a user clicking a link whose visible text reads `https://www.paypal.com/verify` while its actual `href` points to `https://evil-phish.example/login`, I want `EmailWebView` to intercept the click and show a confirmation dialog displaying both the visible text and the real destination domain before opening the browser.
6. As a privacy-conscious user, I want the reading pane privacy bar to distinguish blocked remote images from blocked tracking pixels (`N trackers blocked`), so I can see what surveillance Plume neutralized.
7. As a user reading normal authenticated emails (e.g. GitHub, coworkers, legitimate newsletters), I want zero noisy warning banners cluttering my reading canvas (with clean registrable-domain matching across multi-part TLDs like `.com.cn` and `.co.uk`).

## Implementation Decisions

- **Pure Security Module & Sanitizer Extension (`plume-core::security`, `plume-core::sanitize`)**:
  - `AuthCheckStatus`: `pass | fail | softfail | neutral | none` (`snake_case`).
  - `EmailAuthResults { spf, dkim, dmarc }`.
  - `SecurityRiskLevel`: `none | caution | high` (`snake_case`).
  - `SecuritySignalKind`: `dmarc_fail`, `spf_fail`, `dkim_fail`, `display_name_spoof`, `reply_to_mismatch`, `punycode_or_homograph`, `mismatched_links`.
  - `SecuritySignal { kind, severity, detail }`.
  - `MismatchedLink { display_text, href, display_host, target_host }`.
  - `MessageSecurityReport { auth, reply_to, risk_level, signals, mismatched_links, blocked_tracker_count, tracker_hosts }` embedded as `#[serde(default)] pub security: MessageSecurityReport` on `MessageDetail`.
  - `parse_authentication_results(raw: Option<&str>) -> EmailAuthResults`: strips RFC 8601 parenthesized comments, reads `spf=`, `dkim=`, `dmarc=` tokens case-insensitively, prefers the first (topmost/nearest receiving MTA) occurrence per mechanism.
  - Registrable domain helper handles common multi-part suffixes (`.co.uk`, `.com.cn`, `.org.cn`, `.net.cn`, `.com.au`, `.co.jp`, `.com.hk`, `.com.tw`) so legitimate subdomains (e.g. `offers@marketing.navicat.com.cn` vs `navicat.com.cn`) never trigger false positives.
  - `sanitize_email_html` preserves `blocked_remote_count` and adds `blocked_tracker_count` + `tracker_hosts` by detecting 1×1 dimensions, known tracker URL path patterns (`/pixel`, `/open`, `/track`, `/beacon`), and known tracker host prefixes/domains (`track.`, `pixel.`, `open.`, `doubleclick`, `google-analytics`, `sendgrid`, `mailgun`, `hubspot`, `mailchimp`, `klaviyo`, `mixpanel`).
- **4-Protocol Extraction & SQLite Storage (`plume-imap`, `plume-gmail`, `plume-graph`, `plume-jmap`, `plume-store`, `plume-daemon`)**:
  - Add `authentication_results: Option<String>` and `reply_to: Option<String>` to `FetchedMessage` and `UpsertMessageInput`.
  - Extract headers in `plume-imap` (raw MIME), `plume-gmail` (payload headers), `plume-graph` (`replyTo` + `internetMessageHeaders`), and `plume-jmap` (`replyTo` + `header:Authentication-Results:all`).
  - Idempotent SQLite column migrations on `messages`: `auth_spf TEXT`, `auth_dkim TEXT`, `auth_dmarc TEXT`, `reply_to_addr TEXT`, `security_risk_level TEXT NOT NULL DEFAULT 'none'`.
  - `get_message_detail` builds the full `MessageSecurityReport` deterministically from persisted auth/reply-to fields plus HTML/sanitized output.
  - Seed a realistic high-risk phishing demo email in `demo.rs` (`gmail:INBOX:109`) featuring DMARC/SPF fail, Punycode sender domain, Reply-To mismatch, mismatched `<a href>`, and blocked tracking pixels.
- **macOS Reading Pane & Link Interception (`PlumeModels`, `PlumeApp`)**:
  - `SecurityModels.swift` mirrors `MessageSecurityReport` and its nested types with legacy-safe decoding defaults, plus `SuspiciousLinkInterceptor` pure helper for matching clicked URLs against `mismatchedLinks` and Punycode `xn--` hosts.
  - Add `--select-message <id>` (`PLUME_SELECT_MESSAGE`) to `PlumeLaunchOptions` for direct Zero-Hijack QA routing to a specific message.
  - `MessageDetailView`:
    - `securityWarningBanner(detail)`: shown only when `detail.security.riskLevel != .none`; danger/warning Atelier `PlumeGlassCard` with headline, SPF/DKIM/DMARC status chips, localized signal rows, and expandable technical details.
    - `privacyBanner(detail)`: surfaces a distinct blocked tracker count badge (`已拦截 N 个追踪器` / `N trackers blocked`) whenever `detail.security.blockedTrackerCount > 0`.
    - Suspicious link confirmation alert/sheet when `EmailWebView` intercepts a mismatched or Punycode link, showing displayed text/host vs actual target host with `Cancel` (default) and `Open Anyway` (destructive).
  - `EmailWebView`: checks `SuspiciousLinkInterceptor` in `WKNavigationDelegate.decidePolicyFor` before calling `NSWorkspace.shared.open(url)`.

## Testing Decisions

- **Public seams tested (strict TDD, Red→Green)**:
  1. **Rust `plume-core::security` & `sanitize` seam**: Unit tests for RFC 8601 `Authentication-Results` parsing (comments, multiple headers, case variations), brand & email-in-display-name spoofing, Reply-To mismatch (including `.com.cn` non-false-positive), Punycode `xn--` & Cyrillic/Greek mixed-script homographs, `<a href>` visible-URL vs destination-host mismatch, and tracker pixel/domain classification.
  2. **Rust 4-protocol + `plume-store` + `plume-daemon` seam**: Protocol header extraction tests (IMAP MIME, Gmail payload, Graph/JMAP JSON), SQLite column migration + `upsert_message` persistence + `get_message_detail` full `MessageSecurityReport` verification, and `--demo` phishing message RPC verification (`messages.read`).
  3. **Swift `PlumeModels` seam**: Codable decoding (full report + legacy JSON without `security`), `SuspiciousLinkInterceptor` matching (exact href, query-normalized mismatch, Punycode host, safe link passthrough), `--select-message` launch option parsing, and EN/ZH localization parity + zero orphaned keys.
  4. **Visual QA seam**: Zero-Hijack `--snapshot-out` + `decision-gate` (`ui-qa`) scoring on `--demo --lang zh-Hans --select-message gmail:INBOX:109` (dark & light) showing the Security Warning Banner, SPF/DKIM/DMARC badges, and tracker count badge.

## Out of Scope

- External cloud reputation / Safe Browsing API lookups (Plume Mail is strictly local-first and never leaks user emails or URLs to third-party scanning services).
- Cryptographic S/MIME or PGP signature verification (deferred to a dedicated encryption milestone).
