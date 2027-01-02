# Ticket: AI Cross-Inbox Action Plan Copilot & Bilingual Delegation Studio

- **ID**: `ai-action-items-bilingual-copilot-and-delegation-studio-01`
- **Spec**: `docs/specs/ai-action-items-bilingual-copilot-and-delegation-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strict)
Create or edit ONLY these files:
- `apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotL10n.swift` (new)
- `apple/Sources/PlumeProductivityKit/ActionItemsAiCopilotEngine.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsHubSheetView.swift` (edit — keep ≤ 775 lines)
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsHubSheetView+AiCopilot.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ActionItemsAiCopilotDrawerView.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/ActionItemAiFollowUpSheetView.swift` (new)

Do NOT touch `AiMeetingPrep*`, `OutOfOffice*`, `CalendarInviteCardView*`, `MeetingsAgenda*`, `PlumeModels`, `PlumeApp`, or any Rust crate.

## Implementation Requirements
1. **Models & L10n (`PlumeProductivityKit`)**:
   - Create `ActionItemsAiCopilotModels.swift` (`public`, `Sendable`, `Codable` where cached): `ActionAiPriorityLevel`, `ActionAiFollowUpIntent`, `ActionAiTone`, `ActionAiTaskInsight`, `ActionAiExecutionPlan`, `ActionAiFollowUpDraft`.
   - Create `ActionItemsAiCopilotL10n.swift` with complete EN and `zh-Hans` strings (`action_ai.*`) and exact 1:1 key parity.
2. **Engine (`ActionItemsAiCopilotEngine.swift`)**:
   - Deterministic cache key (`action_hub_ai:<fnv1a>:<lang>:<glossaryFp>`) + JSON encode/decode helpers.
   - Cross-inbox execution plan prompt builder (up to 24 open tasks + `TranslationGlossaryStore.shared.enabledEntries`) and tolerant JSON parser returning executive brief, Top 3 focus IDs, blocker alerts, and per-task bilingual translated titles + effort + rationale.
   - Cross-language follow-up prompt builder (`delegate`, `statusUpdate`, `requestExtension`, `clarifyBlocker` × 4 tones × target language), tolerant response parser, source language detector (`EmailTranslationHelper`), factual number/date preservation verifier, Markdown plan exporter, and rich EN/ZH `--demo` & local heuristic fallback builders.
3. **Host Sheet Wiring (`ActionItemsHubSheetView.swift` + `+AiCopilot.swift`)**:
   - Add `@Environment(\.openSettings)` and `@Environment(\.openWindow)` (same pattern as `ContactsDirectorySheetView`).
   - Add header ✨ "AI Plan" trigger button, collapsible `aiCopilotDrawerSlot`, inline bilingual translated subtitle + AI priority/effort chip + ✨ "AI Draft" button on each open `entryRow`, and `.sheet(item: $activeAiFollowUpEntry)`.
   - Keep `ActionItemsHubSheetView.swift` safely ≤ 775 lines (move helper styling methods like `bucketTint`/`bucketSoftTint`/`feedbackDisplay` into `+AiCopilot.swift` if needed so `ActionItemsHubSheetView.swift` stays lean).
   - Wire SQLite caching (`store.client.getTranslationCache`/`setTranslationCache`) and live Responses API calls (`store.client.aiDraftReply` with valid anchor `messageId` resolved from entry or `store.messages.first?.id`).
4. **Drawer & Follow-Up Sheet (`PlumeProductivityUI`)**:
   - `ActionItemsAiCopilotDrawerView.swift`: target language menu, Executive Brief, Top 3 Focus Order interactive rows (click to filter/highlight or open Follow-Up Studio), Blocker Alerts, Copy Plan Markdown, Refresh, and AI Settings CTA when AI is disabled outside demo.
   - `ActionItemAiFollowUpSheetView.swift`: 760×560 sheet with intent segmented chips, tone menu, target language picker (auto-detected default), native-language note field, Generate / Regenerate, side-by-side Target Email + Back-Translation Verification (`store.client.aiTranslateText`), Factual Verification badge, Copy Email, and "Open in Compose" (`store.prepareNewCompose()` + prefill subject/body/recipient + `openWindow(id: "compose")`).

## Fast-Dev Zero-Compile Delivery Contract
- **Do NOT write unit tests** and **do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** (verification is batched in the consolidated verification round).
- Manually inspect imports, Swift 6 `Sendable`/`@MainActor`/access levels, `wc -l` on every touched file (strictly ≤ 800 lines), and 1:1 EN/`zh-Hans` L10n key symmetry before committing.
- Never hardcode any API key or secret.
