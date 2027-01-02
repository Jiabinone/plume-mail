# Ticket: ai-drafts-rescue-and-bilingual-revival-studio-01

## Goal
Implement the **AI Drafts Rescue, Completion & Cross-Language Revival Studio** inside `--view drafts` (`DraftsTriageBarView`), empowering users to audit their draft backlog, rescue stale or incomplete drafts into send-ready 7-language emails with back-translation verification and Fact Guard, and open them directly in the Composer.

## Strict Fast-Dev Constraints (MUST FOLLOW)
- **Zero-Compile / Zero-Test Mode**: Do **NOT** write unit tests and do **NOT** run `cargo check`, `cargo test`, `swift build`, `swift test`, or `scripts/check-file-lines.sh`.
- Self-verify with static inspection and `wc -l` that every new/modified file is strictly **≤ 800 lines**, Swift 6 concurrency-safe (`Sendable`, `@MainActor`, explicit imports), and has **100% EN/ZH-Hans L10n key parity**.
- Never write any real API key or secret into any file.
- Only touch files listed in `owned_paths`.

## Owned Paths
- `apple/Sources/PlumeTriageKit/DraftsAiRescueModels.swift` (create)
- `apple/Sources/PlumeTriageKit/DraftsAiRescueEngine.swift` (create)
- `apple/Sources/PlumeTriageKit/DraftsAiRescueL10n.swift` (create)
- `apple/Sources/PlumeTriageUI/Views/DraftsAiRescueDrawerView.swift` (create)
- `apple/Sources/PlumeTriageUI/Views/DraftsAiRevivalSheetView.swift` (create)
- `apple/Sources/PlumeApp/Views/DraftsTriageBarView+AiRescue.swift` (create)
- `apple/Sources/PlumeApp/Views/DraftsTriageBarView.swift` (modify — minimal hook ≤ 40 lines)

