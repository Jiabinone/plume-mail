# Ticket: ai-compose-reply-coverage-bilingual-auditor-studio-01

## Objective
Implement **Compose Bilingual Reply-Coverage & Question-Answer Auditor Studio** per `docs/specs/ai-compose-reply-coverage-bilingual-auditor-studio.md`.

## Fast-Dev Mode Constraints (MANDATORY)
- **Non-QA round — DO NOT write unit tests and DO NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.**
- Write clean, strictly compilable Swift 6 production code (`Sendable`, `@MainActor`, explicit imports, no `@_exported import`, `public` in `PlumeComposeKit`, `package` in `PlumeComposeUI`).
- Keep every created and modified file **≤ 800 lines** (`ComposeWindowView+Toolbar.swift` is currently 532 lines—add ≤ 12 lines).
- Do NOT touch `ComposeWindowView.swift`, `ComposeWindowView+Polish.swift`, `ComposeWatermarkPopoverView.swift`, or `ComposeAttachmentBudgetBarView.swift` (occupied by sibling workers).
- Maintain 100% EN (`en`) & ZH (`zh-Hans`) localization parity and rich `--demo` offline fixtures. Never hardcode any API key.

## Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeReplyCoverageAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeReplyCoverageAiL10n.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeReplyCoverageAiEngine.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeReplyCoverageAiButtonView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeReplyCoverageAiDrawerView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeReplyCoverageAiStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+Toolbar.swift` (edit — minimal)
- `docs/specs/ai-compose-reply-coverage-bilingual-auditor-studio.md`
- `docs/tickets/ai-compose-reply-coverage-bilingual-auditor-studio/01-ai-compose-reply-coverage-bilingual-auditor-studio.md`

## Implementation Checklist
1. **`PlumeComposeKit` domain layer**:
   - Create `ComposeReplyCoverageAiModels.swift` with `ReplyCoverageStatus`, `ReplyParentAskCategory`, `ReplyFactMismatch`, `ReplyCoverageItem`, `ReplyCoverageAuditReport`, `ReplyMissingAnswerDraft`.
   - Create `ComposeReplyCoverageAiL10n.swift` with complete EN/ZH strings and formatting helpers (100% symmetric keys).
   - Create `ComposeReplyCoverageAiEngine.swift`:
     - `extractParentContext(selectedDetail:draftBody:draftSubject:)` supporting reply detail or quoted body fallback;
     - `localHeuristicAudit(...)` with deterministic question/request extraction and number/date/currency conflict detection;
     - `buildAuditPrompt(...)` & `parseAuditResponse(...)` with glossary injection and deterministic mismatch merge;
     - `buildMissingAnswerPrompt(...)` & `parseMissingAnswerResponse(...)` producing target-language insertion text + user-language back-translation + polite deferral option;
     - `demoAuditReport(...)` & `demoMissingAnswerDraft(...)` with realistic EN/JA/ZH cross-language questions, conflicts, and bilingual answer snippets.
2. **`PlumeComposeUI` interactive surfaces**:
   - Create `ComposeReplyCoverageAiButtonView.swift` (`package struct`): self-contained toolbar trigger with status pill/badge, popover anchor to `ComposeReplyCoverageAiDrawerView`, and sheet presentation to `ComposeReplyCoverageAiStudioSheetView`. Automatically refreshes when opened or when user taps Re-Audit.
   - Create `ComposeReplyCoverageAiDrawerView.swift`: compact coverage summary ring, language pair indicator, filter pills (`All`/`Gaps`/`Conflicts`), bilingual ask list, quick "Draft & Insert Missing" and "Open Full Studio" actions.
   - Create `ComposeReplyCoverageAiStudioSheetView.swift`: full 2-pane studio allowing users to inspect every parent question (Original + Translation), review draft evidence & deterministic fact conflicts, select 1 or multiple missing/partial items, choose target language + `ComposeCulturalRegister`, generate bilingual answer or polite deferral via `store.client.aiCompleteText(..., scenario: "compose", ...)`, verify back-translation, and click **"Insert into Draft"** (updating `store.composeState.body` cleanly and invoking `onDraftMutated()`).
3. **`PlumeApp` wiring**:
   - In `ComposeWindowView+Toolbar.swift`, mount `ComposeReplyCoverageAiButtonView(store: store, compact: tier == .compactAllSecondary, onDraftMutated: { draftSaved = false; scheduleDraftAutosave() })` inside `secondaryActionButtons(tier:)`.

## Verification & Done Definition (Manual Static Audit Only in Fast-Dev Mode)
- Audit all Swift 6 concurrency annotations, `public`/`package` access levels, and `PlumeComposeKit` -> `PlumeModels` dependency hygiene.
- Confirm all new/edited files are ≤ 800 lines and EN/ZH localization keys have 100% parity.
- Confirm `--demo` produces complete end-to-end audit + bilingual insertion without requiring live credentials, and live mode uses `store.client.aiCompleteText` cleanly.
