# Ticket: AI Multilingual Signature Localizer, Title & Legal Disclaimer Studio

- **Ticket ID**: `ai-multilingual-signature-and-disclaimer-studio-01`
- **Spec**: `docs/specs/ai-multilingual-signature-and-disclaimer-studio.md`
- **Complexity**: `complex`
- **Touches UI**: `true`

## Owned Paths (Strict — Do Not Touch Files Outside This List)
- `apple/Sources/PlumeComposeKit/SignatureAiLocalizerModels.swift` (new)
- `apple/Sources/PlumeComposeKit/SignatureAiLocalizerEngine.swift` (new)
- `apple/Sources/PlumeComposeKit/SignatureAiLocalizerL10n.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/SignatureStudioSheetView.swift` (modify — **STRICT BUDGET: currently 742 lines, add at most 28 lines so file stays `<= 770` lines!**)
- `apple/Sources/PlumeComposeUI/Views/SignatureStudioSheetView+AiLocalizer.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/SignatureAiLocalizerDrawerView.swift` (new)
- `apple/Sources/PlumeComposeUI/Views/SignatureAiDisclaimerSheetView.swift` (new)

## Fast Zero-Compile Delivery Rules (Mandatory)
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`！**
- 编译、测试、行数红线检查与实景 UI/AI 验收统一延迟到每 3 轮的集中验收轮。
- 请专注交付**零语法错误、Swift 6 严格并发安全（`Sendable` / `@MainActor`）、完整功能、无占位 stub** 的生产代码；用 `wc -l` 确认每个生产文件 `<= 800` 行（尤其确认 `SignatureStudioSheetView.swift <= 775` 行），并静态核对 EN / ZH-Hans L10n 字典键 100% 一致。
- 严禁写入任何真实 API Key 或外部依赖。

## Implementation Steps

### Step 1: Domain Models, Pure Engine & L10n (`PlumeComposeKit`)
1. Inspect `SignatureStudioModels.swift`, `PlumeModels/TranslationSupport.swift`, `PlumeModels/TranslationGlossaryModels.swift`, and `ReplyTemplateAiEngine.swift` (for token shielding & glossary prompt conventions).
2. Create `SignatureAiLocalizerModels.swift` (`public` + `Sendable` + `Codable` where cached):
   - `SignatureAiRegister`: `.executiveFormal`, `.modernTech`, `.warmDiplomatic`, `.compactReply`
   - `SignatureAiOutputFormat`: `.targetOnly`, `.bilingualStack`
   - `SignatureAiFactGuardResult`: `verifiedTokens: [String]`, `missingTokens: [String]`, `isAllVerified: Bool`
   - `SignatureAiLocalizationResult`: `targetLanguage`, `register: SignatureAiRegister`, `outputFormat: SignatureAiOutputFormat`, `localizedTitle: String`, `localizedBody: String`, `backTranslationBody: String`, `culturalNotes: [String]`, `glossaryTermsApplied: Int`, `factGuard: SignatureAiFactGuardResult`, `generatedAt: Date`, `fromCache: Bool`
   - `SignatureAiDisclaimerKind`: `.standardCorporate`, `.strictNda`, `.gdprPrivacy`, `.financialAdvisory`, `.conciseEcoSecurity`
   - `SignatureAiDisclaimerResult`: `kind: SignatureAiDisclaimerKind`, `targetLanguage`, `isBilingual: Bool`, `disclaimerText: String`, `backTranslationText: String`, `entityPreserved: Bool`, `generatedAt: Date`, `fromCache: Bool`
3. Create `SignatureAiLocalizerEngine.swift`:
   - Stable FNV-1a 64-bit hash + 24h TTL SQLite cache envelope (`sig_ai_loc:<hash>:<lang>:<reg>:<fmt>:<glossaryFp>`, `sig_ai_disc:<hash>:<kind>:<lang>:<bilingual>`).
   - Dynamic placeholder shield (`{{name}}`, `{{email}}`, `{{date}}` -> `[[SIG_TOK_0]]`, etc., plus tolerant restore handling case/spaces).
   - `verifyIdentityFactGuard(sourceBody:localizedBody:)`: checks preservation of all `{{...}}` tokens, email addresses, HTTP(S)/www URLs, and phone digit sequences (normalized for dashes/spaces).
   - `composeBilingualDualStack(original:localized:isCompact:)` and `appendDisclaimer(to:disclaimerText:)` (cleanly replaces or appends under a `---` separator without doubling dividers).
   - Responses API JSON prompt builders & resilient parsers (stripping markdown fences, recovering from partial JSON) for both signature localization (with `TranslationGlossaryEntry` rules) and legal disclaimers.
   - Rich offline `--demo` / deterministic fallback generators covering all 7 `TranslationTargetLanguage` options (`zh-CN`, `en`, `ja`, `ko`, `fr`, `de`, `es`), 4 cultural registers, and 5 disclaimer kinds in authentic target-language business etiquette.
4. Create `SignatureAiLocalizerL10n.swift` with 100% EN / ZH-Hans key parity.

### Step 2: Sheet Integration & AI Views (`PlumeComposeUI`)
1. Carefully edit `SignatureStudioSheetView.swift` (**keep total lines `<= 770`**, currently 742 lines):
   - Add minimal `@State` hooks (`showAiDrawer`, `aiTargetLanguage`, `aiRegister`, `aiOutputFormat`, `aiResult`, `isRunningAiLocalizer`, `aiErrorMessage`, `lastPreAiBodySnapshot`, `showAiDisclaimerSheet`, `aiLocalizerTask`, `aiFeedbackMessage`) — group UI-only AI state into a small `internal struct SignatureAiDrawerState` inside `SignatureStudioSheetView+AiLocalizer.swift` so `SignatureStudioSheetView.swift` only needs **1 single `@State var aiState = SignatureAiDrawerState()`** line!
   - Expose `selectedProfile`, `previewAccount`, `selectedProfileId`, `studioStore`, `localeCode`, `isDemoActive`, `reduceMotion` as `internal` (remove `private` where needed by `+AiLocalizer.swift`).
   - In `headerBar`, insert `aiLocalizerToggleButton` next to Done.
   - In `body`, mount `if aiState.showDrawer { Rectangle().fill(palette.borderSubtle).frame(width: 1); aiLocalizerDrawerPane }` inside the main `HStack`, adjust `.frame(width: aiState.showDrawer ? 1060 : 760, height: 540)`, attach `.sheet(isPresented: $aiState.showDisclaimerSheet) { aiDisclaimerSheetContent }`, and add `.onChange(of: selectedProfileId) { _, _ in handleProfileSwitchForAi() }` + `.onDisappear { aiState.activeTask?.cancel() }`.
2. Create `SignatureStudioSheetView+AiLocalizer.swift`:
   - Holds `SignatureAiDrawerState` struct + all AI orchestration methods:
     - `runAiLocalization(forceRefresh:)`: uses `--demo` -> SQLite cache -> live `store.client.aiDraftReply` (if `store.messages.first?.id` exists) or `store.client.aiTranslateText` (if mailbox is empty), shielding/restoring tokens, applying `TranslationGlossaryStore.shared.enabledEntries`, running `verifyIdentityFactGuard`, and writing SQLite cache outside demo mode.
     - `saveLocalizedAsNewProfile()`: calls `studioStore.addProfile(title:body:isCompact:)` and selects the newly created profile (`selectedProfileId = created.id`).
     - `applyLocalizedToCurrentProfile()`: saves `lastPreAiBodySnapshot` for one-click Undo, then calls `studioStore.updateProfile(id:body:)`.
     - `undoLastAiApply()`: restores `lastPreAiBodySnapshot` to the profile.
     - `appendDisclaimerToCurrentProfile(_ disclaimerText:)`: saves Undo snapshot and updates current profile body via `SignatureAiLocalizerEngine.appendDisclaimer(to:disclaimerText:)`.
     - `openAiSettings()` helper via `@Environment(\.openSettings)`.
3. Create `SignatureAiLocalizerDrawerView.swift`:
   - 310pt trailing Atelier drawer with target language picker, cultural register chips, Target-Only vs Bilingual-Stack segmented control, cache/demo pill + Regenerate button, editable localized title & body, live rendered preview using `SignatureStudioEngine.renderBody` with `previewAccount`, Back-Translation verification box, Identity Fact Guard pill strip, Cultural Etiquette Notes, Undo pill, **Save as New Profile** / **Apply to Current** buttons, and **Legal Disclaimer Studio** launcher.
4. Create `SignatureAiDisclaimerSheetView.swift`:
   - 720×520 modal sheet with 5 compliance preset cards, target language picker, Bilingual Dual-Language toggle, Company/Entity Name field, Generate CTA (Responses API / `--demo` + SQLite cache), editable disclaimer preview + Back-Translation card, Entity Fact Guard indicator, Copy button, and **Append to Current Signature** primary CTA.

## Acceptance Criteria (Static & Structural Self-Check Only)
- Every file in `owned_paths` exists, is clean Swift 6 code, and has `<= 800` lines (`wc -l`, with `SignatureStudioSheetView.swift <= 775`).
- Zero files modified outside `owned_paths`; zero unit tests added; zero build/test commands run.
- `SignatureAiLocalizerL10n.swift` has 100% EN / ZH-Hans key parity.
- Works seamlessly in `--demo` (EN & ZH-Hans, Light & Dark) and with live Responses API endpoints via `store.client`.
