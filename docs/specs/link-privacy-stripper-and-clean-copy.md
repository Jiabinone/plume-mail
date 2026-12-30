# Outbound Link Tracking-Parameter Stripper, Redirect Unwrapper & Clean-Link Reader Pill

## Problem Statement

Marketing emails, newsletters, receipts, and SaaS notifications routinely embed cross-site tracking query parameters (`utm_*`, `fbclid`, `gclid`, `mc_eid`, `spm`, `_hsenc`, `mkt_tok`, etc.) and click-tracking redirect wrappers (such as `safelinks.protection.outlook.com`, `google.com/url`, and `l.facebook.com`) inside hyperlinks. Today, Plume Mail blocks remote tracking pixels and warns on deceptive phishing links, but clicking an ordinary outbound link still leaks email-campaign identifiers to destination websites, and users have no way to control or audit outbound link sanitization from Privacy settings.

## Solution

Add a zero-dependency, deterministic Outbound Link Privacy Shield directly in Plume Mail's native macOS reader and Privacy Control Center:

1. **Deterministic URL Sanitizer & Safe Redirect Unwrapper**: Before opening any clicked `http(s)` hyperlink from an email, strip curated tracking parameters and safely unwrap known click-tracking redirects (validating that the unwrapped target is an `http`/`https` URL with a valid host, never unwrapping `javascript:`, `data:`, or `file:` schemes, and never mutating `mailto:` or auth/OAuth parameters).
2. **Non-Intrusive Reader Privacy Pill**: Whenever one or more tracking parameters or a redirect wrapper are removed on click, display a subtle, auto-dismissing Plume Atelier pill in the bottom-right corner of the message reader confirming how many trackers were stripped (respecting Reduce Motion and never blocking scrolling or text selection).
3. **Settings → Privacy Control Card**: Surface a dedicated Outbound Link Privacy card inside the Privacy Control Center with persisted toggles (auto-strip tracking parameters, unwrap known redirect wrappers), a lifetime stripped-tracker counter with reset control, and a live interactive URL sanitizer preview input so users can test how any tracking URL is cleaned in real time.

## User Stories

1. As a privacy-conscious user, I want tracking query parameters like `utm_source`, `fbclid`, `gclid`, `mc_eid`, and `spm` automatically stripped when I click a link in an email, so that destination sites cannot correlate my click with my inbox identity.
2. As a user receiving emails routed through Outlook SafeLinks, Google redirects, or Facebook click wrappers, I want Plume Mail to safely unwrap the true `https://` destination before opening it, so I bypass tracking intermediaries without risking unsafe URI schemes.
3. As a user clicking an authenticated login link, magic link, or OAuth callback, I want non-tracking parameters (`token`, `code`, `state`, `sig`, `expires`, `redirect_uri`) preserved intact, so account flows never break.
4. As a user clicking a `mailto:` or `tel:` link, I want it passed through untouched without corruption.
5. As a user reading an email, I want a brief, non-blocking confirmation pill when trackers are stripped from a link I clicked, so I have transparent feedback without modal interruption.
6. As a user with Reduce Motion enabled, I want the privacy pill to appear and dismiss without spring or slide motion.
7. As a user in Settings → Privacy, I want independent toggles to enable/disable tracking parameter stripping and redirect unwrapping, persisted across launches.
8. As a user in Settings → Privacy, I want to see how many outbound link trackers Plume Mail has stripped and reset the counter whenever I choose.
9. As a user evaluating the feature (or running `--demo`), I want a live URL tester row inside the Privacy card where I can paste or preview a sample tracking link and immediately see the cleaned URL and removed parameter chips.
10. As a bilingual user (English / Simplified Chinese), I want every label, toggle, pill message, and counter in the Outbound Link Privacy feature localized with 100% EN/ZH parity.

## Implementation Decisions

- **Pure Domain Module (`LinkPrivacySanitizer`)**: Implement RFC 3986-safe URL parsing via `URLComponents` with case-insensitive parameter matching against a curated tracking-parameter list (`utm_*` prefix plus exact keys such as `fbclid`, `gclid`, `gbraid`, `wbraid`, `msclkid`, `mc_eid`, `mc_cid`, `igshid`, `spm`, `_hsenc`, `_hsmi`, `mkt_tok`, `yclid`, `vero_id`, `trk`, `ref_src`, `ref_url`, `si`, `oly_enc_id`, `oly_anon_id`, `wickedid`, `twclid`, `dclid`, `rb_clickid`). Preserve non-tracking parameters, original percent-encoding, and URL fragments; drop empty `?` when all query items are removed.
- **Safe Redirect Unwrapper**: Only unwrap explicitly allowlisted redirect wrapper host/path patterns (`l.facebook.com`, `lm.facebook.com`, `google.com/url`, `www.google.com/url`, `safelinks.protection.outlook.com`), bounded to a maximum unwrap depth of 3 hops to prevent loops. Reject any unwrapped target whose scheme is not `http` or `https` or whose host is empty; fall back to the original URL safely.
- **Demo-Isolated Preferences (`LinkPrivacyPreferences`)**: Persist user toggles and stripped-tracker count in `UserDefaults`, while automatically using an in-memory store when launched with `--demo` (or `PLUME_DEMO=1`) so real user preferences are never polluted. Seed a realistic demo stripped-tracker count (e.g., 14) and a prefilled sample tracking URL in `--demo` mode.
- **Self-Contained EN/ZH Localization (`LinkPrivacyL10n`)**: Keep all new EN/ZH copy in a dedicated localization table with compile/test-verified 100% key and format-placeholder parity, avoiding edits to shared `Localizable.strings`.
- **Reader Integration**: Wire `LinkPrivacySanitizer` inside `WKNavigationDelegate` link interception in the HTML reader before opening external URLs (and before passing to suspicious-link evaluation so the user inspects the unwrapped target). Render a lightweight, hit-testing-disabled transient overlay pill on strip events with a cancellable dismiss `Task` (resetting cleanly on view disappear or new click).
- **Settings Integration**: Embed a Plume Atelier `LinkPrivacySettingsCardView` inside the Privacy Control Center (`PrivacyPolicyDashboardView`) with toggles, metric badge, reset button, and interactive URL preview tester.

## Testing Decisions

- Test external behavior of `LinkPrivacySanitizer` across:
  - Stripping multiple `utm_*` and ad/email click-ID parameters while preserving legitimate query parameters and `#fragment`.
  - Leaving URLs without tracking parameters completely unchanged (`removedParameters.isEmpty`, `unwrappedRedirect == false`).
  - Preserving `mailto:`, `tel:`, and non-HTTP schemes untouched.
  - Safely unwrapping Outlook SafeLinks, Google `/url`, and Facebook `l.facebook.com` wrappers and recursively stripping tracking parameters from the destination.
  - Rejecting malicious unwrapped targets (`javascript:alert(1)`, `file:///etc/passwd`, `data:text/html,...`) and bounding nested redirect chains.
  - Respecting disabled preference flags (`stripTrackingParameters = false`, `unwrapKnownRedirects = false`).
  - Verifying 100% EN/ZH key and format-placeholder parity in `LinkPrivacyL10n`.
- Visual QA via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`) in `--demo --open-settings privacy` across Light/Dark and EN/ZH.

## Out of Scope

- Network-based HTTP `HEAD`/`GET` redirect resolution (strictly prohibited to avoid leaking user IP or triggering tracking beacons).
- Modifying stored email HTML bodies on disk (sanitization happens cleanly at click/preview time).
- Third-party Swift packages.
