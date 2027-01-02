# Ticket: ai-needs-reply-sla-bilingual-strategist-studio-01

## Objective
Build the AI Needs-Reply SLA Bilingual Queue Strategist & Rapid Reply Studio inside `--view needs_reply` (`PlumeTriageKit`, `PlumeTriageUI`, and a minimal 2-line wiring update in `MessageListView+Actions.swift`).

## Zero-Compile Fast-Dev Rules (STRICT)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- Verify every modified/created file is ≤ 800 lines via `wc -l`, check EN/ZH-Hans key parity statically, and never embed real API keys.
- Use zero third-party Swift packages, explicit module `import`s, and strict Swift 6 concurrency (`Sendable`, `@MainActor`).

## Owned Paths (Modify / Create ONLY these files)
- `apple/Sources/PlumeTriageKit/NeedsReplyAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/NeedsReplyAiL10n.swift` (new)
- `apple/Sources/PlumeTriageKit/NeedsReplyAiEngine.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/NeedsReplySlaBarView.swift`
- `apple/Sources/PlumeTriageUI/Views/NeedsReplySlaBarView+AiStrategist.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/NeedsReplyAiDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/NeedsReplyAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift`

## Implementation Plan

### 1. Domain Models, L10n & Engine (`PlumeTriageKit`)
1. Create `apple/Sources/PlumeTriageKit/NeedsReplyAiModels.swift`:
   - `NeedsReplyAiUrgencyTier`: `.critical`, `.high`, `.normal`, `.low` (`Codable, Sendable, CaseIterable`).
   - `NeedsReplyAiDraftIntent`: `.confirmCommit`, `.askClarification`, `.politeDefer`, `.delegateHandoff`, `.declineGracefully` (`String, Codable, Sendable, CaseIterable, Identifiable`).
   - `NeedsReplyAiTone`: `.formal`, `.warm`, `.concise`.
   - `NeedsReplyAiQueueItem`: `messageId`, `senderName`, `senderAddr`, `originalSubject`, `detectedLanguageCode`, `urgencyScore` (0–100), `urgencyTier`, `waitHours`, `isVip`, `bilingualAskSummary`, `questionsToAnswer: [String]`, `recommendedIntent: NeedsReplyAiDraftIntent`, `recommendedReason`.
   - `NeedsReplyAiQueueBrief`: `headline`, `riskSummary`, `targetLanguageCode`, `items: [NeedsReplyAiQueueItem]`, `generatedAt`, `isDemoFallback`, `isHeuristicFallback`.
   - `NeedsReplyAiFactGuardItem` & `NeedsReplyAiFactGuardReport`: tracks extracted dates, amounts/currencies, ticket/reference IDs, URLs, emails and whether each is preserved in the draft.
   - `NeedsReplyAiDraftResult`: `messageId`, `replyLanguageCode`, `replySubject`, `replyBody`, `backTranslation`, `etiquetteNote`, `factGuard: NeedsReplyAiFactGuardReport`, `intent`, `tone`, `generatedAt`.
   - `NeedsReplyAiCacheEnvelope<T: Codable & Sendable>`: `storedAt: TimeInterval`, `payload: T` (TTL = 6 hours = 21_600s).
2. Create `apple/Sources/PlumeTriageKit/NeedsReplyAiL10n.swift`:
   - Complete, symmetric `en` and `zh-Hans` dictionaries covering bar pill, drawer, studio sheet, urgency tiers, 5 intents, 3 tones, Fact Guard labels, back-translation panel, error/empty/AI-disabled states, and action buttons.
3. Create `apple/Sources/PlumeTriageKit/NeedsReplyAiEngine.swift`:
   - `cacheKey(messages:vipAddresses:targetLanguageCode:)` and `draftCacheKey(messageId:intent:tone:replyLanguageCode:userNotes:)` using deterministic FNV-1a 64-bit hash.
   - `decodeCacheEnvelope<T>(json:now:ttlSeconds:)` and `encodeCacheEnvelope<T>(payload:now:)`.
   - `detectSenderLanguageCode(subject:snippet:)` heuristic supporting `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`, `en`.
   - `buildQueueAnalysisPrompt(messages:vipAddresses:targetLanguageCode:uiLocale:)` and tolerant JSON parser `parseQueueBrief(raw:messages:vipAddresses:targetLanguageCode:)` (handles markdown code fences, partial fields, and falls back gracefully to `heuristicQueueBrief`).
   - `buildRapidReplyPrompt(item:message:intent:tone:replyLanguageCode:uiLocale:userNotes:glossaryTerms:)` and tolerant JSON parser `parseDraftResult(raw:item:replyLanguageCode:intent:tone:userNotes:)`.
   - `verifyFactGuard(sourceText:userNotes:draftBody:)` checking numeric/date/currency/ID/email/URL tokens (with comma/space normalization).
   - `heuristicQueueBrief(...)` and `demoQueueBrief(messages:vipAddresses:localeCode:)` + `demoDraftResult(for:intent:tone:replyLanguageCode:userNotes:localeCode:)` producing authentic EN/ZH-Hans demo experiences.

