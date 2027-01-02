# Ticket: ai-sieve-bilingual-architect-and-auditor-studio-01

## Objective
Implement the **AI RFC 5228 Sieve Bilingual Architect, Logic Auditor & Cross-Server Migration Studio** in `PlumeTriageKit` and `PlumeTriageUI`, empowering users to audit exported/imported Sieve scripts in plain bilingual language, detect Fastmail/Dovecot/Proton/Cyrus compatibility pitfalls, compile natural-language routing instructions into valid RFC 5228 Sieve scripts with live `SieveRulesParser` preview, and send bilingual migration handoff notes.

## Strictly Owned Paths (Do Not Modify Other Files)
- `apple/Sources/PlumeTriageKit/SieveAiArchitectModels.swift` (new)
- `apple/Sources/PlumeTriageKit/SieveAiArchitectEngine.swift` (new)
- `apple/Sources/PlumeTriageKit/SieveAiArchitectL10n.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SieveStudioSheetView.swift` (edit — keep ≤ 640 lines)
- `apple/Sources/PlumeTriageUI/Views/SieveStudioSheetView+AiArchitect.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SieveAiAuditorDrawerView.swift` (new)
- `apple/Sources/PlumeTriageUI/Views/SieveAiArchitectSheetView.swift` (new)

## Zero-Compile Fast-Dev Rules (Mandatory)
- **Do NOT write unit tests** and **do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`**. Compilation, tests, line-count gate, and Peekaboo UI QA are deferred to the consolidated 3-round verification batch.
- Before committing, self-audit thoroughly:
  1. Confirm every owned `.swift` file is **≤ 780 lines** (`wc -l`).
  2. Confirm access levels across `SieveStudioSheetView.swift` and `SieveStudioSheetView+AiArchitect.swift` (promote `StudioTab`, `activeTab`, `importScriptText`, `locale`, `compileResult`, `sheetStatusMessage`, `sheetErrorMessage` from `private` to internal where referenced in the extension!).
  3. Confirm 100% EN / ZH-Hans key parity in `SieveAiArchitectL10n.swift`.
  4. Confirm zero hardcoded secrets/API keys and zero third-party imports.

## Implementation Plan

### 1. `PlumeTriageKit` Pure-Swift Models, Engine & L10n
- **`SieveAiArchitectModels.swift`** (`public`, `Sendable`, `Codable`, `Equatable`):
  - `SieveTargetServer` (`genericRfc5228`, `fastmail`, `dovecot`, `protonMail`, `cyrus`) with display labels and supported RFC 5228 capability sets.
  - `SieveAiRiskSeverity` (`critical`, `warning`, `tip`) & `SieveAiHealthGrade` (`a`, `b`, `c`, `d`, `f`).
  - `SieveAiAuditFinding` (`id`, `severity`, `category`, `title`, `detail`, `remediationHint`).
  - `SieveAiRuleExplanation` (`id`, `blockTitle`, `conditionSummary`, `actionSummary`, `secondarySummary: String?`).
  - `SieveAiAuditReport` (`grade`, `server`, `summary`, `secondarySummary: String?`, `findings: [SieveAiAuditFinding]`, `explanations: [SieveAiRuleExplanation]`, `rewrittenScript: String?`, `outputLanguage`, `isHeuristicFallback`, `generatedAtTs`).
  - `SieveAiPresetKind` (`overseasInvoices`, `vipBilingualEscalation`, `newsletterAutoFiling`, `securityAlerts`).
  - `SieveAiGeneratedProposal` (`prompt`, `server`, `script`, `bilingualSummary`, `secondarySummary: String?`, `annotations: [String]`, `capabilities: [String]`, `isHeuristicFallback`, `generatedAtTs`).
  - `SieveAiFactGuardItem` (`token`, `kind`, `isPreserved`) & `SieveAiFactGuardReport` (`items`, `allPreserved`, `preservedCount`, `totalCount`).
  - `SieveAiHandoffDraft` (`targetLanguage: TranslationTargetLanguage`, `subject`, `body`, `backTranslationSubject: String?`, `backTranslationBody: String?`, `isHeuristicFallback`, `generatedAtTs`).
- **`SieveAiArchitectEngine.swift`** (`public enum SieveAiArchitectEngine: Sendable`):
  - FNV-1a 64-bit stable fingerprint + cache key builders (`sieve_ai_audit:<hash>:<server>:<lang>`, `sieve_ai_compile:<hash>:<server>:<lang>`, `sieve_ai_handoff:<hash>:<lang>`) with 24h TTL envelope.
  - `supportedCapabilities(for server: SieveTargetServer) -> Set<String>` (e.g. Fastmail supports `fileinto`, `imap4flags`, `copy`, `relational`, `reject`, `vacation`; Proton Mail has stricter extension constraints; Dovecot/Pigeonhole supports full suite).
  - Responses API prompt builders (`buildAuditInstruction`, `buildCompileInstruction`, `buildHandoffInstruction`, `buildBackTranslationPrompt`) outputting strict JSON + injection-safe RFC 5228 scripts.
  - Tolerant JSON/code-fence extractor (`extractJsonObject(from:)`).
  - `verifyIdentifierPreservation(prompt:script:)`: extracts email addresses, `@domain` patterns, quoted folder paths, and `X-*` header names from the user prompt and verifies each appears intact in the generated Sieve script.
  - Deterministic static `heuristicAudit(script:server:localeCode:)` (parses `require [...]` declarations, checks undeclared `fileinto`/`addflag`/`copy` usage, detects early `stop;` shadowing, flags `redirect` loop risk, flags server-unsupported capabilities, and produces a normalized `rewrittenScript` with canonical `require [...]` header).
  - Deterministic `heuristicCompile(prompt:server:localeCode:)` and `heuristicHandoffDraft(...)` plus rich `--demo` fixtures for all 4 presets and EN/ZH-Hans + 7 target languages.
- **`SieveAiArchitectL10n.swift`** (`public enum SieveAiArchitectL10n: Sendable`):
  - Full `en` and `zh-Hans` dictionaries with 100% key parity (`string(_:localeCode:)` and `format(_:localeCode:_:)`) covering drawer, architect studio, server names, preset prompts, pitfall categories, Fact Guard, back-translation, and Settings → AI CTA.

### 2. `PlumeTriageUI` Integration & Studio Views
- **`SieveStudioSheetView.swift`** (keep ≤ 640 lines):
  - Add `@Environment(\.openWindow) var openWindow`.
  - Promote `StudioTab`, `activeTab`, `importScriptText`, `locale`, `compileResult`, `importPreview`, `sheetStatusMessage`, `sheetErrorMessage` to internal access for `+AiArchitect.swift`.
  - Add internal `@State` fields for AI auditor drawer (`showAiAuditorDrawer`, `selectedAiServer`, `isRunningAiAudit`, `aiAuditReport`, `aiAuditError`, `showBilingualAuditSecondary`) and architect sheet (`showAiArchitectSheet`).
  - In `headerBar`, add compact **AI Audit** toggle button and **AI Architect** button (`sparkles` / `wand.and.stars`, `palette.accentAi` / `palette.accentAiSoft`).
  - Below `headerBar` divider, conditionally render `sieveAiAuditorDrawerSection` when `showAiAuditorDrawer` is true.
  - Attach `.sheet(isPresented: $showAiArchitectSheet)` presenting `SieveAiArchitectSheetView`.
- **`SieveStudioSheetView+AiArchitect.swift`**:
  - Computes `activeSieveScriptForAudit` (returns `compileResult.script` on `.export` tab, `importScriptText` on `.import` tab).
  - Implements `runAiSieveAudit(forceRefresh:)` with SQLite KV cache lookup/write (`store.client.getTranslationCache` / `setTranslationCache`), live Responses API call (`store.client.aiDraftReply` using `store.messages.first?.id` with `store.client.aiTranslateText` fallback), `--demo` offline fixtures, and AI-disabled heuristic fallback.
  - Implements `loadAiScriptIntoImportTab(_ script: String)`: switches `activeTab = .import`, sets `importScriptText = script` (which automatically triggers `reparseImportScript`), sets confirmation `sheetStatusMessage`, and closes the architect sheet if open.
  - Implements `openHandoffInCompose(subject:body:targetLanguage:)`:
    ```swift
    store.prepareNewCompose()
    store.composeState.subject = subject
    store.composeState.body = body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
    store.composeState.suggestedTranslateLanguage = targetLanguage
    showAiArchitectSheet = false
    dismiss()
    openWindow(id: "compose")
    ```
- **`SieveAiAuditorDrawerView.swift`**:
  - Compact Atelier drawer showing active script source badge (`Export Script` vs `Import Script`), Target Server picker, Health Grade badge, Bilingual Summary with EN/ZH toggle, Pitfall & Compatibility cards, Rule-by-Rule bilingual cards, Refresh button, and one-click **Load Cleaned Script into Import Tab** button when `rewrittenScript != nil`.
- **`SieveAiArchitectSheetView.swift`** (`820×600`):
  - Left pane (~290pt): Natural-language rule description `TextEditor`, 4 quick preset chips (`Overseas Invoices`, `VIP Bilingual`, `Newsletter Filing`, `Security Alerts`), Target Server picker, **Compile to Sieve** button, and live `SieveRulesParser.parse(proposal.script, existingRules: store.mailRules, localeCode: locale)` compatibility pill strip (`exact` / `partial` / `skipped` counts!).
  - Right pane: segmented switch between **RFC 5228 Script & Annotations** (monospaced editable/selectable script + line-by-line bilingual explanation + **Identifier Fact Guard** strip + **Load into Import Tab** + **Copy Script**) and **Bilingual Admin Handoff** (7-language `TranslationTargetLanguage` picker, editable Subject/Body, live **Back-Translation Verification** panel, **Copy**, and **Open in Compose**).

## Acceptance Checklist (Self-Audit Only — No Build/Test Execution)
- [ ] All 7 files created/updated within `owned_paths`; zero overlap with in-flight `LabelManagerStudioSheetView*`.
- [ ] Every file ≤ 780 lines (`wc -l`).
- [ ] 100% EN / ZH-Hans key parity in `SieveAiArchitectL10n.swift`.
- [ ] Swift 6 `Sendable` and access-level consistency verified across `PlumeTriageKit` and `PlumeTriageUI`.
- [ ] Works seamlessly in `--demo`, AI-disabled heuristic mode, and live Responses API (`/responses`) mode with SQLite KV cache.
