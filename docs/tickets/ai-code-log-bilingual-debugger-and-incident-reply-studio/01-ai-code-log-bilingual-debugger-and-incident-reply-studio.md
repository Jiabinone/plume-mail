# Ticket: AI Code & Log Bilingual Debugger & Incident Reply Studio

- **ID**: `ai-code-log-bilingual-debugger-and-incident-reply-studio-01`
- **Spec**: `docs/specs/ai-code-log-bilingual-debugger-and-incident-reply-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Fast Zero-Compile Delivery Rules (Mandatory)
- **DO NOT** write unit tests or test files in this turn.
- **DO NOT** run `swift test`, `cargo test`, `swift build`, `cargo check`, or `scripts/check-file-lines.sh`.
- Focus on clean, type-checked-by-inspection Swift 6 production code with zero third-party dependencies, every `.swift` file strictly **≤ 800 lines**, 100% EN/ZH-Hans `CodeInspectorAiL10n` key parity, and rich `--demo` offline behavior.
- Never hardcode any API key or secret anywhere.

## Owned Paths (Strict — Do Not Touch Anything Outside)
1. `apple/Sources/PlumeReaderKit/CodeInspectorAiModels.swift` (new)
2. `apple/Sources/PlumeReaderKit/CodeInspectorAiL10n.swift` (new)
3. `apple/Sources/PlumeReaderKit/CodeInspectorAiEngine.swift` (new)
4. `apple/Sources/PlumeReaderUI/Views/CodeInspectorSheetView.swift` (edit — keep ≤ 760 lines!)
5. `apple/Sources/PlumeReaderUI/Views/CodeInspectorSheetView+AiDebugger.swift` (new)
6. `apple/Sources/PlumeReaderUI/Views/CodeInspectorAiDebuggerDrawerView.swift` (new)
7. `apple/Sources/PlumeReaderUI/Views/CodeInspectorAiReplySheetView.swift` (new)
8. `apple/Sources/PlumeApp/Views/MessageDetailView+CodeInspector.swift` (edit — pass `store` & `messageDetail`)

## Implementation Plan

### 1. `PlumeReaderKit` Domain Layer
- **`CodeInspectorAiModels.swift`**:
  - Define `Sendable`, `Codable`, `Equatable`, `Hashable` types:
    - `CodeAiAudience`: `engineerRootCause`, `leadTriage`, `bilingualClientUpdate`
    - `CodeAiSeverity`: `critical`, `high`, `medium`, `info`
    - `CodeAiCategory`: `runtimeException`, `buildCi`, `sqlSchema`, `apiPayload`, `gitDiff`, `configSecret`
    - `CodeAiReplyIntent`: `acknowledgeEta`, `requestReproLogs`, `rootCauseFixHandoff`, `escalateVendorInfra`
    - `CodeAiLineFinding`: `id`, `lineNumber` (1-based), `snippet`, `whyItFails`
    - `CodeAiFixStep`: `id`, `title`, `detail`, `commandOrPatch: String?`, `riskNote: String?`
    - `CodeAiGlossaryPill`: `id`, `term`, `localizedMeaning`
    - `CodeAiDiagnosisReport`: `severity`, `category`, `headline`, `rootCauseSummary`, `bilingualCounterpartSummary: String?`, `lineFindings: [CodeAiLineFinding]`, `fixSteps: [CodeAiFixStep]`, `secretWarnings: [String]`, `glossaryPills: [CodeAiGlossaryPill]`, `targetLanguage`, `audience`, `isFromCache`, `isDemoFallback`, `generatedAtTs`
    - `CodeAiTechnicalFactCheck`: `expectedTokens: [String]`, `matchedTokens: [String]`, `missingTokens: [String]`, `var isAllPreserved: Bool`
    - `CodeAiReplyDraft`: `intent`, `targetLanguage`, `subject`, `body`, `backTranslation`, `bilingualAppendix`, `factCheck: CodeAiTechnicalFactCheck`, `isDemoFallback`
    - `CodeAiCacheEnvelope`: versioned wrapper (`version: Int`, `cachedAtTs: Int64`, `report: CodeAiDiagnosisReport`) with 7-day TTL helper.
- **`CodeInspectorAiL10n.swift`**:
  - Provide `public enum CodeInspectorAiL10n: Sendable` with complete, 1:1 matched `en` and `zh-Hans` dictionaries (prefix `code_ai.*`), `string(_:localeCode:)` and `format(_:localeCode:_:)`.
- **`CodeInspectorAiEngine.swift`**:
  - `buildCompactBlockDigest(_:maxLines:maxChars:)`: preserves lines around `block.errorLineIndices` plus leading/trailing context with 1-based line numbers (`L12: ...`).
  - `detectPotentialSecrets(in:)`: regex checks for Bearer tokens, AWS `AKIA...`, `sk-...` keys, private key headers, `password=`/`secret=` assignments (never echoing full secret values — masks middle characters).
  - `cacheKey(block:subject:targetLanguage:audience:glossaryFingerprint:)`: deterministic 64-bit FNV-1a hash prefixed `code_ai_debug:`.
  - `buildDiagnosisPrompt(block:subject:targetLanguage:audience:glossaryTerms:uiLocaleCode:)`: concise strict-JSON prompt for Responses API including bilingual counterpart summary and glossary constraints.
  - `parseDiagnosisResponse(_:block:targetLanguage:audience:uiLocaleCode:)`: tolerant JSON extraction (strips ```json fences, handles missing optional fields) with deterministic heuristic fallback (`heuristicDiagnosis(for:...)`) so UI never crashes or blanks out.
  - `buildReplyPrompt(block:diagnosis:subject:intent:targetLanguage:uiLocaleCode:glossaryTerms:)`: strict-JSON prompt returning `subject`, `body`, `backTranslation`.
  - `parseReplyResponse(_:block:diagnosis:subject:intent:targetLanguage:uiLocaleCode:)`: tolerant parser + `verifyTechnicalFactPreservation(block:draftText:)`.
  - `extractTechnicalIdentifiers(from:)`: extracts HTTP 4xx/5xx statuses, error codes (`E\d{4}`, `ORA-\d+`, `ERR_[A-Z0-9_]+`, `EXIT \d+`), `filename.ext:line`, and 7-40 char git commit hashes.
  - `buildIncidentMarkdown(block:subject:report:localeCode:)`: clean Markdown incident brief.
  - `demoDiagnosis(for:targetLanguage:audience:localeCode:)` and `demoReplyDraft(for:diagnosis:subject:intent:targetLanguage:localeCode:)`: rich bilingual offline fixtures for `--demo`.

