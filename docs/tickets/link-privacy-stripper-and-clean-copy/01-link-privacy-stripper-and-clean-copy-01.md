# 01: Outbound Link Tracking-Parameter Stripper, Redirect Unwrapper & Clean-Link Reader Pill

**What to build:** End-to-end Outbound Link Privacy Shield in Plume Mail: deterministic tracking-parameter stripping and safe click-redirect unwrapping in `PlumeModels`, automatic sanitization with a non-intrusive Reduce-Motion-compliant confirmation pill on link clicks in `EmailWebView`, and a Settings → Privacy Outbound Link Privacy card (with persisted toggles, demo-isolated counter, and live URL sanitizer tester) with 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

## Owned Paths (strictly disjoint)
- `apple/Sources/PlumeModels/LinkPrivacySanitizer.swift` (new)
- `apple/Sources/PlumeModels/LinkPrivacyL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/LinkPrivacySettingsCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/EmailWebView.swift`
- `apple/Sources/PlumeApp/Views/PrivacyPolicyDashboardView.swift`
- `apple/Tests/PlumeAppTests/LinkPrivacySanitizerTests.swift` (new)

## Acceptance Criteria

- [ ] `LinkPrivacySanitizer` strips curated tracking parameters (`utm_*`, `fbclid`, `gclid`, `gbraid`, `wbraid`, `msclkid`, `mc_eid`, `mc_cid`, `igshid`, `spm`, `_hsenc`, `_hsmi`, `mkt_tok`, `yclid`, `vero_id`, `trk`, `ref_src`, `ref_url`, `si`, `oly_enc_id`, `oly_anon_id`, `wickedid`, `twclid`, `dclid`, `rb_clickid`) while preserving non-tracking query parameters, percent-encoding, and fragments.
- [ ] Safe redirect unwrapper unwraps allowlisted click-wrappers (`safelinks.protection.outlook.com`, `google.com/url`, `www.google.com/url`, `l.facebook.com`, `lm.facebook.com`) with max depth 3, validating `http`/`https` scheme + non-empty host and rejecting `javascript:`, `data:`, and `file:` targets.
- [ ] `mailto:`, `tel:`, and auth/OAuth parameters (`code`, `state`, `token`, `sig`, `redirect_uri`) are never corrupted.
- [ ] `LinkPrivacyPreferences` persists toggles and stripped counter in `UserDefaults` normally and isolates all state in memory under `--demo` / `PLUME_DEMO=1` (with realistic demo counter seeded).
- [ ] `EmailWebView` sanitizes clicked `http(s)` links before opening (and before suspicious-link evaluation) and displays a transient, non-blocking, Reduce-Motion-compliant bottom-right privacy pill when trackers/redirects are removed, with cancellable auto-dismiss task cleanup.
- [ ] `PrivacyPolicyDashboardView` embeds `LinkPrivacySettingsCardView` with both toggles, stripped-tracker count + reset button, and a live URL sanitizer preview input that works interactively in `--demo --open-settings privacy`.
- [ ] `LinkPrivacyL10n` provides 100% EN/ZH key and format-placeholder parity, verified by unit tests in `LinkPrivacySanitizerTests.swift`.
- [ ] Zero third-party Swift dependencies, zero `TODO`/`FIXME`/`fatalError`/`try!`, `swift test --package-path apple` passes, and Zero-Hijack `decision-gate` UI QA passes across Light/Dark × EN/ZH.
