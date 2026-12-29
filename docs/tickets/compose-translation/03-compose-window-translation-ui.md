# Ticket 03: Compose Window Translation UI & `--open-compose` Launch Routing

- **Status**: done
- **Blocked by**: `01-daemon-client-translate-text.md`, `02-models-store-privacy-l10n.md`
- **Spec**: `docs/specs/compose-translation.md`

## Scope
1. In `apple/Sources/PlumeApp/Views/ComposeWindowView.swift`:
   - Import `Translation` and wire `.translationTask(composeTranslationConfig)` for Apple on-device offline translation (supporting macOS 15+ `TranslationSession`, handling errors gracefully).
   - Default engine to `.system` (Apple on-device offline). Default target language to `store.composeState.suggestedTranslateLanguage ?? (store.effectiveLocaleCode.hasPrefix("zh") ? .en : .zhHans)` and update when `suggestedTranslateLanguage` changes.
   - Add a compact **Translate ▾** (`Menu`) button in the footer toolbar (between follow-up checkbox and Schedule/Send):
     - Section 1: Target language picker (`TranslationTargetLanguage.allCases`), clicking a language immediately translates with the active engine (or triggers cloud confirmation if needed).
     - Section 2: Engine selector:
       - Apple On-Device Translation (`本机离线` / `On-Device`)
       - AI Translation — dynamically labeled:
         - If `!store.settings.ai.enabled` (unless demo mode) → clearly marked / disabled if unavailable, or in demo mode labeled appropriately;
         - If `store.settings.ai.isLocalEndpoint` → labeled `本地 AI（零上传）` / `Local AI (On-Device)`;
         - Otherwise → labeled `云端 AI（<host>）` / `Cloud AI (<host>)`, and **disabled** when `store.composeTranslateLocalOnly` is `true` (with a caption explaining Privacy Settings restricts cloud upload).
     - Option to toggle whether to also translate the subject line (default: body + subject when subject is non-empty, or body-only if empty).
   - First-time Cloud AI confirmation `.alert`:
     - Shown before the first cloud AI compose translation when `!store.settings.ai.isLocalEndpoint && !store.composeCloudTranslateConfirmed`.
     - Clearly states only draft subject and body are sent to `<host>` (no recipients, headers, or attachments).
     - Buttons: "Continue & Remember", "Translate Once", "Cancel".
   - Non-destructive **Translation Preview Panel** above the footer bar when a translation is ready (or loading / error):
     - Header showing engine + privacy badge (`本机离线` / `本地 AI` / `云端 · <host>`), target language, and close (`xmark`) button.
     - Scrollable translated text preview (and translated subject if changed), max height ~130pt so the editor stays visible.
     - Action buttons: **Replace Body** (and subject if translated), **Insert Bilingual** (keeps original + separator + translated), **Copy**.
   - **Undo / Restore Original** strip:
     - After applying Replace or Insert Bilingual, store pre-apply `(subject, body)` snapshot and show a slim dismissible bar with a one-click **Restore Original** button; auto-clear if user clicks Restore or dismisses.
2. In `apple/Sources/PlumeApp/PlumeApp.swift` (or `MainSplitView.swift`):
   - When `store.launchOpenCompose` is `true`, seed a sample Chinese draft in demo mode (if body is empty) and call `openWindow(id: "compose")` on appear so Zero-Hijack visual verification can capture the Compose window directly.

## Acceptance Criteria
- [x] Default engine in Compose is Apple on-device offline translation.
- [x] Cloud AI shows explicit badge, triggers first-time confirmation alert, and is disabled when `composeTranslateLocalOnly` is enabled.
- [x] Preview panel supports Replace Body, Insert Bilingual, and Close; post-apply Undo restores original draft cleanly.
- [x] Reply draft auto-selects incoming email's language as target language.
- [x] `--open-compose` opens the Compose window cleanly in `--demo` mode.
- [x] `swift build --package-path apple` succeeds with zero errors (full `build-macos-app.sh --install` deferred to packaging/visual verification).
