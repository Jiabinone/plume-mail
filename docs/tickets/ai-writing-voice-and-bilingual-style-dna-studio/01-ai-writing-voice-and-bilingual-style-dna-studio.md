# Ticket 01: AI Personal Bilingual Writing Voice & Style DNA Studio

## Objective
Build Plume Mail's **AI Personal Bilingual Writing Voice & Style DNA Studio** in `PlumeProductivityKit` and `PlumeProductivityUI`, mounted as a sleek settings card inside `Settings -> AI` (`SettingsView+AI.swift`), enabling users to extract their authentic writing voice from Sent emails, customize banned AI clichés and per-language personas, and live-test cross-language voice calibration with back-translation verification.

## Fast-Dev Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Deliver complete, cleanly structured, compilable production code with zero placeholders/stubs, zero third-party Swift packages, full EN/ZH L10n symmetry, rich `--demo` data, and every file strictly ≤ 800 lines.

## Owned Paths (Do NOT edit outside this list)
- `apple/Sources/PlumeProductivityKit/WritingVoiceDnaModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/WritingVoiceDnaStore.swift` (new)
- `apple/Sources/PlumeProductivityKit/WritingVoiceDnaEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/WritingVoiceDnaL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/WritingVoiceSettingsCardView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/WritingVoiceDnaStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift`

## Implementation Plan

### 1. Models (`apple/Sources/PlumeProductivityKit/WritingVoiceDnaModels.swift`)
- Define `Sendable`, `Codable`, `Equatable` models with `package` visibility:
  - `WritingVoiceTraitScores`: `directness: Int`, `warmth: Int`, `conciseness: Int`, `formality: Int` (clamped 0...100).
  - `WritingVoiceClicheRule`: `id: String`, `phrase: String`, `languageCode: String`, `replacementHint: String`, `isEnabled: Bool`.
  - `WritingVoiceLanguagePersona`: `id: String` (matches `TranslationTargetLanguage.rawValue`), `languageCode: String`, `registerLabel: String`, `preferredGreeting: String`, `preferredClosing: String`, `culturalRule: String`.
  - `WritingVoiceProfile`: `isEnabled: Bool`, `profileName: String`, `summary: String`, `traits: WritingVoiceTraitScores`, `preferredOpenings: [String]`, `preferredClosings: [String]`, `structuralHabits: [String]`, `bannedCliches: [WritingVoiceClicheRule]`, `languagePersonas: [WritingVoiceLanguagePersona]`, `extractedSampleCount: Int`, `updatedAtTs: Int64`.
  - `WritingVoiceExtractionSample`: `subject: String`, `snippet: String`, `recipientHint: String`.
  - `WritingVoiceSandboxPreset`: `id: String`, `titleEn: String`, `titleZh: String`, `sourceDraft: String`, `defaultTarget: TranslationTargetLanguage`.
  - `WritingVoiceCalibrationResult`: `rewrittenSubject: String`, `rewrittenBody: String`, `backTranslation: String`, `clichesEliminated: [String]`, `styleSignalsApplied: [String]`, `voiceMatchScore: Int`, `rationale: String`, `targetLanguage: TranslationTargetLanguage`, `usedDemoFallback: Bool`.
  - `WritingVoiceStudioTab`: `.dna`, `.personas`, `.sandbox`.

### 2. Local Persistence & Demo Preset (`apple/Sources/PlumeProductivityKit/WritingVoiceDnaStore.swift`)
- `@Observable @MainActor package final class WritingVoiceDnaStore`:
  - `package static let shared = WritingVoiceDnaStore()`
  - `package var profile: WritingVoiceProfile`
  - Demo-isolated storage URL (`Application Support/PlumeMail/writing-voice-dna.json` vs in-memory/demo seed when `isDemo == true` so `--demo` never mutates real user data).
  - `configureForMode(isDemo: Bool, localeCode: String)` seeding a high-craft bilingual executive default profile (directness 82, warmth 64, conciseness 86, formality 68; 6 realistic EN/ZH anti-cliché rules; EN/ZH/JA/DE/FR personas).
  - Mutators with automatic persistence: `setEnabled(_:)`, `updateProfile(_:)`, `toggleCliche(id:)`, `addCliche(phrase:replacementHint:languageCode:)`, `removeCliche(id:)`, `updatePersona(_:)`, `resetToDefault(localeCode:)`.

