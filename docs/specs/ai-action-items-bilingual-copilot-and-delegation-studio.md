# AI Cross-Inbox Action Plan Copilot & Bilingual Delegation Studio

## 1. Problem & Opportunity
`ActionItemsHubSheetView` aggregates email-extracted commitments and action items across all accounts (`EmailActionTaskStore` + `ActionItemsHubEngine`), offering local bucket filtering (`overdue`, `dueToday`, `dueThisWeek`, `noDueDate`, `completed`) and Apple Reminders export. However, busy multilingual professionals face two unresolved pain points:
1. **Cross-Language Priority Blindness**: Open tasks come from English, Japanese, German, and Chinese threads with varying real urgency, hidden dependencies, and unclear effort. Mechanical due-date sorting cannot tell you the top 3 highest-leverage actions to do *today*, nor translate foreign-language task titles inline into your working language.
2. **High-Friction Stakeholder Outreach**: Acting on an email task almost always requires sending a follow-up — delegating to a teammate, sending a proactive status update, requesting a deadline extension, or clarifying a blocker — often in the sender's language rather than your own.

## 2. Product Goals
1. **AI Cross-Inbox Action Plan & Priority Synthesis**: Add a collapsible Atelier AI Copilot drawer (`ActionItemsAiCopilotDrawerView`) inside `ActionItemsHubSheetView` powered by Responses API (`store.client.aiDraftReply`) + `TranslationGlossaryStore` + SQLite caching (`action_hub_ai:<fingerprint>:<lang>:<glossaryFp>`). Given up to 24 open tasks, AI returns:
   - **Bilingual Executive Plan Summary**: Concise daily focus strategy in the user's preferred language.
   - **Top 3 Focus Queue**: Ranked action recommendations with AI impact/urgency score (`critical`/`high`/`normal`), estimated effort chip (`5m`, `15m`, `30m`, `1h+`), dependency/blocker note, and click-to-highlight/scroll or quick-draft trigger.
   - **Inline Bilingual Task Translations**: Non-destructive translated subtitle displayed beneath foreign-language task titles in the list so the original commitment remains intact while becoming instantly scannable.
   - **Blocker & Deadline Risk Alerts**: Highlights stalled/conflicting commitments across threads.