### 2. Inline Bar Trigger, Drawer & Rapid Reply Studio (`PlumeTriageUI`)
1. Update `apple/Sources/PlumeTriageUI/Views/NeedsReplySlaBarView.swift` (keep ≤ 380 lines):
   - Add optional `package var store: AppStore? = nil` and `package var allMessages: [MessageSummary] = []` (defaulting cleanly so any existing initializer callers still compile).
   - Add `@State` fields for drawer expanded state, sheet presentation, `aiBrief`, `isAiLoading`, `aiError`, `selectedTargetLanguageCode`, `aiTask`.
   - Place a compact Atelier **"AI SLA"** sparkles pill in `slaMicroRow` that toggles the inline drawer (and triggers auto-load on first expand), plus render `NeedsReplyAiDrawerView` below `slaMicroRow` when expanded and attach `.sheet(isPresented: $showAiStudioSheet)` presenting `NeedsReplyAiStudioSheetView`.
2. Create `apple/Sources/PlumeTriageUI/Views/NeedsReplySlaBarView+AiStrategist.swift`:
   - Implements `runAiQueueBrief(forceRefresh:)` with 6h SQLite KV cache lookup/store via `store.client.getTranslationCache` / `setTranslationCache`, Live AI via `store.client.aiDraftReply` (anchored on the first pending `needsReply` message), `--demo` fixture path, and non-demo AI-disabled heuristic fallback.
   - Ensures `aiTask` cancellation on `onDisappear`.
3. Create `apple/Sources/PlumeTriageUI/Views/NeedsReplyAiDrawerView.swift`:
   - Compact Atelier card showing executive SLA headline, critical count badge, target language menu, refresh button, top 3 ranked bilingual ask rows (click to jump/select message or open directly in Studio), and primary **"Rapid Reply Studio"** CTA button.
4. Create `apple/Sources/PlumeTriageUI/Views/NeedsReplyAiStudioSheetView.swift` (880×640):
   - Left rail: ranked queue list with urgency score pill, wait-time pill, VIP dot, detected language tag, and handled badge.
   - Right pane: Bilingual Ask Breakdown card (original subject + translated ask + numbered questions to answer) -> Reply Intent segmented chips + Target Language selector (Auto-Match Sender + 7 languages) + Tone picker + single-line native-language quick notes field -> Side-by-side editable Outbound Draft & Back-Translation Verifier (with "Refresh Back-Translation" button calling `aiTranslateText` in live mode) + Fact Guard chip strip -> Footer with `Open in Compose`, `Copy Bilingual Draft`, and `Mark Handled & Next`.
   - For `Open in Compose`, use `store.prepareReply(to: detail, replyAll: false)` (fetching `store.client.getMessageDetail` if needed, or falling back to `store.prepareNewCompose()` pre-populated with recipient/subject/body) and open the compose window (`openWindow(id: "compose")`).

### 3. App Wiring (`PlumeApp`)
1. Update `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift` (only ~3 lines inside `needsReplySlaBar`, keeping total lines ≤ 762):
   - Pass `store: store` and `allMessages: store.messages` into `NeedsReplySlaBarView(...)`.

## Verification Checklist (Static Only — Zero-Compile Mode)
- [ ] All modified/created files are ≤ 800 lines (`wc -l`).
- [ ] `NeedsReplyAiL10n.swift` has 100% key parity between `en` and `zh-Hans`.
- [ ] `PlumeTriageUI` and `PlumeApp` imports are explicit (no `@_exported import`).
- [ ] `--demo` mode in both `--lang en` and `--lang zh-Hans` renders rich ranked asks and multi-intent bilingual replies with zero network calls.
- [ ] No real API keys or placeholder dead buttons anywhere.
