# AI Quick-Action Macro Architect, Bilingual Workflow Compiler & Safety Auditor Studio

## 1. Background & Problem Statement
Plume Mail's **Quick Action Macros Studio** (`QuickActionMacrosStudioSheetView`) lets users build one-click multi-step triage workflows combining `markRead`, `markUnread`, `archive`, `moveToInbox`, `star`, `pin`, `muteThread`, `snoozeTomorrowMorning`, `snoozeHours(1...168)`, `followUpDays(1...30)`, `applyLabel(labelName)`, and `moveToTrash`. Today, composing complex chains manually, keeping macro titles clear for bilingual workflows, spotting contradictory or risky combinations (e.g., `archive` + `moveToInbox`, `markRead` + `markUnread`, `moveToTrash` combined with `followUpDays` or `star`, or redundant duplicate steps), and documenting team triage SOPs requires trial-and-error.

## 2. Product Goals
Enhance `QuickActionMacrosStudioSheetView` with an **AI Quick-Action Macro Architect & Bilingual Safety Auditor Studio** backed by Responses API:
1. **Collapsible AI Macro Safety Auditor & Bilingual Explainer Drawer (`QuickMacroAiAuditorDrawerView`)**:
   - Audits both the **active draft macro** and the **entire saved macro suite** for destructive risk (`moveToTrash` / `muteThread`), contradictory/redundant action pairs, overlapping near-duplicate macros, and missing label/follow-up hygiene.
   - Surfaces actionable **1-Click Auto-Fix Patches** (e.g., removing contradictory steps, normalizing execution order, replacing `moveToTrash` with `archive + muteThread`) that apply directly to the current draft.
   - Generates a **Bilingual Plain-Language Execution Summary** & localized macro title suggestions across 7 languages (`en`, `zh-Hans`, `ja`, `ko`, `fr`, `de`, `es`), plus 1-click **Copy Bilingual Team Playbook (Markdown)**.
2. **Natural-Language Macro Compiler & Simulator Sheet (`QuickMacroAiArchitectSheetView`)**:
   - Lets users describe any triage workflow in EN or ZH (e.g. `"把供应商发票邮件标星、打上 Finance 标签并设 2 天跟进提醒"` or `"Mark newsletters read, apply Reading label, and archive"`), plus 4 bilingual 1-click inspiration presets.
   - Compiles the request via Responses API into a schema-validated `QuickActionMacro` strictly constrained to supported `QuickActionStepKind` cases, clamped ranges (`snoozeHoursRange`, `followUpDaysRange`), valid `QuickActionAccentToken`, and curated SF Symbols.
   - Runs real `QuickActionMacroEngine.validate(...)` and `QuickActionMacroEngine.executionOrder(for:)` to render a **Deterministic Execution Order Preview**, **Parameter Preservation Guard** (verifying exact hours, days, and label names requested in the prompt survived intact), and **Bilingual Back-Explanation** confirming what the compiled macro will do before saving.
   - Supports **1-Click Load into Studio Editor** or **Save Macro Directly** (`store.saveQuickMacro(...)`).

## 3. Architecture & Module Ownership
Pure-Swift models, prompt compiler, strict step parser, deterministic suite auditor, parameter guard, and EN/zh-Hans strings live in `PlumeTriageKit`; all SwiftUI views live in `PlumeTriageUI`. Zero changes required in `PlumeApp` or `PlumeAppCore` (`QuickActionMacrosStudioSheetView` already receives `@Bindable var store: AppStore`).

### 3.1 `PlumeTriageKit`
- `QuickMacroAiModels.swift`:
  - `QuickMacroAiSourceMode`: `.ai`, `.heuristic`, `.demo`.
  - `QuickMacroAuditSeverity`: `.critical`, `.warning`, `.info`.
  - `QuickMacroAuditIssueKind`: `.destructiveAction`, `.contradictorySteps`, `.redundantStep`, `.duplicateMacro`, `.emptyLabel`, `.missingFollowUpContext`, `.namingClarity`.
  - `QuickMacroAutoFixPatch`: `label`, `patchedName`, `patchedSteps: [QuickActionStep]`, `rationale`.
  - `QuickMacroAuditIssue`: `id`, `macroId`, `macroName`, `severity`, `kind`, `title`, `explanation`, `recommendation`, `autoFixPatch: QuickMacroAutoFixPatch?`.
  - `QuickMacroAuditReport`: `safetyScore` (0...100), `summary`, `bilingualActiveSummary`, `translatedNameSuggestion`, `issues`, `sourceMode`, `generatedAt`.
  - `QuickMacroParamCheck`: `id`, `label`, `expectedValue`, `matched: Bool`.
  - `QuickMacroCompiledProposal`: `macro: QuickActionMacro`, `validation: QuickActionMacroValidationResult`, `orderedSteps: [QuickActionStep]`, `bilingualSummary`, `riskNote`, `paramChecks: [QuickMacroParamCheck]`, `sourceMode`.
  - `QuickMacroAiCacheEnvelope<Payload: Codable & Sendable>`: 12-hour TTL SQLite KV cache wrapper (`quick_macro_ai_v1:<mode>:<lang>:<fp>`).
