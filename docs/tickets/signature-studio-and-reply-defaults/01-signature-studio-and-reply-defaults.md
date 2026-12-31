# Ticket 01: Signature Studio & Context-Aware Reply Defaults

- **ID**: `signature-studio-and-reply-defaults-01`
- **Spec**: `docs/specs/signature-studio-and-reply-defaults.md`
- **Complexity**: `standard`
- **Touches UI**: `true`
- **UI QA Views**: `--open-settings accounts`

## Objective

Implement the local-first **Signature Studio** in **Settings → Accounts** and wire context-aware signature resolution (**New Message** vs. **Reply/Forward**) into `AppStore+Compose.swift`, with 100% EN/ZH localization, `--demo` preset data, and unit tests.

## Owned Paths (Strict)

- `apple/Sources/PlumeModels/SignatureStudioModels.swift` (new)
- `apple/Sources/PlumeModels/SignatureStudioL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/SignatureStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+Accounts.swift` (modify — keep strictly ≤ 800 lines)
- `apple/Sources/PlumeApp/State/AppStore+Compose.swift` (modify — keep strictly ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/SignatureStudioTests.swift` (new)
- `docs/specs/signature-studio-and-reply-defaults.md`
- `docs/tickets/signature-studio-and-reply-defaults/01-signature-studio-and-reply-defaults.md`

## Implementation Checklist

1. **Models & Engine (`SignatureStudioModels.swift`)**:
   - Define `SignatureComposeContext` (`.newMessage`, `.reply`, `.forward`), `SignatureProfile`, `AccountSignatureAssignment`, `SignatureStudioState`, and `SignatureTemplatePreset`.
   - Implement `SignatureStudioEngine`:
     - `noSignatureSentinel = "__none__"`
     - `renderBody(_:accountName:accountEmail:date:)` expanding `{{name}}`, `{{email}}`, `{{date}}`
     - `resolveSignature(accountId:context:state:accountFallback:accountName:accountEmail:date:)` returning normalized signature or `nil`
     - `starterTemplates(localeCode:)` (Minimal, Executive, Engineering, Bilingual)
     - `demoState(accounts:)` with realistic Work/Personal signatures and distinct New vs. Reply defaults
   - Implement `SignatureStudioPersistence` (load/save JSON file at configurable URL, atomic write) and `@MainActor @Observable SignatureStudioStore` (isolated in-memory state when `isDemoMode == true`).
2. **Localization (`SignatureStudioL10n.swift`)**:
   - Provide complete `en` and `zh-Hans` tables covering settings card, sheet header, template names, variable chips, preview card, assignment pickers, and empty/delete states.
3. **UI (`SignatureStudioSheetView.swift` + `SettingsView+Accounts.swift`)**:
   - Build `SignatureStudioSettingsCard` (in `SignatureStudioSheetView.swift`) and embed it in `AccountsSettingsTab` right after `ContactsDirectorySettingsCard` (~12 lines added to `SettingsView+Accounts.swift`, keeping it well under 800 lines).
   - Build `SignatureStudioSheetView` (760×520pt Atelier sheet): left list of profiles + Add / From Template menu; right editor with Title field, Body `TextEditor`, variable insert pills (`{{name}}`, `{{email}}`, `{{date}}`), live preview card showing rendered RFC 3676 signature for selected account, and per-account New vs. Reply/Forward pickers.
4. **Compose Integration (`AppStore+Compose.swift`)**:
   - Add `signatureForAccount(id:context:)` delegating to `SignatureStudioStore.shared.resolvedSignature(...)` with `AccountConfig.signature` fallback.
   - Determine current compose context (`.reply` / `.forward` when `composeState.inReplyTo != nil` or subject starts with `Re:`/`Fwd:`, else `.newMessage`) so `prepareNewCompose`, `prepareReply`, `prepareForward`, and `switchComposeAccount` automatically apply the right signature. Keep `AppStore+Compose.swift` strictly ≤ 800 lines.
5. **Unit Tests (`SignatureStudioTests.swift`)**:
   - Cover variable rendering, context resolution (override, `__none__`, legacy fallback), deleting a profile cleans up assignments, JSON round-trip persistence, demo state, and 100% EN/ZH key parity.

## Acceptance Criteria

- `swift test --package-path apple --disable-xctest --filter SignatureStudioTests` passes 100%.
- `swift build --package-path apple` succeeds with zero warnings/errors.
- `bash scripts/check-file-lines.sh` passes (every modified/created file within redlines).
- `--demo --open-settings accounts` displays the Signature Studio card with populated demo summary pills and opens the functional Signature Studio sheet cleanly in Light/Dark × EN/ZH-Hans.
