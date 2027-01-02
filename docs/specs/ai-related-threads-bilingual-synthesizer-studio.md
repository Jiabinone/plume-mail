# 关联邮件跨会话 AI 双语脉络编译与变更雷达工作室（Related Threads AI Bilingual Context Synthesizer & Delta Radar Studio）

## Background & Problem
`RelatedThreadsCardView` currently lists 2–5 locally matched related conversations inside the email reader (`MessageDetailView`), helping users jump across related threads. However, cross-border knowledge workers constantly read an incoming email (e.g., an English or Japanese vendor revision or executive escalation) whose real context lives across 3–4 earlier related threads in multiple languages. Clicking back and forth across separate threads makes it easy to miss:
1. How the story evolved across threads and what changed (budget/pricing shifts, revised deadlines, scope changes, or contradicted commitments).
2. Unanswered questions or implicit promises from prior related threads that the latest email quietly omitted.
3. How to compose a crisp, culturally calibrated reply in the recipient's language that accurately cites and resolves those cross-thread carry-over items without fact drift.

## Goals
1. **Inline AI Cross-Thread Brief Drawer (`RelatedThreadsAiDrawerView`)**:
   - Adds a compact ✨ **AI Context Brief** pill trigger in `RelatedThreadsCardView` header (visible when expanded; keeps `RelatedThreadsCardView.swift` compact and well under 800 lines).
   - Hydrates the full bodies of up to 4 top related candidate messages in parallel via `store.client.readMessage(id:allowRemote: false)` (falling back gracefully to `candidate.message.snippet` when a read fails or in offline `--demo`).
   - Invokes Plume's real Responses API backend (`store.client.aiDraftReply` anchored on `detail.summary.id`, with strict JSON schema instructions + FNV-1a SQLite KV cache `related_threads_ai:<hash>:<targetLang>` via `store.client.getTranslationCache` / `setTranslationCache`, 24h TTL).
   - Surfaces a concise unified **Bilingual Executive Narrative** (target language picker across `zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es` + bilingual toggle when source threads differ from target language), compact **Cross-Thread Delta Badges** (price/deadline/scope/decision shifts), clickable `[#N]` thread citation chips that jump via `store.openMessageById(...)`, and a button to launch the full **Synthesizer Studio Sheet**.
2. **Cross-Thread Bilingual Synthesizer & Reply Context Studio (`RelatedThreadsAiSynthesizerSheetView`, `820×580`)**:
   - **Chronological Bilingual Timeline**: displays the current email + hydrated related threads in chronological order with detected language badge, 1-line localized/bilingual summary (using `[SEG N]` batching via `store.client.aiTranslateText` + `TranslationGlossaryStore.shared` custom glossary injection when available), match-reason tags, and Jump-to-Thread action.
   - **Delta & Contradiction Radar**: structured comparison cards (`Topic`, `Earlier Thread [#N]`, `Current Email`, `Severity: high/medium/info`, `Bilingual Explanation`) backed by a deterministic **Cross-Thread Fact & Number Guard** that verifies currencies, amounts, percentages, ISO/calendar dates, and reference IDs (e.g., PO/ticket numbers) across the synthesis.
   - **Carry-Over Unresolved Questions & Commitments**: interactive checklist of open items carried over from earlier related threads that the current email has not yet resolved. Users check which items to address.
   - **Context-Aware Bilingual Reply Generator + Back-Translation Verification**:
     - Generates a reply in the chosen target language (`TranslationTargetLanguage`, auto-defaulting to the current sender's detected language or user selection) and tone (`executive`, `diplomatic`, `direct`, `warm`), incorporating the checked carry-over items and delta clarifications.
     - Produces an automatic **Back-Translation Verification** (`store.client.aiTranslateText` into the user's UI language) plus deterministic Fact Guard check before handoff.
     - One-click **Open in Compose** (`store.prepareReply(detail: detail, replyAll: false)` + populating `store.composeState.subject` / `store.composeState.body`) and **Copy Bilingual Brief (Markdown)**.
3. **Offline `--demo` & AI-Disabled Graceful Degradation**:
   - In `--demo` mode, supplies rich, realistic bilingual EN/ZH-Hans (plus sample JA/DE/FR/KO/ES) cross-thread synthesis, deltas, carry-over items, and bilingual reply + back-translation fixtures with zero network dependency.
   - Outside `--demo` when cloud AI is disabled (`!store.settings.ai.enabled`), provides a deterministic local heuristic cross-thread timeline & shared-reference/number comparison plus an inline Settings → AI CTA (never dead buttons).

## Architecture & Module Boundaries
- **`PlumeReaderKit` (Pure Swift, `public`, `Sendable`)**:
  - `RelatedThreadsAiModels.swift`: `RelatedThreadHydratedInput`, `RelatedThreadDeltaSeverity`, `RelatedThreadDeltaItem`, `RelatedThreadCarryOverItem`, `RelatedThreadTimelineEntry`, `RelatedThreadReplyTone`, `RelatedThreadFactGuardResult`, `RelatedThreadSynthesisReport`, `RelatedThreadReplyDraft`, `RelatedThreadAiCacheEnvelope`.
  - `RelatedThreadsAiEngine.swift`: FNV-1a 64-bit stable cache key generator (including message IDs, updated timestamps, target language, and glossary fingerprint), bounded multi-thread digest builder, Responses API JSON prompt builders (synthesis & context-aware bilingual reply), `[SEG N]` batch translation encoder/decoder with glossary rules, resilient fenced/partial JSON parser, deterministic `verifyFactGuard(sources:generatedText:)` (currencies, numbers, dates, PO/ticket IDs), heuristic offline fallback builder, Markdown bilingual brief exporter, and rich `--demo` fixtures.
  - `RelatedThreadsAiL10n.swift`: Complete `en` and `zh-Hans` localized string table with 100% key parity.
- **`PlumeReaderUI` (SwiftUI, `package`)**:
  - `RelatedThreadsCardView.swift`: Minimal surgical additions (~30–45 lines; currently 281 lines → stays ~330 lines): add `@State` hooks for drawer expansion, synthesis report, sheet presentation, target language, and header ✨ **AI Brief** toggle pill + embedded `RelatedThreadsAiDrawerView` + `.sheet` for `RelatedThreadsAiSynthesizerSheetView`.
  - `RelatedThreadsCardView+AiSynthesizer.swift`: Async orchestration (`hydrateRelatedMessages`, SQLite KV cache lookup/store, live Responses API calls, `--demo` branch, heuristic fallback, and Compose handoff helper).
  - `RelatedThreadsAiDrawerView.swift`: Compact Atelier inline card displaying bilingual executive story, delta summary chips, clickable `[#N]` thread jump chips, target language menu, refresh button, and "Open Full Synthesizer Studio" CTA.
  - `RelatedThreadsAiSynthesizerSheetView.swift`: Dedicated `820×580` modal studio with segmented tabs (`Overview & Deltas`, `Bilingual Timeline`, `Context Reply`), Fact Guard banner, interactive carry-over checklist, live reply generation + back-translation verification pane, Copy Markdown Brief, and Open in Compose.

## Constraints & Redlines
- Zero third-party Swift dependencies; pure SwiftUI + Foundation.
- Every `.swift` file ≤ 800 lines; strict Swift 6 concurrency (`Sendable`, `@MainActor`).
- Explicit module imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`); never add `@_exported import`.
- Zero hardcoded API keys or secrets.
- Full EN & ZH-Hans parity, Light/Dark Atelier palette compliance (`@Environment(\.plumePalette)`), and `accessibilityReduceMotion` support via `PlumeMotion`.