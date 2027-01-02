# Ticket 01: Compose Cross-Cultural Diplomatic Tone Ladder & Negotiation Bilingual Studio

- **ID**: `ai-compose-diplomatic-tone-ladder-bilingual-studio-01`
- **Spec**: `docs/specs/ai-compose-diplomatic-tone-ladder-bilingual-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Scope & Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeDiplomaticLadderModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeDiplomaticLadderL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeDiplomaticLadderEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeDiplomaticLadderButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeDiplomaticLadderStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (minimal ≤ 6-line hook only)

## Implementation Requirements
1. **Domain Models & Symmetric L10n (`PlumeComposeKit`)**:
   - `ComposeDiplomaticLadderModels.swift`:
     - `DiplomaticScenario`: `.politeDecline`, `.scopePricePushback`, `.deadlineExtension`, `.overdueChase`, `.accountableApology`, `.firmBoundary` (each with SF Symbol and default recommended rung).
     - `DiplomaticCulturalProfile`: `.enUS`, `.enUK`, `.jaKeigo`, `.deSie`, `.frSoutenu`, `.koHonorific`, `.zhHans` (mapping to target language code, native label, etiquette hallmark badge).
     - `DiplomaticFirmnessRung`: `.warmCushioning` (1), `.balancedDiplomatic` (2), `.firmPrincipled` (3), `.formalEscalation` (4).
     - `CulturalLandmineFinding` (`id`, `sourcePhrase`, `severity`, `culturalRisk`, `suggestedSoftener`).
     - `DiplomaticLadderRungDraft` (`rung`, `subject`, `body`, `backTranslation`, `culturalRationale`, `etiquetteMarkers`, `factGuard`).
     - `DiplomaticFactGuardSummary` (`checkedTokens`, `missingTokens`, `isAllPreserved`).
     - `DiplomaticLadderReport` (`scenario`, `profile`, `backTranslationLanguage`, `landmines`, `rungs`, `recommendedRung`, `glossaryAppliedCount`, `isDemoFallback`).
   - `ComposeDiplomaticLadderL10n.swift`: 100% symmetric EN and ZH-Hans keys.
2. **Engine (`ComposeDiplomaticLadderEngine.swift`)**:
   - `detectDeterministicLandmines(subject:body:profile:localeCode:)`: offline instant scanner flagging blunt/high-friction English & Chinese patterns (e.g., "you must", "asap", "why didn't you", "unacceptable", "no,", "必须", "马上", "为什么还没", "不可能") so users see immediate diagnostics before even invoking AI.
   - `inferDefaultScenario(subject:body:)` and `inferDefaultProfile(suggestedLanguage:recipientAddresses:fallbackLocale:)` for smart zero-friction defaults.
   - `buildPrompt(subject:body:userIntent:scenario:profile:backTranslationLocale:glossaryEntries:)`: strict JSON system & user prompt instructing Responses API (`ai.complete_text`) to return `landmines`, `recommended_rung`, and all 4 calibrated rungs with `subject`, `body`, `back_translation`, `cultural_rationale`, and `etiquette_markers`, while preserving locked `TranslationGlossaryEntry` terms and all factual numbers/dates/currencies.
   - `parseReport(rawResponse:sourceSubject:sourceBody:scenario:profile:backTranslationLocale:glossaryCount:)`: tolerant JSON extractor (strips code fences / leading prose) + runs deterministic `verifyFactGuard(sourceText:targetText:)` on every rung.
   - `formatBilingualReference(rung:localeCode:)` for optional bilingual insertion.
   - `demoReport(subject:body:scenario:profile:backTranslationLocale:)`: rich, culturally authentic 4-rung demo data across all scenarios & profiles (including Japanese Keigo クッション言葉, German Sie, UK/US English, ZH-Hans).
3. **Atelier UI (`PlumeComposeUI`)**:
   - `ComposeDiplomaticLadderButtonView.swift`: compact toolbar pill (`scale.3d` or `dial.medium` icon) matching sibling buttons (`ComposeDualLanguageAudienceButtonView`, `ComposeReplyCoverageAiButtonView`), presenting `ComposeDiplomaticLadderStudioSheetView` and invoking `onDraftMutated()` when applied.
   - `ComposeDiplomaticLadderStudioSheetView.swift` (keep ≤ 750 lines):
     - Header with title, scenario badge, privacy badge (local AI vs. cloud host vs. local-only privacy block with Open AI Settings button).
     - Configuration bar: Scenario segmented/menu picker, Cultural Profile picker, optional extra constraint/intent one-liner (e.g., "keep 15% discount cap / mention Q3"), and Generate 4-Rung Ladder CTA.
     - Cultural Landmine Strip showing deterministic + AI-detected friction points from the current draft.
     - Interactive 4-Rung Firmness Ladder selector (4 sleek cards showing rung level 1–4, recommended badge, Fact-Guard status dot) driving a split detail workspace:
       - Left pane: Target-language Subject + Body + Cultural Etiquette Markers & Rationale.
       - Right pane: Native Back-Translation Verification + Fact-Guard token parity pills.
     - Footer actions: Copy, Append Bilingual Reference, Apply Body, Apply Subject & Body (primary CTA).
4. **Toolbar Integration (`ComposeWindowView+Toolbar.swift`)**:
   - Add `ComposeDiplomaticLadderButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` inside `secondaryActionButtons(tier:)`. Keep total lines ≤ 550.

## Redlines & Zero-Compile Fast Dev Rules
- Every Swift file MUST stay ≤ 800 lines; zero third-party dependencies; Swift 6 `Sendable` / `package` access compliance; explicit imports (`import PlumeComposeKit`, `import PlumeComposeUI`).
- **Fast dev mode**: Do NOT write unit tests, and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Write clean, compiling production code with complete EN/ZH parity and `--demo` fixtures, then finish.
