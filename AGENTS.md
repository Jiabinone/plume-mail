# Plume Mail — Agent Guide

## Build & Test
- **Default dev loop (compile-only)**: for routine changes, verifying compilation/build is enough — do **not** run unit test suites (`cargo test` / `swift test`) every turn.
- **Release gate (full tests required)**: run full test suites when preparing a new release:
  - Rust tests & clippy: `cargo test --workspace && cargo clippy --workspace --all-targets -- -D warnings`
  - Swift tests (includes EN/ZH localization parity): `swift test --package-path apple`
- **UI & animation changes**: still run visual verification (Zero-Hijack combo + `decision-gate`) whenever layout, styling, or motion changes.
- **Routine app install (dev & UI iteration default)**: `bash scripts/build-macos-app.sh --fast --install` (incremental debug build + `Plume Mail Local Dev` signing; skips Swift WMO full rebuild).
- **Release / distribution app build**: use `bash scripts/build-macos-app.sh --install` (parallel release) or `bash scripts/build-macos-app.sh --dist --no-install` (Thin-LTO stripped bundle) only when preparing a release or verifying release performance.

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
