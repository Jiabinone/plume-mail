# Ticket: AI Context-Aware Bilingual Smart Reply Chips & Intent Studio

## Goal
Upgrade Plume Mail's Quick Reply smart chips (`QuickReplySmartChipsView` + `QuickReplyBarView`) with an **AI Context-Aware Bilingual Smart Reply Chips & Intent Studio** (`ai-quick-reply-bilingual-smart-chips-studio-01`) supporting 8+ languages, contextual fact-anchored chips, native-language meaning glosses, and a stance-selectable Atelier studio popover.

## Owned Paths (Strictly Stay Within These Files)
- `apple/Sources/PlumeProductivityKit/QuickReplyAiChipsModels.swift` (new)
- `apple/Sources/PlumeProductivityKit/QuickReplyAiChipsEngine.swift` (new)
- `apple/Sources/PlumeProductivityKit/QuickReplyAiChipsL10n.swift` (new)
- `apple/Sources/PlumeProductivityUI/Views/QuickReplySmartChipsView.swift` (modify — currently 103 lines)
- `apple/Sources/PlumeProductivityUI/Views/QuickReplyAiChipsPopoverView.swift` (new)
- `apple/Sources/PlumeApp/Views/QuickReplyBarView+AiSmartChips.swift` (new)
- `apple/Sources/PlumeApp/Views/QuickReplyBarView.swift` (modify — minimal hook, stay well under 800 lines)

