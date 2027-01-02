# Ticket: Follow-Up & Waiting-On AI Cross-Language Chase Studio (`followup-ai-cross-language-chase-studio-01`)

## Goal
Build the end-to-end **Follow-Up & Waiting-On AI Cross-Language Chase Studio** directly inside `--view follow_up`, turning static follow-up nudges into an AI-powered blocker diagnosis, recipient-language culturally-calibrated chase drafter, and bilingual back-translation verifier backed by real daemon AI (`ai.draft_reply` + SQLite `translation.cache_get`/`set`) and rich `--demo` fixtures.

## Owned Paths (Strict — Do Not Modify Outside These Paths)
- `apple/Sources/PlumeTriageKit/FollowUpAiChaseModels.swift` (new)
- `apple/Sources/PlumeTriageKit/FollowUpAiChaseEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/FollowUpAiChaseL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/FollowUpAiChaseSheetView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/FollowUpAiChaseTriggerView.swift` (new)
- `apple/Sources/PlumeApp/Views/FollowUpRadarBarView.swift` (modify — stay well under 800 lines)

## Implementation Plan
1. **`PlumeTriageKit/FollowUpAiChaseModels.swift`**:
   - Define `FollowUpChaseStrategy` (`gentleCheckIn`, `valueAddPing`, `decisionOptions`, `deadlineReminder`, `gracefulClose`), `FollowUpChaseLanguage` (`auto`, `en`, `zhHans`, `ja`, `ko`, `de`, `fr`, `es`), `FollowUpStallRisk` (`low`, `medium`, `high`), `FollowUpFactualToken` (kind: amount/date/number/reference, value, preserved: Bool), `FollowUpSenderHint` (preferredReplyLanguage, toneLabel, culturalNote), and `FollowUpChaseAnalysis` (waitingOnSummary, likelyBlocker, stallRisk, recommendedStrategy, detectedRecipientLanguage, targetLanguage, targetSubject, targetBody, backTranslationSubject, backTranslationBody, culturalNotes: [String], factualChecks: [FollowUpFactualToken], cachedAtTs: Int64?).
2. **`PlumeTriageKit/FollowUpAiChaseEngine.swift`**:
   - Implement recipient language detection from subject/snippet/body (CJK / Hiragana-Katakana / Hangul / German / French / Spanish / English heuristics), respecting `FollowUpSenderHint.preferredReplyLanguage` when target language is `.auto`.
   - Implement structured JSON prompt builder (`buildPromptInstruction(...)`) requesting strict JSON with `waiting_on`, `likely_blocker`, `stall_risk`, `recommended_strategy`, `detected_language`, `target_subject`, `target_body`, `back_translation_subject`, `back_translation_body`, `cultural_notes` — instructing the LLM to keep exact numbers/dates/amounts/IDs intact and adapt to target language cultural etiquette.
   - Implement resilient JSON parser (`parseResponse(rawText:...)`) that strips `<think>` blocks and markdown code fences, falls back gracefully if partial JSON or plain text is returned, and runs deterministic factual token preservation checks (`verifyFactualPreservation(source:draft:)`).
   - Implement cache key builder (`cacheKey(messageId:strategy:targetLang:uiLocale:)`) and rich deterministic `--demo` fixture generator (`demoAnalysis(...)`) producing tailored EN/ZH/JA results per message + strategy + target language so switching strategy/language in `--demo` immediately updates the UI realistically.
3. **`PlumeTriageKit/FollowUpAiChaseL10n.swift`**:
   - Provide complete `en` and `zh-Hans` string tables for all badges, strategies, languages, stall risks, cultural note headers, factual verification states, buttons, tooltips, and error states with 100% key parity.
4. **`PlumeTriageUI/Views/FollowUpAiChaseSheetView.swift` & `FollowUpAiChaseTriggerView.swift`**:
   - `FollowUpAiChaseTriggerView`: Compact Atelier pill (`sparkles` icon + localized `AI Chase` / `AI 追问`) owning `@State private var isPresented = false` and presenting `FollowUpAiChaseSheetView`.
   - `FollowUpAiChaseSheetView` (780×580):
     - Header with message subject/recipient badge, target language picker, force-refresh button, and Close button.
     - AI Diagnosis card: Waiting-On summary, Likely Blocker, Stall Risk pill, and Recommended Strategy badge (with one-click apply if user is on another strategy).
     - Strategy segmented/pill selector (5 strategies) that regenerates or hits SQLite cache (`store.client.getTranslationCache` / `setTranslationCache`).
     - Dual-pane Bilingual Draft & Back-Translation view:
       - Left card: Editable/copyable Target Language Subject & Body + Target Language badge.
       - Right card: Mother-Tongue Back-Translation + Cultural Etiquette Notes + Factual Preservation chips (green check vs amber review).
     - Real AI execution path: hydrates full `MessageDetail` via `store.client.getMessage(id:)` (or `store.selectedDetail` if matching), checks SQLite cache unless force-refreshed, calls `store.client.aiDraftReply(messageId:instruction:outputLanguage:)`, parses JSON, persists to SQLite cache; uses `--demo` fixture path when `store.isDemoMode || store.launchDemoMode`.
     - Footer bar: `Open in Compose` (primary), `Copy Draft`, `+2d`, `+1w`, `Done`, and transient feedback badge.
5. **`PlumeApp/Views/FollowUpRadarBarView.swift`**:
   - Import `PlumeTriageUI` and `PlumeProductivityKit`.
   - Add `FollowUpAiChaseTriggerView` inside `followUpActions(for:)` alongside `nudgeSplitPill`, passing `store`, recipient `FollowUpSenderHint` extracted from `SenderLanguageProfileStore.shared.profile(for:)` (without writing to UserDefaults), `onOpenComposeDraft` (hydrating `store.composeState` with account signature & calling `openWindow(id: "compose")`), `onExtendDays`, and `onDone`.

## Verification (Fast-Dev Mode — No Unit Tests)
- Do **not** write unit tests or run `swift test` / `cargo test`.
- Run and verify zero errors:
  1. `bash scripts/check-file-lines.sh` (all modified/created files strictly ≤ 800 lines)
  2. `swift build --package-path apple --disable-index-store -debug-info-format none`
