# Ticket: Native Touch ID Biometric App Lock & Auto-Lock Privacy Shield

- **ID**: `privacy-app-lock-biometric-01`
- **Spec**: `docs/specs/privacy-app-lock-biometric.md`
- **Complexity**: `standard`
- **Touches UI**: `true` (`--open-settings privacy`)
- **Blocking Edges**: None (strictly orthogonal to all in-flight and queued tickets)

## Owned Paths
- `apple/Sources/PlumeModels/AppLockModels.swift`
- `apple/Sources/PlumeModels/AppLockL10n.swift`
- `apple/Sources/PlumeApp/Services/AppLockService.swift`
- `apple/Sources/PlumeApp/State/AppStore+AppLock.swift`
- `apple/Sources/PlumeApp/Views/AppLockOverlayView.swift`
- `apple/Sources/PlumeApp/Views/AppLockSettingsCardView.swift`
- `apple/Sources/PlumeApp/Views/SettingsView+ConnectionPrivacy.swift`
- `apple/Sources/PlumeApp/PlumeApp.swift`
- `apple/Tests/PlumeModelsTests/AppLockTests.swift`

## Acceptance Criteria
1. `AppLockModels.swift` defines `AppLockTimeout`, `AppLockConfig`, `AppLockReason`, `AppLockPolicyEngine`, and `UserDefaults` persistence isolated in-memory during `--demo`.
2. `AppLockService.swift` uses native `LocalAuthentication` (`LAContext` + `.deviceOwnerAuthentication`) behind a testable `AppLockAuthenticating` protocol with zero third-party deps and zero custom password storage.
3. `AppStore+AppLock.swift` uses `NSMapTable<AppStore, AppLockRuntime>` (zero `AppStore.swift` edits), monitors sleep/active/idle timers, never auto-locks on launch in `--demo` mode, and supports `enterLockPreview()` / `exitLockPreview()`.
4. `AppLockOverlayView.swift` provides a full-window frosted Atelier lock overlay (respecting `accessibilityReduceMotion`) plus optional inactive-window blur veil when `blurWhenInactive` is enabled.
5. `AppLockSettingsCardView.swift` is mounted cleanly inside `SettingsView+ConnectionPrivacy.swift` (~4 lines) with enable toggle, biometry hardware status, timeout picker, lock-on-sleep, blur-when-inactive, Lock Now (`⌃⌘L`), and Preview Lock Screen actions.
6. `PlumeApp.swift` mounts `.modifier(AppLockOverlayModifier(store: store))` and the `⌃⌘L` command cleanly (~15 lines), keeping both host files well below 800 lines.
7. `AppLockL10n.swift` has 100% EN / ZH-Hans key and placeholder parity, and `AppLockTests.swift` + `swift build --package-path apple` + `bash scripts/check-file-lines.sh` all pass.
