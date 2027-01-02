# Ticket: ai-pdf-privacy-bilingual-auditor-and-clearance-studio-01

## Goal
Upgrade `PdfPrivacyInspectorSheetView` with an end-to-end **AI Privacy Risk Auditor Drawer**, **Bilingual Hidden-Note & Metadata Translator**, and **AI Bilingual Clearance / Pushback Memo Studio** backed by Plume Mail's Responses API RPC pipeline (`aiDraftReply`, `aiTranslateText`) and SQLite KV cache (`getTranslationCache`/`setTranslationCache`).

## Owned Paths (Strictly Scoped)
- `apple/Sources/PlumeAttachmentsKit/PdfPrivacyAiModels.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/PdfPrivacyAiEngine.swift` (new)
- `apple/Sources/PlumeAttachmentsKit/PdfPrivacyAiL10n.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/PdfPrivacyInspectorSheetView.swift` (edit — minimal hook only, keep <= 620 lines)
- `apple/Sources/PlumeAttachmentsUI/Views/PdfPrivacyInspectorSheetView+AiAuditor.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/PdfPrivacyAiAuditorDrawerView.swift` (new)
- `apple/Sources/PlumeAttachmentsUI/Views/PdfPrivacyAiClearanceSheetView.swift` (new)

## Implementation Requirements

### 1. Domain Models & Engine (`PlumeAttachmentsKit`)
- Create `PdfPrivacyAiModels.swift` with `public` + `Sendable` + `Codable` types:
  - `PdfAiDrawerTab` (`audit`, `bilingual`), `PdfAiClearanceVerdict` (`safeToShare`, `scrubRecommended`, `doNotShareUnscrubbed`), `PdfAiExposureCategory`, `PdfAiExposureFinding`, `PdfAiRecommendedPolicy` (matching the 6 flags of `PdfScrubOptions` + `rationale`), `PdfAiAuditReport` (`riskScore: Int`, `verdict`, `executiveSummary`, `findings`, `recommendedPolicy`, `targetLanguage`, `generatedAt`, `isDemo`, `isHeuristic`, `fromCache`).
  - `PdfAiTranslatedSegment`, `PdfAiBilingualTranslation` (`targetLanguage`, `segments`, `summaryNote`, `generatedAt`, `isDemo`, `isHeuristic`, `fromCache`).
  - `PdfAiClearanceIntent` (`clearanceCoverNote`, `senderCleanCopyRequest`, `internalComplianceMemo`), `PdfAiClearanceTone` (`formalCompliance`, `politePartner`, `internalSecurity`), `PdfAiFactGuardReport` (`preservedFacts: [String]`, `missingFacts: [String]`, `leakedSensitiveTokens: [String]`, `isClean: Bool`), `PdfAiClearanceDraft`.
- Create `PdfPrivacyAiEngine.swift`:
  - Deterministic FNV-1a cache key builders (`pdf_ai_audit:<hash>:<lang>`, `pdf_ai_bilingual:<hash>:<lang>`) + 6-hour TTL JSON envelope codec (`encodeCache` / `decodeCache`).
  - Responses API prompt builders:
    - Audit prompt: serializes `PdfPrivacyInspectionReport` (filename, pageCount, encrypted, metadataFields, annotationFindings, outlineBookmarkCount, formFieldCount) + optional `PdfScrubResult` delta and requests strict JSON.
    - Bilingual `[SEG N]` batch prompt: packages non-empty metadata fields and annotation `contentsPreview` strings into numbered `[SEG 1] ...` blocks, appending active `TranslationGlossaryStore.shared` terms so domain terminology stays accurate; tolerant `[SEG N]` decoder with line-order fallback.
    - Clearance / Pushback prompt: generates target-language subject + body tailored to `intent` and `tone`, explicitly instructing the model NOT to repeat sensitive scrubbed PII strings verbatim when intent is external.
  - Fault-tolerant JSON fence stripper & parser (`parseAuditReport`, `parseClearanceDraft`).
  - Dual **Evidence & Non-Leak Fact Guard** (`evaluateFactGuard`): checks (a) filename / page count / removed count preservation, and (b) flags any sensitive scrubbed author or comment preview (>6 chars) that accidentally appears verbatim in an external draft (`leakedSensitiveTokens`).
  - Deterministic `demoAuditReport`, `demoBilingualTranslation`, `demoClearanceDraft`, `heuristicAuditReport`, `heuristicClearanceDraft`, and `exportBilingualAuditMarkdown`.
