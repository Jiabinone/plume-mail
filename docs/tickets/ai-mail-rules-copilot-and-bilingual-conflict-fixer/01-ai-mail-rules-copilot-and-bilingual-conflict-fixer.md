# Ticket: AI Mail Rules Conflict Auto-Fixer, Bilingual Policy Explainer & Adversarial Simulator Studio

- **ID**: `ai-mail-rules-copilot-and-bilingual-conflict-fixer-01`
- **Spec**: `docs/specs/ai-mail-rules-copilot-and-bilingual-conflict-fixer.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast-Dev Zero-Compile Contract (MANDATORY)
- **DO NOT** write any unit tests or test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- **DO** ensure Swift 6 concurrency safety (`Sendable`), strict module boundary imports (`PlumeTriageKit` imports only `Foundation` & `PlumeModels`; `PlumeTriageUI` imports only `PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeTriageKit`, `SwiftUI`, `AppKit`), exact symbol matching against `MailRule` / `MailRuleAuditor` / `AppStore+Organization`, EN/ZH L10n parity, and **every owned file <= 800 lines** (verify via `wc -l`).
- **NEVER** write any real API key anywhere.

## Owned Paths (Strict — Do Not Touch Other Files)
1. `apple/Sources/PlumeTriageKit/MailRuleAiCopilotModels.swift` (NEW)
2. `apple/Sources/PlumeTriageKit/MailRuleAiCopilotEngine.swift` (NEW)
3. `apple/Sources/PlumeTriageKit/MailRuleAiCopilotL10n.swift` (NEW)
4. `apple/Sources/PlumeTriageUI/Views/RulesAuditorAndSimulatorView.swift` (MODIFY)
5. `apple/Sources/PlumeTriageUI/Views/RulesAuditorAndSimulatorView+AiCopilot.swift` (NEW)
6. `apple/Sources/PlumeTriageUI/Views/MailRuleAiCopilotDrawerView.swift` (NEW)
7. `apple/Sources/PlumeTriageUI/Views/MailRuleAiArchitectSheetView.swift` (NEW)

## Implementation Steps

### Step 1: Pure Swift Models & L10n in `PlumeTriageKit`
Inspect `apple/Sources/PlumeModels/MailRuleModels.swift` first (read-only) so every `MailRule`, `RuleCondition`, and `RuleAction` field matches the real Swift struct definitions 100%.

Create `MailRuleAiCopilotModels.swift` (`public`, `Codable`, `Sendable`, `Equatable`, `Hashable`):
- `MailRuleAutoFixKind`: `disableStopProcessing`, `reorderPriority`, `disableDuplicateRule`, `openRuleEditor`.
- `MailRuleAutoFixProposal`: `id`, `findingId: String?`, `ruleId: String`, `ruleName: String`, `kind: MailRuleAutoFixKind`, `suggestedPriority: Int?`, `title: String`, `impactExplanation: String`, `riskNote: String`.
- `MailRulePlainSummaryItem`: `id` (`ruleId`), `ruleId`, `ruleName`, `priority: Int`, `enabled: Bool`, `plainLanguageSummary: String`.
- `MailRuleAdversarialTestCase`: `id`, `title`, `languageTag`, `rationale`, `fromAddress`, `fromName`, `subject`, `snippet`, `hasAttachment: Bool`, `isVip: Bool`, `hasUnsubscribe: Bool` (with helper `toSimulationSample() -> MailRuleSimulationSample`).
- `MailRuleAiAuditAnalysis`: `targetLanguageCode`, `executiveOverview`, `ruleSummaries: [MailRulePlainSummaryItem]`, `autoFixProposals: [MailRuleAutoFixProposal]`, `adversarialTests: [MailRuleAdversarialTestCase]`, `generatedAtTs: Int64`, `isHeuristicFallback: Bool`.
- `MailRuleArchitectStarter`: `id`, `titleKey`, `promptKey`, `iconName`.

Create `MailRuleAiCopilotL10n.swift`:
- `public enum MailRuleAiCopilotL10n` with `string(_ key: String, localeCode: String) -> String` and `format(_ key: String, localeCode: String, _ args: CVarArg...) -> String`.
- Complete 1:1 EN and ZH-Hans dictionaries covering drawer headers, language switcher, auto-fix action labels, rulebook export headings, adversarial test badges, architect sheet starter prompts, conflict warnings, and toast feedback.

### Step 2: Engine in `PlumeTriageKit/MailRuleAiCopilotEngine.swift`
Implement pure static helpers (`public enum MailRuleAiCopilotEngine`):
- `cacheKey(rules: [MailRule], targetLanguage: TranslationTargetLanguage) -> String`: deterministic key `mail_rules_ai:<lang>:<fingerprint>` based on sorted rule IDs, priorities, enabled flags, `stopProcessing`, conditions, and actions.
- `buildCompactRulesDigest(rules: [MailRule], report: MailRuleAuditReport, localeCode: String) -> String`: concise structured summary of all rules and deterministic `MailRuleAuditFinding` items for the Responses API prompt.
- `buildCopilotPrompt(rules: [MailRule], report: MailRuleAuditReport, targetLanguage: TranslationTargetLanguage, localeCode: String) -> String` and `parseCopilotResponse(_ rawText: String, rules: [MailRule], report: MailRuleAuditReport, targetLanguage: TranslationTargetLanguage) -> MailRuleAiAuditAnalysis?`: tolerant JSON parser stripping markdown fences, validating referenced `ruleId`s against actual `rules`, and merging any deterministic auto-fix proposals if omitted.
- `deterministicAutoFixProposals(rules: [MailRule], report: MailRuleAuditReport, localeCode: String) -> [MailRuleAutoFixProposal]`: maps every `shadowedByStopProcessing`, `duplicateRule`, `conflictingActions`, and `emptyOrNoopRule` finding into a concrete, safe, executable proposal.
- `applyAutoFix(_ proposal: MailRuleAutoFixProposal, to rules: [MailRule]) -> MailRule?`: pure transformation returning the updated `MailRule` (clearing `stopProcessing`, adjusting `priority` below the conflicting rule, or setting `enabled = false` for duplicates) ready to pass to `await store.saveMailRule(updated)`.
- `heuristicAnalysis(rules: [MailRule], report: MailRuleAuditReport, targetLanguage: TranslationTargetLanguage, localeCode: String) -> MailRuleAiAuditAnalysis`: provides clean local plain-language summaries, deterministic auto-fix proposals, and curated multilingual adversarial test cases when AI is disabled or as parse fallback.
- `demoAnalysis(rules: [MailRule], report: MailRuleAuditReport, targetLanguage: TranslationTargetLanguage, localeCode: String) -> MailRuleAiAuditAnalysis`: rich bilingual `--demo` analysis with authentic multilingual edge-case test emails (JP invoice, EN VIP urgent, ZH newsletter) and clear conflict explanations.
- `demoArchitectRule(prompt: String, existingRules: [MailRule], localeCode: String) -> (rule: MailRule, explanation: String)`: deterministic offline `--demo` natural-language rule synthesizer for the Architect Sheet.
- `exportBilingualRulebookMarkdown(analysis: MailRuleAiAuditAnalysis, rules: [MailRule], localeCode: String) -> String`: exports a clean Markdown policy document for copying/sharing.

### Step 3: Wire `RulesAuditorAndSimulatorView.swift` + `+AiCopilot.swift`
**CRITICAL LINE-COUNT RULE**: `RulesAuditorAndSimulatorView.swift` is 556 lines; keep edits small (~40–55 lines net, strictly **<= 625 lines**).
1. Change only the few needed state/helpers in `RulesAuditorAndSimulatorView.swift` from `private` to `internal` (`locale`, `sample`, `hasEditedSample`, `palette`, `reduceMotion`, `t(_:)`, `tf(_:_:)`).
2. Add lightweight `@State` properties in `RulesAuditorAndSimulatorView.swift`:
   - `showAiCopilotDrawer: Bool = false`
   - `aiTargetLanguage: TranslationTargetLanguage` (initialized from `store.effectiveLocaleCode`)
   - `aiAnalysis: MailRuleAiAuditAnalysis? = nil`
   - `isRunningAiCopilot: Bool = false`
   - `aiCopilotError: String? = nil`
   - `aiCopilotTask: Task<Void, Never>? = nil`
   - `appliedFixFeedback: String? = nil`
   - `lastUndoRuleSnapshot: MailRule? = nil`
   - `showAiArchitectSheet: Bool = false`
3. In `auditHealthCard` headerAccessory, add a compact **AI Copilot** pill button (toggling `showAiCopilotDrawer` and triggering `runAiRuleCopilot(forceRefresh: false)` on first open) and a compact **AI Architect** button opening `showAiArchitectSheet`.
4. Render `MailRuleAiCopilotDrawerView` cleanly between `auditHealthCard` and `simulatorCard` when `showAiCopilotDrawer` is true, cancel `aiCopilotTask` in `.onDisappear`, and attach `.sheet(isPresented: $showAiArchitectSheet)` presenting `MailRuleAiArchitectSheetView`.
5. Implement all AI & mutation logic in `RulesAuditorAndSimulatorView+AiCopilot.swift`:
   - `runAiRuleCopilot(forceRefresh: Bool)`: checks `translation.cache_get`, handles `--demo` and AI-disabled fallback cleanly, calls `store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: aiTargetLanguage.rawValue)` (falling back to `store.client.aiTranslateText` when `store.messages.first?.id` is nil), parses JSON, and caches via `translation.cache_set`.
   - `executeAutoFix(_ proposal: MailRuleAutoFixProposal)`: for `.openRuleEditor`, calls `store.openEditRuleEditor(rule)`; otherwise snapshots the original `MailRule` in `lastUndoRuleSnapshot`, builds the repaired rule via `MailRuleAiCopilotEngine.applyAutoFix`, saves via `await store.saveMailRule(updated)`, shows feedback with one-click **Undo**, and refreshes the analysis.
   - `undoLastAutoFix()`: restores `lastUndoRuleSnapshot` via `await store.saveMailRule(snapshot)`.
   - `loadAdversarialTestIntoSimulator(_ testCase: MailRuleAdversarialTestCase)`: sets `hasEditedSample = true`, `sample = testCase.toSimulationSample()`, expands `isSimulatorExpanded = true`, and displays a brief confirmation banner.
   - `copyBilingualRulebookMarkdown()`.

### Step 4: Drawer & Architect Sheet Views in `PlumeTriageUI`
- `MailRuleAiCopilotDrawerView.swift`:
  - Clean `SettingsSectionCard` matching `RulesAuditorAndSimulatorView` craft:
    - Header: AI Copilot badge, 7-language `TranslationTargetLanguage` picker, Refresh button, Copy Bilingual Rulebook button, Open AI Rule Architect CTA, and collapse button.
    - Executive Overview + AI-disabled inline CTA (`store.selectedSettingsTab = .ai`) when `isHeuristicFallback && !isDemoActive`.
    - Undo banner when `appliedFixFeedback != nil`.
    - **Conflict Auto-Fix Proposals** section: each card shows rule name, plain-language failure impact, risk note, and a one-click **Apply Fix** (or **Edit Rule**) button.
    - **Plain-Language Bilingual Rulebook** list: priority badge, rule name, localized one-line plain explanation.
    - **Adversarial Multilingual Test Emails** strip: language tag badge (`JA` / `EN` / `ZH` / etc.), test rationale, subject preview, and one-click **Load into Simulator** button.
- `MailRuleAiArchitectSheetView.swift`:
  - Dedicated 780×560 Atelier sheet:
    - Top prompt studio: Multilingual natural-language input field + 4 one-click starter prompt chips + Output Explanation Language picker + **Generate & Audit Rule** primary button.
    - Live AI path: calls `store.client.aiParseMailRule(prompt:accountId:targetLanguage:)` (and optionally enriches explanation; in `--demo` mode uses `MailRuleAiCopilotEngine.demoArchitectRule`).
    - Preview & Pre-Save Verification panel:
      - Editable rule name, priority stepper, and `stopProcessing` toggle.
      - Visual condition & action pill summary + bilingual plain-language explanation.
      - **Live Pre-Save Conflict Check**: runs `MailRuleAuditor.audit(rules: store.mailRules + [candidate])` and highlights either "Zero new conflicts" (green) or exact new conflict warnings (amber/red) before saving!
      - **Live Dry-Run Check**: runs `MailRuleAuditor.simulate(rules: store.mailRules + [candidate], sample: currentSample, localeCode: locale)` to show immediate match status.
    - Footer: **Open in Full Editor** (`store.openNewRuleEditor(template: candidate)`) and **Save Rule** (`await store.saveMailRule(candidate)`).

## Verification Checklist (No Build / No Tests)
- Run `wc -l` on all 7 owned files and confirm every file is **<= 800 lines** (`RulesAuditorAndSimulatorView.swift` <= 625 lines).
- Confirm 100% EN / ZH-Hans key parity in `MailRuleAiCopilotL10n.swift`.
- Confirm exact field/method names against `MailRuleModels.swift`, `MailRuleAuditor.swift`, and `AppStore+Organization.swift`.
- Confirm zero real API keys, zero stub buttons, and full `--demo` coverage via `--open-settings rules`.
