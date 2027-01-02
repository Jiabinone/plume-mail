# Ticket: ai-compose-cultural-honorifics-and-salutation-architect-studio-01

## Goal
Implement the **Compose AI Cross-Cultural Honorifics, Salutation & Closing Etiquette Studio** across `PlumeComposeKit`, `PlumeComposeUI`, and `ComposeWindowView+HonorificsAi.swift` / `ComposeWindowView+Polish.swift`, giving cross-language email writers instant cultural honorific audits, pronoun-register checks, 3 curated salutation/opener/closing packages with bilingual back-translations, and one-click partial or full draft harmonization.

## Strict Constraints (Fast Dev Mode)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this round (compilation, line-limit checks, and live UI/AI QA are deferred to the batch verification round).
- Keep every new and edited `.swift` file strictly **≤ 800 lines**.
- **DO NOT** touch `ComposeWindowView+Toolbar.swift` or `ComposeWindowView.swift` (occupied/near limit); attach the sheet host modifier on `polishMenu` in `ComposeWindowView+Polish.swift` following the exact pattern of `.composePolishAiStudioSheetHost(...)`.
- Zero third-party Swift packages; explicit module imports only; no hardcoded API keys; full EN/ZH localization parity.

## Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeHonorificsModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeHonorificsL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeHonorificsEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeHonorificsCardsView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeHonorificsStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+HonorificsAi.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Polish.swift` (edit — add menu entry & host modifier)

## Implementation Checklist
1. **Models (`ComposeHonorificsModels.swift`)**:
   - Define `ComposeEtiquetteCulture` (`ja`, `ko`, `de`, `fr`, `zhHans`, `zhHant`, `enUS`, `enGB`, `es`) with native titles, honorific system labels (e.g., `敬語 / Keigo`, `Sie / du`, `vous / tu`, `합쇼체 / 해요체`), and target language code mapping.
   - Define `ComposeRecipientHierarchy` (`executiveClient`, `firstContact`, `seniorInternal`, `peerColleague`, `vendorSupport`).
   - Define `ComposeHonorificPackageTier` (`ceremonialFormal`, `standardBusiness`, `warmProfessional`), `ComposeHonorificIssue` (`severity`, `title`, `detail`, `bilingualTip`), `ComposeHonorificDiagnostic`, `ComposeHonorificPackage`, `ComposeHonorificFactGuard`, and `ComposeHonorificsReport`.
2. **Localization (`ComposeHonorificsL10n.swift`)**:
   - Provide complete symmetric `en` and `zh-Hans` localization maps for all culture names, hierarchy options, diagnostic warnings, package badges, button labels, apply toasts, and privacy/error states.
3. **Engine (`ComposeHonorificsEngine.swift`)**:
   - Implement `extractPrimaryRecipientName(from toField: String) -> String` and `detectRecommendedCulture(toField:subject:body:suggestedLanguage:) -> ComposeEtiquetteCulture`.
   - Implement deterministic `runLocalDiagnostic(body:culture:hierarchy:localeCode:) -> ComposeHonorificDiagnostic` checking opening/closing presence and mixed formality pronouns (`Sie`/`du`, `vous`/`tu`, `您`/`你`, `usted`/`tú`, Japanese `様` vs casual endings).
   - Implement `applyGreetingAndClosing(to body: String, salutation: String, opener: String, closing: String, signOff: String, activeSignature: String?) -> String` using `ComposeSignatureHelper.splitBodyAndSignature` so existing trailing signatures are preserved cleanly.
   - Implement `verifyFactGuard(original:rewritten:) -> ComposeHonorificFactGuard` ensuring numbers, currencies, and dates survive full draft harmonization.
   - Implement `buildPrompt(...) -> (system: String, prompt: String)` and tolerant JSON parser `parseAiResponse(...) -> ComposeHonorificsReport?` for `ai.complete_text` (`scenario: "compose"`, `response_format: "json"`, with `TranslationGlossaryStore.shared.rpcGlossaryParams`).
   - Implement rich deterministic `buildDemoReport(...)` producing authentic cultural honorifics packages for Japanese, German, French, Korean, Chinese, English, and Spanish in `--demo` mode.
4. **UI Views (`PlumeComposeUI`)**:
   - `ComposeHonorificsCardsView.swift`: Diagnostic score & warning strip, 3 interactive Etiquette Package cards (salutation, cultural opener, closing, sign-off, honorific system pill, bilingual back-translation, cultural rationale, **Apply Opening & Closing** + Copy buttons), and Full Harmonized Draft preview card with Fact-Guard badge and **Apply Full Draft** button.
   - `ComposeHonorificsStudioSheetView.swift`: `780×670` sheet with Culture dropdown/pills, Recipient Hierarchy selector, editable Recipient Name/Role input, Analyze / Regenerate button, local-only privacy notice when cloud AI is blocked, and smooth loading/empty/error states.
5. **App Integration (`ComposeWindowView+HonorificsAi.swift` & `ComposeWindowView+Polish.swift`)**:
   - Implement `ComposeHonorificsStudioCoordinator` (`@MainActor @Observable`, singleton with `registerHost`/`unregisterHost` deduplication to avoid duplicate sheets under `ViewThatFits`) and `.composeHonorificsAiStudioSheetHost(...)` modifier.
   - Add menu item inside `polishMenu` in `ComposeWindowView+Polish.swift` right below the Polish Studio button and attach `.composeHonorificsAiStudioSheetHost(...)`, applying greeting/closing or full rewrite into `store.composeState.body` with `draftSaved = false; scheduleDraftAutosave()` and action toast feedback.

## Definition of Done (No Build/Test Commands)
- All 7 owned files are written/updated cleanly with Swift 6 `package` access and exact imports.
- Real AI calls `store.client.aiCompleteText` with `TranslationGlossaryStore.shared.rpcGlossaryParams`; `--demo` mode works out-of-the-box with realistic multilingual honorifics packages.
- All files strictly ≤ 800 lines; EN/ZH localization keys 100% symmetric.
