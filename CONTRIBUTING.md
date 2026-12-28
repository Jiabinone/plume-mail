# Contributing to Plume

Thank you for your interest in contributing to **Plume**!

## Prerequisites

- **Rust** (stable toolchain, Edition 2024)
- **macOS 15+ & Xcode / Swift 6** (only required when developing or testing `apple/`)

## Local Verification

Before opening a pull request, please run:

```bash
cargo fmt --all -- --check
cargo clippy --workspace --all-targets -- -D warnings
cargo test --workspace
swift test --package-path apple
```

To build and test the macOS bundle locally without overwriting `/Applications/Plume.app`:

```bash
bash scripts/build-macos-app.sh --no-install
PLUME_DEMO=1 open dist/Plume.app
```

## High-Impact Contribution Areas

### 1. Adding a New UI Language (i18n)

Plume uses standard Apple `.lproj` localization bundles under `apple/Sources/PlumeModels/Resources/`:

1. Copy `apple/Sources/PlumeModels/Resources/en.lproj/Localizable.strings` to `<locale>.lproj/Localizable.strings` (e.g., `ja.lproj`, `zh-Hant.lproj`, `de.lproj`).
2. Translate all keys while preserving format specifiers (`%@`, `%d`, `%lld`).
3. Register the new locale in `AppLanguage` (`apple/Sources/PlumeModels/Localization.swift`) and `CFBundleLocalizations` in `scripts/build-macos-app.sh`.
4. Run `swift test --package-path apple` to verify 100% key parity across all `.lproj` tables.

### 2. Adding an Email Provider Preset

1. Add a `ProviderPreset` entry in `crates/plume-core/src/presets.rs` with verified IMAP/SMTP/JMAP host, port, TLS mode, and auth hint.
2. Add a unit test covering domain auto-detection and preset lookup.
3. Update `docs/provider-setup.md`.

## Pull Request Guidelines

- Keep PRs focused and well-scoped.
- Never commit `.env`, database files (`*.db`), keys (`*.key`), or personal email screenshots (use `PLUME_DEMO=1` for UI screenshots).
- Include test results and screenshots for UI changes.
