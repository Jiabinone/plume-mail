# AI Drafts Rescue, Completion & Cross-Language Revival Studio

## Problem & Motivation
Users accumulate half-finished emails in `--view drafts`: rough bullet notes, foreign-language replies abandoned mid-sentence due to phrasing friction, drafts missing a subject or clear call-to-action, and 7-day-old stale drafts that feel awkward to send without a polite apology for the delay. Today `DraftsTriageBarView` only counts readiness states (`Ready` / `Needs Attention` / `Stale`) and bulk-deletes stale drafts — it cannot help users *rescue, finish, or localize* valuable drafts.

## Product Solution
Add an end-to-end **AI Drafts Rescue, Completion & Cross-Language Revival Studio** integrated directly into `--view drafts` (`DraftsTriageBarView`):
1. **Inline AI Rescue Trigger in `DraftsTriageBarView`**:
   - Adds a crisp Atelier **"AI Rescue / AI 抢救"** pill in `DraftsTriageBarView`'s `actionAndSortRow` (with subtle count badge when drafts need attention or are stale), opening an expandable inline/sheet **Drafts Portfolio AI Triage Drawer (`DraftsAiRescueDrawerView`)**.
2. **Drafts Portfolio AI Triage Drawer (`DraftsAiRescueDrawerView`)**:
   - Analyzes the visible draft portfolio (up to 15 drafts: subject, recipients, snippet, readiness state, age in days, detected language) via live daemon AI (`store.client.aiDraftReply` anchored to the selected/first draft, or `aiTranslateText` fallback when needed) with a deterministic local heuristic fallback and rich offline `--demo` bilingual fixtures.
   - Assigns each draft a prioritized rescue recommendation:
     - `finishAndSend` (High-value near-ready draft — just needs closing polish)
     - `apologizeAndRevive` (Stale ≥ 5d draft — suggest culturally appropriate "sorry for the delay" opener)
     - `bilingualPolish` (Foreign/mixed-language rough notes — localize cleanly)
     - `archiveOrDiscard` (Empty/obsolete/superseded scratchpad)
   - Shows per-draft **Missing Blockers** (e.g., *Missing Recipient*, *No Subject*, *Unfinished Closing*, *Stale 9d*), estimated rescue time, and one-click **"Revive with AI / AI 续写润色"** button.
   - Persists portfolio triage snapshots in SQLite KV cache (`drafts_ai:audit:<fnv1a>`, 12h TTL; skips writes in `--demo`).
3. **Cross-Language Draft Completion & Revival Studio (`DraftsAiRevivalSheetView`)**:
   - Loads the chosen draft's full `MessageDetail` via `store.client.readMessage(id:)` (falling back gracefully to `store.selectedDetail` or `MessageSummary` snippet in `--demo`).
   - Configurable revival controls:
     - **Revival Mode**: *Complete Unfinished Draft*, *Apologize for Delay & Revive*, *Executive Tighten*, *Cross-Language Localize*
     - **Target Language**: 7 languages (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) with auto-detection from draft recipients/body
     - **Tone / Cultural Register**: *Warm Professional*, *Executive Crisp*, *Polite Apologetic*, *Casual Colleague*
     - **Optional Delay Context / Guidance** text field (e.g., "Mention that legal sign-off arrived this morning")
   - Generates a complete, send-ready **Revived Subject + Body**, plus:
     - **Side-by-Side Back-Translation Verification** in the user's UI language so cross-language senders verify exact nuance before sending.
     - **Deterministic Draft Fact Guard**: Verifies that every date, amount, percentage, URL, email address, and alphanumeric ID/reference present in the original rough draft is preserved accurately in the revived draft (highlighting any missing/added tokens).
     - **1-Click "Open in Composer" Handoff**: Calls `store.prepareEditDraft(detail:)` (or `store.prepareNewCompose()` if detail unavailable), injects the revived subject and body into `store.composeState`, and opens the Compose window (`openWindow(id: "compose")`), plus a 1-click **Copy Revived Draft** button.
   - Persists per-draft revival outputs in SQLite KV cache (`drafts_ai:revive:<fnv1a>`, 12h TTL; skips `--demo` writes).

## Architecture & Owned Files
- **`PlumeTriageKit`** (depends only on `PlumeModels`):
  - `DraftsAiRescueModels.swift`: `DraftRescueActionKind` (`finishAndSend`, `apologizeAndRevive`, `bilingualPolish`, `archiveOrDiscard`), `DraftRescuePriority`, `DraftRescueAuditItem`, `DraftRescuePortfolioReport`, `DraftRevivalMode`, `DraftRevivalTone`, `DraftFactGuardReport`, `DraftRevivalProposal`, `DraftsAiCacheEnvelope` (12h TTL), `DraftsAiRescueState` (single bundled `@State` struct).
  - `DraftsAiRescueEngine.swift`:
    - Deterministic FNV-1a 64-bit cache keys (`drafts_ai:audit:<hex>`, `drafts_ai:revive:<hex>`) + 12h TTL codec.
    - Prompt builders for portfolio audit JSON and single-draft revival + back-translation JSON (Responses API friendly).
    - Tolerant JSON extractor/parser + deterministic heuristic portfolio analyzer (`heuristicPortfolioAudit(messages:now:localeCode:)`).
    - Deterministic `evaluateDraftFactGuard(originalSubject:originalBody:revivedSubject:revivedBody:)`.
    - Rich offline `--demo` fixtures for EN & ZH-Hans across all 4 revival modes and 7 target languages.
  - `DraftsAiRescueL10n.swift`: Complete `en` and `zh-Hans` localization tables with 100% key parity.
- **`PlumeTriageUI`** (depends on `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`):
  - `DraftsAiRescueDrawerView.swift`: Compact Atelier drawer/sheet displaying portfolio health summary, filter pills by recommendation kind, prioritized draft cards with blocker pills, AI-disabled banner with Settings -> AI CTA, and direct "Revive" action buttons.
  - `DraftsAiRevivalSheetView.swift`: 820×600 Atelier studio sheet with original-draft context strip, mode/language/tone controls, optional guidance input, editable revived subject & body, side-by-side back-translation verification pane, Fact Guard status badge, Copy button, and **Open in Composer** primary CTA.
- **`PlumeApp`**:
  - `DraftsTriageBarView+AiRescue.swift`: Handles live AI portfolio audit, draft detail hydration (`store.client.readMessage`), single-draft revival generation, SQLite KV caching, `--demo` offline dispatch, and `store.prepareEditDraft` + `openWindow(id: "compose")` handoff.
  - `DraftsTriageBarView.swift`: Minimal hook (≤ 40 lines added, stays ~455 lines) passing `store: AppStore` from `MessageListView.draftsTriageBar` (defined in the same file!), adding `@State var aiRescueState = DraftsAiRescueState()`, `@Environment(\.openWindow) var openWindow`, the **AI Rescue** button in `actionAndSortRow`, and `.sheet` bindings for `DraftsAiRescueDrawerView` and `DraftsAiRevivalSheetView`.

## Hard Constraints
- Zero third-party Swift packages; explicit `import PlumeTriageKit` / `import PlumeTriageUI` only.
- All production files strictly ≤ 800 lines; `DraftsTriageBarView.swift` stays under 480 lines.
- 100% EN/ZH-Hans L10n key parity; full offline `--demo` mode with zero network requests and zero `UserDefaults` mutations.
- Fast zero-compile mode: do not write tests or execute build/test/line-check scripts.
