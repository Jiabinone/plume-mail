# Spec: AI Personal Bilingual Writing Voice & Style DNA Studio

## 1. Background & Problem
Professionals using AI for daily email drafting and cross-language replies consistently run into the "generic AI voice" problem: hollow openings ("I hope this email finds you well"), overused buzzwords ("delve", "synergy", "circle back"), and unnatural tonal shifts when switching between Chinese, English, Japanese, or European languages.

Plume Mail already lets users configure AI models, routing, custom prompts, glossaries, and translation memory in `Settings -> AI`, but lacks a **Personal Bilingual Writing Voice & Style DNA Studio** that learns from the user's real Sent emails, codifies their authentic writing habits and banned AI clichés, defines per-language persona rules, and lets them calibrate drafts live with bilingual back-translation verification.

## 2. Goals
1. **Bilingual Writing Voice DNA Data Model & Local Persistence (`PlumeProductivityKit`)**:
   - Define `WritingVoiceProfile` containing:
     - `isEnabled`, `profileName`, `summaryEn`, `summaryZh`, `extractedFromCount`, `updatedAtTs`
     - `traits: WritingVoiceTraitScores` (`directness`, `warmth`, `conciseness`, `formality`, 0–100 scales)
     - `preferredOpenings: [String]`, `preferredClosings: [String]`, `structuralHabits: [String]`
     - `bannedCliches: [WritingVoiceClicheRule]` (toggleable anti-AI-slop rules with EN/ZH defaults such as `"I hope this email finds you well"`, `"delve"`, `"kindly revert"`, `"敬启者"`, `"谨此通知"`)
     - `languagePersonas: [WritingVoiceLanguagePersona]` (per-language register, greeting, sign-off, and cultural calibration for EN, ZH-Hans, JA, DE, FR, ES, KO)
   - Persist locally in Application Support JSON via `WritingVoiceDnaStore` with strict `--demo` isolation and a rich, realistic bilingual executive default voice profile in demo mode.
2. **Sent-Mail Voice DNA Extraction & Live Calibration Engine (`WritingVoiceDnaEngine`)**:
   - **Extract Voice from Sent Mail**: Gather up to 12 recent outgoing messages from `store.client.listMessages(accountId: nil, folder: "Sent", ...)` (falling back to loaded sent messages or rich bilingual demo sent samples in `--demo` mode) and call `store.client.aiCompleteText(..., scenario: "compose", outputLanguage: ..., responseFormat: "json")` to distill authentic style metrics, habits, openings/closings, and suggested anti-cliché rules.
   - **Live Voice Transfer & Bilingual Calibration Sandbox**: Take any rough native draft or robotic AI email, rewrite it into the target language matching the active `WritingVoiceProfile` via `ai.complete_text`, return:
     - `rewrittenSubject` & `rewrittenBody` in the user's exact voice;
     - `backTranslation` in the user's UI/native language for zero-drift verification;
     - `clichesEliminated: [String]` and `styleSignalsApplied: [String]`;
     - `voiceMatchScore: Int` (0–100) + concise bilingual rationale.
   - **Reusable Style Prompt Directive Export**: Deterministically compile the active `WritingVoiceProfile` into a clean, copyable system/instruction prompt snippet (`compileStyleDirective(for:targetLanguage:)`) ready for custom prompts, Compose, or external agents.
3. **Settings -> AI Card & Full 3-Tab Atelier Studio (`PlumeProductivityUI`)**:
   - `WritingVoiceSettingsCardView`: compact Atelier settings card mounted in `Settings -> AI` (`SettingsView+AI.swift`), showing active voice profile status, live enable toggle, top trait pills (e.g. `Direct 84% · Concise 78% · 6 Clichés Blocked`), and **"Open Style DNA Studio"** button.
   - `WritingVoiceDnaStudioSheetView` (clean 3-tab macOS sheet):
     - **Tab 1: Voice DNA & Sent-Mail Miner**: 1-click **"Extract My Voice from Sent Mail"** button (real AI + `--demo` synthesis), editable profile name, interactive 4-dimension trait sliders, opening/closing/habit chips, and toggleable/addable **Banned AI Clichés** blocklist.
     - **Tab 2: Cross-Language Personas**: Per-language persona matrix (EN / ZH / JA / DE / FR / ES / KO) with editable preferred greeting, closing, formality register, and cultural note.
     - **Tab 3: Live Voice Sandbox**: Input box with quick sample presets (e.g. robotic English follow-up, terse Chinese status update, Japanese client delay notice), target language picker, **"Calibrate in My Voice"** AI run button, side-by-side **Voice-Matched Output + Back-Translation Verification**, eliminated cliché badges, style match meter, **"Copy Output"**, **"Copy Style Directive"**, and **"Open in Compose"** action.

## 3. Non-Goals
- Do not modify `ComposeWindowView+Toolbar.swift`, `SettingsView+ConnectionPrivacy.swift`, or Rust daemon files.
- Do not add third-party Swift dependencies.

## 4. File Size & Architecture Constraints
- Keep `SettingsView+AI.swift` strictly ≤ 800 lines (currently 760 lines; add only a single 1-line `WritingVoiceSettingsCardView(store: store)` mount).
- Keep every newly created file in `PlumeProductivityKit` and `PlumeProductivityUI` strictly ≤ 800 lines.
- Use Swift 6 `package` visibility and explicit imports; full EN/ZH localization parity in `WritingVoiceDnaL10n.swift`.
