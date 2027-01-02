# Ticket 01: Meetings Agenda Hub AI Cross-Meeting Bilingual Briefing & Prep Strategist Studio

## Objective
Add a cross-meeting **AI Bilingual Executive Briefing, Conflict & Prep Triage Matrix, and Bilingual Pre-Read/Handover Pack Studio** directly inside `MeetingsAgendaHubView` (`PlumeProductivityKit` + `PlumeProductivityUI`), operating across the user's entire visible agenda slate.

## Scope & Owned Paths
- `docs/specs/ai-meetings-agenda-bilingual-briefing-studio.md`
- `docs/tickets/ai-meetings-agenda-bilingual-briefing-studio/01-ai-meetings-agenda-bilingual-briefing-studio.md`
- `apple/Sources/PlumeProductivityKit/MeetingsAgendaAiModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/MeetingsAgendaAiEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/MeetingsAgendaAiL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaHubView.swift` (edit, keep ≤ 520 lines)
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaHubView+AiBriefing.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaAiDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaAiStudioSheetView.swift` (new)

## Implementation Checklist
1. **Domain Models & L10n (`PlumeProductivityKit`)**:
   - Create `MeetingsAgendaAiModels.swift` (`MeetingsAgendaAiFocusScope`, `MeetingsAgendaTriageTier`, `MeetingsAgendaAiDraftIntent`, `MeetingsAgendaAiMeetingRank`, `MeetingsAgendaAiBriefing`, `MeetingsAgendaAiDraft`).
   - Create `MeetingsAgendaAiL10n.swift` with complete EN and ZH-Hans localization tables (`meetings_agenda_ai.*`).
2. **Engine (`PlumeProductivityKit/MeetingsAgendaAiEngine.swift`)**:
   - Implement `buildDeterministicBriefing(items:summary:scope:targetLanguage:localeCode:)` that evaluates `visibleItems` for overlapping conflicts, pending RSVPs, missing video links, and today's density, generating ranked tiers, prep checklist items, and cross-meeting themes.
   - Implement `buildBriefingPrompt(...)` & `parseBriefingResponse(rawText:fallback:)` for strict JSON output from `ai.complete_text`.
   - Implement `buildDeterministicDraft(...)`, `buildDraftPrompt(...)`, `parseDraftResponse(rawText:fallback:)`, and `buildBilingualMarkdownHandover(...)` supporting `EN/ZH/JA/KO/FR/DE/ES`.
3. **UI Integration (`PlumeProductivityUI`)**:
   - Update `MeetingsAgendaHubView.swift` with `@State` properties for AI briefing/drawer/studio, a compact AI Briefing pill button in `headerBar`, collapsible `MeetingsAgendaAiDrawerView` mounted inside the scroll layout, and `.sheet(isPresented: $showAiBriefingStudio)` presenting `MeetingsAgendaAiStudioSheetView`.
   - Implement `MeetingsAgendaHubView+AiBriefing.swift`:
     - Use `store.client.aiCompleteText(system:..., prompt:..., scenario: "analysis", outputLanguage:..., responseFormat: "json", glossary:...)` for briefing generation and `scenario: "compose"` for pre-read / reschedule / handover drafting;
     - Use `store.client.aiTranslateText(...)` ONLY for secondary-language bilingual display and back-translation verification;
     - Wire quick actions to open existing `AiMeetingPrepSheetView` (via `aiPrepTarget`), jump to source email (`openSourceEmail`), copy bilingual Markdown handover, and open Compose (`store.openCompose(...)` + `openWindow(id: "compose")`).
   - Build `MeetingsAgendaAiDrawerView.swift` and `MeetingsAgendaAiStudioSheetView.swift` with crisp Atelier hierarchy, narrow-width safe `ViewThatFits` action headers, and zero truncation.

## Guardrails & Constraints
- **Fast-Dev Zero-Compile Mode**: Do **NOT** write unit tests and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this non-QA round.
- Keep every `.swift` file strictly ≤ 800 lines; no third-party dependencies; no `@_exported import`.
- Never include real API keys.
- Never route structured JSON prompts through `ai.translate_text` — always use `store.client.aiCompleteText(...)`.
- Ensure EN/ZH-Hans localization parity and rich `--demo` showcase behavior.