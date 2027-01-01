# Native Touch ID Biometric App Lock & Auto-Lock Privacy Shield

## Problem Statement

Plume Mail is a local-first privacy email client that holds sensitive OTP codes, banking invoices, tax receipts, private sender notes, and local AI RAG briefings. Today, anyone who accesses an unlocked Mac — or glances at the app window during screen-sharing or stepping away at a café — can immediately read every email and verification code. Adding a zero-dependency native macOS **Touch ID / Biometric App Lock** with configurable idle auto-lock, sleep lock, and focus-lost privacy blur delivers foundational trust and privacy polish.

## Goals

1. **Pure-Swift Policy & State Machine (`AppLockModels.swift`)**:
   - `AppLockTimeout`: `.never`, `.oneMinute` (60s), `.fiveMinutes` (300s), `.fifteenMinutes` (900s), `.thirtyMinutes` (1800s).
   - `AppLockConfig`: `isEnabled: Bool`, `timeout: AppLockTimeout`, `lockOnSleep: Bool`, `blurWhenInactive: Bool`.
   - `AppLockPolicyEngine`: pure deterministic functions `shouldAutoLock(config:lastActivityTs:nowTs:isDemoMode:)`, `evaluateUnlockFailure(attemptCount:)` (clean error mapping with system passcode fallback messaging), and `UserDefaults` persistence (`plume.privacy.app_lock_config`) strictly isolated in-memory during `--demo`.
   - `AppLockL10n`: 100% EN / ZH-Hans key and placeholder parity.
2. **Native `LocalAuthentication` Service (`AppLockService.swift`)**:
   - Uses Apple's built-in `LocalAuthentication` (`LAContext`) with `.deviceOwnerAuthentication` (supports Touch ID, Apple Watch unlock, and macOS login password fallback — zero third-party deps, zero custom stored passwords!).
   - Clean capability check (`biometryAvailability()`) returning `.touchID`, `.opticID`, `.faceID`, `.passcodeOnly`, or `.unavailable` so labels adapt dynamically to Mac hardware.
   - Safe unit-testable `AppLockAuthenticating` protocol with mock support.
3. **Lifecycle & Idle Controller (`AppStore+AppLock.swift`)**:
   - Uses the `NSMapTable<AppStore, AppLockRuntime>` pattern (zero edits to `AppStore.swift`).
   - Tracks idle activity via `NSWorkspace.willSleepNotification`, `NSApplication.didBecomeActiveNotification`, `NSApplication.didResignActiveNotification`, and a lightweight cancellable periodic check (`15s` timer while enabled).
   - **Never** locks automatically on launch in `--demo` mode so Zero-Hijack Peekaboo UI QA stays completely unblocked.
   - Exposes `lockAppNow()`, `unlockApp() async`, `enterLockPreview()` / `exitLockPreview()` (lets users and `--demo` QA inspect the exact Atelier lock screen without requiring Touch ID hardware!).
4. **Atelier Lock Overlay & Settings UI**:
   - `AppLockOverlayView.swift`: full-window frosted native privacy shield (`.ultraThinMaterial` + subtle Atelier surface tint) that completely obscures underlying mail/OTP/sidebar content, displays the Plume app icon/shield badge, current lock reason (*Manually locked* / *Auto-locked after inactivity* / *Locked after sleep* / *Preview Mode*), hardware-adaptive **Unlock with Touch ID** / **Unlock** primary button, inline non-blocking error message on cancellation/failure, and **Exit Preview** button when in preview mode. Respects `accessibilityReduceMotion`.
   - Also renders a lighter non-blocking privacy veil when `config.blurWhenInactive && !isAppActive && config.isEnabled && !isLocked` (hides sensitive mail previews in Exposé / app switcher / background).
   - `AppLockSettingsCardView.swift`: clean Atelier settings card mounted at the top of `SettingsView+ConnectionPrivacy.swift` (just below `PrivacyPolicyDashboardView`) with enable toggle, hardware biometry availability badge, auto-lock timeout picker, lock-on-sleep toggle, blur-when-inactive toggle, **Lock Now (`⌃⌘L`)** button, and **Preview Lock Screen** button.
   - `PlumeApp.swift`: minimal hook applying `.modifier(AppLockOverlayModifier(store: store))` on the main window scene and adding `Lock Plume Mail` (`⌃⌘L`) in the Mail/App menu (disabled cleanly when in `--demo` unless triggered manually via Settings Preview).

## Non-Goals

- No custom PIN/password storage (delegates exclusively to macOS `LocalAuthentication` / Keychain-backed device owner authentication).
- No edits to `AppStore.swift`, `MainSplitView.swift`, or any Rust crate.
- No auto-lock activation during `--demo` startup or headless automated screenshots.

## Design Notes

- Keep `SettingsView+ConnectionPrivacy.swift` edits tiny (~4 lines) — place all settings UI inside `AppLockSettingsCardView.swift`.
- Keep `PlumeApp.swift` edits tiny (~15 lines) — place lifecycle observer & overlay modifier inside `AppLockOverlayView.swift`.
- When locked, disable keyboard shortcut routing inside `PlumeApp.swift` `isEditingTextInput` check? Even simpler: intercept only lock state cleanly; when `store.isAppLocked` is `true`, the overlay blocks pointer events and `CommandMenu` triage actions are safe to guard if concise, or focus is captured by the Unlock button.

## Testing (`AppLockTests.swift`)

- `AppLockPolicyEngine.shouldAutoLock` across `.never`, `.oneMinute`, `.fiveMinutes`, `.fifteenMinutes`, `.thirtyMinutes`, boundary equality, negative clock skew, disabled config, and `--demo` safety suppression.
- `AppLockConfig` `UserDefaults` save/load round-trip and `--demo` in-memory isolation.
- `AppLockService` capability mapping and mock `AppLockAuthenticating` success / cancel / failure transitions.
- 100% EN / ZH-Hans `AppLockL10n` key and format-placeholder parity.
