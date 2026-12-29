# Ticket 02: Models, AppStore Privacy/Reply-Language State, Settings Privacy Toggle & L10n

- **Status**: done
- **Blocked by**: none
- **Spec**: `docs/specs/compose-translation.md`

## Scope
1. In `apple/Sources/PlumeModels/Models.swift` (or `TranslationSupport.swift`):
   - Add computed helpers on `AiConfig`:
     - `public var isLocalEndpoint: Bool` — `true` iff `backend == .api` and the host of `baseUrl` is `localhost`, `127.0.0.1`, `::1`, or ends with `.local`.
     - `public var endpointDisplayHost: String` — clean host string for `baseUrl` (or `cliPreset.rawValue` when `backend == .cli`) for cloud upload disclosure badges.
   - Add a helper function `detectComposeTargetLanguage(from text: String) -> TranslationTargetLanguage?` using `NaturalLanguage.NLLanguageRecognizer` (returns one of the supported `TranslationTargetLanguage` cases when detected with confidence, else `nil`).
2. In `apple/Sources/PlumeApp/State/AppStore.swift`:
   - Add `public var suggestedTranslateLanguage: TranslationTargetLanguage? = nil` to `ComposeDraftState`.
   - In `prepareReply(detail:replyAll:)`, detect the incoming message's language from `detail.summary.subject + "\n" + detail.textBody` and set `composeState.suggestedTranslateLanguage`.
   - Add persisted `UserDefaults` preferences on `AppStore`:
     - `var composeTranslateLocalOnly: Bool` (key `"plume.composeTranslateLocalOnly"`, default `false`) + `setComposeTranslateLocalOnly(_:)`
     - `var composeCloudTranslateConfirmed: Bool` (key `"plume.composeCloudTranslateConfirmed"`, default `false`) + `setComposeCloudTranslateConfirmed(_:)`
   - Add `var launchOpenCompose: Bool = false` (parsed from `--open-compose` CLI flag in `AppStore.init`, in-memory override just like `--open-settings`).
3. In `apple/Sources/PlumeApp/Views/SettingsView.swift`:
   - In the Privacy tab, add a toggle for `composeTranslateLocalOnly` with clear title and hint explaining that enabling it restricts compose translation to on-device Apple Translation and local AI endpoints only.
4. In `apple/Sources/PlumeModels/Resources/en.lproj/Localizable.strings` and `zh-Hans.lproj/Localizable.strings`:
   - Add all EN & ZH-Hans keys needed for Privacy setting + Compose translation menu, badges, confirmation alert, preview panel, and undo banner (strict 1:1 key parity).

## Acceptance Criteria
- [x] `AiConfig.isLocalEndpoint` and `endpointDisplayHost` implemented.
- [x] `ComposeDraftState.suggestedTranslateLanguage` populated in `prepareReply`.
- [x] `composeTranslateLocalOnly`, `composeCloudTranslateConfirmed`, and `--open-compose` wired in `AppStore`.
- [x] Privacy tab in `SettingsView` includes the local-only compose translation toggle.
- [x] All new localization keys exist in both `en.lproj` and `zh-Hans.lproj` with identical key sets.
