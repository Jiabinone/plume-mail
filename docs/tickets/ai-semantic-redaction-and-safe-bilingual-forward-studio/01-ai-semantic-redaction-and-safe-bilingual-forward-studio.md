# Ticket: AI Semantic PII Redaction Advisor & Safe Bilingual Forward Studio

- **ID**: `ai-semantic-redaction-and-safe-bilingual-forward-studio-01`
- **Spec**: `docs/specs/ai-semantic-redaction-and-safe-bilingual-forward-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths (Strict)
Create or edit ONLY these files:
- `apple/Sources/PlumeReaderKit/MessageRedactionAiModels.swift` (new)
- `apple/Sources/PlumeReaderKit/MessageRedactionAiL10n.swift` (new)
- `apple/Sources/PlumeReaderKit/MessageRedactionAiEngine.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionSheetView.swift` (edit — keep ≤ 770 lines)
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionSheetView+AiAdvisor.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionAiAdvisorCardView.swift` (new)
- `apple/Sources/PlumeReaderUI/Views/MessageRedactionSafeForwardSheetView.swift` (new)

Do NOT touch `PlumeModels`, `PlumeApp`, `PlumeAppCore`, or any Rust crate.

## Implementation Requirements
1. **Models & L10n (`PlumeReaderKit`)**:
   - Define `public` `Sendable` models in `MessageRedactionAiModels.swift`: `SemanticRedactionCategory`, `SemanticRedactionSeverity`, `SemanticRedactionFinding`, `SemanticRedactionReport`, `SafeForwardAudience`, `SafeBilingualForwardDraft`, `CombinedRedactionSegment`.
   - Define complete EN and `zh-Hans` strings in `MessageRedactionAiL10n.swift` with exact 1:1 key parity (zero missing keys).
2. **Engine (`MessageRedactionAiEngine.swift`)**:
   - Build deterministic FNV-1a cache key `redact_ai:<messageId>:<hash>:<lang>:<glossaryFp>` and JSON encode/decode helpers for `translation.cache_get`/`cache_set`.
   - Build Responses-API-friendly structured JSON prompt for semantic confidentiality scanning (injecting matching `TranslationGlossaryStore.shared.enabledEntries`), plus tolerant JSON parser that locates UTF-16 ranges in `report.subject` / `report.body` and skips spans already covered by regex findings.
   - Implement hybrid merge (`buildCombinedPreviewSegments`, `applyCombinedRedaction`, `renderCombinedMarkdown`, `renderCombinedSafeForward`) combining `MessageRedactionReport` regex findings with user-enabled `[SemanticRedactionFinding]` spans without modifying `MessageRedactionEngine`.
   - Implement Safe Bilingual Forward prompt builder, tolerant parser, `verifyZeroLeakage(subject:body:sensitiveLiterals:)`, `autoScrubLeaks(...)`, and rich EN/ZH `--demo` & local heuristic fallbacks.
3. **Host Sheet Integration (`MessageRedactionSheetView.swift` + `+AiAdvisor.swift`)**:
   - Add a compact ✨ "AI Semantic Audit" trigger in `headerBar`, collapsible `aiAdvisorCardSlot` above `previewCard`, and a secondary ✨ "AI Bilingual Forward" button in `footerBar`.
   - Update `attributedPreview`, `buildRedactedMarkdown`, `exportRedactedMarkdown`, and `performSafeForward` via `+AiAdvisor.swift` so enabled AI semantic spans highlight in distinct AI tint (`palette.accentAi` / `palette.accentAiSoft`) and carry through into Copy/Export/Safe Forward.
   - Keep `MessageRedactionSheetView.swift` concise and well under 775 lines; place all new orchestration and helper methods in `MessageRedactionSheetView+AiAdvisor.swift`.
4. **Advisor Card & Safe Bilingual Forward Sheet (`PlumeReaderUI`)**:
   - `MessageRedactionAiAdvisorCardView.swift`: risk pill, bilingual summary, batch buttons (`Accept High Risk`, `Accept All`, `Clear`), per-finding toggle rows with category/severity badges and localized rationale, cache indicator, refresh button, and AI Settings CTA when AI is disabled outside demo.
   - `MessageRedactionSafeForwardSheetView.swift`: 780×580 Atelier sheet with target language picker (`TranslationTargetLanguage`), `SafeForwardAudience` chips, optional native-language context field, Generate / Regenerate action (calling `store.client.aiDraftReply` + `store.client.aiTranslateText` for back-translation), dual-pane Target Forward + Back-Translation Verification preview, Zero-Leak Guard banner (with 1-click Auto-Scrub if any active redacted literal appears), Copy Markdown, and "Open in Compose" (`store.prepareForward` + overwrite subject/body + `openComposeWindow()`).

## Fast-Dev Zero-Compile Delivery Contract
- **Do NOT write unit tests** and **do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`** (verification is batched in the consolidated verification round).
- Manually inspect imports, Swift 6 `Sendable`/`@MainActor`/access levels (`package` vs `public`), `wc -l` on every touched file (strictly ≤ 800 lines), and 1:1 EN/`zh-Hans` L10n key symmetry before committing.
- Never hardcode any API key or secret.
