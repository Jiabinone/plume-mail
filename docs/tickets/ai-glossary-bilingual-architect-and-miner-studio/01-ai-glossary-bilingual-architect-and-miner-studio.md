# Ticket: ai-glossary-bilingual-architect-and-miner-studio-01

## Goal
Implement the **AI Translation Glossary Architect, Mailbox Term Miner & Live Fidelity Sandbox Studio** per `docs/specs/ai-glossary-bilingual-architect-and-miner-studio.md`, upgrading `TranslationGlossarySheetView` with Responses API term mining, natural-language domain pack generation, glossary conflict auditing, live side-by-side With-vs-Without glossary fidelity testing, inline row editing, and JSON import/export.

## Strict Constraints (Zero-Compile Fast-Dev Mode)
- **DO NOT** write unit tests, **DO NOT** run `swift test` / `cargo test` / `swift build` / `cargo check` / `scripts/check-file-lines.sh`. Compilation, line-count scripts, and visual QA are deferred to the consolidated 3-round verification pass.
- **DO NOT** introduce any third-party Swift dependencies or include any real API key anywhere.
- **File size redline**: Keep EVERY new and modified `.swift` file strictly **≤ 800 lines** (aim for ≤ 720 lines; double-check manually with `wc -l`).
- **Strict `owned_paths` isolation**: Only create or edit files listed in `owned_paths`. Do NOT modify `PlumeModels/TranslationGlossaryModels.swift` (reuse its public `TranslationGlossaryStore` APIs: `entries`, `enabledEntries`, `addEntry`, `updateEntry`, `deleteEntry`, `toggleEntry`, `togglePreserveOriginal`, `glossaryFingerprint`).
- **100% EN/zh-Hans L10n parity**: Every key in `GlossaryAiL10n` must exist in both `en` and `zh-Hans`.
- **Swift 6 concurrency**: Ensure all models and engine types are `Sendable` and UI/store coordination is `@MainActor`-safe.

## Owned Paths
- `apple/Sources/PlumeReaderKit/GlossaryAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/GlossaryAiEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/GlossaryAiL10n.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView.swift` (modify)
- `apple/Sources/PlumeReaderUI/Views/TranslationGlossarySheetView+AiArchitect.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/GlossaryAiArchitectDrawerView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/GlossaryAiSandboxSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Translation.swift` (modify)

## Implementation Checklist
1. **`PlumeReaderKit/GlossaryAiModels.swift`**:
   - Define `public` `Sendable` models: `GlossaryMessageContext`, `GlossaryMiningScope`, `GlossaryTermCategory`, `GlossaryTermConfidence`, `GlossaryTermCandidate`, `GlossaryAuditSeverity`, `GlossaryAuditIssueKind`, `GlossaryAuditIssue`, `GlossaryAuditReport`, `GlossaryTermVerification`, `GlossarySandboxComparison`, `GlossaryAiSourceMode`, `GlossaryAiCacheEnvelope<Payload>`, and `GlossaryJsonTransferDocument`.
   - Use `TranslationTargetLanguage` from `PlumeModels` (do not redeclare language enums).
2. **`PlumeReaderKit/GlossaryAiEngine.swift`**:
   - Implement FNV-1a 64-bit cache key helper (`glossary_ai_v1:<mode>:<lang>:<fp>`), 12h TTL cache envelope encode/decode.
   - Implement `buildTermMiningDigest`, `buildTermMiningPrompt`, `buildDomainPackPrompt`, and fence-tolerant JSON parsers (`parseTermCandidates`, `parseAiAuditNotes`).
   - Implement deterministic `auditGlossary(entries:localeCode:)` catching case-insensitive duplicates, substring masking overlaps, blank target rules when `preserveOriginal == false`, and generic 1-2 char non-acronym stopwords, with 0-100 health score.
   - Implement deterministic `mineHeuristicTerms(activeContext:recentMessages:scope:existingEntries:targetLanguage:localeCode:)` for AI-disabled fallback.
   - Implement `buildGlossaryConstrainedInput(sampleText:entries:targetLanguage:)` and `evaluateTermPreservation(sampleText:translatedText:entries:)` for the Live Fidelity Sandbox.
   - Implement `exportJson(entries:)` and `importJson(data:)` for JSON portability.
   - Implement rich EN/zh-Hans `--demo` fixtures for term mining (both `.currentEmail` and `.recentMailbox`), domain packs, and sandbox side-by-side comparisons.
