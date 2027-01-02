# Ticket: AI Meeting Prep Brief & Cross-Language RSVP Studio (`ai-meeting-prep-and-bilingual-rsvp-studio-01`)

## Objective
Implement the **AI Meeting Prep Brief & Cross-Language RSVP Studio** per `docs/specs/ai-meeting-prep-and-bilingual-rsvp-studio.md`, enabling users to launch a 780×590 native Atelier AI Prep & Cross-Language RSVP sheet from both `CalendarInviteCardView` and `MeetingsAgendaHubView` / `MeetingsAgendaCardView`.

## Owned Paths (Exclusive — Do Not Touch Any Other Files)
- `apple/Sources/PlumeProductivityKit/AiMeetingPrepModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiMeetingPrepEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/AiMeetingPrepL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiMeetingPrepSheetView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/AiMeetingPrepSheetView+Rsvp.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/CalendarInviteCardView+AiPrep.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/CalendarInviteCardView.swift` (minimal hook only, keep ≤ 780 lines)
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaHubView.swift` (minimal hook only)
- `apple/Sources/PlumeProductivityUI/Views/MeetingsAgendaCardView.swift` (minimal hook only)

## Implementation Checklist
1. **Models & L10n (`PlumeProductivityKit`)**:
   - Create `AiMeetingPrepModels.swift` with `Sendable` / `Codable` models for `AiMeetingPrepInput`, `AiMeetingPrepContextItem`, `AiMeetingAgendaPoint`, `AiMeetingPrepReport`, `AiMeetingRsvpIntent`, `AiMeetingRsvpTone`, `AiMeetingRsvpDraft`, and `AiMeetingFactualCheck`.
   - Create `AiMeetingPrepL10n.swift` with 100% symmetrical `en` and `zh-Hans` localization tables.
2. **Engine (`PlumeProductivityKit`)**:
   - Create `AiMeetingPrepEngine.swift` implementing:
     - Local cross-thread context matching (`findRelatedContext(for:in:maxCount:)`).
     - Language detection via `NaturalLanguage` (`detectInviteLanguage`).
     - Structured JSON prompt builders (`buildPrepPrompt`, `buildRsvpPrompt`) embedding active `TranslationGlossaryStore` entries and conflict warnings.
     - Resilient JSON parsers (`parsePrepResponse`, `parseRsvpResponse`) handling fenced markdown blocks and graceful degradation.
     - Deterministic factual preservation verification (`verifyFactualPreservation`) for times, dates, and meeting codes.
     - SQLite cache key / JSON codec helpers (`meeting_prep:<messageId>:<lang>:<glossaryFp>`) and Markdown export (`renderMarkdownBrief`).
     - Rich bilingual `--demo` fixtures (`demoPrepReport`, `demoRsvpDraft`) + non-AI heuristic fallback (`baselineFallbackReport`).
3. **Studio Sheet UI (`PlumeProductivityUI`)**:
   - Create `AiMeetingPrepSheetView.swift` (≤ 520 lines): Atelier header, live/demo/cached badges, target language selector, Refresh button, related-context & conflict strip, and Prep Brief & Bilingual Agenda tab with Copy Markdown action.
   - Use `store.client.getTranslationCache` / `setTranslationCache` and `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` when `store.settings.ai.enabled` is true; cleanly fall back to `--demo` fixture when in demo mode or baseline report + "Open AI Settings" CTA when AI is off.
   - Create `AiMeetingPrepSheetView+Rsvp.swift` (≤ 380 lines): Intent/tone/language selectors, optional custom note field, AI draft generation, editable Subject/Body, Mother-Tongue Back-Translation verification card, factual preservation chips, Copy RSVP, and **"Open in Compose"** handoff (`openWindow(id: "compose")`).
4. **Minimal Entry-Point Wiring**:
   - Create `CalendarInviteCardView+AiPrep.swift` and wire a ~6-line hook in `CalendarInviteCardView.swift` (ensure `CalendarInviteCardView.swift` stays well under 800 lines; change `@State private var showAiMeetingPrep` / `conflictAssessment` visibility to internal if needed).
   - Wire `onAiPrep` into `MeetingsAgendaCardView.swift` and sheet presentation + lazy message hydration in `MeetingsAgendaHubView.swift`.

## Strict Fast-Dev Constraints (Zero-Compile Mode)
- **DO NOT** write unit test files or modify any test targets.
- **DO NOT** run `swift build`, `swift test`, `cargo check`, `cargo test`, or `scripts/check-file-lines.sh` in this non-verification round.
- Carefully self-verify Swift 6 concurrency (`Sendable`, `@MainActor`), exact imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeProductivityKit`, `SwiftUI`), access modifiers (`public` in Kit, `package`/internal in UI), EN/ZH L10n key symmetry, and every file ≤ 800 lines before committing.
- Never write any real API key or hardcoded secret anywhere.