## Implementation Checklist
1. **`PlumeTriageKit/DraftsAiRescueModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
   - `DraftRescueActionKind` (`finishAndSend`, `apologizeAndRevive`, `bilingualPolish`, `archiveOrDiscard`).
   - `DraftRescuePriority` (`high`, `medium`, `low`).
   - `DraftRescueAuditItem` (`id`, `messageId`, `subject`, `recipientSummary`, `ageDays`, `readiness: DraftReadinessState`, `recommendedAction: DraftRescueActionKind`, `priority: DraftRescuePriority`, `blockers: [String]`, `rationale: String`, `estimatedMinutes: Int`, `suggestedTargetLanguage: String`).
   - `DraftRescuePortfolioReport` (`headline`, `items: [DraftRescueAuditItem]`, `generatedAtTs: Int64`, `fromCache: Bool`, `isDemo: Bool`).
   - `DraftRevivalMode` (`completeUnfinished`, `apologizeForDelay`, `executiveTighten`, `crossLanguageLocalize`).
   - `DraftRevivalTone` (`warmProfessional`, `executiveCrisp`, `politeApologetic`, `casualColleague`).
   - `DraftFactGuardReport` (`preservedTokens: [String]`, `missingTokens: [String]`, `isClean: Bool`).
   - `DraftRevivalProposal` (`messageId`, `mode`, `tone`, `targetLanguage`, `revivedSubject`, `revivedBody`, `backTranslation`, `improvements: [String]`, `factGuard: DraftFactGuardReport`, `generatedAtTs: Int64`, `fromCache: Bool`, `isDemo: Bool`).
   - `DraftsAiCacheEnvelope<T: Codable & Sendable>` (12h TTL = `43_200` seconds) and `DraftsAiRescueState` (bundled `@State` struct for drawer/sheet visibility, loading states, active audit report, selected draft target & hydrated `MessageDetail`, revival mode/tone/targetLanguage/userNote, active proposal, error banner).

2. **`PlumeTriageKit/DraftsAiRescueEngine.swift`**:
   - FNV-1a 64-bit deterministic cache key helpers (`drafts_ai:audit:<hex>`, `drafts_ai:revive:<hex>`) + 12h TTL envelope encode/decode.
   - `heuristicPortfolioAudit(messages: [MessageSummary], now: Date, localeCode: String) -> DraftRescuePortfolioReport`: deterministic fallback evaluating age (`>= 7d` stale -> `apologizeAndRevive`), empty body/subject -> `archiveOrDiscard`, foreign-vs-UI script delta -> `bilingualPolish`, ready/near-ready -> `finishAndSend`.
   - `buildPortfolioAuditPrompt(messages:uiLocale:) -> String` & tolerant JSON parser `parsePortfolioAuditResponse(_:messages:uiLocale:)`.
   - `buildRevivalPrompt(subject:body:recipients:ageDays:mode:tone:targetLanguage:uiLocale:userGuidance:glossaryLines:) -> String` & tolerant JSON parser `parseRevivalResponse(_:originalSubject:originalBody:messageId:mode:tone:targetLanguage:)`.
   - `evaluateDraftFactGuard(originalSubject:originalBody:revivedSubject:revivedBody:) -> DraftFactGuardReport` checking emails, URLs, currency amounts, dates, and numeric/alphanumeric IDs.
   - Rich offline `--demo` fixtures (`demoPortfolioReport`, `demoRevivalProposal`) supporting EN and ZH-Hans UI locales and all 4 modes / 7 target languages.

3. **`PlumeTriageKit/DraftsAiRescueL10n.swift`**:
   - Complete `en` and `zh-Hans` string tables covering toolbar trigger, portfolio drawer, recommendation kinds, blocker chips, revival studio modes/tones, Fact Guard, back-translation pane, and Composer handoff with 100% key parity.

4. **`PlumeTriageUI/Views/DraftsAiRescueDrawerView.swift`**:
   - 760×540 Atelier sheet/drawer displaying:
     - Executive portfolio headline, Regenerate button, and recommendation-kind filter pills (`All`, `Finish & Send`, `Apologize & Revive`, `Bilingual Polish`, `Discard`).
     - AI-disabled non-demo inline info banner (heuristic triage still usable + Settings -> AI CTA).
     - Prioritized draft cards showing age pill, readiness dot, blocker badges, AI rationale, estimated minutes, and **Revive with AI** CTA (plus quick jump to select draft).

5. **`PlumeTriageUI/Views/DraftsAiRevivalSheetView.swift`**:
   - 840×600 Atelier studio sheet:
     - Original draft compact context card (subject, recipients, age, readiness, collapsible raw draft preview).
     - Mode segmented pills, 7-language target menu, tone menu, optional steering note field, and **Generate / Regenerate** button.
     - Two-column / stacked result workspace: editable **Revived Subject + Body** alongside **Back-Translation Verification** card (when target language differs from UI language, or concise polish notes when same language), **Fact Guard** verification badge, AI improvement bullets, **Copy Revived Draft**, and primary **Open in Composer** button.

6. **`PlumeApp/Views/DraftsTriageBarView+AiRescue.swift` & `DraftsTriageBarView.swift`**:
   - Notice `MessageListView.draftsTriageBar` lives at the bottom of `DraftsTriageBarView.swift` — pass `@Bindable var store: AppStore` directly into `DraftsTriageBarView` without touching `MessageListView.swift`!
   - Keep `DraftsTriageBarView.swift` edits ≤ 40 lines:
     - Add `@Bindable var store: AppStore`, `@Environment(\.openWindow) var openWindow`, `@State var aiRescueState = DraftsAiRescueState()`.
     - Add compact **AI Rescue** pill button in `actionAndSortRow` (and quick-revive button when a draft is selected).
     - Attach `.sheet(isPresented: $aiRescueState.showAuditDrawer)` and `.sheet(isPresented: $aiRescueState.showRevivalSheet)` delegating to `+AiRescue.swift`.
   - In `DraftsTriageBarView+AiRescue.swift`:
     - Hydrate full draft via `store.client.readMessage(id:)` (with safe fallback to `store.selectedDetail` or summary snippet in `--demo`).
     - Call `store.client.aiDraftReply` (anchored on target draft ID or first draft ID) + SQLite KV cache (`getTranslationCache`/`setTranslationCache`, skipping `--demo`).
     - Composer handoff: if `MessageDetail` is available call `store.prepareEditDraft(detail:)`, else `store.prepareNewCompose()` + populate recipients; then apply `proposal.revivedSubject` & `proposal.revivedBody` to `store.composeState`, dismiss sheet, and call `openWindow(id: "compose")`.

## Done Criteria (Zero-Compile Mode)
- All 7 owned files created/updated cleanly; every file verified `<= 800` lines via `wc -l`.
- `DraftsAiRescueL10n` has 100% EN/ZH-Hans key parity.
- Works offline in `--demo --view drafts` (zero network calls, zero `UserDefaults` writes) and uses real Responses API + 12h SQLite KV cache when AI is enabled.
- Strict Swift 6 concurrency & explicit imports; zero third-party packages.