3. **`PlumeReaderKit/GlossaryAiL10n.swift`**:
   - Provide complete symmetric `en` and `zh-Hans` strings for all drawer tabs, buttons, badges, categories, audit severities, sandbox labels, JSON import/export feedback, inline edit controls, and error/empty states.
4. **`PlumeReaderUI/Views/TranslationGlossarySheetView.swift` & `+AiArchitect.swift`**:
   - Add optional `store: AppStore? = nil` and `activeMessageContext: GlossaryMessageContext? = nil` to `TranslationGlossarySheetView.init` with default `nil` so existing call sites remain source-compatible.
   - Add header controls: `AI Architect` toggle pill, `Live Sandbox` button, and `JSON` menu (Copy JSON / Export JSON File / Import JSON File).
   - Add inline row editing state (`editingEntryId`, edit fields for source/target/preserveOriginal/note, Save/Cancel buttons calling `glossaryStore.updateEntry(...)`).
   - Implement Responses API orchestration in `TranslationGlossarySheetView+AiArchitect.swift`:
     - Term mining & domain pack generation via `store.client.aiDraftReply(messageId:instruction:outputLanguage:)` anchored to `activeMessageContext?.messageId ?? store.messages.first?.id` (with `aiTranslateText` / heuristic fallback when mailbox is empty), cached via `getTranslationCache` / `setTranslationCache` (skip writes in demo mode).
     - Live Sandbox dual translation via `store.client.aiTranslateText(subject:body:targetLanguage:)` (one call with `[GLOSSARY]` rule header stripped from response, one baseline call without glossary) + `GlossaryAiEngine.evaluateTermPreservation`.
     - Respect demo isolation and cloud AI privacy state (`store.settings.ai.enabled`, `store.isDemoMode || store.launchDemoMode`).
5. **`PlumeReaderUI/Views/GlossaryAiArchitectDrawerView.swift`**:
   - Collapsible Plume Atelier drawer (`Mine Terms` | `Domain Pack` | `Conflict Audit`) with candidate selection checkboxes, preserve-original/target badges, category chips, quick domain prompt presets, audit health badge, and 1-click Auto-Fix / Import Selected actions.
6. **`PlumeReaderUI/Views/GlossaryAiSandboxSheetView.swift`**:
   - 780×560 modal sheet with sample text input (`Load Current Email Excerpt`), 7-language target selector, side-by-side **With Active Glossary** vs **Baseline** output panes, Term Preservation Guard pills (`matched / expected` green/amber badges), and Copy button.
7. **`PlumeApp/Views/MessageDetailView+Translation.swift`**:
   - Pass `store: store` and `activeMessageContext: GlossaryMessageContext(...)` constructed from `detail` (`detail.id`, `detail.subject`, `detail.from.displayName ?? detail.from.address`, trimmed plain-text body excerpt up to 2400 chars) into `TranslationGlossarySheetView(...)`.

## Verification (Static Only — Zero-Compile Mode)
- Manually inspect imports (`import PlumeModels`, `import PlumeAppCore`, `import PlumeReaderKit`, `import PlumeClient` where needed), access levels (`public` in `PlumeReaderKit`, `package` where exposed from `PlumeReaderUI`), and Swift 6 `Sendable` / `@MainActor` annotations.
- Verify line count of every touched file via `wc -l` is strictly `<= 800`.
- Verify 100% EN/zh-Hans key parity in `GlossaryAiL10n.swift`.
- Commit directly with a clear conventional commit message when complete.
