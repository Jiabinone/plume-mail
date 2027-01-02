# Ticket: ai-compose-draft-evolution-and-bilingual-advisor-studio-01

## Objective
Implement the **Compose Draft Evolution AI Semantic Diff, Tone/Commitment Drift Auditor & Bilingual Advisor Studio** across `PlumeComposeKit` and `PlumeComposeUI`, turning `ComposeDraftHistoryPopoverView` from a static line-diff viewer into an intelligent cross-language drafting & version-synthesis studio.

## Strict Owned Paths (Do NOT modify files outside this list)
- `apple/Sources/PlumeComposeKit/DraftEvolutionAiModels.swift` (NEW)
- `apple/Sources/PlumeComposeKit/DraftEvolutionAiEngine.swift` (NEW)
- `apple/Sources/PlumeComposeKit/DraftEvolutionAiL10n.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeDraftHistoryPopoverView.swift` (EDIT — keep ≤ 710 lines)
- `apple/Sources/PlumeComposeUI/Views/ComposeDraftHistoryPopoverView+AiAdvisor.swift` (NEW)
- `apple/Sources/PlumeComposeUI/Views/ComposeDraftAiEvolutionSheetView.swift` (NEW)

## Implementation Plan
1. **`PlumeComposeKit` Pure Models & Engine (`public`, `Sendable`)**:
   - Create `DraftEvolutionAiModels.swift` defining Codable/Sendable structs & enums for tone shift axes (`directness`, `warmth`, `formality`, `clarity`), shift directions (`higher`, `steady`, `lower`), fact drift kinds (`amount`, `date`, `url`, `email`, `number`, `commitment`), synthesis goals (`restoreDroppedFacts`, `executiveConcise`, `diplomaticSoften`, `mergeBestAndLocalize`), `DraftEvolutionAuditReport`, `DraftEvolutionSynthesisResult` (synthesized subject, body, back-translation, preserved/missing fact guard items), and 24h TTL SQLite cache envelopes.
   - Create `DraftEvolutionAiEngine.swift`:
     - FNV-1a 64-bit cache key builder (`draft_evo_ai:<hash>:<locale>` and `draft_evo_syn:<hash>:<goal>:<targetLang>`).
     - Deterministic `auditFactDrift(oldSubject:oldBody:newSubject:newBody:)` extracting currencies/amounts, dates, URLs, emails, numeric literals, and key reference tokens from the older snapshot vs current draft so dropped or altered facts are always caught deterministically even offline.
     - Strict JSON prompt builders for (a) Semantic Evolution & Tone Audit comparing selected snapshot vs live draft, and (b) Best-of-Both Bilingual Synthesis incorporating selected dropped facts, chosen goal, target language (`TranslationTargetLanguage`), and custom glossary terms from `TranslationGlossaryStore.shared`.
     - Resilient JSON/code-fence extractor & parser.
     - Deterministic local heuristic audit fallback (when AI is disabled outside `--demo`) and rich EN/ZH-Hans (plus sample JA/DE/FR/KO/ES) `--demo` fixtures.
   - Create `DraftEvolutionAiL10n.swift` with complete `en` and `zh-Hans` localized strings and 100% key parity.

2. **`PlumeComposeUI` Host Integration & Studio Sheet (`package`)**:
   - Update `ComposeDraftHistoryPopoverView.swift` minimally (keep ≤ 710 lines):
     - Add `@State private var showAiEvolutionSheet: Bool = false`.
     - Add a compact ✨ **AI Evolution** pill button in the inspector header/action bar (disabled only when `selectedSnapshot == nil`).
     - Attach `.sheet(isPresented: $showAiEvolutionSheet)` presenting `ComposeDraftAiEvolutionSheetView(store: historyStore: draftKey: snapshot: isDemoActive: onRestored:)`.
   - Create `ComposeDraftHistoryPopoverView+AiAdvisor.swift`:
     - Helper methods for resolving a live AI anchor message ID (`store.composeState.inReplyTo` → matching message in `store.messages` → `store.messages.first?.id`), reading/writing SQLite KV cache via `store.client.getTranslationCache` / `setTranslationCache` (skipping cache writes in `--demo`), executing live Responses API calls via `store.client.aiDraftReply` (with `aiTranslateText` fallback when mailbox has zero messages), running back-translation via `store.client.aiTranslateText`, and executing **Safe Reversible Apply** (saving a `.beforeRestore` checkpoint into `historyStore` before mutating `store.composeState.subject` / `store.composeState.body` and calling `onRestored()`).
   - Create `ComposeDraftAiEvolutionSheetView.swift`:
     - `780×560` Plume Atelier sheet with header comparing snapshot timestamp/label vs Current Draft, mode switcher (`Semantic Audit` / `Bilingual Synthesis`), Tone Shift pills, Dropped-Fact Guard list (with toggleable checkboxes to restore dropped facts into the synthesis), Goal + `TranslationTargetLanguage` pickers, editable synthesized Subject & Body preview, side-by-side Back-Translation Verification card, Fact Guard pass/warning badge, Copy Synthesized Text, and Safe Apply to Draft button.
     - When `!isDemoActive && !store.settings.ai.enabled`, shows the deterministic Dropped-Fact & Structural Drift Audit cleanly plus an inline Settings → AI guidance banner (no dead buttons).

## Fast Zero-Compile Delivery Contract (MUST FOLLOW)
- **DO NOT** write unit test files.
- **DO NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`.
- **DO** manually verify every new/edited `.swift` file is **≤ 800 lines** (`wc -l`), verify Swift 6 concurrency and exact `PlumeModels`/`PlumeClient`/`PlumeAppCore`/`PlumeComposeKit` API signatures, verify 100% EN/ZH-Hans L10n key parity, ensure `--demo` works completely offline with zero real API keys, and commit/package cleanly.