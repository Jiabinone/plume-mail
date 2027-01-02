# Ticket `ai-tempmail-bilingual-decoder-and-shield-studio-01`

## Objective
Implement the **TempMail AI Bilingual Decoder, Tracker/Phishing Shield & Safe Alias Reply Studio** across `PlumeTriageKit` and `PlumeTriageUI`, bringing real AI bilingual translation, glossary preservation, hidden billing/phishing/leakage auditing, Keep-vs-Burn lifecycle verdicts, and cross-language opt-out/deletion drafting to `--view tempmail`.

## Strict Fast-Dev Constraints
- **ZERO-COMPILE FAST DEV MODE**: Do **NOT** write unit tests, do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. All compilation, file-line audits, and live AI/UI checks run centrally in the scheduled acceptance round.
- **File size redline**: Keep every Swift production file **≤ 800 lines** (`TempMailView.swift` is currently 651 lines — keep net edits to ≤ 25 lines and place all helper logic in `TempMailView+AiDecoder.swift` and the new sibling files).
- **Zero third-party Swift packages**, pure SwiftUI + Foundation/AppKit, Swift 6 `Sendable` cleanliness, explicit imports only (no `@_exported import`).
- **Never commit real API keys** or leave stub buttons / unimplemented actions.
- **100% EN / ZH-Hans localization parity** across all new keys in `TempMailAiDecoderL10n.swift`.

## Owned Paths (Strictly Stay Within These Files)
- Create `apple/Sources/PlumeTriageKit/TempMailAiDecoderModels.swift`
- Create `apple/Sources/PlumeTriageKit/TempMailAiDecoderEngine.swift`
- Create `apple/Sources/PlumeTriageKit/TempMailAiDecoderL10n.swift`
- Create `apple/Sources/PlumeTriageUI/Views/TempMailAiDecoderDrawerView.swift`
- Create `apple/Sources/PlumeTriageUI/Views/TempMailAiShieldSheetView.swift`
- Create `apple/Sources/PlumeTriageUI/Views/TempMailView+AiDecoder.swift`
- Edit `apple/Sources/PlumeTriageUI/Views/TempMailView.swift`
- Spec & ticket docs (pre-populated by coordinator):
  - `docs/specs/ai-tempmail-bilingual-decoder-and-shield-studio.md`
  - `docs/tickets/ai-tempmail-bilingual-decoder-and-shield-studio/01-ai-tempmail-bilingual-decoder-and-shield-studio.md`

## Implementation Checklist
1. **`PlumeTriageKit` Models (`TempMailAiDecoderModels.swift`)**:
   - Define `public` `Sendable`, `Codable`, `Equatable` types: `TempMailMessageClassification`, `TempMailKeepOrBurnVerdict`, `TempMailDisplayMode`, `TempMailRiskSeverity`, `TempMailRiskSignal`, `TempMailExtractedActionKind`, `TempMailExtractedAction`, `TempMailBilingualParagraph`, `TempMailAiDecodeResult`, `TempMailAliasAuditResult`, `TempMailOutreachGoal`, `TempMailOutreachDraft`.
   - Use `TranslationTargetLanguage` from `PlumeModels` for target language selection.
2. **`PlumeTriageKit` Engine (`TempMailAiDecoderEngine.swift`)**:
   - Implement FNV-1a 64-bit content fingerprinting & 6-hour `CacheEnvelope` JSON codecs for `tempmail_ai_decode:<fp>:<lang>:<glossaryFp>` and `tempmail_ai_shield:<fp>:<lang>`.
   - Implement local heuristic analyzer: detects source language (`en`, `zh`, `ja`, `ko`, `de`, `fr`, `es`), flags auto-renewal / credit-card trial traps, urgency/phishing lures, third-party alias leakage (comparing alias note keywords against sender domains), and extracts OTPs/URLs/deadlines.
   - Implement structured AI prompt builders & resilient parsers for:
     - Per-message decode + `[SEG N]` bilingual paragraph translation (compatible with `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)`).
     - Alias-wide privacy shield audit across `[TempMessage]`.
     - Cross-language Opt-Out / Cancel-Trial / Delete-Account / Report-Abuse draft generation + back-translation verification + Fact Guard (verifies alias address, dates, amounts, and codes are preserved).
   - Provide rich deterministic EN/ZH demo/offline synthesis for `--demo --view tempmail`.
3. **`PlumeTriageKit` Localization (`TempMailAiDecoderL10n.swift`)**:
   - Provide `public enum TempMailAiDecoderL10n` with `string(_:localeCode:)` and `format(_:localeCode:_:)`, ensuring identical EN and ZH-Hans key sets.
4. **`PlumeTriageUI` Views**:
   - **`TempMailAiDecoderDrawerView.swift`**: Compact Atelier card embedded in each `TempMessageCard` with:
     - 1-click **AI 双语解码 / AI Bilingual Decode** trigger + target language picker + glossary pill + refresh button.
     - Classification pill, source→target language badge, Keep-vs-Burn verdict badge, translated subject, bilingual summary, risk signal chips, and extracted action pills (Copy OTP/code or open verified URL).
     - 3-way segmented reader toggle: `Original` / `Bilingual` / `Translated`.
   - **`TempMailAiShieldSheetView.swift`**: 740×540 Atelier sheet with two tabs:
     - **Privacy Shield & Lifecycle**: Alias Trust Score, vendor leakage radar, cross-message risk summary, Keep/Burn recommendation, and 1-click **Burn & Create Replacement Alias** button (deletes current alias and creates a fresh clean alias with suggested note).
     - **Cross-Language Opt-Out / Delete Draft**: Goal selector, auto-detected vendor language picker, AI draft + live back-translation card, Fact-Guard check badge, Copy Draft & Open in Compose buttons (`store.prepareNewCompose(...)` + `openWindow(id: "compose")`).
   - **`TempMailView+AiDecoder.swift` & `TempMailView.swift`**:
     - Add an `AI 护盾 / AI Shield` trigger pill in `TempMailMessagesDetailView` next to the alias header / message list top bar and mount `.sheet(isPresented: $showAiShieldSheet)`.
     - Embed `TempMailAiDecoderDrawerView` inside `TempMessageCard` cleanly without breaking OTP copy or layout responsiveness.
     - Wire real daemon calls: check `store.client.getTranslationCache`, call `store.client.aiTranslateText` (injecting active glossary entries from `TranslationGlossaryStore`), persist with `store.client.setTranslationCache`, and fall back gracefully in `--demo` or when AI is disabled.

## Done Definition
- All 7 Swift files are cleanly structured, Swift 6 `Sendable`-safe, and each ≤ 800 lines.
- Every UI control is wired to real logic (no stub buttons), supports Light/Dark themes via `plumePalette`, respects `accessibilityReduceMotion`, and renders richly in `--demo --view tempmail` for both `en` and `zh-Hans`.
