# Ticket: ai-quick-macros-bilingual-architect-studio-01

## Goal
Implement the **AI Quick-Action Macro Architect, Bilingual Workflow Compiler & Safety Auditor Studio** per `docs/specs/ai-quick-macros-bilingual-architect-studio.md`, upgrading `QuickActionMacrosStudioSheetView` with Responses API natural-language macro compilation, deterministic + AI suite conflict auditing with 1-click auto-fix patches, parameter preservation verification, and bilingual playbook export.

## Strict Constraints (Zero-Compile Fast-Dev Mode)
- **DO NOT** write unit tests, **DO NOT** run `swift test` / `cargo test` / `swift build` / `cargo check` / `scripts/check-file-lines.sh`. Compilation, line-count script checks, and visual QA happen in the consolidated 3-round verification pass.
- **DO NOT** introduce any third-party Swift dependencies or include any real API key anywhere.
- **File size redline**: Keep EVERY new and modified `.swift` file strictly **≤ 800 lines** (target ≤ 720 lines; verify with `wc -l`).
- **Strict `owned_paths` isolation**: Only touch the files listed in `owned_paths`. Do NOT modify `QuickActionMacroModels.swift`, `QuickActionMacroEngine.swift`, `AppStore+QuickActionMacros.swift`, or any `Focus*` files.
- **100% EN/zh-Hans L10n parity** in `QuickMacroAiL10n.swift`.

## Owned Paths
- `apple/Sources/PlumeTriageKit/QuickMacroAiModels.swift` (new)
- `apple/Sources/PlumeTriageKit/QuickMacroAiEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/QuickMacroAiL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/QuickActionMacrosStudioSheetView.swift` (modify)
- `apple/Sources/PlumeTriageUI/Views/QuickActionMacrosStudioSheetView+AiArchitect.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/QuickMacroAiAuditorDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/QuickMacroAiArchitectSheetView.swift` (new)

## Implementation Checklist
1. **`PlumeTriageKit/QuickMacroAiModels.swift`**:
   - Define `public` `Sendable` types: `QuickMacroAiSourceMode`, `QuickMacroAuditSeverity`, `QuickMacroAuditIssueKind`, `QuickMacroAutoFixPatch`, `QuickMacroAuditIssue`, `QuickMacroAuditReport`, `QuickMacroParamCheck`, `QuickMacroCompiledProposal`, `QuickMacroPromptPreset`, and `QuickMacroAiCacheEnvelope<Payload>`.
   - Reuse `QuickActionMacro`, `QuickActionStep`, `QuickActionStepKind`, `QuickActionAccentToken`, `QuickActionMacroValidationResult` from `PlumeTriageKit` and `TranslationTargetLanguage` from `PlumeModels`.
2. **`PlumeTriageKit/QuickMacroAiEngine.swift`**:
   - Implement FNV-1a 64-bit cache key helper (`quick_macro_ai_v1:<mode>:<lang>:<fp>`) and 12h TTL cache envelope encode/decode.
   - Implement `auditDeterministically(draft:allMacros:localeCode:)`: detects destructive steps (`moveToTrash` / `muteThread`), contradictory chains (`archive`+`moveToInbox`, `markRead`+`markUnread`, `moveToTrash`+`star`/`pin`/`followUpDays`/`snooze*`), duplicate steps, blank label names, and near-duplicate macros across the suite; produces safe `QuickMacroAutoFixPatch` items and a 0–100 `safetyScore`.
   - Implement `buildAuditPrompt(...)`, `buildCompilePrompt(userBrief:targetLanguage:existingLabels:uiLocale:)`, `parseAuditEnrichment(...)`, and `parseCompiledProposal(...)` (fence-tolerant JSON extraction mapping strictly onto normalized `QuickActionStepKind` cases and curated SF Symbols, validated via `QuickActionMacroEngine.validate` and ordered via `QuickActionMacroEngine.executionOrder(for:)`).
   - Implement `verifyPromptParameters(brief:macro:)` checking requested hours (`snoozeHours`), days (`followUpDays`), and quoted/named labels against compiled steps.
   - Implement `compileHeuristically(userBrief:existingCount:targetLanguage:localeCode:)` (EN/ZH keyword parser for AI-disabled offline mode) and `buildBilingualPlaybookMarkdown(macros:targetLanguage:localeCode:)`.
   - Implement rich EN/zh-Hans `--demo` fixtures for suite auditing and natural-language macro compilation (including all 4 quick-preset briefs).
3. **`PlumeTriageKit/QuickMacroAiL10n.swift`**:
   - Provide complete symmetric `en` and `zh-Hans` strings for all buttons, drawer cards, audit severities/kinds, compiler presets, parameter guard pills, playbook export feedback, and AI-disabled CTA.
4. **`PlumeTriageUI/Views/QuickActionMacrosStudioSheetView.swift` & `+AiArchitect.swift`**:
   - Add header pills: `AI Architect` (opens `QuickMacroAiArchitectSheetView`) and `AI Audit` (toggles `showAiAuditDrawer`).
   - Mount `QuickMacroAiAuditorDrawerView` cleanly inside `editorPane` above the step editor when toggled open.
   - Implement Responses API orchestration in `+AiArchitect.swift`: `store.client.aiDraftReply` anchored to `store.selectedMessageId ?? store.messages.first?.id` (with `aiTranslateText` / heuristic fallback when empty), 12h SQLite KV cache via `getTranslationCache` / `setTranslationCache` (skip writes in demo), auto-fix application to `draft`, localized name application, and Markdown playbook copy to `NSPasteboard`.
5. **`PlumeTriageUI/Views/QuickMacroAiAuditorDrawerView.swift`**:
   - Collapsible Atelier drawer showing safety score badge, 7-language target picker, bilingual execution explanation of the current macro, suggested localized macro name with 1-click `Apply`, severity-badged audit findings with `Apply Auto-Fix` buttons, and `Copy Bilingual Playbook`.
6. **`PlumeTriageUI/Views/QuickMacroAiArchitectSheetView.swift`**:
   - 760×560 modal sheet with bilingual prompt input, 4 quick-preset workflow chips (`Vendor Invoice Follow-Up`, `Newsletter Zero`, `VIP Escalation Pin`, `Waiting-On Snooze`), target language picker, `Compile Workflow` CTA, deterministic execution-order step preview, validation badge, Parameter Preservation Guard pills, bilingual back-explanation card, and `Load into Editor` / `Save Macro` buttons.

## Verification (Static Only — Zero-Compile Mode)
- Verify every new and modified file with `wc -l` is strictly `<= 800`.
- Verify 100% EN/zh-Hans key parity in `QuickMacroAiL10n.swift`.
- Double-check all `public` / `package` access modifiers, imports (`PlumeModels`, `PlumeAppCore`, `PlumeTriageKit`, `PlumeClient`), and Swift 6 `Sendable` / `@MainActor` safety.
- Commit directly with a clear conventional commit message when complete.
