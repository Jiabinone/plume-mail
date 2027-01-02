# Compose Live Bilingual Mirror-Draft & Paragraph-Lock Studio

## 1. Background & Problem
Heavy cross-language office users frequently compose important foreign-language emails (EN, JA, DE, FR, KO, ES) iteratively: they refine paragraph 2's pricing terms, soften paragraph 3's ask, and hand-tweak a key sentence in the target language. Existing Compose translation (`ComposeCrossLangVerifyCardView`) translates the entire draft as one monolithic block and overwrites prior manual edits every time the draft changes. Users lack a true **paragraph-aligned side-by-side live bilingual mirror drafting studio** where native edits on the left sync incrementally to idiomatic target-language paragraphs on the right—while respecting **per-paragraph user locks**, **glossary terms**, **writing voice DNA**, and **number/date/currency fact checks**.

## 2. Goals & Non-Goals
### Goals
1. **Paragraph-Aligned Split-Screen Mirror Drafting (`ComposeLiveMirrorStudioSheetView`)**:
   - Opens from Compose's toolbar via a sleek native trigger button (`ComposeLiveMirrorButtonView`).
   - Seeds automatically from the current Compose `subject` + `body` (or rich realistic multilingual `--demo` draft paragraphs when invoked on an empty demo compose window), splitting into numbered aligned paragraph cards (`P1`, `P2`, `P3`...) plus a synced Subject bar.
   - Left column: editable native-language paragraph (`TextEditor`); Right column: editable target-language paragraph (`TextEditor`) with inline status badge (`Synced`, `Dirty`, `Locked`, `Translating`, `Manual Edit`).
2. **Dirty-Only Incremental Translation & Per-Paragraph Locking (`ComposeLiveMirrorEngine`)**:
   - Tracks a normalized content hash per source paragraph. Editing paragraph 2 marks ONLY paragraph 2 as `Dirty`—paragraphs 1 and 3 remain `Synced`.
   - Clicking **Lock** on any target paragraph freezes it (`isLocked = true`) so batch re-syncs never overwrite carefully hand-crafted phrasing.
   - **"Sync Dirty Only"** batches ONLY unlocked dirty paragraphs (+ dirty subject) using `[SEG N]` markers via `client.aiCompleteText` (`scenario: "compose"`), injecting active `TranslationGlossaryStore.shared` locked terms, optional `WritingVoiceDnaStore.shared` active voice profile summary, and chosen target cultural register (`Business Neutral`, `Executive Concise`, `Warm Collaborative`, `Japanese Keigo / Formal`).
   - Supports optional **Auto-Sync Debounce (1.4s)** toggle so typing in your native language smoothly refreshes dirty target paragraphs automatically.
   - Individual paragraph actions: **Re-translate this paragraph**, **Lock / Unlock**, **Add Paragraph**, **Delete Paragraph**.
3. **Real-Time Glossary Fidelity & Numeric/Date Fact Guard**:
   - Deterministic local cross-language audit per paragraph comparing numbers, percentages, currencies (`$`, `€`, `£`, `¥`, `USD`, `EUR`, `RMB`), ISO/calendar dates, and active glossary source→target pairs between left and right columns.
   - Displays a compact live fidelity summary strip at the top of the Studio (Matched Glossary Terms, Numeric Fact Guard pass/warning badges) and inline warning chips on any mismatched paragraph.
4. **One-Click Commit Back to Compose & Session Persistence**:
   - **Apply Target Language to Draft**: replaces `store.composeState.subject` (when subject sync enabled) and `store.composeState.body` with the target-language mirror output, then triggers `onDraftMutated()`.
   - **Apply Bilingual Parallel Email**: formats a clean bilingual body (Target Language first, separated by a crisp divider, followed by Native Reference or alternating paragraph pairs) and writes into `store.composeState.body`.
   - **Copy Bilingual Markdown**: copies aligned parallel Markdown to clipboard.
   - In-memory session store keyed by `store.composeState.sessionId` so closing and reopening the Studio in the same compose session preserves all locks, manual edits, and native source text.
5. **Demo Mode & Localization Parity**:
   - Full EN & ZH-Hans strings in `ComposeLiveMirrorL10n.swift`.
   - Rich `--demo` deterministic translations (EN, JA, DE, FR, ZH) when AI backend is unconfigured in demo mode, so UI/UX and dirty-paragraph syncing work immediately out of the box.

### Non-Goals
- No Rust/daemon changes required; uses existing `client.aiCompleteText` RPC (Responses API compatible) and existing `TranslationGlossaryStore` / `WritingVoiceDnaStore`.
- No third-party Swift packages; every file strictly ≤ 800 lines.

## 3. UI & Craft Guidelines
- Follow Plume Atelier design system (`PlumePalette`, `PlumeTypography`, `PlumeMetrics`, `PlumeGlassCard`, `PlumePressButtonStyle`, `PlumeMotion.adaptive`).
- Clean split-header with target language picker, cultural register picker, Auto-Sync toggle, Glossary/Fact-Guard live status pills, and primary "Sync Dirty (N)" CTA.
- Responsive minimum sheet frame (`minWidth: 880, minHeight: 600`), zero text clipping in both EN and ZH-Hans, dark and light themes.
