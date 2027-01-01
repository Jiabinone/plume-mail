# Plume Mail — Agent Guide

## Build & Test
- **Default dev loop (compile-only)**: for routine changes, verifying compilation/build is enough — do **not** run unit test suites (`cargo test` / `swift test`) every turn.
- **Targeted / daily iteration**: `scripts/test-all.sh` separates `swift_build` (`swift build --build-tests` or `--target <Kit>Tests`) and `swift_exec` (parallel `swiftpm-testing-helper` across built `.xctest` bundles) symmetrically with Rust, standardizing Swift dev/test flags on `--disable-index-store -debug-info-format none` (shared warm cache with `build-macos-app.sh --fast`). Pass `--rust-only`, `--swift-only`, or `--filter <SuiteOrTarget>` (e.g., `bash scripts/test-all.sh --swift-only --filter PlumeAttachmentsKitTests` skips `PlumeApp` completely).
- **Release gate (full tests required)**: run full test suites when preparing a new release:
  - Fast parallel full suite (file-size redlines + all Rust & Swift tests): `bash scripts/test-all.sh`
  - Rust clippy & tests: `cargo clippy --workspace --all-targets -- -D warnings && cargo test --workspace`
  - Swift tests (includes EN/ZH localization parity): `swift test --package-path apple --disable-xctest`
- **UI & animation changes**: still run visual verification (Zero-Hijack combo + `decision-gate`) whenever layout, styling, or motion changes.
- **Routine app install (dev & UI iteration default)**: `bash scripts/build-macos-app.sh --fast --install` (incremental debug build + auto `Apple Development` / `Plume Mail Local Dev` signing; skips Swift WMO full rebuild).
- **Release / distribution app build**: use `bash scripts/build-macos-app.sh --install` (parallel release) or `bash scripts/build-macos-app.sh --dist --no-install` (Thin-LTO stripped bundle) only when preparing a release or verifying release performance.

## Apple SwiftPM Targets
- `PlumeModels` holds core shared models, RPC payloads, `Localization` + `Resources` bundle, and cross-domain helpers; domain modules live in 6 leaf kits depending only on `PlumeModels`: `PlumeComposeKit`, `PlumeAttachmentsKit`, `PlumePrivacyKit`, `PlumeReaderKit`, `PlumeProductivityKit`, `PlumeTriageKit` (with matching `<Kit>Tests` targets).
- UI targets split into `PlumeAppCore` (`State/`, `Services/`, `Theme`, shared primitives using Swift 6 `package` access), 6 parallel leaf domain UI kits (`PlumeComposeUI`, `PlumeAttachmentsUI`, `PlumePrivacyUI`, `PlumeReaderUI`, `PlumeProductivityUI`, `PlumeTriageUI`), and the thin `PlumeApp` executable shell.
- Always use explicit `import <Kit>` / `import <Domain>UI` in callers (`PlumeApp`, tests) and **never** add `@_exported import` to `PlumeModels` or `PlumeAppCore` (which would reintroduce full downstream rebuild cascades).

## File Size Redlines
- Keep production `.rs` / `.swift` files at **≤ 800 lines** and test files at **≤ 1,000 lines**.
- Legacy files listed in `.file-size-baseline.json` are ratchet-frozen at their recorded ceiling — place new features, views, RPC handlers, store ops, and tests in new sibling modules or extensions (`foo/bar.rs`, `AppStore+Feature.swift`, `FeatureTests.swift`).
- Verify with `bash scripts/check-file-lines.sh` (automatically run by `scripts/test-all.sh` and CI); tighten ceilings downward after refactors via `bash scripts/check-file-lines.sh --ratchet`.

## Zero-Hijack macOS UI Verification Combo
Verify UI changes silently in the background so the user's cursor, active window, and real preferences stay untouched:

1. **Isolated direct launch**: start `"/Applications/Plume Mail.app/Contents/MacOS/PlumeApp"` with a temp `PLUME_HOME` and `--demo`, routing directly via launch flags (in-memory overrides that leave `UserDefaults` intact):
   - `--lang zh-Hans|en`
   - `--appearance light|dark|system`
   - `--view unified_inbox|needs_reply|follow_up|snoozed|otp|starred|scheduled|drafts|sent|tempmail`
   - `--open-settings general|accounts|connection|privacy|ai`
2. **Background capture by PID + window ID**: discover windows with `peekaboo window list --pid "$APP_PID" --json` and capture via `peekaboo see --no-elements --pid "$APP_PID" --window-id "$WIN_ID" --path <out.png>`.
3. **Background interaction when needed**: take a fresh exact-window `peekaboo see --pid "$APP_PID" --window-id "$WIN_ID" --json` snapshot, then dispatch in the background using `--on <id> --snapshot <sid>`, `--window-id "$WIN_ID" --at x,y --snapshot <sid>`, or `set-value` — keep foreground activation and global pointer clicks out of UI tests.
4. **Gate & cleanup**: score screenshots with `decision-gate` (`ui-qa`), kill the isolated `APP_PID` and its temp daemon, and remove the temp `PLUME_HOME`.
