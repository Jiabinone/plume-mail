# Ticket: Smart Mail Rules Conflict Auditor & Live Dry-Run Simulator

- **ID**: `rules-conflict-auditor-and-simulator-01`
- **Spec**: `docs/specs/rules-conflict-auditor-and-simulator.md`
- **Touches UI**: Yes (`--open-settings rules`)

## Scope
Build a pure-Swift rules auditor and interactive dry-run simulator inside **Settings → Rules**:
1. Add `apple/Sources/PlumeModels/MailRuleAuditor.swift` implementing:
   - Static `audit(rules:)` detecting duplicate enabled rules, `stopProcessing` shadowing, contradictory actions across overlapping rules, and empty/no-op enabled rules.
   - Live `simulate(rules:sample:)` evaluating enabled rules in order with `all`/`any` condition matching, `stopProcessing` short-circuiting, step-by-step trace, and aggregated final outcome.
   - Built-in EN/ZH `demoPresets(localeCode:)` for instant one-click simulation in `--demo` and live mode.
2. Add `apple/Sources/PlumeModels/MailRuleAuditorL10n.swift` with full EN/ZH localization parity.
3. Add `apple/Sources/PlumeApp/Views/RulesAuditorAndSimulatorView.swift` displaying the Audit Health Strip (with expandable findings + one-click Edit Rule) and the Dry-Run Simulator (with Sender/Subject/Attachment inputs, "Use Selected Email" button, demo preset chips, ordered rule trace, and predicted outcome pills).
4. Embed `RulesAuditorAndSimulatorView(store: store)` in `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift` (keep total lines well under 800).
5. Add unit tests in `apple/Tests/PlumeModelsTests/MailRuleAuditorTests.swift`.

## Acceptance Criteria
- [ ] `MailRuleAuditor.audit(rules:)` accurately detects duplicate rules, `stopProcessing` shadowing, conflicting actions, and empty/no-op enabled rules while ignoring disabled rules.
- [ ] `MailRuleAuditor.simulate(rules:sample:)` respects rule order, `all`/`any` match modes, and `stopProcessing` short-circuiting, returning accurate per-rule steps and final predicted state.
- [ ] `--demo --open-settings rules` renders the Audit Health Strip and interactive Simulator cleanly in Light/Dark × EN/ZH with zero layout overflow.
- [ ] Clicking "Edit Rule" on an audit finding opens the existing rule editor for that rule; clicking "Use Selected Email" or a preset immediately populates and runs the simulation.
- [ ] All EN/ZH localization keys have 100% parity; `swift test --package-path apple --filter MailRuleAuditorTests --disable-xctest` passes; `bash scripts/check-file-lines.sh` passes.
