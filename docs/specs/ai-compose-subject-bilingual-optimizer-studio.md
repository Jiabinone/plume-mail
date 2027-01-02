# Compose Subject Line AI Bilingual Optimizer & Cross-Cultural A/B Studio

## Overview
Add an inline AI Subject Line Optimizer & Cross-Cultural A/B Studio directly inside the Compose window's Subject header row (`ComposeWindowView+Header.swift`). Cross-language professionals frequently draft bodies in one language or reply to multilingual threads and then struggle to craft a concise, culturally appropriate, scannable, non-spammy subject line—or a clean dual-language subject for multinational CC lists. This feature uses Plume Mail's real `ai.complete_text` RPC (Responses API `/responses` with active Translation Glossary enforcement) and provides deterministic `--demo` fallback candidates.

## User Stories
- As a cross-border user composing an email, I can click a compact AI sparkle pill right inside the Subject row to generate 4 strategic subject variants tailored to the body, recipient context, and target language.
- As a non-native writer, I can read an immediate native-language back-translation and cultural tone rationale for every suggested subject before applying it.
- As a detail-oriented sender, I can verify mobile truncation length (`<= 52` chars ideal), spam-trigger safety, and numeric/date/ID fact-lock parity against my email body, and restore my previous subject in one click.
- As a coordinator on bilingual threads, I can generate a dual-language subject line (e.g. `[Action] Q3 MSA Redline / 【需确认】Q3 协议修订`) ready for both English and Chinese stakeholders.

## Architecture & Module Placement
- **`PlumeComposeKit`** (pure Swift 6 models, L10n, engine; depends only on `PlumeModels`):
  - `ComposeSubjectAiModels.swift`:
    - `ComposeSubjectStrategy`: `.executive`, `.actionDeadline`, `.warmCollaborative`, `.bilingualDual`
    - `ComposeSubjectLengthBand`: `.optimal` (`<= 52`), `.acceptable` (`53...70`), `.truncated` (`> 70`)
    - `ComposeSubjectFactCheck`: `preservedFacts: [String]`, `missingBodyFacts: [String]`, `unverifiedNumbers: [String]`
    - `ComposeSubjectCandidate`: `id`, `strategy`, `subject`, `backTranslation`, `culturalNote`, `charCount`, `lengthBand`, `spamRiskFlags: [String]`, `factCheck`, `glossaryHits: [String]`
    - `ComposeSubjectAiReport`: `detectedBodyLanguage`, `targetLanguage`, `dualSecondaryLanguage`, `currentSubjectScore`, `currentSubjectIssues: [String]`, `candidates: [ComposeSubjectCandidate]`, `isDemoFallback: Bool`
  - `ComposeSubjectAiL10n.swift`: Full EN & `zh-Hans` bilingual dictionary with key parity.
  - `ComposeSubjectAiEngine.swift`:
    - Deterministic local pre-audit (`auditSubject(_:body:localeCode:)`) detecting length band, ALL-CAPS shouting, excessive punctuation (`!!!`, `???`), common spam-trigger phrases, and body key facts (dates, currencies, invoice/ticket numbers).
    - Prompt builder (`buildSystemPrompt`, `buildUserPrompt`) injecting active `TranslationGlossaryStore.shared.rpcGlossaryParams`, target language, optional dual-language mode, current subject, body excerpt, and custom refinement hint.
    - Lenient JSON parser (`parseAiResponse(_:body:currentSubject:targetLanguage:secondaryLanguage:glossary:localeCode:)`) with automatic post-parse local fact-lock, length-band, and glossary-hit verification.
    - Deterministic demo fallback generator (`buildDemoReport(...)`) producing realistic contextual EN/ZH/JA/DE subject candidates when AI is disabled or `--demo` mode is active.
- **`PlumeComposeUI`** (SwiftUI views; uses `package` access, `PlumeAtelierPrimitives`, `PlumePalette`):
  - `ComposeSubjectAiButtonView.swift`: Compact trailing pill button (`sparkles` + short label or compact icon on tight widths) hosted inside the Subject row; owns `@State private var showStudio` and `@State private var previousSubjectBackup: String?`, so `ComposeWindowView+Header.swift` requires only a ~12-line insertion (staying safely under 770 lines).
  - `ComposeSubjectAiStudioSheetView.swift`: 760x560 macOS sheet with:
    - Header bar with target language picker, Dual-Language toggle (`EN / ZH` etc.), and Regenerate button.
    - Current Subject Diagnostic strip (score pill, length gauge, spam/fact warnings, one-click Restore Previous Subject if replaced).
    - Optional Custom Refinement Hint input + quick intent chips (e.g., `Highlight Deadline`, `Softer Tone`, `Shorter for Mobile`, `Executive CC`).
    - 4 interactive Candidate Cards showing strategy badge, generated subject, native back-translation, cultural rationale, char-count badge, fact-lock chip, spam safety badge, Copy button, and prominent **Apply Subject** button.
- **`PlumeApp`**:
  - `ComposeWindowView+Header.swift`: Place `ComposeSubjectAiButtonView` at the trailing edge of `headerRow(label: store.l("compose.subject"))` inside an `HStack(spacing: PlumeMetrics.space2)`, binding apply/undo callbacks to `store.composeState.subject`, `draftSaved = false`, and `scheduleDraftAutosave()`.

## Technical Constraints
- Zero third-party Swift dependencies.
- Keep `ComposeWindowView+Header.swift` <= 800 lines (currently 751 lines; keep diff <= 20 lines).
- Use `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)` with `scenario: "compose_polish"` and `responseFormat: "json"`.
- Full EN and `zh-Hans` localization parity and rich `--demo` mode support.