- `QuickMacroAiEngine.swift`:
  - `buildSuiteAuditDigest(draft:allMacros:existingLabels:)` & FNV-1a 64-bit fingerprint helper.
  - `buildAuditPrompt(...)` & `buildCompilePrompt(userBrief:targetLanguage:existingLabels:uiLocale:)`: strict JSON prompts enumerating the exact valid step kinds (`mark_read`, `mark_unread`, `archive`, `move_to_inbox`, `star`, `pin`, `mute_thread`, `snooze_tomorrow_morning`, `snooze_hours`, `follow_up_days`, `apply_label`, `move_to_trash`), accent tokens, and allowed SF symbols.
  - `parseCompiledProposal(from:userBrief:existingCount:targetLanguage:localeCode:)`: fence-tolerant JSON decoder that maps AI step JSON strictly onto `QuickActionStepKind.normalized()`, runs `QuickActionMacroEngine.validate` + `executionOrder`, and runs `verifyPromptParameters(brief:macro:)`.
  - `auditDeterministically(draft:allMacros:localeCode:)`: pure-Swift conflict & safety detector catching `archive`+`moveToInbox`, `markRead`+`markUnread`, `moveToTrash`+(`star`|`pin`|`followUpDays`|`snooze*`), duplicate steps, empty `applyLabel`, and duplicate macro step signatures across the suite, generating real `QuickMacroAutoFixPatch` objects.
  - `compileHeuristically(userBrief:existingCount:targetLanguage:localeCode:)`: deterministic EN/ZH keyword compiler (parsing hours/days/labels/archive/star/pin/snooze/mute/read/trash) so AI-disabled mode remains genuinely useful.
  - `verifyPromptParameters(brief:macro:)`: checks numeric hours/days and quoted/named labels from `brief` against compiled `macro.steps`.
  - `buildBilingualPlaybookMarkdown(macros:targetLanguage:localeCode:)`: exports a clean bilingual Markdown SOP table of all saved macros and their ordered execution steps.
  - `demoAuditReport(...)` & `demoCompiledProposal(...)`: rich bilingual `--demo` fixtures.
- `QuickMacroAiL10n.swift`:
  - 100% symmetric `en` and `zh-Hans` dictionary (`macro_ai.*`).

### 3.2 `PlumeTriageUI`
- `QuickActionMacrosStudioSheetView.swift`:
  - Adds compact **AI Architect** and **AI Audit** pills in `headerBar`.
  - Mounts collapsible `QuickMacroAiAuditorDrawerView` at the top of `editorPane` when toggled open.
  - Presents `QuickMacroAiArchitectSheetView` as a modal sheet with callbacks to load a compiled proposal into `draft` or save directly.
- `QuickActionMacrosStudioSheetView+AiArchitect.swift`:
  - Coordinates Responses API calls (`store.client.aiDraftReply` anchored to `store.selectedMessageId ?? store.messages.first?.id` with `store.client.aiTranslateText` / heuristic fallback), 12h SQLite KV cache (`getTranslationCache` / `setTranslationCache`, skipped in demo), auto-fix application, and clipboard Markdown playbook export.
- `QuickMacroAiAuditorDrawerView.swift`:
  - Collapsible Atelier drawer showing safety score badge (`0-100`), target language selector (7 languages), bilingual execution summary of the current macro, localized name suggestion (`Apply Name`), grouped conflict/safety findings with 1-click `Apply Auto-Fix` buttons, and `Copy Bilingual Playbook`.
- `QuickMacroAiArchitectSheetView.swift`:
  - 760×560 modal sheet with natural-language workflow prompt editor, 4 bilingual quick-preset chips, target language picker, `Compile Workflow` CTA, deterministic ordered step-pipeline preview, `QuickActionMacroEngine.validate` status pill, Parameter Preservation Guard badges, bilingual back-explanation card, and `Load into Editor` / `Save Macro` actions.

## 4. Privacy, Caching & Demo Isolation
- `--demo` mode runs completely offline with realistic bilingual demo audit & compilation responses and never writes to real `UserDefaults` or SQLite cache.
- When AI is disabled outside `--demo`, deterministic conflict auditing, heuristic EN/ZH macro compilation, and bilingual playbook export work locally alongside an explicit **Open AI Settings** CTA.

## 5. File-Size & Quality Constraints
- Keep `QuickActionMacrosStudioSheetView.swift` strictly **≤ 740 lines** and every new file strictly **≤ 720 lines** (hard ceiling 800).
- Zero third-party Swift packages; Swift 6 strict concurrency; 100% EN/zh-Hans L10n parity.
