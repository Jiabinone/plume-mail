# Spec: OTP Vault Live Command Bar (`otp-vault-command-bar`)

## 1. Problem & Product Value
Plume Mail already extracts verification codes into the `--view otp` smart view and seeds 3 realistic OTP messages in `--demo` mode (GitHub `482910` fresh/unread, 阿里云 `739204` 30m ago/unread, Apple `839201` 2h ago/read). However, opening `--view otp` currently renders a plain `MessageListView` without a dedicated hero card, freshness indicator, copy-and-archive workflow, or one-click cleanup for expired codes.

This feature elevates `--view otp` to parity with the `follow_up` radar bar and `snoozed` wake-up timeline bar, giving users an Atelier-grade **OTP Vault Command Bar** for sub-second 2FA code copying and zero-clutter OTP hygiene.

## 2. Core Functional Requirements

### 2.1 Pure-Swift Engine (`PlumeModels/OtpVaultEngine.swift`)
- **Freshness Classification (`OtpFreshnessBucket`)**:
  - `.fresh`: unread and received within `<= 15 minutes` (900s) of `now`. Exposes remaining progress `0.0...1.0` over the 15-minute window and human-friendly age/countdown metadata.
  - `.recent`: received within `<= 60 minutes` (3600s) of `now` and not classified as `.fresh` (or read within 15m).
  - `.expired`: older than 60 minutes (`> 3600s`), or read and older than 15 minutes (`> 900s`).
- **Filter & Sort (`OtpVaultFilter`, `OtpVaultSort`)**:
  - Filters: `.all`, `.active` (`.fresh` + `.recent`), `.expired`.
  - Sort: `.activeFirst` (fresh -> recent -> expired, then newest `date` desc, tie-break `id`), `.newest` (`date` desc, tie-break `id`).
- **Hero Candidate (`OtpHeroItem`)**:
  - Picks the highest-priority active OTP message (`.fresh` preferred over `.recent`, newest first) that has a non-empty `otpCode`.
  - Provides `formattedCode` (e.g. 6-digit `"482910"` -> `"482 910"`, 8-digit `"12345678"` -> `"1234 5678"`, other lengths unchanged) while keeping raw `code` for clipboard copy.
- **Expired Cleanup Targets (`expiredSweepMessageIds`)**:
  - Returns IDs of all messages classified as `.expired` so the UI can batch-mark-read and archive them in one click.
- **Preferences (`OtpVaultPreferencesStore`)**:
  - Persists `autoArchiveAfterCopy: Bool` (default `false`) in `UserDefaults` for normal mode, and uses an isolated in-memory store when `isDemoMode == true` so `--demo` never mutates user preferences.

### 2.2 Localization (`PlumeModels/OtpVaultL10n.swift`)
- Complete 100% key and format-placeholder parity between `en` and `zh-Hans` (`enTable`, `zhHansTable`, `string(_:localeCode:)`, `format(_:localeCode:_:)`).

### 2.3 SwiftUI Command Bar (`PlumeApp/Views/OtpVaultCommandBarView.swift`)
- Rendered at the top of `MessageListView` only when `store.selection == .smart(.otp)` and `!store.messages.isEmpty`.
- **Hero Card** (shown when an active OTP hero exists):
  - Displays service badge (`otpService` or sender display label), large monospaced grouped code (`482 910`), live freshness/countdown pill (refreshed via lightweight `TimelineView(.periodic(from: .now, by: 15))`), and prominent **Copy** button (switches to green checkmark "Copied" feedback for 2s).
  - Clicking Copy copies the raw `otpCode` to `NSPasteboard.general`; if `autoArchiveAfterCopy` is enabled, marks the message read and archives it via existing `AppStore` actions.
- **Compact Filter & Hygiene Strip**:
  - Horizontally scrollable filter pills (`ScrollView(.horizontal, showsIndicators: false)`) with `.fixedSize(horizontal: true, vertical: false)` on every pill label so 300px column width never truncates pill text with ellipses (`All`, `Active`, `Expired` + counts).
  - Compact sort toggle (`Active First` / `Newest`), `Auto-archive on copy` toggle chip, and conditional `Clean Expired (N)` button when `expiredCount > 0`.
- **MessageListView Wiring (`MessageListView.swift`)**:
  - Add `@State var otpFilter: OtpVaultFilter = .all` and `@State var otpSort: OtpVaultSort = .activeFirst`.
  - Extend `displayedMessages` and `onChange(of: store.selection)` for `.smart(.otp)`.
  - Keep `MessageListView.swift` strictly under 800 lines (current 609 lines, net addition <= 35 lines).

## 3. Non-Goals & Guardrails
- Zero third-party Swift dependencies.
- Do not modify `TempMailView.swift`, `AppStore+Screener.swift`, or Rust backend files.
- `--demo` mode must remain completely side-effect-free against `UserDefaults`.

## 4. Verification Plan
- Unit tests in `apple/Tests/PlumeModelsTests/OtpVaultEngineTests.swift` covering:
  1. Fresh/recent/expired boundary classification (including read vs unread rules and future-timestamp clamping).
  2. Filter & sort determinism (`activeFirst` vs `newest`).
  3. Code formatting (6-digit, 8-digit, alphanumeric) and hero selection priority.
  4. Expired sweep target extraction.
  5. Demo-mode preference isolation vs normal `UserDefaults` persistence.
  6. 100% EN/ZH-Hans L10n key and format-placeholder parity.
- Build & test verification: `swift test --package-path apple --filter OtpVaultEngineTests --disable-xctest`, `swift build --package-path apple`, and `bash scripts/check-file-lines.sh`.
- Post-merge UI QA target: `--demo --view otp` across Light/Dark × EN/ZH-Hans.
