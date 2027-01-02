# Ticket 01: Accounts Health & Multi-Provider Auth AI Bilingual Troubleshooter Studio

## Context
Read `docs/specs/ai-accounts-health-bilingual-troubleshooter-studio.md` and inspect:
- `apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift`
- `apple/Sources/PlumePrivacyUI/Views/ServiceFootprintSettingsCardView.swift`
- `apple/Sources/PlumeClient/PlumeClient+AI.swift`

## Hard Constraints
- **Fast-Dev Zero-Compile Mode**: Do **NOT** write unit tests, and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Focus on writing clean, strictly compilable Swift 6 production code.
- **File Size Redline**: Keep EVERY new or modified `.swift` file ≤ 800 lines (`SettingsView+Accounts.swift` is 724 lines — add ONLY the minimal ~5-line card mount!).
- **Zero 3rd-Party Packages**: Pure Apple frameworks + existing Plume targets only.
- **Owned Paths Only**: Modify/create ONLY the files listed in `owned_paths`. Never touch `StorageAndSyncHealthView*`, `SyncStorageAiDoctor*`, `AppStore.swift`, or `Models.swift`.
- **Visual Craft & Copy Hygiene**: Never display raw protocol tokens like `imap_smtp`; always use humanized localized labels (`IMAP / SMTP`, `Gmail OAuth`, `Microsoft Graph`, `JMAP`). Ensure clean responsive layout at 756px Settings width in both Light and Dark mode.
- **Secret Safety**: Always redact potential passwords/tokens/API keys before calling `store.client.aiCompleteText(...)` and block/warn on any detected secret in the IT Escalation Ticket tab.

## Implementation Checklist
1. **`apple/Sources/PlumePrivacyKit/AccountHealthAiModels.swift`** (`public` types):
   - Define `AccountHealthRiskSeverity`, `AccountHealthFinding`, `AccountErrorPreset`, `AccountErrorDiagnosis`, `AccountItTicketLanguage`, `AccountSecretLeakGuardResult`, `AccountItEscalationDraft`, `AccountHealthAiSource`, and `AccountHealthAuditReport`.
2. **`apple/Sources/PlumePrivacyKit/AccountHealthAiEngine.swift`** (`public` engine):
   - Implement `humanizedProtocolLabel`, `redactSecrets`, `evaluateSecretGuard`, deterministic audit (`buildDeterministicAudit`), deterministic error decoder (`buildDeterministicErrorDiagnosis`), deterministic IT ticket builder (`buildDeterministicItTicket`), plus strict JSON prompts & fence-tolerant parsers for live `ai.complete_text` calls.
3. **`apple/Sources/PlumePrivacyKit/AccountHealthAiL10n.swift`** (`public` L10n):
   - Provide complete, symmetrical `en` and `zh-Hans` dictionaries (`acct_health_ai.*`) and lookup helpers.
4. **`apple/Sources/PlumePrivacyUI/Views/AccountHealthAiDrawerView.swift`**:
   - Build the crisp inline summary drawer rendered inside Settings → Accounts (score pill, healthy/attention counters, top finding preview with humanized protocol pill, quick-action buttons).
5. **`apple/Sources/PlumePrivacyUI/Views/AccountHealthAiSettingsCardView.swift`**:
   - Build `package struct AccountHealthAiSettingsCardView: View` wrapping the drawer in `SettingsSectionCard` and presenting `AccountHealthAiStudioSheetView`.
6. **`apple/Sources/PlumePrivacyUI/Views/AccountHealthAiStudioSheetView.swift`**:
   - Build the `820 × 600` Atelier sheet with 3 tabs (**Auth & Posture Audit**, **Error Code Bilingual Doctor**, **IT Escalation Ticket**), live `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")` execution with graceful deterministic fallback, Secret Leak Guard badge + one-click Scrub, Copy, and Open in Compose (`store.composeState` + `ComposeSignatureHelper`).
7. **`apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift`**:
   - Mount `AccountHealthAiSettingsCardView(store: store)` in `AccountsSettingsTab` right after the accounts list `SettingsSectionCard` (~5 lines added, total file ≤ 735 lines).

## Verification (Code-Level Self-Audit Only — Zero Compile/Test Runs)
- Verify `PlumePrivacyUI` only imports `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumePrivacyKit`, `SwiftUI`, `AppKit` (note: do NOT import `PlumeComposeKit` inside `PlumePrivacyUI` — check `ComposeSignatureHelper` lives in `PlumeModels` before calling it!).
- Verify every `public`/`package` access level, `@MainActor`/`Sendable` conformance, and line count ≤ 800.
- Verify EN and ZH-Hans dictionaries in `AccountHealthAiL10n.swift` have identical key sets.
