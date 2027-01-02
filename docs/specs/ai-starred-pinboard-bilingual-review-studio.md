# Starred Pinboard AI Bilingual Action Review & Resolution Studio

## Problem & Motivation
`--view starred` is the only primary smart view in Plume Mail without a dedicated triage bar or bilingual AI copilot. Cross-language knowledge workers star dozens of multilingual emails (supplier quotes in Japanese, legal memos in German, customer escalations in English, internal notes in Chinese) as a personal pinboard. Over time, resolved items pile up alongside urgent foreign-language commitments, making it hard to tell what still needs action versus what is safe to unstar.

## Goals
1. **Compact Atelier Starred Strip (`StarredPinboardAiBarView`)**:
   - Shown at the top of `--view starred` when `store.messages` is non-empty.
   - Displays starred total, detected non-native/foreign-language count, stale (`> 14d`) starred count, and a 1-click **"AI Bilingual Review"** trigger pill.
   - Responsive at narrow list widths (`280–340pt`) via `ViewThatFits` so labels never clip or wrap awkwardly.
2. **Starred Pinboard AI Bilingual Review Studio (`StarredPinboardAiStudioSheetView`)**:
   - Lets the user choose target output language (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`) and review focus (`Action Triage`, `Executive Digest`, `Stale Cleanup`).
   - Calls live `ai.complete_text` RPC (Responses API compatible via `store.client.aiCompleteText`) with bounded prompt excerpts (hydrating top starred messages cleanly) and active `TranslationGlossaryStore` hints; includes rich deterministic bilingual `--demo` fallback when in demo mode or AI unconfigured.
   - Classifies each starred message into one of 4 buckets:
     - `actionNeeded`: requires user reply or concrete task
     - `awaitingReply`: waiting on counterparty response
     - `referenceVault`: durable reference worth keeping starred
     - `resolvedUnstar`: resolved or superseded, safe to unstar
   - Renders per-message cards with source language badge (`EN`/`JA`/`DE`/`FR`/`KO`/`ES`/`ZH`), bilingual subject & 1-line translated takeaway, staleness/urgency pill, concrete next step, and selectable unstar checkbox for resolved items.
3. **Real End-to-End Actions (Zero Fake Buttons)**:
   - **Batch Unstar Resolved**: invokes real `store.toggleStar(message)` for selected resolved candidates (with confirmation counter and immediate UI refresh).
   - **Jump to Message**: selects the message in `AppStore` and dismisses the sheet.
   - **Draft Cross-Language Follow-Up**: opens Compose (`openWindow(id: "compose")`) pre-populated with counterparty language suggestion and bilingual follow-up draft seed.
   - **Copy Bilingual Digest (Markdown)**: exports structured executive summary and per-bucket checklist to `NSPasteboard`.

## Architecture & Module Boundaries
- **`PlumeTriageKit`** (pure Swift models, localization, prompt/response parser, deterministic demo engine):
  - `StarredPinboardAiModels.swift`
  - `StarredPinboardAiL10n.swift` (100% EN / ZH-Hans key parity)
  - `StarredPinboardAiEngine.swift`
- **`PlumeTriageUI`** (pure SwiftUI Atelier views using `PlumeAppCore` palette/typography/motion):
  - `StarredPinboardAiBarView.swift`
  - `StarredPinboardAiCardsView.swift`
  - `StarredPinboardAiStudioSheetView.swift`
- **`PlumeApp`**:
  - `MessageListView+StarredAi.swift`: clean extension hosting `starredPinboardAiBar` and sheet/action wiring (batch unstar, jump, compose handoff).
  - `MessageListView.swift`: minimal hook (≤ 8 lines) rendering `starredPinboardAiBar` when `store.selection == .smart(.starred) && !store.messages.isEmpty` (keeping `MessageListView.swift` safely under 800 lines).

## Non-Goals & Redlines
- Zero third-party Swift dependencies.
- All new production files ≤ 550 lines; `MessageListView.swift` strictly ≤ 800 lines.
- No hardcoded API keys or direct network calls outside `store.client.aiCompleteText`.
