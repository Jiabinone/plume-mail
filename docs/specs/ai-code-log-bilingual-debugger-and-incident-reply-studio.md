# AI Code & Log Bilingual Debugger & Incident Reply Studio

## 1. Problem & Opportunity
Engineers, DevOps/SREs, and technical product managers frequently receive incident emails containing stack traces, CI/CD logs, SQL queries, JSON API error payloads, or unified git diffs—often written in English or mixed languages from international vendors or distributed teams. Currently `CodeInspectorSheetView` only formats, searches, and copies raw code lines without explaining *why* it failed, highlighting secret leaks, translating technical diagnostics into the reader's working language, or helping draft an accurate cross-language triage reply.

## 2. Goals
1. **AI Bilingual Root-Cause Forensic Drawer (`CodeInspectorAiDebuggerDrawerView`)** inside `CodeInspectorSheetView`:
   - Supports all 7 `TranslationTargetLanguage` options (`zh-Hans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), 3 explanation depth audiences (`engineerRootCause`, `leadTriage`, `bilingualClientUpdate`), and optional `TranslationGlossaryStore` glossary injection.
   - Calls live Responses API via `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` (falling back to `store.client.aiTranslateText` when no mailbox message anchor exists), with SQLite KV persistence (`code_ai_debug:<fnv1a64>` via `getTranslationCache` / `setTranslationCache`, 7-day TTL, skipping demo samples).
   - Produces structured bilingual diagnostics:
     - Severity (`critical`, `high`, `medium`, `info`) + Failure Category (`runtimeException`, `buildCi`, `sqlSchema`, `apiPayload`, `gitDiff`, `configSecret`).
     - Concise bilingual root-cause summary + optional secondary language comparison toggle.
     - Pinpointed offending lines (`lineNumber` 1-based, `snippet`, `whyItFails`) that jump/scroll `CodeInspectorSheetView` directly to the referenced line on click.
     - Ranked remediation actions (`title`, `commandOrPatch`, `riskNote`) with one-click copy for shell commands/patches.
     - Local + AI secret/PII exposure alert if the snippet contains unredacted API keys, Bearer tokens, private keys, or credentials.
     - Bilingual technical glossary pills explaining domain-specific error terms.
2. **AI Bilingual Incident Reply & Escalation Studio (`CodeInspectorAiReplySheetView`)**:
   - Generates cross-language incident replies across 4 operational intents:
     - `acknowledgeEta` (Acknowledge & ETA)
     - `requestReproLogs` (Request Repro / Missing Logs)
     - `rootCauseFixHandoff` (Root-Cause & Fix Handoff)
     - `escalateVendorInfra` (Escalate to Vendor / Infra)
   - **Technical Fact Preservation Guard (`verifyTechnicalFactPreservation`)**: deterministically extracts critical tokens from the active code/log block (HTTP 4xx/5xx codes, error codes like `E0308`/`ORA-01017`/`ERR_*`/`EXIT \d+`, `file:line` references, commit SHAs) and verifies every referenced identifier appears verbatim in the generated reply; highlights missing tokens with one-click insert/copy.
   - **Mother-Tongue Back-Translation Verification**: produces a back-translation of the foreign-language draft into the user's UI language so the engineer can verify nuance before sending.
   - **One-Click Compose Handoff & Markdown Export**: pre-fills `store.prepareReply` / `store.composeState` (with optional bilingual appendix) and opens the Compose window, or copies a clean Markdown incident report.
3. **Offline `--demo` Showcase & Full EN/ZH-Hans Parity**:
   - Deterministic rich offline fixtures for `--demo` mode covering stack traces, JSON errors, and git diffs in both `zh-Hans` and `en`.
   - Zero third-party Swift packages; every `.swift` file ≤ 800 lines.

## 3. Architecture & Data Flow
- **`PlumeReaderKit` (pure logic, zero SwiftUI)**:
  - `CodeInspectorAiModels.swift`: `CodeAiAudience`, `CodeAiSeverity`, `CodeAiCategory`, `CodeAiReplyIntent`, `CodeAiLineFinding`, `CodeAiFixStep`, `CodeAiGlossaryPill`, `CodeAiDiagnosisReport`, `CodeAiTechnicalFactCheck`, `CodeAiReplyDraft`, `CodeAiCacheEnvelope`.
  - `CodeInspectorAiL10n.swift`: 1:1 symmetric `en` / `zh-Hans` localization dictionary + formatters.
  - `CodeInspectorAiEngine.swift`:
    - Compact prompt digest builder (caps snippet around error lines + first/last context lines to stay fast & bounded).
    - Deterministic FNV-1a 64-bit cache key builder (`code_ai_debug:<hash>`).
    - Glossary prompt injection via `TranslationGlossaryStore`.
    - Resilient JSON extractor/parser (strips Markdown fences, recovers partial JSON, falls back to deterministic heuristic diagnosis on malformed LLM output).
    - Local secret/credential detector for code/log blocks.
    - Technical identifier extractor & `verifyTechnicalFactPreservation(block:draft:)`.
    - Rich `--demo` bilingual fixtures for both diagnosis and incident reply drafts.
- **`PlumeReaderUI` (native macOS Atelier UI)**:
  - `CodeInspectorSheetView.swift`: minimal surgical additions (optional `store: AppStore? = nil`, `messageDetail: MessageDetail? = nil`, AI drawer state + `highlightedLineIndex: Int?`, sparkles trigger button in `headerBar`, drawer slot, and `.sheet` for reply studio). Must remain ≤ 760 lines (currently 706 lines).
  - `CodeInspectorSheetView+AiDebugger.swift`: AI orchestration (SQLite KV lookup/store, Responses API `aiDraftReply` / `aiTranslateText` calls, jump-to-line helper, Compose handoff, Markdown incident report copy).
  - `CodeInspectorAiDebuggerDrawerView.swift`: collapsible side/bottom Atelier diagnostic panel displaying severity, summary, bilingual toggle, clickable line findings, copyable fix steps, secret exposure warning, and glossary pills.
  - `CodeInspectorAiReplySheetView.swift`: 680×560 sheet with intent picker, target language picker, tone selector, editable localized draft, mother-tongue back-translation panel, technical fact guard badges, and Compose/Copy actions.
- **`PlumeApp` wiring**:
  - `MessageDetailView+CodeInspector.swift`: pass `store: store, messageDetail: detail` into `CodeInspectorSheetView(...)`.

## 4. Non-Goals & Constraints
- No new Rust daemon RPC endpoints or Swift package dependencies.
- Do not modify `CodeInspectorEngine.swift`, `CodeInspectorModels.swift`, or `MessageDetailView.swift`.
- Keep every `.swift` file ≤ 800 lines.
