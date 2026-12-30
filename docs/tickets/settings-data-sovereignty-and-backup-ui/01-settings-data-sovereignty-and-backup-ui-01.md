# 01: Native Settings Data Sovereignty Studio (Vault-Safe Metadata Backup, Dry-Run Restore & MBOX Export)

**What to build:** Native macOS Data Sovereignty & Backup studio card in Settings → General: SHA-256-verified vault-safe metadata backup & dry-run restore codec (`CryptoKit`, zero credentials), RFC 4155 MBOX formatter with `>From ` escaping and header-injection protection, typed `PlumeClient` extension over existing daemon RPCs, and a polished Plume Atelier `DataSovereigntyView` with native Save/Open panels, live counts, cancellable export progress, and 100% EN/ZH localization parity.

**Blocked by:** None (can start immediately).

**Status:** ready-for-agent

## Owned Paths (strictly disjoint)
- `apple/Sources/PlumeModels/VaultSafeBackupCodec.swift` (new)
- `apple/Sources/PlumeModels/DataSovereigntyL10n.swift` (new)
- `apple/Sources/PlumeClient/PlumeClient+DataSovereignty.swift` (new)
- `apple/Sources/PlumeApp/Views/DataSovereigntyView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView.swift`
- `apple/Tests/PlumeAppTests/DataSovereigntyBackupTests.swift` (new)

## Acceptance Criteria

- [ ] `VaultSafeBackupCodec` encodes rules, labels, saved searches, reply templates, and domain trust policies into a versioned JSON envelope with a deterministic `CryptoKit` SHA-256 digest and zero credential fields.
- [ ] `VaultSafeBackupCodec.decodeAndVerify` rejects tampered payloads (`.checksumMismatch`), malformed JSON, and unsupported schema versions, and `computeRestorePlan` computes accurate per-category `toAdd` / `toUpdate` dry-run counts.
- [ ] `MboxArchiveFormatter` outputs valid RFC 4155 MBOX entries with `>From ` body escaping and CR/LF header sanitization.
- [ ] `PlumeClient+DataSovereignty` fetches and idempotently restores all 5 metadata collections and streams paginated messages for MBOX export using existing daemon RPCs without editing `PlumeClient.swift`.
- [ ] `DataSovereigntyView` is cleanly integrated into `SettingsView` (General tab), showing live metadata counts (populated in `--demo --open-settings general`), Vault-Safe Backup export, Verify & Dry-Run Restore preview + apply, and account-scoped MBOX export with cancellable progress and Reduce-Motion compliance.
- [ ] `DataSovereigntyL10n` provides 100% EN/ZH key and format-placeholder parity, verified by `DataSovereigntyBackupTests.swift`.
- [ ] Zero third-party Swift dependencies, zero `TODO`/`FIXME`/`fatalError`/`try!`, `swift test --package-path apple` passes, and Zero-Hijack `decision-gate` UI QA passes on `--demo --open-settings general` across Light/Dark × EN/ZH.
