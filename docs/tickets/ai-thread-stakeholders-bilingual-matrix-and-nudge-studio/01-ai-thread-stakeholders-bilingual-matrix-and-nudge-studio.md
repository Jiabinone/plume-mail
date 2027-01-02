# Ticket: Thread Participants AI Bilingual Stakeholder Matrix & Nudge Studio (`ai-thread-stakeholders-bilingual-matrix-and-nudge-studio-01`)

## Objective
Implement an end-to-end **Thread Participants AI Bilingual Stakeholder Matrix & Targeted Cross-Language Nudge Studio** launched from `ThreadParticipantsPopoverView`, mapping roles, stances, open asks, detected languages, and dropped-CC alerts across the full thread, and generating language-matched alignment nudges with Fact Guard and back-translation verification.

## Owned Paths (Strictly Stay Within)
- `docs/specs/ai-thread-stakeholders-bilingual-matrix-and-nudge-studio.md`
- `docs/tickets/ai-thread-stakeholders-bilingual-matrix-and-nudge-studio/01-ai-thread-stakeholders-bilingual-matrix-and-nudge-studio.md`
- `apple/Sources/PlumeReaderKit/ThreadStakeholdersAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/ThreadStakeholdersAiEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/ThreadStakeholdersAiL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ThreadParticipantsPopoverView.swift`
- `apple/Sources/PlumeReaderUI/Views/ThreadStakeholdersAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/ThreadStakeholdersAiNudgeDrawerView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`
- `apple/Sources/PlumeApp/Views/MessageDetailView+Participants.swift`

## Implementation Checklist
1. **Models, Structural Signals & AI Engine (`PlumeReaderKit`)**:
   - Create `ThreadStakeholdersAiModels.swift` (`public`, `Sendable`, `Codable`, `Equatable`):
     - `StakeholderRole`: `.decisionMaker`, `.approver`, `.blocker`, `.actionOwner`, `.observer` (`CaseIterable`, SF symbol).
     - `StakeholderFormality`: `.executive`, `.formal`, `.neutral`, `.collaborative`.
     - `ThreadStakeholderProfile`: `id` (normalized email), `displayName`, `email`, `isExternal`, `isVip`, `role`, `detectedLanguage: TranslationTargetLanguage`, `formality`, `stanceSummary`, `bilingualStanceSummary: String?`, `openAsks: [String]`, `messageCount`, `wasDroppedFromLatest`.
     - `DroppedParticipantAlert`: `email`, `displayName`, `lastSeenMessageIndex`, `reason`.
     - `ThreadStakeholdersMatrixReport`: `threadHeadline`, `bilingualHeadline: String?`, `consensusSummary`, `stakeholders: [ThreadStakeholderProfile]`, `droppedAlerts: [DroppedParticipantAlert]`, `recommendedNextStep`, `outputLanguage`, `usedLiveAi`, `generatedAt`.
     - `StakeholderNudgeIntent`: `.requestDecision`, `.unblockIssue`, `.reLoopDropped`, `.confirmOwnership`.
     - `StakeholderNudgeDraft`: `targetEmails`, `ccEmails`, `targetLanguage`, `intent`, `subject`, `body`, `backTranslation: String?`, `factGuardMissingTokens: [String]`, `culturalNote: String?`, `usedLiveAi`.
     - `ThreadStakeholdersAiCacheEnvelope` (6h / 21,600s TTL).
   - Create `ThreadStakeholdersAiEngine.swift`:
     - `detectDroppedParticipants(summary:threadMessages:latestDetail:)` comparing earlier thread participants vs the latest message's From/To/Cc.
     - `detectLanguage(forText:)` heuristic distinguishing `zhHans`, `ja`, `ko`, `de`, `fr`, `es`, `en`.
     - `buildMatrixPrompt(detail:threadMessages:summary:outputLanguage:uiLocale:)` & `parseMatrixResponse(...)` parsing structured JSON into `ThreadStakeholdersMatrixReport` with deterministic heuristic fallback (`buildHeuristicMatrix(...)`) so it always yields accurate participants even offline or on malformed LLM output.
     - `buildNudgePrompt(stakeholder:report:intent:targetLanguage:customNote:glossary:)` & `parseNudgeResponse(...)` + `verifyFactGuard(source:generated:)` preserving dates/numbers/currencies/emails.
     - `cacheKey(threadId:messageCount:outputLanguage:uiLocale:)` using FNV-1a (`stakeholders_ai_v1:<hash>`).
     - `demoReport(summary:detail:outputLanguage:uiLocale:)` & `demoNudge(...)` providing compelling multilingual executive demo data in `--demo`.
   - Create `ThreadStakeholdersAiL10n.swift` with complete symmetric `en` / `zh-Hans` keys.
