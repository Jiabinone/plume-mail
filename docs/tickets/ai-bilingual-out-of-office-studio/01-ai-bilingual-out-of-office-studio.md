# Ticket: ai-bilingual-out-of-office-studio-01

## Goal
Build an **AI Bilingual Out-of-Office Auto-Responder & Cultural Etiquette Studio** directly inside `OutOfOfficeStudioSheetView` (`PlumeProductivityKit` + `PlumeProductivityUI`) so cross-border users can generate, translate, factually verify, and apply bilingual Out-of-Office auto-replies via `Responses API (/responses)` or `--demo` mode.

## Spec Reference
- `docs/specs/ai-bilingual-out-of-office-studio.md`

## Owned Paths (Strictly Stay Within These Paths)
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/OutOfOfficeAiL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/OutOfOfficeStudioSheetView.swift` (modify)
- `apple/Sources/PlumeProductivityUI/Views/OutOfOfficeStudioSheetView+AiBilingual.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/OutOfOfficeAiPreviewCardView.swift` (new)

## Zero-Compile Fast Dev Mode Contract (STRICT)
- **DO NOT write unit tests.**
- **DO NOT run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.**
- Compilation, line-count redline enforcement, and live UI/AI QA are batched in the scheduled verification round.
- Carefully self-review all Swift 6 types, `Sendable` conformances, `public`/`package`/`internal` access control, imports (`import PlumeProductivityKit` in `PlumeProductivityUI`!), `PlumePalette`/`PlumeTypography`/`PlumeMetrics` symbols, and keep EVERY `.swift` file strictly **≤ 800 lines**.

## Implementation Checklist

1. **Models (`PlumeProductivityKit/OutOfOfficeAiModels.swift`)**
   - Define `public` `Sendable` `Codable` types:
     - `OutOfOfficeAiScenario`: `vacation`, `businessTravel`, `conference`, `leave`, `holiday`, `custom`.
     - `OutOfOfficeAiTone`: `clientProfessional`, `executiveConcise`, `warmFriendly`, `formalCompliance`.
     - `OutOfOfficeAiLanguage`: `zhCN = "zh-CN"`, `en = "en"`, `ja = "ja"`, `ko = "ko"`, `de = "de"`, `fr = "fr"`, `es = "es"` with `defaultPrimary(localeCode:)` and `defaultSecondary(for primary:)` (e.g., `zhCN` pairs with `en`, `en` pairs with `zhCN`).
     - `OutOfOfficeAiLayoutMode`: `stackedBilingual`, `primaryOnly`.
     - `OutOfOfficeAiRequest`: scenario, tone, primaryLanguage, secondaryLanguage (`OutOfOfficeAiLanguage?`), layoutMode, senderName, startDate (`Date?`), endDate (`Date?`), delegateName, delegateEmail, emergencyContact, extraNote.
     - `OutOfOfficeAiFactCheckItem`: `id`, `label`, `token`, `inPrimary: Bool`, `inSecondary: Bool`.
     - `OutOfOfficeAiDraftResult`: `primaryLanguage`, `secondaryLanguage`, `primarySubjectPrefix`, `secondarySubjectPrefix`, `combinedSubjectPrefix`, `primaryBody`, `secondaryBody`, `combinedBody`, `etiquetteNote`, `factChecks: [OutOfOfficeAiFactCheckItem]`, `isDemoFallback: Bool`, `generatedAt: Date`.

2. **Engine (`PlumeProductivityKit/OutOfOfficeAiEngine.swift`)**
   - `assembleBilingualSubject(primary:secondary:layoutMode:) -> String` (e.g., `Out of Office / 休假自动回复:`) and `assembleBilingualBody(primary:secondary:primaryLang:secondaryLang:layoutMode:) -> String` (clean `---` divider between languages).
   - `verifyFactualPreservation(request:primaryBody:secondaryBody:localeCode:) -> [OutOfOfficeAiFactCheckItem]`: extracts critical tokens (delegate email, delegate name, emergency contact, formatted return date day/month digits) and checks presence in primary and secondary text.
   - `buildGenerateInstruction(request: OutOfOfficeAiRequest) -> String`: strict JSON instruction requesting `primary_subject_prefix`, `primary_body`, `secondary_subject_prefix`, `secondary_body`, `etiquette_note` with explicit return-date & delegate preservation rules.
   - `parseGenerateResponse(_ raw: String, request: OutOfOfficeAiRequest, localeCode: String) -> OutOfOfficeAiDraftResult`: resilient fence-stripping JSON parser with clean fallback and automatic `verifyFactualPreservation` attachment.
   - `buildResultFromTranslatedDraft(originalSubject:originalBody:translatedSubject:translatedBody:primaryLang:secondaryLang:request:localeCode:) -> OutOfOfficeAiDraftResult` for the "Translate Current Draft" flow using `store.client.aiTranslateText`.
   - Cache key & JSON codec (`ooo_ai:<accountId>:<fingerprint>`) for `store.client.getTranslationCache`/`setTranslationCache`.
   - Rich deterministic `demoGenerate(request:localeCode:)` and `demoTranslateCurrentDraft(...)` supporting EN, ZH-Hans, JA, KO, DE, FR, ES with realistic tone variations, locale-formatted dates, and delegate handoff lines.

3. **Localization (`PlumeProductivityKit/OutOfOfficeAiL10n.swift`)**
   - Complete EN and ZH-Hans string dictionary with strict 1:1 key parity for tab label, scenarios, tones, languages, layout modes, form fields, buttons, factual guard badges, etiquette note header, AI-disabled state, and toasts.

4. **UI (`OutOfOfficeStudioSheetView.swift`, `+AiBilingual.swift`, `OutOfOfficeAiPreviewCardView.swift`)**
   - In `OutOfOfficeStudioSheetView.swift`:
     - Add `import PlumeProductivityKit`.
     - Promote `WorkspaceTab` to `enum WorkspaceTab { case settings, aiBilingual, preview }` and add `@Environment(\.openSettings) var openSettings`.
     - Add compact AI studio `@State` properties (`aiScenario`, `aiTone`, `aiPrimaryLang`, `aiSecondaryLang`, `aiLayoutMode`, `aiDelegateName`, `aiDelegateEmail`, `aiEmergencyContact`, `aiExtraNote`, `aiResult`, `aiResultFromCache`, `isGeneratingAi`, `aiError`) and promote the minimal shared properties (`draft`, `useStartDate`, `useEndDate`, `startDate`, `endDate`, `activeTab`, `locale`, `selectedAccount`, `palette`, `reduceMotion`) from `private` to `internal`.
     - Add the `AI Bilingual` tab pill (`sparkles` icon) in `workspaceTabBar` and switch on `activeTab` in `workspaceColumn` to render `aiBilingualWorkspaceContent`.
     - Keep `OutOfOfficeStudioSheetView.swift` strictly **≤ 740 lines**.
   - In `OutOfOfficeStudioSheetView+AiBilingual.swift`:
     - Build the structured Atelier controls card (Scenario chips, Tone chips, Primary/Secondary language menus, Layout toggle, Delegate & Emergency Contact inputs, Extra Note field) + Action buttons (**Generate Bilingual OOO** and **Translate Current Draft**).
     - Live AI flow:
       - **Generate Bilingual OOO**: if `let anchorId = store.selectedMessageId ?? store.messages.first?.id`, call `store.client.aiDraftReply(messageId: anchorId, instruction: ..., outputLanguage: aiPrimaryLang.rawValue)`. If `anchorId == nil`, generate local primary scaffold and call `store.client.aiTranslateText` to localize primary/secondary seamlessly via `Responses API (/responses)`!
       - **Translate Current Draft**: directly call `store.client.aiTranslateText(subject: draft.subjectPrefix, body: draft.bodyTemplate, targetLanguage: targetLang.rawValue)`.
       - Cache results in SQLite via `getTranslationCache`/`setTranslationCache`.
     - Demo flow: calls `OutOfOfficeAiEngine.demoGenerate` / `demoTranslateCurrentDraft` when live AI is off and `store.isDemoMode || store.launchDemoMode`.
     - Apply handlers: update `draft.subjectPrefix` & `draft.bodyTemplate`, show toast via `store.showActionToast(...)`, and let user review/save immediately.
   - In `OutOfOfficeAiPreviewCardView.swift`:
     - Side-by-side Primary / Secondary preview panes, Subject Prefix preview pill, Factual Preservation Guard checkmarks/warnings, Cultural Etiquette note banner, and Apply Bilingual / Apply Primary / Copy buttons.

## Acceptance Criteria (Verified in Scheduled Verification Round)
- Clean compilation across `PlumeProductivityKit`, `PlumeProductivityUI`, and `PlumeApp`.
- Every touched/created file ≤ 800 lines; 100% EN/ZH L10n key parity; zero overlap with `AiMeetingPrep*` / `CalendarInvite*` / `MeetingsAgenda*`.
- In `--demo --open-settings accounts`, opening Out-of-Office Studio -> `AI Bilingual` tab renders cleanly in EN/ZH and Light/Dark, generates bilingual drafts with factual check badges, and applies them to the account OOO draft.
- With real Responses API enabled, both Generate Bilingual OOO and Translate Current Draft execute live AI calls and cache results.
