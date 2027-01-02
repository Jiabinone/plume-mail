# Follow-Up & Waiting-On AI Cross-Language Chase Studio

## Problem & Motivation
Plume Mail's Follow-Up Radar (`--view follow_up`) currently surfaces overdue/due-today/upcoming threads and offers a static template Nudge button. For cross-border professionals chasing overseas vendors, clients, legal counsel, or partners (English, Japanese, Chinese, Korean, German, French, Spanish), static templates fail in three ways:
1. They ignore what the thread is actually waiting on and why the reply may have stalled.
2. They draft in the app UI language instead of the recipient's preferred language and cultural etiquette (e.g., Japanese keigo cushion phrasing vs. concise US executive check-in vs. polite German directness).
3. Users cannot verify whether a foreign-language follow-up sounds too pushy or preserves exact invoice numbers, dates, and monetary commitments before sending.

## Product Solution
Add an end-to-end **AI Cross-Language Chase Studio** integrated directly into `FollowUpRadarBarView`:
- **One-Click Entry (`AI Chase` / `AI 跨语言追问`)**: Shown right beside the existing Nudge split-pill in `FollowUpRadarBarView` whenever a follow-up message is selected.
- **AI Waiting-On & Stall Blocker Diagnosis**: Calls daemon AI (`ai.draft_reply` with a structured JSON prompt over Responses API + SQLite `translation.cache_get`/`set` caching keyed by `followup_chase:<msgId>:<strategy>:<lang>:<uiLocale>`) using full hydrated `MessageDetail` body and optional per-sender language/tone hints passed from `PlumeApp` (`SenderLanguageProfileStore`). Outputs:
  - Detected recipient language & recommended reply language (auto-matching recipient or honoring per-sender profile).
  - **What You're Waiting On**: crisp summary of the open ask/deliverable.
  - **Likely Blocker & Stall Risk** (`low` / `medium` / `high`): concrete hypothesis (e.g., internal sign-off pending, missing quote detail, holiday/timezone lag).
  - **Recommended Strategy**: one of 5 strategies — `gentleCheckIn`, `valueAddPing`, `decisionOptions`, `deadlineReminder`, `gracefulClose`.
- **Culturally-Calibrated Cross-Language Draft + Back-Translation Verification**:
  - Generates a ready-to-send subject & body in the chosen target language (`auto`, `en`, `zh-Hans`, `ja`, `ko`, `de`, `fr`, `es`).
  - Side-by-side **Bilingual Verification Pane**: Target Language Draft alongside Natural Mother-Tongue Back-Translation + **Cultural Etiquette Notes** (explaining phrasing choices and politeness register).
  - **Factual Preservation Check**: Deterministic token extraction compares numbers, currency amounts, dates, and reference IDs between the original thread and generated chase draft, surfacing verified/needs-check badges so critical commitments are never silently altered.
- **Action Closure**:
  - **Open in Compose**: Prefills `store.composeState` (recipient, `Re:` subject, target-language body with account signature, `inReplyTo`/`references`) and opens the Compose window.
  - **Copy Target Draft**: Copies ready-to-send text with transient confirmation.
  - **Quick Follow-Up Actions**: Defer `+2d`, `+1w`, or `Mark Resolved` directly from the sheet footer.

## Architecture & Module Boundaries
- **`PlumeTriageKit`** (depends only on `PlumeModels`):
  - `FollowUpAiChaseModels.swift`: `FollowUpChaseStrategy`, `FollowUpChaseLanguage`, `FollowUpStallRisk`, `FollowUpFactualCheckItem`, `FollowUpChaseContext`, `FollowUpChaseResult`, `FollowUpChaseCacheKey`.
  - `FollowUpAiChaseEngine.swift`: Language auto-detection, structured JSON prompt builder (incorporating recipient language, strategy, cultural register, sender profile hint, and thread body), resilient JSON / code-fence parser, factual token preservation verifier (numbers/amounts/dates/IDs), SQLite cache key/serialization helpers, and rich `--demo` offline fixtures (EN/ZH/JA realistic scenarios).
  - `FollowUpAiChaseL10n.swift`: Complete `en` and `zh-Hans` localization tables with 100% key parity.
- **`PlumeTriageUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`):
  - `FollowUpAiChaseTriggerView.swift`: Self-contained Atelier pill button + `.sheet` owner so `MessageListView` needs no new stored `@State`.
  - `FollowUpAiChaseSheetView.swift`: 780×580 Atelier studio sheet with header, diagnosis & blocker strip, strategy/language controls, side-by-side Target Draft & Back-Translation cards, cultural notes, factual check chips, and action footer.
- **`PlumeApp`**:
  - `FollowUpRadarBarView.swift`: Mounts `FollowUpAiChaseTriggerView` in `followUpActions(for:)`, passing `store`, optional `SenderLanguageProfileStore.shared.profile(for:)` language/tone/etiquette hints, and Compose/Defer/Done callbacks.

## Offline `--demo` & Graceful Degradation
- Under `--demo` (`store.isDemoMode || store.launchDemoMode`), generates deterministic, realistic multi-language chase analyses & drafts (covering English enterprise quote follow-up, Japanese/Chinese partner sign-off, and overdue deadline check-in) with zero network/UserDefaults mutation.
- Outside `--demo`, when AI is disabled or errors, surfaces a clear localized banner with retry and fallback to the static Nudge template.

## Hard Constraints
- Zero third-party Swift packages.
- All production files strictly ≤ 800 lines.
- Fast-dev mode: no unit tests written or executed; verify with `bash scripts/check-file-lines.sh` and fast `swift build`.
