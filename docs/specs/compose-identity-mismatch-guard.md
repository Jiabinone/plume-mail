# Compose Identity & Alias Auto-Match Guard

## Problem Statement

Heavy multi-account email users frequently maintain both corporate/custom-domain accounts (e.g. `alex@studio.example.com`) and personal freemail accounts (e.g. `alex@gmail.com`). Today, `ComposeWindowView+Header.swift` renders a static `From` account menu, while `ComposePreflightGuard` only warns about external domains at send time and never proactively recommends switching to a better-matching configured account while composing. Users routinely type a colleague's work address while accidentally leaving their personal account selected in `From`, or lose track of how many internal vs. external domains are in `To`/`Cc`/`Bcc`.

## Solution

Add a zero-latency, 100% local **Compose Identity & Audience Guard** embedded directly inside the compose header:

1. **Pure-Swift Identity Matcher Engine (`ComposeIdentityMatcher.swift`)**:
   - Parses `To`, `Cc`, and `Bcc` fields (supporting RFC 5322 `"Display Name" <user@domain>` and comma/semicolon-separated addresses, deduplicated case-insensitively).
   - Evaluates the currently selected `From` account against all configured `AccountInfo` accounts (`enabled != false`):
     - **Account Switch Recommendation**: When the current `From` account's domain does not match any recipient's non-freemail domain, but another configured account's domain *does* match one or more recipients (e.g. composing to `team@studio.example.com` while `From` is `alex@gmail.com` and `work` is `alex@studio.example.com`), emits a deterministic `IdentitySwitchRecommendation` naming the target account, matched domain, and matched recipient count.
     - **External Audience Breakdown**: When the current `From` account uses a non-freemail corporate/custom domain and recipients include external domains, computes `internalCount`, `externalCount`, and sorted unique `externalDomains` (while staying silent for pure freemail-to-freemail emails to avoid noise).
     - **Dismissal Fingerprint**: Produces a stable `dismissKey` derived from `(currentAccountId, recommendedAccountId, sortedRecipientDomains)` so clicking "Keep" silences the banner for the current combination until the user changes `From` or edits recipients.
2. **Bilingual Localization (`ComposeIdentityMatcherL10n.swift`)**:
   - Self-contained EN / ZH-Hans string dictionary with 100% key and format-placeholder parity verified by unit tests.
3. **Compact Atelier Banner & Audience Pill (`ComposeIdentityBannerView.swift`)**:
   - Mounted cleanly inside `ComposeWindowView+Header.swift` right below the `From` row (keeping `ComposeWindowView+Header.swift` well under the 800-line redline).
   - Renders either:
     - **Identity Mismatch Banner** (warm amber accent strip): concise single-line explanation (`Recipients include @studio.example.com — switch From to Work?`), a one-click **Switch** button calling `store.switchComposeAccount(to:)` (automatically swapping account signatures cleanly), and a **Keep** dismiss button.
     - **Audience Breakdown Pill** (subtle neutral/amber pill when no better account switch exists but external domains are present): shows e.g. `1 internal · 2 external` with a click popover listing internal vs. external recipient domains.
   - Respects `accessibilityReduceMotion` and supports `--demo --open-compose` (with optional `PLUME_DEMO_IDENTITY_MISMATCH=1` env trigger for deterministic visual QA in addition to live typing).

## Acceptance Criteria

- Pure-Swift `ComposeIdentityMatcher` accurately parses RFC 5322 recipients, ignores freemail-to-freemail noise, recommends the best matching configured account when domains mismatch, and computes deterministic `dismissKey` values.
- Clicking **Switch** in `ComposeIdentityBannerView` invokes `store.switchComposeAccount(to:)` and immediately dismisses the mismatch banner; clicking **Keep** suppresses the banner until recipients or `From` change.
- `ComposeIdentityMatcherL10n` has 100% EN/ZH key and format-placeholder parity.
- `ComposeWindowView+Header.swift` stays ≤ 800 lines; zero third-party Swift dependencies.
- All new unit tests in `ComposeIdentityMatcherTests.swift` pass via `swift test --package-path apple --disable-xctest`.
