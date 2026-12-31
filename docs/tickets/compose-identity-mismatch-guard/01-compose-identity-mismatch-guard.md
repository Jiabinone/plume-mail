# Ticket: Compose Identity & Alias Auto-Match Guard (`compose-identity-mismatch-guard-01`)

## Objective
Implement a deterministic, zero-latency Compose Identity & Audience Guard in `PlumeModels` and `PlumeApp` so multi-account users are immediately alerted when their `From` account mismatches recipient domains and can switch to the matching account in one click.

## Owned Paths
- `apple/Sources/PlumeModels/ComposeIdentityMatcher.swift` (new)
- `apple/Sources/PlumeModels/ComposeIdentityMatcherL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeIdentityBannerView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Header.swift` (edit — minimal wiring, keep ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/ComposeIdentityMatcherTests.swift` (new)
- `docs/specs/compose-identity-mismatch-guard.md`
- `docs/tickets/compose-identity-mismatch-guard/01-compose-identity-mismatch-guard.md`

## Implementation Tasks
1. **Pure-Swift Engine (`ComposeIdentityMatcher.swift`)**:
   - Define `ComposeIdentityInput`, `IdentitySwitchRecommendation`, `AudienceDomainBreakdown`, and `ComposeIdentityEvaluation`.
   - Implement RFC 5322 address extraction across `to`, `cc`, `bcc` (deduplicated lowercase) and freemail domain list (matching `gmail.com`, `googlemail.com`, `icloud.com`, `me.com`, `outlook.com`, `hotmail.com`, `live.com`, `yahoo.com`, `qq.com`, `163.com`, `126.com`, `proton.me`, `protonmail.com`, `fastmail.com`).
   - Implement `ComposeIdentityMatcher.evaluate(_:)` returning:
     - `recommendation`: highest-match other configured account whose non-freemail domain matches at least one recipient domain (tie-broken by matched recipient count then account order), only when current `From` domain does not already match any recipient domain.
     - `audience`: internal vs. external recipient counts and sorted unique external domains when current `From` is non-freemail and `externalCount > 0`.
     - `dismissKey`: deterministic string for suppressing a specific recommendation.
2. **Bilingual L10n (`ComposeIdentityMatcherL10n.swift`)**:
   - Add EN and ZH-Hans keys for banner prompt, switch CTA, keep CTA, audience summary pill (`internal`, `external`), and domain breakdown popover header.
3. **SwiftUI Banner View (`ComposeIdentityBannerView.swift`) & Minimal Header Wiring (`ComposeWindowView+Header.swift`)**:
   - Build compact, single-line-safe `ComposeIdentityBannerView` following Plume Atelier styling (`PlumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeMotion`).
   - Wire into `ComposeWindowView+Header.swift` directly under the `From` row, passing `store.composeState`, `store.accounts`, `store.effectiveLocaleCode`, and an `onSwitchAccount` closure that calls `store.switchComposeAccount(to:)` and marks draft dirty.
   - Support `ProcessInfo.processInfo.environment["PLUME_DEMO_IDENTITY_MISMATCH"] == "1"` in `--demo` mode so visual QA can render a realistic mismatch state immediately without typing.
4. **Unit Tests (`ComposeIdentityMatcherTests.swift`)**:
   - Test personal-to-work domain mismatch recommendation, tie-breaking by matched recipient count, no recommendation when current `From` already matches, freemail-to-freemail silence, corporate external audience breakdown, RFC 5322 quoted display names, `dismissKey` stability, and 100% EN/ZH L10n key/placeholder parity.

## Verification
- `swift test --package-path apple --disable-xctest --filter ComposeIdentityMatcherTests`
- `bash scripts/check-file-lines.sh`
- Zero-Hijack Visual QA target: `--demo --open-compose` (with `PLUME_DEMO_IDENTITY_MISMATCH=1`, Light/Dark × EN/ZH-Hans).
