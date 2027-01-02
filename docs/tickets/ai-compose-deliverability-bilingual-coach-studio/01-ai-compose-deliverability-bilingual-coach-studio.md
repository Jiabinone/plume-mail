# Ticket: ai-compose-deliverability-bilingual-coach-studio-01

## Goal
Implement the **AI Bilingual Deliverability Coach, Spam-Trigger Rewriter & Cross-Language Compliance Studio** per `docs/specs/ai-compose-deliverability-bilingual-coach-studio.md`, upgrading Compose's Deliverability Radar with bilingual spam/tone diagnosis, 3 spam-safe rewrite variants scored deterministically by `ComposeDeliverabilityEngine`, factual preservation guard, mother-tongue back-translation, and 1-click Apply/Undo.

## Strict Constraints (Zero-Compile Fast-Dev Mode)
- **DO NOT** write unit tests, **DO NOT** run `swift test` / `cargo test` / `swift build` / `cargo check` / `scripts/check-file-lines.sh`. All compilation, file-size script checks, and visual QA happen in the consolidated 3-round verification pass.
- **DO NOT** add any third-party Swift dependencies or include any real API key anywhere.
- **File size redline**: Keep EVERY modified and new `.swift` file strictly **≤ 800 lines**. Pay special attention to `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (currently 763 lines — keep additions to ≤ 15 lines by placing sheet construction and apply/undo helpers in `ComposeWindowView+EditorAndActions.swift`!).
- **Strict `owned_paths` isolation**: Only touch the files listed in `owned_paths`. Do NOT modify `ComposeDeliverabilityEngine.swift` (call its existing public `ComposeDeliverabilityEngine.analyze(subject:body:)` and `normalizeSubject(_:)`).
- **100% EN/zh-Hans L10n parity** in `ComposeDeliverabilityAiL10n.swift`.

## Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeDeliverabilityAiModels.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeDeliverabilityAiEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/ComposeDeliverabilityAiL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeDeliverabilityPopoverView.swift` (modify)
- `apple/Sources/PlumeComposeUI/Views/ComposeDeliverabilityPopoverView+AiCoach.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeDeliverabilityAiCoachSheetView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/ComposeMarkdownToolbarView.swift` (modify)
- `apple/Sources/PlumeApp/Views/ComposeWindowView.swift` (modify — minimal wiring ≤ 15 lines)
- `apple/Sources/PlumeApp/Views/ComposeWindowView+EditorAndActions.swift` (modify)

## Implementation Checklist
1. **`PlumeComposeKit/ComposeDeliverabilityAiModels.swift`**:
   - Define `public` `Sendable` types: `DeliverabilityRewriteStyle` (`warmHuman`, `conciseExecutive`, `lowFrictionFollowUp`), `DeliverabilityTargetLanguageOption` (`auto`, `zhHans`, `en`, `ja`, `ko`, `fr`, `de`, `es`), `DeliverabilityAiFinding`, `DeliverabilityFactKind`, `DeliverabilityFactCheckItem`, `DeliverabilityRewriteVariant`, `DeliverabilityCoachReport`, `DeliverabilityCoachSourceMode`, `DeliverabilityCoachCacheEnvelope`, and `ComposeDeliverabilityRewriteSnapshot`.
2. **`PlumeComposeKit/ComposeDeliverabilityAiEngine.swift`**:
   - Implement FNV-1a 64-bit cache key (`deliverability_ai_v1:<lang>:<fp>`) and 12h TTL cache serialization.
   - Implement `buildCoachPrompt(subject:editableBody:report:targetLanguage:uiLocale:)` instructing Responses API to return strict JSON with `overall_diagnosis`, `detected_language`, `findings`, and 3 `variants` (each with `style`, `subject`, `body`, `rationale`, optional `back_translation_subject`, `back_translation_body`).
   - Implement `parseCoachResponse(...)` with fence-tolerant JSON extraction; for each variant, run real `ComposeDeliverabilityEngine.analyze(subject: variant.subject, body: variant.body)` to calculate true `postRewriteReport` and `scoreDelta = postRewriteReport.score - originalReport.score`, plus run `verifyFactPreservation(...)`.
   - Implement `verifyFactPreservation(originalSubject:originalBody:rewrittenSubject:rewrittenBody:)` extracting and verifying amounts/currencies, ISO/common dates, URLs, emails, alphanumeric IDs, and numbers (normalizing commas/spacing).
   - Implement deterministic `heuristicCoachReport(...)` (for AI-disabled offline mode) and rich bilingual `demoCoachReport(...)` (for `--demo` mode, especially impressive on the existing deliverability demo spam sample!).