2. **Popover Entry & Studio Views (`PlumeReaderUI`)**:
   - In `ThreadParticipantsPopoverView.swift` (currently 406 lines, keep ≤ 470 lines):
     - Add optional `package var onOpenAiStakeholderStudio: (() -> Void)? = nil` (default `nil` in `init` so existing callers keep compiling).
     - Add a crisp Atelier CTA pill button (`sparkles` icon + localized label) opening the AI Stakeholder Matrix Studio.
   - Create `ThreadStakeholdersAiStudioSheetView.swift` (`package struct`, strictly ≤ 760 lines):
     - Hydrates full thread on appear via `store.client.getThread(threadId:)` when `!store.isDemoMode` (falling back to `store.threadMessages`).
     - Reads/writes SQLite KV cache via `store.client.getTranslationCache` / `setTranslationCache` (gated strictly on `!store.isDemoMode` and `!forceRefresh`).
     - Calls live `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` (falling back to `aiTranslateText` if needed) when `store.settings.ai.enabled && !store.isDemoMode`, else uses `demoReport` / `buildHeuristicMatrix`.
     - Displays bilingual consensus banner, dropped-from-CC warning strip with 1-click "Re-Loop" button, role filter pills (`All`, `Decision Makers`, `Blockers`, `Action Owners`), and interactive stakeholder cards showing role badge, detected language + formality pill, bilingual stance, open asks, and "Draft Nudge" button.
   - Create `ThreadStakeholdersAiNudgeDrawerView.swift` (`package struct`, strictly ≤ 620 lines):
     - Triggered when a stakeholder (or dropped member) is selected inside the studio sheet.
     - Auto-selects the stakeholder's `detectedLanguage` as `targetLanguage`, lets user switch intent (`StakeholderNudgeIntent`) and optional custom note, injects `TranslationGlossaryStore.shared.rpcGlossaryParams`, calls live Responses API (`aiTranslateText` / `aiDraftReply`) + back-translation check, displays Fact Guard badge, and triggers `onOpenInCompose(to:cc:subject:body:)` or Copy Bilingual Brief.
3. **App Wiring (`PlumeApp`)**:
   - In `MessageDetailView.swift` (currently 742 lines — keep strictly ≤ 755 lines!):
     - Add `@State var showStakeholdersAiStudio: Bool = false`, reset it when `store.selectedMessageId` changes, and attach `.sheet(isPresented: $showStakeholdersAiStudio)` delegating body rendering to `threadStakeholdersAiSheet(for:)`.
   - In `MessageDetailView+Participants.swift` (currently 109 lines, keep ≤ 190 lines):
     - Pass `onOpenAiStakeholderStudio` to `ThreadParticipantsPopoverView` (closing popover then setting `showStakeholdersAiStudio = true`).
     - Implement `threadStakeholdersAiSheet(for detail: MessageDetail)` wiring `onOpenInCompose` to populate `store.composeState` (`accountId`, `to`, `cc`, `subject`, `body`) and call `openWindow(id: "compose")`.

## Fast-Dev Zero-Compile Mode Rules (STRICT)
- **DO NOT** write unit tests.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Carefully self-check Swift 6 syntax, `public` / `package` / `internal` visibility, explicit module imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`), symmetric EN/ZH L10n keys, and ensure every `.swift` file stays strictly **≤ 800 lines**.
- Do not add boilerplate `deferred_notes`.
