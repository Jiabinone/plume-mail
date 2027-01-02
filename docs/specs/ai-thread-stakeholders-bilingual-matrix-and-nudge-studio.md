# Spec: Thread Participants AI Bilingual Stakeholder Matrix & Targeted Cross-Language Nudge Studio

## Problem & Product Opportunity
`ThreadParticipantsPopoverView` currently lists unique To/Cc/From participants grouped into external vs internal domains. In long, multi-party cross-border email threads (e.g., Tokyo engineering, Munich legal, SF finance), users still struggle to answer four critical questions quickly:
1. Who is the actual **Decision Maker**, **Approver**, **Blocker / Risk Owner**, **Action Owner**, or **Silent Observer**?
2. What is each stakeholder's current stance, open ask, and preferred **language & formality register**?
3. Was an important stakeholder **silently dropped from To/CC** in recent replies?
4. How do I send a culturally calibrated, language-matched **alignment nudge** to one stakeholder (or all blockers/decision makers) without missing dates, numbers, or commitments?

## Goals
1. Add an **AI Stakeholder Matrix & Bilingual Nudge Studio** directly launched from `ThreadParticipantsPopoverView` (keeping the reader header compact and uncluttered).
2. Hydrate full thread context (`store.client.getThread` with graceful fallback to `store.threadMessages` + active `MessageDetail`) and compute deterministic structural signals (message participation timeline, dropped-from-latest-reply detection, per-sender detected language) combined with live **Responses API** analysis (`ai.draft_reply` anchored to the active message or `ai.translate_text` fallback, with 6-hour SQLite KV cache in non-demo mode).
3. Present a rich **Bilingual Stakeholder Matrix** showing per-participant:
   - Role badge (`Decision Maker`, `Approver`, `Blocker`, `Action Owner`, `Observer`)
   - Detected language & formality register chip (`EN · Exec`, `JA · Formal`, `ZH · Business`, `DE · Formal`, etc.)
   - Concise bilingual stance summary + open asks / commitments owned by that stakeholder
   - Dropped-from-CC / silent-observer warning banner when a previously active participant is absent from the latest thread hop.
4. Include a **Targeted Cross-Language Alignment Nudge Drawer** (`ThreadStakeholdersAiNudgeDrawerView`) that pre-selects the chosen stakeholder's detected language (overrideable across all 7 `TranslationTargetLanguage` options), injects active `TranslationGlossaryStore` terms, generates a targeted nudge reply with **Fact Guard** + **Back-Translation Verification**, and offers 1-click **Open in Compose** (pre-addressing that stakeholder + optional CC restore for dropped stakeholders) or **Copy Bilingual Brief**.

## Architecture & Module Boundaries
- **`PlumeReaderKit`** (depends only on `PlumeModels`):
  - `ThreadStakeholdersAiModels.swift`: `StakeholderRole`, `StakeholderFormality`, `ThreadStakeholderProfile`, `DroppedParticipantAlert`, `ThreadStakeholdersMatrixReport`, `StakeholderNudgeIntent` (`.requestDecision`, `.unblockIssue`, `.reLoopDropped`, `.confirmOwnership`), `StakeholderNudgeDraft`, `ThreadStakeholdersAiCacheEnvelope`.
  - `ThreadStakeholdersAiEngine.swift`: Local structural analyzer (detecting dropped-from-latest-reply participants, message counts, per-sender script/language heuristic), Responses API prompt builders for matrix synthesis and targeted nudge drafting, JSON parsers with resilient fallback, Fact Guard checking numbers/dates/amounts/emails, FNV-1a SQLite KV cache keys (`stakeholders_ai_v1:<hash>`), and rich `--demo` multilingual executive scenario.
  - `ThreadStakeholdersAiL10n.swift`: Complete symmetric EN/ZH-Hans localization dictionary.
- **`PlumeReaderUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`):
  - `ThreadParticipantsPopoverView.swift`: Adds optional `onOpenAiStakeholderStudio: (() -> Void)? = nil` CTA button in the popover header/footer.
  - `ThreadStakeholdersAiStudioSheetView.swift`: Master matrix studio sheet with thread hydration, language selector for bilingual brief output, Refresh (bypass cache) button, dropped-participant alert strip, role filter chips, stakeholder cards, and inline split/drawer toggle to `ThreadStakeholdersAiNudgeDrawerView`.
  - `ThreadStakeholdersAiNudgeDrawerView.swift`: Targeted nudge composer for a selected stakeholder (or "All Blockers / Decision Makers") with intent selector, target language auto-matched to stakeholder, live AI generation + back-translation confidence strip + Fact Guard badge + 1-click Open in Compose / Copy.
- **`PlumeApp`**:
  - `MessageDetailView.swift`: Minimal `@State var showStakeholdersAiStudio: Bool = false` + reset on message switch + sheet attachment hook (keeping file strictly ≤ 755 lines).
  - `MessageDetailView+Participants.swift`: Wires `onOpenAiStakeholderStudio` in `ThreadParticipantsPopoverView` and builds `threadStakeholdersAiSheet(for:)`, handling `openWindow(id: "compose")` with pre-addressed To/Cc/Subject/Body.

## Non-Goals & Guardrails
- Zero overlap with in-flight `PlumeReaderKit` / `PlumeReaderUI` cleanup files (`EmailRevision*`, `EmailTable*`, `MessageRedaction*`, `ReaderImage*`, `RelatedThreads*`, `CodeInspector*`, `ThreadCopilot*`).
- Zero third-party Swift dependencies; SQLite KV cache strictly gated on `!store.isDemoMode`.
- Every `.swift` file strictly ≤ 800 lines.
