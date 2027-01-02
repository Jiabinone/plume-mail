# Scheduled Card Polish, Contacts Warning Fix & Productivity/Compose/App AI Complete RPC Migration

## Problem Statement
1. `ContactsDirectorySheetView+AiStrategist.swift:27` emits a pre-existing Swift compiler warning (`immutable value 'candidates' was never used`).
2. `ScheduledOutboxAiCardView.swift` was adjusted in Fast QA #3 to move the verdict badge and primary CTA into `footerActionRow`, but was not visually re-verified and still renders `metadataBadgesRow` (`detected_lang` + `recipient_tz`) in a rigid single-line `HStack` and `footerActionRow` without narrow-width wrapping.
3. 14 AI studio files across `PlumeProductivityUI` (including newly landed `EmailActionTasksCardView+AiCopilot.swift` and `SignatureHarvester*`), `PlumeComposeUI` (`ComposeAttachment`, `ComposeIdentity`, `ComposeMeetingSlots`, `ComposeQuote`, `ComposeSlash*`), and `PlumeApp` (`BounceRecovery`, `ComposeWindowView+ClarityAi`, `InboxBriefingSheet+BilingualStudio`, `LocalArchiveInspectorSheetView+AiHistorian`, `SnoozedQueueBarView+AiReentry`) still send structured-JSON / instruction prompts through `ai.translate_text`, causing real Responses API endpoints to translate the prompt instead of returning JSON.

## Goals
- Eliminate the Swift compiler warning in `ContactsDirectorySheetView+AiStrategist.swift`.
- Polish `ScheduledOutboxAiCardView.swift` so card title, subtitle, metadata chips, verdict badge, and primary CTA remain completely legible without truncation at default and narrow detail-pane widths (`--view scheduled --lang en --appearance dark`).
- Migrate all structured-JSON / instruction-prompt `aiTranslateText` calls in `PlumeProductivityUI`, `PlumeComposeUI`, and `PlumeApp` (excluding in-flight `ComposeTimezoneAi*`) to `store.client.aiCompleteText(...)`, preserving all genuine translation, back-translation, and `[SEG N]` calls on `aiTranslateText`.

## Design
### 1. Compiler Warning Cleanup
- Remove unused `let candidates = discoverCandidates` in `ContactsDirectorySheetView+AiStrategist.swift:27` (verify no downstream reference).

### 2. `ScheduledOutboxAiCardView` Responsive Polish
- Keep `headerRow` displaying icon + full title (`fixedSize(horizontal: false, vertical: true)`) + `modeBadge` + full subtitle (`fixedSize(horizontal: false, vertical: true)`).
- Wrap `metadataBadgesRow` (`detected_lang` chip + `recipient_tz` chip) in `ViewThatFits(in: .horizontal)` with a horizontal `HStack` preferred and a compact `VStack(alignment: .leading, spacing: 4)` fallback so long timezone labels never clip.
- Wrap `footerActionRow` (`verdictBadge` + primary CTA button) in `ViewThatFits(in: .horizontal)` with an `HStack` preferred and a `VStack(alignment: .leading, spacing: 6)` fallback so narrow detail panes never crush the verdict pill or CTA label.

### 3. `aiCompleteText` RPC Migration
- Replace every structured-JSON / instruction-prompt call to `store.client.aiTranslateText(...)` with `store.client.aiCompleteText(system:prompt:scenario:outputLanguage:responseFormat:glossary:)` and pass `res.text` to the corresponding engine parser.
- Use `responseFormat: "json"` for JSON-schema prompts, and `responseFormat: nil` (or `"text"`) only when a prompt expects freeform prose/Q&A text (verify `LocalArchiveInspectorSheetView+AiHistorian.swift:530` and `ComposeSlashAiExpanderSheetView.swift:610` before choosing `"json"` vs `nil`).
- Where a call site previously forwarded `res.translatedSubject` alongside `res.translatedBody` (`ComposeWindowView+ClarityAi`, `InboxBriefingSheet+BilingualStudio` L428, `SignatureHarvesterSheetView+AiEnricher`, `SignatureHarvesterAiStudioSheetView`), read the call's parser signature and pass `res.text` plus `""` (or local fallback subject) so the parser extracts the structured JSON `subject`/`body` cleanly.
- Explicitly leave genuine translations/back-translations on `aiTranslateText` (e.g., `EmailActionTasksCardView+AiCopilot.swift` L489 back-translation, `InboxBriefingSheet+BilingualStudio.swift` L267/L285 `[SEG N]` briefing translation, `LocalArchiveInspectorSheetView+AiHistorian.swift` L296 `[SEG N]` message translation, `ComposeWindowView+ClarityAi.swift` L244 back-translation, `ComposeQuoteAiStudioSheetView.swift` L668 back-translation, `ComposeAttachmentAiStudioSheetView.swift` L615 back-translation, `ComposeSlashAiExpanderSheetView.swift` L622/L687 back-translation).

## Non-Goals
- Do not modify `ComposeWindowView+Header.swift`, `ComposeRecipientTimezoneStripView*`, or `ComposeTimezoneAi*` (owned by queued ticket).
- Do not write unit tests or run build/test commands in this fast-dev round.
