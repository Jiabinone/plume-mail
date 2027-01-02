# Spec: AI Needs-Reply SLA Bilingual Queue Strategist & Rapid Reply Studio

## 1. Problem & Opportunity
`--view needs_reply` is one of Plume Mail's core action queues, displaying `NeedsReplySlaBarView` with static wait-time buckets (`All`, `>24h`, `VIP`, `Today`) and a stale-cleanup trigger. For cross-language professionals facing 5–25 unanswered emails across English, Chinese, Japanese, Korean, French, German, and Spanish, static age buckets do not answer the real questions:
- Which thread carries the highest deadline/VIP/escalation risk right now?
- What exact questions or decisions is each foreign-language sender asking (summarized in my native language)?
- How can I rapidly draft accurate, culturally polite replies in each sender's language and verify via back-translation before sending?

## 2. Goals & Non-Goals
### Goals
1. **Pure Domain Engine (`PlumeTriageKit`)**:
   - `NeedsReplyAiModels.swift`: queue brief models (`NeedsReplyAiQueueBrief`, `NeedsReplyAiQueueItem`, `NeedsReplyAiUrgencyTier`, `NeedsReplyAiDraftIntent`, `NeedsReplyAiDraftResult`, `NeedsReplyAiFactGuardReport`, `NeedsReplyAiCacheEnvelope`).
   - `NeedsReplyAiEngine.swift`:
     - Builds compact multi-message SLA digest (up to 12 highest-priority `needsReply` messages with sender, VIP status, age hours, subject, snippet, detected language).
     - Generates Responses API structured JSON prompts for (a) **Bilingual SLA Queue Prioritization & Ask Breakdown** (urgency score 0–100, risk tier, translated executive ask, explicit questions to answer, recommended reply intent, detected sender language) and (b) **Cross-Language Rapid Reply Draft + Back-Translation** supporting 5 intents (`Confirm & Commit`, `Clarify / Ask Info`, `Polite Defer / Buy Time`, `Delegate / Hand Off`, `Decline Gracefully`) across all 7 `TranslationTargetLanguage` options + Auto-Match Sender Language.
     - Implements deterministic **Fact Guard** verifying dates, deadlines, amounts/currencies, ticket/order IDs, emails, and URLs are preserved between source context/user points and the drafted reply.
     - Implements FNV-1a cache key builder with 6-hour SQLite KV TTL envelope (`needs_reply_ai:<hash>`, `needs_reply_draft:<hash>`) reusing `translation.cache_get` / `translation.cache_set`.
     - Provides deterministic local heuristic analysis AND rich offline `--demo` fixtures in both `en` and `zh-Hans`.
   - `NeedsReplyAiL10n.swift`: full symmetric EN / `zh-Hans` localization dictionary.
2. **Inline SLA AI Strategist Trigger & Drawer (`PlumeTriageUI`)**:
   - Add a crisp, Atelier-styled **"AI Queue Brief"** pill button inside `NeedsReplySlaBarView` (gracefully compact in narrow list panes) that toggles `NeedsReplyAiDrawerView` directly below the SLA bar:
     - Displays bilingual SLA executive overview, critical/overdue risk count, top 3 priority asks with translated 1-line summary + detected language pill, and a 1-click **"Open Rapid Reply Studio"** button.
3. **Rapid Cross-Language Reply Queue Studio Sheet (`NeedsReplyAiStudioSheetView`, 880×640)**:
   - Master-detail workbench:
     - **Left Queue Rail**: AI-ranked `needs_reply` emails sorted by urgency score with SLA age badge, VIP badge, detected language chip, and handled checkmark state.
     - **Right Rapid Reply Stage**:
       - **Bilingual Ask Card**: original subject/sender + target-language Executive Ask & bulleted Questions to Answer.
       - **Reply Controls**: 5 intent chips, target language picker (Auto-Match Sender Language + 7 languages), tone selector (`Formal`, `Warm`, `Concise`), optional native-language quick notes field ("Tell AI your answer in 1 line…"), and Generate/Regenerate button.
       - **Split Draft & Back-Translation Verifier**: editable outbound reply in recipient's language alongside live Back-Translation in the user's UI language + Fact Guard integrity strip.
       - **Action Footer**: `Open in Compose` (pre-fills reply via `store.prepareReply` + drafted body), `Copy Bilingual Draft`, and `Mark Handled & Next` (calls `store.setMessagesNeedsReply([msg], needsReply: false)` and auto-advances to the next urgent item).
4. **Minimal App Wiring**:
   - Pass `store: store` and `messages: store.messages` into `NeedsReplySlaBarView` in `apple/Sources/PlumeApp/Views/MessageListView+Actions.swift` (keeping `MessageListView+Actions.swift` ≤ 765 lines).

### Non-Goals
- Do not modify `FollowUpRadarBarView.swift` or `DraftsTriageBarView.swift` (strictly orthogonal to follow-up chase and in-flight drafts rescue).
- Do not add backend Rust RPCs or third-party Swift dependencies.
- Do not write unit tests or run compilation/test commands during this zero-compile fast-dev round.

## 3. Live AI & Demo Mode Behavior
- **Live AI (`store.settings.ai.enabled`)**:
  - Queue prioritization calls `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: targetLang)` with Responses API JSON recovery and deterministic fallback if JSON is malformed.
  - Rapid reply drafting calls `store.client.aiDraftReply(messageId: item.messageId, instruction: draftPrompt, outputLanguage: replyLang)` and verifies back-translation (embedded in JSON response or refreshed via `store.client.aiTranslateText(...)` with glossary terms).
- **Demo Mode (`--demo`)**:
  - Instant rich bilingual SLA queue ranking (highlighting overdue VIP cross-language threads in EN/ZH/JA/DE) + realistic multi-intent drafted replies and back-translations with zero network dependency.
- **AI Disabled (non-demo)**:
  - Shows deterministic SLA heuristic ranking + localized template reply scaffold with an inline CTA button to open Settings -> AI.