3. **`PlumeComposeKit/ComposeDeliverabilityAiL10n.swift`**:
   - Complete symmetric `en` and `zh-Hans` strings for all popover CTA, sheet controls, variant styles, score delta labels, fact guard badges, back-translation panel, error/empty states, and undo feedback.
4. **`PlumeComposeUI/Views/ComposeDeliverabilityPopoverView.swift` & `+AiCoach.swift`**:
   - Add optional `var onOpenAiCoach: (() -> Void)? = nil` to `ComposeDeliverabilityPillButton` and `ComposeDeliverabilityPopoverView`.
   - Render `aiCoachStripSection` (implemented in `+AiCoach.swift`) above the footer with a clean Atelier CTA button that closes the popover and invokes `onOpenAiCoach()`.
5. **`PlumeComposeUI/Views/ComposeDeliverabilityAiCoachSheetView.swift`**:
   - Build `package struct ComposeDeliverabilityAiCoachSheetView: View` (820×600) taking `store: AppStore`, `subject: String`, `editableBody: String`, `originalReport: ComposeDeliverabilityReport`, `canUndoRewrite: Bool`, `onApplyRewrite: (String, String) -> Void`, `onUndoRewrite: () -> Void`, `onLoadDemoSample: (() -> Void)?`.
   - Orchestrate Responses API (`store.client.aiDraftReply` anchored to reply message ID or `store.messages.first?.id`, with `store.client.aiTranslateText` for on-demand/cross-language back-translation and fallback), SQLite KV caching (`getTranslationCache`/`setTranslationCache`, skipped in demo), and AI-disabled CTA to Settings -> AI.
   - Display: Before→After score delta pills on each variant tab, bilingual trigger diagnosis cards, Subject & Body preview cards, Fact Preservation Guard pills, collapsible Mother-Tongue Back-Translation card (with `Refresh Back-Translation` button), Copy button, `Apply to Draft`, and `Undo Rewrite`.
6. **`PlumeComposeUI/Views/ComposeMarkdownToolbarView.swift`**:
   - Add `var onOpenDeliverabilityAiCoach: (() -> Void)? = nil` and forward it in `deliverabilityPill(...)`.
7. **`PlumeApp/Views/ComposeWindowView.swift` & `+EditorAndActions.swift`**:
   - In `ComposeWindowView.swift`: add `@State var showDeliverabilityAiCoach: Bool = false`, `@State var deliverabilityRewriteSnapshot: ComposeDeliverabilityRewriteSnapshot? = nil`, pass `onOpenDeliverabilityAiCoach: { showDeliverabilityAiCoach = true }`, and attach `.sheet(isPresented: $showDeliverabilityAiCoach) { deliverabilityAiCoachSheetView() }` (keep total added lines ≤ 15 so file stays ≤ 778 lines!).
   - In `ComposeWindowView+EditorAndActions.swift`: implement `deliverabilityAiCoachSheetView()`, `applyDeliverabilityAiRewrite(subject:editableBody:)`, and `undoDeliverabilityAiRewrite()` preserving the active signature via `ComposeSignatureHelper.splitBodyAndSignature`.

## Verification (Static Only — Zero-Compile Mode)
- Verify every touched file with `wc -l` is strictly `<= 800` (and `ComposeWindowView.swift <= 785`).
- Verify 100% EN/zh-Hans key parity in `ComposeDeliverabilityAiL10n.swift`.
- Double-check all `public` / `package` access modifiers and Swift 6 `Sendable` / `@MainActor` safety.
- Commit directly with a clear conventional commit message when complete.
