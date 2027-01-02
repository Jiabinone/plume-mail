# Ticket: ai-compose-regional-variant-localizer-studio-01

## Objective
Implement the **Compose AI Regional Locale, Lexical Variant & Convention Localizer Studio** across `PlumeComposeKit`, `PlumeComposeUI`, `ComposeWindowView+RegionalLocalizerAi.swift`, and `ComposeWindowView+Polish.swift`.

## Strict Fast-Dev Constraints (MANDATORY)
- **DO NOT write unit tests.**
- **DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.**
- **DO NOT embed any API keys or secrets.**
- **DO NOT touch any file outside `owned_paths`.** (Notably do NOT touch `ComposeWindowView.swift` or `ComposeWindowView+Translation.swift`.)
- Ensure every Swift file is clean, Swift 6 `Sendable`-safe, uses explicit `import`s (never `@_exported import`), uses zero third-party packages, and stays well under **800 lines**.

## Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeRegionalLocalizerModels.swift` (NEW)
- `apple/Sources/PlumeComposeKit/ComposeRegionalLocalizerL10n.swift` (NEW)
- `apple/Sources/PlumeComposeKit/ComposeRegionalLocalizerEngine.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeRegionalLocalizerCardsView.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeRegionalLocalizerStudioSheetView.swift` (NEW)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+RegionalLocalizerAi.swift` (NEW)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift` (EDIT: ~18 lines in `polishMenu`)

## Implementation Requirements
1. **`PlumeComposeKit` Domain Layer**:
   - Define `ComposeRegionalLocale` (`zhCN`, `zhTW`, `zhHK`, `enUS`, `enGB`, `jaJP`, `deDE`, `deCH`, `esES`, `esMX`, `frFR`, `frCA`) with region flag/badge code, localized display names, language family, date format convention hint, and currency/tax convention hint.
   - Define `RegionalAdaptationCategory` (`vocabulary`, `dateTime`, `currencyTax`, `spelling`, `businessConvention`, `units`), `RegionalAdaptationItem` (with `isEnabled: Bool`), `AmbiguousDateAlert`, `RegionalFactGuardItem`, `RegionalFactGuardReport`, and `ComposeRegionalLocalizerReport`.
   - Implement `ComposeRegionalLocalizerEngine`:
     - `detectRecommendedTargetLocale(toField:subject:body:appLocaleCode:) -> ComposeRegionalLocale` inspecting recipient domains (`.tw`, `.hk`, `.co.uk`, `.uk`, `.jp`, `.ch`, `.de`, `.mx`, `.es`, `.ca`, `.fr`) and current draft script.
     - `detectAmbiguousDates(in text: String, targetLocale: ComposeRegionalLocale) -> [AmbiguousDateAlert]` finding patterns like `03/04/2027` or `04-05-27` where both day and month are `<= 12`, proposing unambiguous target-locale dates (e.g., `4 March 2027` for `enGB`, `March 4, 2027` for `enUS`, `2027年3月4日` for `zhCN`/`zhTW`/`jaJP`).
     - `buildPrompt(subject:body:targetLocale:glossaryTerms:ambiguousDates:) -> (system: String, prompt: String)` requesting strict JSON with `localized_subject`, `localized_body`, `summary_note`, `adaptations` (each with `category`, `original`, `localized`, `reason`), and `date_disambiguations`.
     - `parseResponse(_ raw: String, originalSubject: String, originalBody: String, targetLocale: ComposeRegionalLocale, usedAi: Bool, modelName: String?, latencyMs: Int?) -> ComposeRegionalLocalizerReport?` with tolerant JSON extraction and deterministic `verifyFactGuard(sourceText:localizedText:glossaryTerms:)`.
     - `buildDeterministicLocalize(subject:body:targetLocale:glossaryTerms:) -> ComposeRegionalLocalizerReport` implementing real curated lexical tables (`zhCN` ↔ `zhTW` / `zhHK`, `enUS` ↔ `enGB`, `deDE` ↔ `deCH` `ß/ss`, `esES` ↔ `esMX`, `frFR` ↔ `frCA`) + ambiguous date rewrites so `--demo` and offline mode deliver immediate real transformations (plus a built-in sample draft preview button if the compose body is currently empty).
     - `composeSelectedOutput(originalSubject: String, originalBody: String, report: ComposeRegionalLocalizerReport) -> (subject: String, body: String)` applying only adaptations where `isEnabled == true` (or using full `report.localizedSubject` / `report.localizedBody` when all items are enabled).
   - Implement `ComposeRegionalLocalizerL10n` with complete EN and ZH-Hans dictionaries.

2. **`PlumeComposeUI` Views (`package` visibility)**:
   - `ComposeRegionalLocalizerCardsView`:
     - Ambiguous Date Alert banner (amber highlight showing ambiguous date token + unambiguous regional rewrite),
     - Fact & Glossary Guard strip (green pass / amber check pill),
     - Interactive Adaptation Cards (`original` → `localized` diff pills, category badge, concise explanation, per-item toggle switch),
     - Live Localized Subject & Body preview card.
   - `ComposeRegionalLocalizerStudioSheetView`:
     - Compact header + Target Regional Locale segmented/chip selector grouped cleanly with recipient-domain recommendation badge,
     - Category filter chips (`All`, `Vocabulary`, `Dates`, `Currency/Tax`, `Spelling`, `Conventions`),
     - Privacy `localOnly` warning banner when cloud AI is blocked (falling back cleanly to deterministic local engine),
     - Footer actions: **Apply to Draft** (replaces editable body & optionally subject while keeping signature intact), **Copy Localized**, and **Re-Analyze**.

3. **`PlumeApp` Coordinator & Hookup**:
   - Follow the exact pattern of `ComposeWindowView+HonorificsAi.swift` in `ComposeWindowView+RegionalLocalizerAi.swift`:
     - `@MainActor @Observable final class ComposeRegionalLocalizerCoordinator` with `shared`, host registration (`registerHost` / `unregisterHost` / `resolvedActiveHostId`) to prevent duplicate sheets across `ViewThatFits`, `openStudio(...)`, `dismiss()`, `resetForSessionChange(...)`, `runLocalization(...)` calling `store.api.aiCompleteText(...)` with `TranslationGlossaryStore` auto-injection, and `toggleAdaptation(id:)`.
     - Signature-safe apply helper using `ComposeSignatureHelper.splitBodyAndSignature` and `ComposeSignatureHelper.joinBodyAndSignature` (matching `ComposeWindowView+HonorificsAi.swift`).
   - In `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift`, add the menu button inside `polishMenu(compact:)` right below `openHonorificsAiStudio()` and attach `.composeRegionalLocalizerSheetHost(...)` next to `.composeHonorificsAiStudioSheetHost(...)`.

## Acceptance Checklist (Code Review Only — No Build/Test Commands)
- All 7 owned files compile cleanly under Swift 6, use explicit imports, and stay well under 800 lines (`ComposeWindowView+Polish.swift` ~655 lines).
- `ComposeRegionalLocalizerL10n` has 100% EN/ZH key parity.
- Real `store.api.aiCompleteText` RPC, `localOnly` privacy check, glossary injection, deterministic fallback, selective per-item toggle, and signature-preserving apply are all implemented without stubs.