2. **Cross-Language Delegation & Status-Update Studio (`ActionItemAiFollowUpSheetView`)**: Each open task row gains a compact ✨ action trigger opening a 760×560 bilingual drafting sheet with:
   - **4 Action Intents**: `delegate` (委派他人), `statusUpdate` (同步进度), `requestExtension` (申请延期), `clarifyBlocker` (澄清卡点).
   - **4 Cultural Tones**: `professional`, `warm`, `concise`, `formal`.
   - **Smart Target Language Auto-Detection**: Auto-detects the source task/email language (`EmailTranslationHelper.detectSourceLanguageIdentifier`) with manual override (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`).
   - **Native-Language Brief Input**: User can jot a 1-line note in their native language (e.g. "需要推迟到周五下午，等法务审批"); AI expands it into a polished target-language email preserving glossary terms.
   - **Back-Translation Verification & Factual Date/Number Check**: Side-by-side back-translation into UI language + deterministic check verifying that dates, amounts, and deadlines from the task/note were preserved accurately.
   - **One-Click Execution**: Copy Subject+Body OR **Open in Compose** directly via `@Environment(\.openWindow)` (`store.prepareNewCompose()` prefilled with subject/body/recipient hint + `openWindow(id: "compose")`).
3. **Zero-Friction `--demo` Mode & Offline Fallback**: Full deterministic bilingual demo plans and per-task delegation drafts in both EN and `zh-Hans` when AI is disabled in `--demo`, and clean local heuristic triage + Settings CTA when AI is disabled outside demo.

## 3. Architecture & File Layout
Strictly scoped to `PlumeProductivityKit` and `PlumeProductivityUI` with zero overlap against in-flight `AiMeetingPrep*` / `OutOfOffice*` files:

- `apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotModels.swift`
  - `ActionAiPriorityLevel` (`critical`, `high`, `normal`), `ActionAiFollowUpIntent` (`delegate`, `statusUpdate`, `requestExtension`, `clarifyBlocker`), `ActionAiTone` (`professional`, `warm`, `concise`, `formal`).
  - `ActionAiTaskInsight` (`entryId`, `priority`, `effortLabel`, `translatedTitle`, `rationale`, `blockerNote`, `recommendedIntent`).
  - `ActionAiExecutionPlan` (`targetLanguage`, `executiveSummary`, `focusOrderEntryIds`, `blockerAlerts`, `insightsByEntryId`, `fromCache`, `isDemo`, `isHeuristicFallback`, `generatedAtTs`).
  - `ActionAiFollowUpDraft` (`entryId`, `intent`, `tone`, `targetLanguage`, `recipientHint`, `subject`, `body`, `backTranslationSubject`, `backTranslationBody`, `missingFacts: [String]`, `glossaryAppliedCount`, `isDemo`).
- `apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotL10n.swift`
  - Complete EN / `zh-Hans` localization dictionary (`action_ai.*`) with exact 1:1 key parity.
- `apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotEngine.swift`
  - Fingerprint & SQLite cache key builder (`action_hub_ai:<hash>:<lang>:<glossaryFp>`), JSON cache codec.
  - Compact task-digest serializer (capped at 24 open tasks), Responses API JSON prompt builder & tolerant parser (fenced JSON stripping, partial recovery, entryId matching).
  - Follow-up email prompt builder, tolerant parser, source-language auto-detector, factual date/number preservation checker, Markdown execution-plan exporter, and rich EN/ZH `--demo` & local heuristic fallback generators.
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsHubSheetView.swift`
  - Minimal surgical wiring (keep ≤ 775 lines; extract `bucketTint`/`bucketSoftTint`/`feedbackDisplay` into `+AiCopilot.swift` if needed to maintain comfortable headroom below 765 lines): add `@Environment(\.openSettings)` & `@Environment(\.openWindow)`, AI Copilot `@State` properties, header ✨ "AI Action Plan" toggle button, collapsible `aiCopilotDrawerSlot`, inline translated subtitle + AI priority pill + ✨ follow-up icon button on `entryRow`, and `.sheet(item: $activeAiFollowUpEntry)`.
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsHubSheetView+AiCopilot.swift`
  - SQLite cache hydration, `runAiExecutionPlan(forceRefresh:)` (resolving an anchor `messageId` from open entries or `store.messages.first?.id` for `store.client.aiDraftReply`), copy AI plan Markdown, highlight/focus task selection, and Compose handoff helper.
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsAiCopilotDrawerView.swift`
  - Collapsible Atelier card with target language menu, Executive Brief, Top 3 Focus Order cards (clickable to filter/focus or open Follow-Up Studio), Blocker Alerts strip, Copy Plan button, Refresh button, and AI-disabled Settings CTA.
- `apple/Sources/PlumeProductivityUI/Views/ActionItemAiFollowUpSheetView.swift`
  - 760×560 sheet for drafting cross-language delegation / status update / extension / blocker clarification emails with intent & tone pickers, target language picker, native-language note input, live Target Draft + Back-Translation Verification panes, Factual Check pill, Copy, and Open in Compose.

## 4. Real AI & Demo Contract
- **Real AI (`store.settings.ai.enabled == true`)**: Calls `store.client.aiDraftReply` (anchor = entry's real `messageId` if present in `store.messages`, else `store.messages.first?.id`) and `store.client.aiTranslateText` for back-translation verification, honoring `TranslationGlossaryStore.shared.enabledEntries`.
- **Demo Mode**: Provides rich realistic EN/ZH execution plans, inline translations, and cross-language follow-up drafts when AI is disabled; when AI is enabled in `--demo`, invokes real AI first and gracefully falls back on transport error.