## Implementation Plan
1. **Models & Cache (`PlumeProductivityKit`)**:
   - Create `QuickReplyAiChipsModels.swift`:
     - `QuickReplyAiStance`: `.concise`, `.diplomatic`, `.collaborative`, `.firmBoundary` (with SF symbol + localization keys).
     - `QuickReplyAiIntentKind`: `.affirm`, `.clarify`, `.negotiate`, `.deferReply` (with SF symbol + accent classification).
     - `QuickReplyAiChip`: `id`, `label` (UI language), `replyBody` (target language), `nativeGloss` (optional meaning check in user's UI language when cross-language), `intent`, `icon`, `preservedFacts: [String]`.
     - `QuickReplyAiChipSet`: `messageId`, `detectedSourceLanguage`, `targetLanguage`, `stance`, `chips: [QuickReplyAiChip]`, `isDemoFallback: Bool`, `generatedAt: Date`.
     - `@Observable @MainActor public final class QuickReplyAiChipsState` and a small bounded LRU `QuickReplyAiChipsCache` (e.g., max 40 entries) keyed by `(messageId, targetLanguage, stance)`.
   - Create `QuickReplyAiChipsL10n.swift` with complete EN and ZH-Hans localization coverage.
2. **Engine (`PlumeProductivityKit`)**:
   - Create `QuickReplyAiChipsEngine.swift`:
     - `detectReplyTargetLanguage(for detail: MessageDetail, senderProfileLanguage: TranslationTargetLanguage?, uiLocale: String) -> TranslationTargetLanguage`: respects saved sender profile first, otherwise detects Japanese (kana), Korean (hangul), Chinese (CJK), German/French/Spanish/Portuguese markers, or English.
     - `buildPrompt(detail:targetLanguage:stance:uiLocale:glossary:) -> (system: String, user: String)`: instructs the model to output strict JSON with 4 distinct, concise, context-grounded reply options (referencing concrete dates, numbers, and requests from the email), each having a UI-language `label`, target-language `reply_body`, UI-language `native_gloss` (empty if same language), `intent`, and `preserved_facts`.
     - `parseResponse(rawText:messageId:detectedSource:targetLanguage:stance:) -> QuickReplyAiChipSet?`: resilient JSON extraction (handles markdown code fences, partial fields, deduplication, max 4 chips).
     - `makeDemoChipSet(detail:targetLanguage:stance:uiLocale:) -> QuickReplyAiChipSet`: inspects `detail.summary.subject`, `detail.summary.from.name`, and `detail.bodyText` to synthesize 4 realistic, message-specific bilingual chips across all supported languages and stances in `--demo` mode.
3. **UI Components (`PlumeProductivityUI`)**:
   - Create `QuickReplyAiChipsPopoverView.swift`:
     - Atelier floating card (`width: 416`) showing header + detected-language badge, target language menu picker, 4-stance segmented pills, and a scrollable list of 4 bilingual chip cards.
     - Each card displays: intent icon + UI-language action title, target-language reply text, subtle native-language gloss banner (when cross-language), preserved fact tags (if any), and action buttons ("Insert" & "Open in Compose").
     - Footer with "Regenerate" button, Demo/AI source badge, and privacy note if cloud AI is blocked by local-only policy.
   - Update `QuickReplySmartChipsView.swift`:
     - Add backward-compatible optional parameters for AI chips (`aiChips: [QuickReplyAiChip] = []`, `aiTargetLanguage: TranslationTargetLanguage? = nil`, `isLoadingAi: Bool = false`, `showAiStudioPopover: Binding<Bool>? = nil`, `onTriggerAiChips: (() -> Void)? = nil`, `onSelectAiChip: ((QuickReplyAiChip) -> Void)? = nil`, plus `@ViewBuilder` or popover content closure for `QuickReplyAiChipsPopoverView`).
     - Render AI chips when available (with subtle `accentAi` sparkle icon, concise UI label, and compact language tag like `JA`/`EN`/`ZH` when cross-language, plus rich `.help(...)` tooltip showing both `replyBody` and `nativeGloss`), otherwise fall back smoothly to the instant deterministic `chips`.
     - Render a compact trailing `✨ AI` pill button that triggers generation / toggles `QuickReplyAiChipsPopoverView`.
4. **Quick Reply Bar Integration (`PlumeApp`)**:
   - Create `QuickReplyBarView+AiSmartChips.swift`:
     - `aiEnhancedSmartReplyStrip`: mounts `QuickReplySmartChipsView` wired to `QuickReplyAiChipsPopoverView`.
     - `syncAiSmartChipsForCurrentMessage()` & `cancelAiSmartChipsTask()`: resets state, restores cached chip set if present, cancels in-flight task on message change/disappear.
     - `generateAiSmartChips(forceRefresh: Bool)`: checks `SmartReplyChipEngine.shouldSuppress`, checks local-only privacy policy (`isCrossLangCloudBlockedByPrivacy`), calls `store.client.aiCompleteText(system:prompt:scenario: "draft_reply", outputLanguage: target.aiLanguageCode, responseFormat: "json", glossary: glossaryParams)` when AI is enabled, or falls back cleanly to `QuickReplyAiChipsEngine.makeDemoChipSet(...)` in `--demo` mode.
     - `insertAiSmartChip(_ chip: QuickReplyAiChip)` inserts `chip.replyBody` into `draftBinding` and expands Quick Reply (also sets `crossLangState.selectedTargetLanguage = chipTargetLanguage` so back-translation/tone tools stay aligned); `expandAiSmartChipToCompose(_ chip: QuickReplyAiChip)` invokes `onExpandToCompose(effectiveReplyAll, chip.replyBody)`.
   - Make a tiny surgical update in `QuickReplyBarView.swift` (add `@State var aiChipsState`, `@State var aiChipsTask`, call `syncAiSmartChipsForCurrentMessage()` / `cancelAiSmartChipsTask()` in lifecycle hooks, and delegate `smartReplyStrip` to `aiEnhancedSmartReplyStrip`). Keep `QuickReplyBarView.swift` well under 800 lines.

## Strict Guardrails (Fast Zero-Compile Mode)
- **DO NOT** write unit tests and **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh` in this turn.
- Keep every file **≤ 800 lines**, strictly Swift 6 compliant, explicit imports only, zero third-party packages.
- Never embed any real API key anywhere. Ensure 100% EN/ZH localization parity and smooth `--demo` functionality.
