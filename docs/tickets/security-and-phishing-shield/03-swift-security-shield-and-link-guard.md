# 03: macOS Security Shield Banner, Tracker Count Badge & Suspicious Link Interception

**What to build:** macOS users see a clear, non-intrusive security warning banner on suspicious emails (showing SPF/DKIM/DMARC chips and localized phishing/spoofing signals), see a blocked tracker count badge in the privacy bar, and receive an explicit confirmation dialog comparing visible vs actual destination domains before `EmailWebView` opens any mismatched or Punycode link.

**Blocked by:** 01 (Core Security & Phishing Analyzer, Tracker Classifier & SQLite Persistence)

**Status:** done

- [x] `PlumeModels` adds `SecurityModels.swift` mirroring `MessageSecurityReport`, `EmailAuthResults`, `AuthCheckStatus`, `SecurityRiskLevel`, `SecuritySignal`, `MismatchedLink`, legacy-safe `MessageDetail.security` decoding, and pure `SuspiciousLinkInterceptor` matching logic, plus `--select-message` (`PLUME_SELECT_MESSAGE`) on `PlumeLaunchOptions`.
- [x] `AppStore` wires `--select-message` startup routing cleanly so Zero-Hijack QA can open directly to any demo message ID.
- [x] `MessageDetailView` renders a non-intrusive Atelier `securityWarningBanner` when `detail.security.riskLevel != .none` (danger/warning tint, SPF/DKIM/DMARC compact badges, localized signal explanations, expandable details, `.focusEffectDisabled()`) and adds a blocked tracker count badge to `privacyBanner` when `detail.security.blockedTrackerCount > 0`.
- [x] `EmailWebView` intercepts clicks on mismatched or Punycode links in `WKNavigationDelegate` and delegates to `MessageDetailView`'s explicit confirmation alert displaying visible link vs actual destination host (`Cancel` default / `Open Anyway` destructive).
- [x] EN/ZH localization keys match 1-to-1 with zero orphaned keys, strict TDD tests cover models/interceptor/launch options, and `swift test --package-path apple && swift build --package-path apple` passes completely.
