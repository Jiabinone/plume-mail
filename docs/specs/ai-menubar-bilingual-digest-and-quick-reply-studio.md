# Menu Bar AI Bilingual Micro-Digest, Inline Translation & Quick Cross-Language Reply

## Problem Statement
Plume Mail's macOS Menu Bar popover (`MenuBarView`) lets users glance at unread, VIP, and OTP mail without switching windows — but cross-language users still face raw untranslated subjects in foreign languages (`EN`, `JA`, `DE`, `FR`, `ZH`), have no AI prioritization summary of their unread burst, and must leave their current app to compose a quick foreign-language reply.

## Goals
1. **1-Click Inline Bilingual Subject Translation in Menu Bar**: Add a compact translate toggle in the `MenuBarView` header that detects foreign-language subjects among visible rows, batch-translates them via `ai.translate_text` (with active Glossary terms and persistent `translation.cache_get` / `translation.cache_set` caching), and displays clean inline translated subtitles + `SRC→TGT` micro-badges right inside `MenuBarTriageRow`.
2. **AI Unread Burst Micro-Digest Strip (`ai.complete_text`)**: Add an expandable micro-digest card (`MenuBarAiDigestStripView`) powered by `ai.complete_text` (scenario `"triage"`, `responseFormat: "json"`) that produces a concise 1–2 sentence catch-up in the user's preferred language, urgent action count, and a clickable **Top Priority Pick** that jumps straight to that email or triggers Quick Reply.
3. **Instant Cross-Language Quick Reply from Menu Bar**: Add a hover sparkle button on `MenuBarTriageRow` (and a button on the Top Priority Pick) opening `MenuBarAiQuickReplyPopoverView` inline inside the menu bar flow: auto-detects the sender's language, lets the user pick a tone (`Concise`, `Warm`, `Formal`) or enter a 1-line native-language intent, generates a polished reply in the sender's language via `ai.complete_text` (scenario `"compose"`), runs an optional back-translation verification into the user's language via `ai.translate_text`, and offers **Copy** or **Open in Compose** (pre-filling recipient, `Re:` subject, and verified body).
4. **Zero-Config `--demo` Parity & Strict Modularity**: Provide rich deterministic bilingual fallbacks in `--demo` mode (or when AI is offline) and keep every file strictly ≤ 800 lines with 100% symmetric EN/ZH-Hans localization.

## Architecture & Design

### 1. Domain Engine & Models (`PlumeTriageKit`)
- **`apple/Sources/PlumeTriageKit/MenuBarAiModels.swift` (NEW)**:
  - `MenuBarAiTargetLanguage` (`.auto`, `.zhHans`, `.en`, `.ja`, `.ko`, `.de`, `.fr`) with display labels and AI codes.
  - `MenuBarAiReplyTone` (`.concise`, `.warm`, `.formal`).
  - `MenuBarAiRowTranslation`: `messageId`, `sourceLanguageTag`, `targetLanguageTag`, `translatedSubject`, `isFromCache`.
  - `MenuBarAiPriorityUrgency` (`.high`, `.medium`, `.low`).
  - `MenuBarAiMicroDigest`: `headline`, `summary`, `urgentCount`, `topPickMessageId`, `topPickReason`, `urgency`, `targetLanguage`, `isAiGenerated`, `generatedAt`.
  - `MenuBarAiQuickReplyDraft`: `messageId`, `senderLanguageTag`, `senderLanguageLabel`, `tone`, `replySubject`, `replyBody`, `backTranslation`, `isAiGenerated`.
- **`apple/Sources/PlumeTriageKit/MenuBarAiEngine.swift` (NEW)**:
  - Lightweight Unicode script / language heuristic (`detectLanguageTag(for:)`) for `ZH`, `JA`, `KO`, `EN` and mismatch check against the user's UI/target language.
  - `[SEG N]` batch subject translation payload builder & parser (`buildBatchTranslatePayload`, `parseBatchTranslateResult`) with per-message cache key helper (`menubar_subj_v1:<msgId>:<targetLang>:<subjectHash>`).
  - Structured JSON prompt builder & tolerant parser (`buildMicroDigestPrompt`, `parseMicroDigestResponse`) for `ai.complete_text` (scenario `"triage"`).
  - Structured JSON prompt builder & tolerant parser (`buildQuickReplyPrompt`, `parseQuickReplyResponse`) for `ai.complete_text` (scenario `"compose"`), preserving sender language matching and exact numbers/dates.
  - Deterministic bilingual `--demo` / offline fallback generators (`buildFallbackRowTranslations`, `buildFallbackMicroDigest`, `buildFallbackQuickReply`).