### 3. AI Extraction & Live Calibration Engine (`apple/Sources/PlumeProductivityKit/WritingVoiceDnaEngine.swift`)
- `package enum WritingVoiceDnaEngine`:
  - `package static func demoSentSamples(localeCode: String) -> [WritingVoiceExtractionSample]` returning 5 realistic bilingual outgoing email samples (EN engineering decision, ZH executive alignment, JA vendor follow-up, EN terse status update, ZH project wrap-up).
  - `package static func sandboxPresets() -> [WritingVoiceSandboxPreset]` returning 3 rich before/after test drafts (robotic AI English follow-up with clichés, rough Chinese bullet notes to Japanese client, stiff German/English partner escalation).
  - `package static func compileStyleDirective(profile: WritingVoiceProfile, targetLanguage: TranslationTargetLanguage, localeCode: String) -> String`: deterministic prompt-ready style guide summarizing traits, preferred openings/closings, structural habits, active banned clichés, and matching language persona.
  - `package static func extractVoiceDna(samples: [WritingVoiceExtractionSample], currentProfile: WritingVoiceProfile, client: PlumeAPIClient, aiEnabled: Bool, isDemo: Bool, localeCode: String) async throws -> WritingVoiceProfile`:
    - When `aiEnabled`: calls `client.aiCompleteText(system: ..., prompt: ..., scenario: "compose", outputLanguage: localeCode, responseFormat: "json")` with strict JSON schema, strips code fences, parses robustly with fallback normalization.
    - When `!aiEnabled && isDemo`: synthesizes a rich deterministic extraction from the samples (analyzing average length, greeting/closing tokens, cliché absence, and returning updated `WritingVoiceProfile`).
  - `package static func calibrateDraft(draft: String, targetLanguage: TranslationTargetLanguage, profile: WritingVoiceProfile, client: PlumeAPIClient, aiEnabled: Bool, isDemo: Bool, localeCode: String) async throws -> WritingVoiceCalibrationResult`:
    - When `aiEnabled`: calls `client.aiCompleteText(...)` injecting `compileStyleDirective(...)`, returning voice-matched subject/body, native-language back-translation, clichés stripped, applied signals, score, and rationale.
    - When `!aiEnabled && isDemo`: performs deterministic cliché stripping + realistic bilingual voice-matched calibration output with back-translation so `--demo` works seamlessly without an API key.

### 4. Symmetric Localization (`apple/Sources/PlumeProductivityKit/WritingVoiceDnaL10n.swift`)
- Complete EN and ZH-Hans dictionary with `package static func string(_ key: String, localeCode: String) -> String` and `format(...)` for every label, slider title, tab name, CTA button, status badge, empty state, and error message.

### 5. Settings Card & Studio Sheet (`PlumeProductivityUI`)
- Create `apple/Sources/PlumeProductivityUI/Views/WritingVoiceSettingsCardView.swift`:
  - Atelier `SettingsSectionCard` displaying:
    - Waveform / signature badge icon + active profile name & concise summary;
    - Enable/disable toggle bound to `WritingVoiceDnaStore.shared`;
    - Compact trait & cliché pills (`Direct 82%`, `Concise 86%`, `6 Clichés Blocked`, `5 Language Personas`);
    - Primary/secondary button **"Open Style DNA Studio"** opening `.sheet(isPresented: $showStudio)`.
  - Calls `WritingVoiceDnaStore.shared.configureForMode(isDemo: store.isDemoMode || store.launchDemoMode, localeCode: store.effectiveLocaleCode)` on `.task(id: store.isDemoMode)`.
- Create `apple/Sources/PlumeProductivityUI/Views/WritingVoiceDnaStudioSheetView.swift`:
  - Clean 860×640 macOS Atelier sheet with header, segmented 3-tab picker (`.dna`, `.personas`, `.sandbox`), and footer bar (status hint + **"Copy Style Directive"** + **"Done"**).
  - **Tab 1 (`Voice DNA`)**:
    - Action banner with **"Extract My Voice from Sent Mail"** button (loads sent samples from `store.messages` / `Sent` + demo fallback, calls `WritingVoiceDnaEngine.extractVoiceDna`, displays progress/error inline) and **"Reset Default"**;
    - Editable profile name & summary;
    - 4 smooth numeric sliders (`Directness`, `Warmth`, `Conciseness`, `Formality`);
    - Structural habits & greeting/closing chips;
    - **Banned AI Clichés** list with toggle switches, replacement hints, inline add-cliché input row, and delete button.
  - **Tab 2 (`Language Personas`)**:
    - Language selector pills (`EN`, `中文`, `日本語`, `DE`, `FR`, `ES`, `KO`) + editable card for Register, Preferred Greeting, Preferred Sign-Off, and Cultural Etiquette Rule.
  - **Tab 3 (`Live Voice Sandbox`)**:
    - Sample preset chips, editable draft `TextEditor`, target language picker, **"Calibrate in My Voice"** CTA;
    - Result card showing Voice Match Score pill, eliminated cliché strike-through badges, side-by-side / stacked **Voice-Matched Email** + **Back-Translation Verification**, **"Copy Draft"** button, and **"Open in Compose"** button (pre-filling `store.composeState.subject` / `store.composeState.body` and opening the compose window via `@Environment(\.openWindow)`).

### 6. Mount in `apple/Sources/PlumeApp/Views/SettingsView+AI.swift`
- Add `WritingVoiceSettingsCardView(store: store)` right next to `AiCustomPromptsSettingsCardView(store: store)` (just 2 lines added; `SettingsView+AI.swift` stays ~762 lines ≤ 800).

## Acceptance Criteria
1. Opening `Settings -> AI` (`--open-settings ai`) immediately shows the Personal Bilingual Writing Voice card with live trait badges and toggle.
2. Opening Style DNA Studio works in both live AI mode (`ai.complete_text` via Responses API) and `--demo` mode across all 3 tabs: Sent-mail Voice DNA extraction, Per-Language Personas editing, and Live Voice Sandbox with back-translation & Open in Compose.
3. All EN/ZH strings are symmetric; dark/light appearance and layout spacing match Atelier design standards.
4. Every new and edited file is strictly ≤ 800 lines with zero third-party dependencies.