- Create `PdfPrivacyAiL10n.swift`:
  - Complete 100% symmetric EN and `zh-Hans` dictionaries under `pdf_ai.*`.

### 2. SwiftUI Integration (`PlumeAttachmentsUI`)
- In `PdfPrivacyInspectorSheetView.swift`:
  - Add `@Environment(\.openWindow) var openWindow`, `@Environment(\.openSettings) var openSettings`, `@Environment(\.accessibilityReduceMotion) var reduceMotion`.
  - Add internal `@State` properties for drawer visibility (`showAiDrawer`), tab (`aiDrawerTab`), target language (`aiTargetLanguage`), audit/translation results, loading/error states, `previousScrubOptions: PdfScrubOptions?` (for Undo), `showAiClearanceSheet`, and `Task` handles.
  - Add header `aiAuditorToggleButton` next to the close button; mount trailing `aiAuditorDrawerPane(report)` inside the main `HStack` with smooth width expansion (`showAiDrawer ? 1080 : 760`), `.sheet(isPresented: $showAiClearanceSheet) { aiClearanceSheetContent }`, and cancel AI tasks on reload & `onDisappear`.
- In `PdfPrivacyInspectorSheetView+AiAuditor.swift`:
  - Implement `toggleAiDrawer`, `runAiAudit(forceRefresh:)`, `runAiBilingualTranslation(forceRefresh:)`, `applyAiRecommendedPolicy(_:)`, `undoAiRecommendedPolicy()`, `copyAiBilingualAuditMarkdown()`, `openAiSettings()`.
  - Anchor live `aiDraftReply` to `item.messageId` (falling back to `store.messages.first?.id`, or `aiTranslateText` + heuristic merge if mailbox is empty). Never write cache entries when `isDemoActive` or `report.isDemoSample`.
- In `PdfPrivacyAiAuditorDrawerView.swift`:
  - Clean Plume Atelier 320pt trailing pane: target language menu (7 languages), Refresh & Close buttons, segmented `Audit | Bilingual` switcher, Risk Score + Clearance Verdict card, Recommended Scrub Policy card with **Apply Policy** / **Undo** button, itemized exposure cards with severity pills & page tags, bilingual original-vs-translated cards with copy buttons, AI-disabled banner with **Open AI Settings** CTA, and footer actions (**Copy Bilingual Report** + **Clearance Memo**).
- In `PdfPrivacyAiClearanceSheetView.swift`:
  - Clean `820×600` sheet: Intent selector (3), Tone selector (3), Target Language menu (7), optional custom instruction input + Generate/Regenerate button, side-by-side editable Subject/Body & Back-Translation pane, **Evidence & Non-Leak Fact Guard** strip (showing green check or warning pills for missing facts / leaked scrubbed tokens), **Copy Bilingual Memo**, and **Open in Compose** (`store.prepareNewCompose()`, populate `to` from `item.senderAddr` when pushback intent or leave blank for cover note, set `subject` & `body`, `openWindow(id: "compose")`).

## Fast-Dev Zero-Compile Mode Constraints (MANDATORY)
- **DO NOT** write unit tests, **DO NOT** run `swift test` / `cargo test`, **DO NOT** run `swift build` / `cargo check`, and **DO NOT** run `scripts/check-file-lines.sh`.
- Self-verify every file is `<= 800` lines (`wc -l`), every EN & `zh-Hans` L10n key is 100% symmetric, all Swift types/imports/access levels (`public` in Kit, `package`/`internal` in UI) are strictly compile-clean under Swift 6 concurrency, and no API keys or placeholders exist.
- Commit cleanly on your branch and deliver.