- **`apple/Sources/PlumeTriageKit/MenuBarAiL10n.swift` (NEW)**:
  - Complete symmetric EN / ZH-Hans dictionary covering header toggle, digest strip, urgency badges, quick-reply tones, back-translation label, action buttons, empty/error states.

### 2. Modular UI Components (`PlumeTriageUI`)
- **`apple/Sources/PlumeTriageUI/Views/MenuBarAiDigestStripView.swift` (NEW)**:
  - Compact Atelier card tailored to the Menu Bar popover width (~360–380px): header with sparkles icon, urgency capsule, target language badge, refresh & dismiss controls, 2-line bilingual summary, and clickable Top Priority Pick chip (`Open` / `Quick Reply`).
  - Supports loading shimmer/spinner, error banner with Retry, and clean reduced-motion transitions.
- **`apple/Sources/PlumeTriageUI/Views/MenuBarAiQuickReplyPopoverView.swift` (NEW)**:
  - Compact inline panel/sheet inside Menu Bar showing target message sender + subject, detected sender language pill (`Auto-matched: JA` / `EN`), tone segmented pills, single-line native intent `TextField` (e.g. "确认周四下午两点参会" / "Confirm Thu 2pm"), **Generate** button, target-language reply preview, collapsible/inline **Back-Translation Verification** strip, and **Copy** / **Open in Compose** buttons.

### 3. Menu Bar Integration (`PlumeApp`)
- **`apple/Sources/PlumeApp/Views/MenuBarView+AiBilingual.swift` (NEW)**:
  - Orchestrates:
    1. `toggleBilingualSubjects()`: checks `translation.cache_get` per visible row, batches uncached foreign subjects into a single `ai.translate_text` call (passing active `TranslationGlossaryStore` params), persists each result via `translation.cache_set`, or uses deterministic `--demo` translations when AI is disabled.
    2. `generateAiMicroDigest()`: calls `store.client.aiCompleteText(system:prompt:scenario:"triage", outputLanguage:..., responseFormat:"json")` with graceful fallback.
    3. `generateQuickReply(for:intent:tone:)`: calls `store.client.aiCompleteText(system:prompt:scenario:"compose", ...)` to write in the sender's language, then calls `store.client.aiTranslateText(...)` for back-translation into the user's preferred language when sender language != user language.
    4. `openQuickReplyInCompose(_:message:)`: activates app / opens compose window pre-filled via `store.startReply(...)` or `store.composeState` with verified subject & body.
- **`apple/Sources/PlumeApp/Views/MenuBarView.swift`** & **`MenuBarView+Rows.swift`**:
  - Add compact translate capsule button (`character.bubble`) and AI Digest button (`sparkles`) in `MenuBarView` header (keeping `MenuBarView.swift` ≤ 740 lines).
  - Mount `MenuBarAiDigestStripView` above the list when active, and present `MenuBarAiQuickReplyPopoverView` when a row's quick-reply sparkle is tapped.
  - In `MenuBarView+Rows.swift`, render the optional bilingual translated subject line + `SRC→TGT` micro-pill under the original subject when enabled, and add a hover sparkle quick-reply icon button.

## Non-Goals
- Do not modify `InboxListInlineTranslation` or `MessageListView*`.
- Do not send emails directly without user confirmation — Quick Reply hands off to Compose (or copies to clipboard).
- Do not introduce any third-party Swift packages.

## Acceptance Criteria
1. Toggling bilingual translation in the Menu Bar translates visible foreign-language subjects in one batch call, caches results via `translation.cache_get`/`set`, and renders inline translated subtitles with `SRC→TGT` badges cleanly without layout overflow.
2. Triggering the Menu Bar AI Micro-Digest calls `ai.complete_text` (scenario `"triage"`) and renders a concise bilingual catch-up with clickable Top Priority Pick.
3. Opening Quick Cross-Language Reply on any row detects the sender's language, drafts a reply matched to that language with back-translation verification into the user's language, and hands off cleanly to Compose.
4. `--demo` mode provides rich bilingual translations, digest, and verified quick reply without requiring external AI keys.
5. Every file stays strictly ≤ 800 lines, uses explicit module imports, and maintains 100% EN/ZH-Hans parity.
