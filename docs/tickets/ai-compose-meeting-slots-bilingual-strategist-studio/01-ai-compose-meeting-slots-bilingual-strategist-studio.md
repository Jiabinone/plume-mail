# Ticket: ai-compose-meeting-slots-bilingual-strategist-studio-01

## Objective

Implement the **AI Cross-Timezone Meeting Slot Strategist & Bilingual Proposal Studio** inside `PlumeComposeKit` and `PlumeComposeUI` (`ComposeMeetingTimesPopoverView`), following `docs/specs/ai-compose-meeting-slots-bilingual-strategist-studio.md`.

## Owned Paths (Strict — Do Not Modify Any Other Files)

- Create: `apple/Sources/PlumeComposeKit/ComposeMeetingSlotsAiModels.swift`
- Create: `apple/Sources/PlumeComposeKit/ComposeMeetingSlotsAiL10n.swift`
- Create: `apple/Sources/PlumeComposeKit/ComposeMeetingSlotsAiEngine.swift`
- Create: `apple/Sources/PlumeComposeUI/Views/ComposeMeetingSlotsAiDrawerView.swift`
- Create: `apple/Sources/PlumeComposeUI/Views/ComposeMeetingSlotsAiSheetView.swift`
- Modify: `apple/Sources/PlumeComposeUI/Views/ComposeMeetingTimesPopoverView.swift` (extract footer/actions to extension so this file shrinks from 784 lines to ≤ 730 lines!)
- Create: `apple/Sources/PlumeComposeUI/Views/ComposeMeetingTimesPopoverView+AiStrategist.swift`
- Docs (pre-managed): `docs/specs/ai-compose-meeting-slots-bilingual-strategist-studio.md`, `docs/tickets/ai-compose-meeting-slots-bilingual-strategist-studio/01-ai-compose-meeting-slots-bilingual-strategist-studio.md`

## Implementation Checklist

1. **Models (`PlumeComposeKit/ComposeMeetingSlotsAiModels.swift`)**:
   - Define `Sendable`, `Codable`, `Equatable` models for:
     - `MeetingSlotFairnessGrade` (`.goldenOverlap`, `.balanced`, `.stretchForRemote`, `.offHours`)
     - `MeetingProposalRegister` (`.executiveConcise`, `.warmCollaborative`, `.formalDiplomatic`)
     - `MeetingProposalLayout` (`.targetLanguageOnly`, `.bilingualParallel`, `.markdownTable`)
     - `RankedMeetingSlot`, `MeetingSlotsFactGuardReport`, `MeetingSlotsAiProposalResult`
     - 6-hour TTL `MeetingSlotsAiCacheEnvelope<T: Codable & Sendable>`

2. **Localization (`PlumeComposeKit/ComposeMeetingSlotsAiL10n.swift`)**:
   - Provide complete EN and ZH-Hans key-symmetric localization (`public enum ComposeMeetingSlotsAiL10n`) for fairness grades, register presets, layout modes, Fact Guard status, etiquette tips, and studio actions.

3. **Engine (`PlumeComposeKit/ComposeMeetingSlotsAiEngine.swift`)**:
   - Implement deterministic cross-timezone fairness scoring (`rankSlots(slots:primaryTimeZone:secondaryTimeZone:localeCode:)`) scoring business-hour overlap (0–100) and emitting bilingual trade-off notes.
   - Implement smart target language inference from Compose recipients/subject/body (supporting EN, ZH, JA, DE, FR, ES, KO).
   - Implement prompt builder + resilient JSON/markdown parser for generating culturally calibrated meeting-time proposals + back-translation + etiquette tip, honoring active `TranslationGlossaryEntry` rules.
   - Implement strict **Time/Date/Timezone Fact Guard** verifying every selected slot's clock times, day numbers, and timezone identifiers against the AI output.
   - Implement FNV-1a 64-bit SQLite KV cache key builder + 6h TTL encode/decode.
   - Implement rich deterministic `--demo` bilingual generator for all 7 supported target languages with accurate slot timestamps and back-translation.

4. **UI Views (`PlumeComposeUI`)**:
   - `ComposeMeetingSlotsAiDrawerView.swift`: Compact Atelier fairness summary strip inside the popover showing Golden Overlap slot count, `Pick Golden` quick button, and `AI Bilingual Proposal` launch trigger.
   - `ComposeMeetingSlotsAiSheetView.swift`: Two-pane Atelier Studio (`780x560`) with:
     - Left pane: Ranked dual-timezone slots with fairness score pills & selection checkboxes, plus Target Language / Register / Layout pickers and Glossary lock badge.
     - Right pane: Editable multilingual proposal draft, live Side-by-Side Back-Translation card, Time/Date/Timezone Fact Guard badge, cultural etiquette micro-tip, Generate/Cancel/Regenerate controls, `Copy`, and `Insert into Draft`.
     - Live AI via `store.client.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` + SQLite KV cache (`getTranslationCache`/`setTranslationCache`), clean `Task` cancellation, and seamless `--demo` / unconfigured fallback.
   - `ComposeMeetingTimesPopoverView.swift` & `ComposeMeetingTimesPopoverView+AiStrategist.swift`:
     - Extract `footerActions` and clipboard/reload helpers from `ComposeMeetingTimesPopoverView.swift` into `ComposeMeetingTimesPopoverView+AiStrategist.swift` so `ComposeMeetingTimesPopoverView.swift` shrinks cleanly below 730 lines!
     - Mount `ComposeMeetingSlotsAiDrawerView`, add the `AI Bilingual Proposal` trigger button, and present `ComposeMeetingSlotsAiSheetView` via `.sheet` wired directly to `onInsert`.

## Guardrails & Zero-Compile Fast Dev Mode

- **Zero-Compile Mode (Mandatory)**: Do **NOT** write unit tests and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Focus on clean, Swift 6 concurrency-safe, immediately compilable production code and commit directly.
- Keep every `.swift` file **strictly ≤ 800 lines** (`ComposeMeetingTimesPopoverView.swift` must shrink from 784 lines to ≤ 730 lines).
- Zero third-party Swift packages; no fake/placeholder buttons; never hardcode API keys; exact EN/ZH-Hans L10n parity and rich `--demo` data.
