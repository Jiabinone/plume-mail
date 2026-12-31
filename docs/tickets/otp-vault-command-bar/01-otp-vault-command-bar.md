# Ticket: `otp-vault-command-bar-01` — OTP Vault Live Command Bar

## Goal
Implement the **OTP Vault Live Command Bar** for `--view otp` per [docs/specs/otp-vault-command-bar.md](file:///docs/specs/otp-vault-command-bar.md), bringing `--view otp` to visual and functional parity with `FollowUpRadarBarView` and `SnoozedQueueBarView`.

## Owned Paths (Strict)
- `apple/Sources/PlumeModels/OtpVaultEngine.swift` (new)
- `apple/Sources/PlumeModels/OtpVaultL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/OtpVaultCommandBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView.swift` (edit, minimal wiring <= 35 lines)
- `apple/Tests/PlumeModelsTests/OtpVaultEngineTests.swift` (new)
- `docs/specs/otp-vault-command-bar.md` (already planned)
- `docs/tickets/otp-vault-command-bar/01-otp-vault-command-bar.md` (this ticket)

## Implementation Checklist
1. **Engine (`OtpVaultEngine.swift`)**:
   - Define `OtpFreshnessBucket`, `OtpVaultFilter`, `OtpVaultSort`, `OtpBucketCounts`, `OtpHeroItem`, `OtpVaultEngine`, and `OtpVaultPreferencesStore`.
   - Implement `classify(_:now:)`, `counts(_:now:)`, `filterAndSort(_:filter:sort:now:)`, `heroItem(in:now:)`, `formatCodeForDisplay(_:)`, `remainingFreshProgress(for:now:)`, and `expiredSweepIds(in:now:)`.
   - Ensure `OtpVaultPreferencesStore` uses an in-memory dictionary when `isDemoMode == true`.
2. **Localization (`OtpVaultL10n.swift`)**:
   - Provide full EN and ZH-Hans tables for hero labels, freshness badges, copy feedback, filter pills, sort labels, auto-archive toggle, and clean-expired action.
3. **SwiftUI View (`OtpVaultCommandBarView.swift`)**:
   - Build compact Atelier hero card with monospaced grouped code, `TimelineView(.periodic(from: .now, by: 15))` freshness badge, and Copy button with animated copied confirmation.
   - Build horizontally scrollable filter pill bar (`ScrollView(.horizontal, showsIndicators: false)`) with `.fixedSize(horizontal: true, vertical: false)` on pill text to guarantee zero ellipsis at 300px column width.
   - Wire `Clean Expired (N)` button and `Auto-archive on copy` toggle chip.
4. **Minimal Wiring (`MessageListView.swift`)**:
   - Add `isOtpView`, `otpFilter`, `otpSort`, render `OtpVaultCommandBarView` when `isOtpView && !store.messages.isEmpty`, wire `displayedMessages`, and reset `otpFilter = .all` when switching to `.smart(.otp)`.
   - Keep `MessageListView.swift` <= 660 lines (strictly under 800-line redline).
5. **Unit Tests (`OtpVaultEngineTests.swift`)**:
   - Write comprehensive tests covering classification boundaries, hero selection, formatting, filtering/sorting, expired sweep IDs, demo preference isolation, and 100% EN/ZH L10n key & placeholder parity.

## Acceptance Criteria
- `bash scripts/check-file-lines.sh` passes with 0 violations.
- `swift test --package-path apple --filter OtpVaultEngineTests --disable-xctest` passes 100%.
- `swift build --package-path apple` succeeds cleanly with zero warnings/errors.
- `--demo --view otp` displays the GitHub `482 910` hero card, non-truncated filter pills (`All 3`, `Active 2`, `Expired 1`), working Copy button, and `Clean Expired (1)` action in both EN and ZH-Hans.
