# Signature Studio & Context-Aware Reply Defaults

## Problem Statement

Heavy email users (founders, engineers, executives, consultants) routinely need different signatures for **New Messages** (full name, title, company, links) versus **Replies & Forwards** (compact sign-off or none at all), and often switch between multiple persona signatures (e.g., Executive, Engineering, Bilingual). Currently, Plume Mail only exposes a single raw text box per account in `EditAccountView` with no multi-signature library, no starter templates, no variable interpolation, no live preview, and no separate default for New vs. Reply/Forward emails.

## Solution

Introduce a local-first, zero-dependency **Signature Studio** inside **Settings → Accounts** (`--open-settings accounts`) paired with context-aware signature resolution in `AppStore+Compose`:

1. **Multi-Signature Library & Templates (`SignatureStudioModels.swift`)**:
   - Named `SignatureProfile` entries (`id`, `title`, `body`, `isCompact`, `updatedAtTs`) persisted locally in JSON (`Application Support/PlumeMail/signature-studio.json`, isolated in-memory during `--demo` mode so real user data is never touched).
   - Built-in starter templates (Minimal, Executive, Engineering, Bilingual EN/ZH) that can be added with one click.
   - Deterministic variable interpolation (`{{name}}`, `{{email}}`, `{{date}}`) evaluated cleanly per account.
   - Per-account `AccountSignatureAssignment` mapping `newMessageSignatureId: String?` (nil = fallback to legacy `AccountConfig.signature`, `"__none__"` sentinel = explicitly no signature) and `replyForwardSignatureId: String?`.
2. **Signature Studio UI (`SignatureStudioSheetView.swift` & `SettingsView+Accounts.swift`)**:
   - Add a compact `SignatureStudioSettingsCard` directly inside `AccountsSettingsTab` (visible immediately on `--demo --open-settings accounts`) summarizing configured signatures and per-account New vs. Reply/Forward defaults, with a primary button to open `SignatureStudioSheetView`.
   - Two-column macOS Atelier sheet: left sidebar listing saved signatures + `+ New` / Starter Template menu; right workspace with title/body editor, variable quick-insert chips (`{{name}}`, `{{email}}`, `{{date}}`), live formatted Light/Dark email preview card, and per-account **New Email** / **Reply & Forward** default pickers.
3. **End-to-End Compose Resolution (`AppStore+Compose.swift`)**:
   - Extend `signatureForAccount(id:context:)` with `SignatureComposeContext` (`.newMessage`, `.reply`, `.forward`).
   - `prepareNewCompose` resolves `.newMessage`; `prepareReply` and `prepareForward` resolve `.reply` / `.forward` (preserving full backward compatibility with `AccountConfig.signature` when no Studio override is assigned).
   - `switchComposeAccount(to:)` swaps cleanly using the active compose context without modifying `ComposeWindowView.swift`.

## User Stories

1. As a daily email user, I want to configure a full signature for new emails and a short sign-off (or none) for replies and forwards per account, so my reply threads stay clean and concise.
2. As a user with multiple roles, I want a library of reusable named signatures with starter templates and dynamic `{{name}}` / `{{email}}` / `{{date}}` tokens, so I can set up professional signatures in seconds.
3. As a user editing a signature, I want a live formatted preview card that adapts to Light and Dark appearance, so I know exactly how my sign-off renders before sending.
4. As a bilingual user, I want 100% EN and ZH-Hans localization across the settings card, studio sheet, templates, and preview labels.
5. As a reviewer running `--demo --open-settings accounts`, I want realistic pre-seeded demo signatures and per-account assignments immediately visible without touching my real preferences.

## Implementation Decisions

- **Pure-Swift Models (`apple/Sources/PlumeModels/SignatureStudioModels.swift`)**:
  - `SignatureComposeContext`: `.newMessage`, `.reply`, `.forward`
  - `SignatureProfile`: `Codable, Identifiable, Equatable, Sendable`
  - `AccountSignatureAssignment`: `Codable, Equatable, Sendable` with explicit sentinel `SignatureStudioEngine.noSignatureSentinel = "__none__"` to distinguish "explicitly disabled" from "inherit legacy `AccountConfig.signature`".
  - `SignatureStudioEngine`: pure functions for variable interpolation (`renderBody(_:accountName:accountEmail:date:)`), context resolution (`resolveSignature(accountId:context:state:accountFallback:accountName:accountEmail:date:)`), starter templates (`starterTemplates(localeCode:)`), and demo fixture factory (`demoState(accounts:)`).
  - `SignatureStudioStore`: `@MainActor @Observable` store handling JSON load/save with atomic write, plus an in-memory `--demo` session mode that never writes to disk.
- **Localization (`apple/Sources/PlumeModels/SignatureStudioL10n.swift`)**:
  - Self-contained EN / ZH-Hans dictionary with `string(_:localeCode:)` and `format(_:localeCode:_:)`, keeping `Localizable.strings` untouched and guaranteeing 100% parity via unit tests.
- **File Size Hygiene**:
  - Keep `SettingsView+Accounts.swift` (currently 695 lines) and `AppStore+Compose.swift` (currently 743 lines) strictly under 800 lines by placing the card and sheet in `SignatureStudioSheetView.swift` and keeping edits in both existing files minimal (~20–30 lines each).

## Testing Decisions

- **Unit Tests (`apple/Tests/PlumeModelsTests/SignatureStudioTests.swift`)**:
  - Variable interpolation (`{{name}}`, `{{email}}`, `{{date}}`, unknown tokens preserved safely)
  - Context resolution priority: explicit profile ID → explicit `__none__` → legacy `AccountConfig.signature` fallback
  - Profile CRUD (add, update, delete auto-clears dangling account assignments)
  - JSON persistence round-trip using a temporary directory
  - Demo state generation produces non-empty profiles and distinct New vs. Reply assignments
  - 100% EN/ZH localization key parity
- **Visual QA**:
  - Verify `--demo --open-settings accounts` in Light/Dark × EN/ZH-Hans via Zero-Hijack Peekaboo + `decision-gate` (`ui-qa`).

## Out of Scope

- Rich HTML WYSIWYG image upload/embedding inside signatures (plain text / Markdown-compatible RFC 3676 signatures only).
- Modifying `ComposeWindowView.swift` (owned by an in-flight ticket).