### 2. `PlumeReaderUI` Views & Orchestration
- **`CodeInspectorSheetView.swift`** (currently 706 lines — keep edits ultra-compact, ≤ 40 lines added!):
  - Add optional `package let store: AppStore?` and `package let messageDetail: MessageDetail?` with `= nil` defaults in `init` so existing callers remain 100% source-compatible.
  - Add `@State var` properties (internal access for sibling extension): `showAiDebuggerDrawer`, `showAiReplySheet`, `aiTargetLanguage`, `aiAudience`, `aiReport`, `aiIsRunning`, `aiErrorMessage`, `aiDiagnosisTask`, `highlightedLineNumber` (1-based).
  - Add `aiDebuggerHeaderButton` in `headerBar`, render `aiDebuggerDrawerSlot` inside the sheet layout when `showAiDebuggerDrawer` is true, highlight `highlightedLineNumber` subtly in `codeViewerArea`, cancel `aiDiagnosisTask` in `onDisappear`, and attach `.sheet(isPresented: $showAiReplySheet) { aiReplySheetContent }`.
- **`CodeInspectorSheetView+AiDebugger.swift`**:
  - Implement `aiDebuggerHeaderButton`, `aiDebuggerDrawerSlot`, `aiReplySheetContent`, `toggleAiDebuggerDrawer()`, `runAiDiagnosis(forceRefresh:)`, `jumpToLine(_ lineNumber: Int)`, `copyIncidentMarkdown()`, and `handoffReplyToCompose(_ draft: CodeAiReplyDraft, includeBilingualAppendix: Bool)`.
  - Live AI path: check SQLite cache via `store.client.getTranslationCache(key:)` unless `forceRefresh` or demo; resolve anchor message ID (`messageDetail?.summary.id ?? store.selectedDetail?.summary.id ?? store.messages.first?.id`); call `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` (falling back to `store.client.aiTranslateText` if mailbox empty); persist non-demo result via `store.client.setTranslationCache(key:contentJson:)`.
  - `--demo` path: return `CodeInspectorAiEngine.demoDiagnosis(...)` with zero network required; non-demo AI-disabled path: show heuristic diagnosis + inline "Open AI Settings" CTA.
- **`CodeInspectorAiDebuggerDrawerView.swift`**:
  - Clean Plume Atelier card/drawer (`296pt` trailing pane or collapsible panel) with:
    - Target language picker (7 languages) + Audience segmented/menu picker + Refresh & Draft Reply buttons.
    - Severity & category badges + cache/demo indicator pill.
    - Root-cause summary + expandable bilingual counterpart box.
    - Secret exposure warning banner (when `secretWarnings` non-empty).
    - Clickable line-finding chips (`L42` pill + snippet + explanation) that call `onJumpToLine(finding.lineNumber)`.
    - Ranked fix steps with monospace command box + one-click Copy button.
    - Bilingual technical glossary chips.
- **`CodeInspectorAiReplySheetView.swift`**:
  - 680×560 Atelier sheet with:
    - 4 intent pills (`Acknowledge & ETA`, `Request Repro`, `Root-Cause & Fix`, `Escalate Vendor`) + 7-language target picker + Regenerate button.
    - Editable Subject & Localized Body (`TextEditor`) alongside collapsible/side-by-side **Back-Translation Verification** pane.
    - **Technical Fact Guard** strip showing preserved vs. missing error codes/file:line tokens, with one-click insert for any missing token.
    - Toggle: "Append bilingual reference" + actions: Copy Draft, Open in Compose (`store.prepareReply` / `store.composeState` + `openWindow(id: "compose")`).

### 3. `PlumeApp` Wiring
- **`MessageDetailView+CodeInspector.swift`**:
  - Pass `store: store, messageDetail: detail` into `CodeInspectorSheetView(...)`.

## Verification Checklist (Static / Zero-Compile Mode)
- Verify all 8 files are strictly under 800 lines (and `CodeInspectorSheetView.swift` ≤ 760 lines).
- Verify all imports (`PlumeModels`, `PlumeClient`, `PlumeAppCore`, `PlumeReaderKit`, `PlumeReaderUI`) and Swift 6 `Sendable` / `package` access modifiers match target boundaries.
- Verify 1:1 `en` and `zh-Hans` key parity in `CodeInspectorAiL10n.swift`.
- Verify `--demo` works completely offline with zero empty/stub buttons.
