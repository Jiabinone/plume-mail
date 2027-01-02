# Ticket 01: Compose Markdown Bilingual Split-Preview & Structure-Preserving Translator Studio

## Context
Read `docs/specs/ai-compose-markdown-bilingual-preview-studio.md` and inspect:
- `apple/Sources/PlumeComposeKit/ComposeMarkdownPreviewParser.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeMarkdownPreviewView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+EditorAndActions.swift`
- `apple/Sources/PlumeClient/PlumeClient+AI.swift`

## Hard Constraints
- **Fast-Dev Zero-Compile Mode**: Do **NOT** write unit tests, and do **NOT** run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`. Focus on writing clean, strictly compilable Swift 6 production code.
- **File Size Redline**: Keep EVERY new or modified `.swift` file ≤ 800 lines.
- **Zero 3rd-Party Packages**: Pure Apple frameworks + existing Plume targets only.
- **Owned Paths Only**: Modify/create ONLY the files listed in `owned_paths`. Never touch `ComposeAttachmentBudgetBarView.swift`, `ComposeImagePrivacyPopoverView*`, `AppStore.swift`, or `Models.swift`.
- **Backwards Compatibility**: `ComposeMarkdownPreviewView(markdown: textBody, localeCode: localeCode)` in `ComposeMailMergeDiagnosticsView.swift` MUST continue to compile untouched via default `nil` arguments on the new parameters.
- **Live AI RPC**: Always call `store.client.aiCompleteText(system:prompt:scenario:"translation", outputLanguage:..., responseFormat:"json", glossary:TranslationGlossaryStore.shared.rpcGlossaryParams)`.

## Implementation Checklist
1. **`apple/Sources/PlumeComposeKit/ComposeMarkdownAiModels.swift`** (`public` types):
   - Define `ComposeMarkdownPreviewMode`, `ComposeMarkdownAiTone`, `ComposeMarkdownBlockKind`, `ComposeMarkdownBlockPair`, `ComposeMarkdownIntegrityReport`, `ComposeMarkdownAiSource`, and `ComposeMarkdownAiResult`.
2. **`apple/Sources/PlumeComposeKit/ComposeMarkdownAiEngine.swift`** (`public` engine):
   - Implement block-level Markdown segmentation that freezes fenced code blocks (` ``` `), prompt builder (`buildTranslationPrompt`), fence-tolerant JSON parser (`parseAiResponse`), interleaved bilingual Markdown composer, deterministic fallback generator (`buildDeterministicFallback`), and syntax/URL/number integrity checker (`evaluateIntegrity`).
3. **`apple/Sources/PlumeComposeKit/ComposeMarkdownAiL10n.swift`** (`public` L10n):
   - Provide complete, symmetrical `en` and `zh-Hans` dictionaries (`compose_md_ai.*`) and lookup helpers.
4. **`apple/Sources/PlumeComposeUI/Views/ComposeMarkdownPreviewView.swift` & `ComposeMarkdownPreviewView+AiBilingual.swift`**:
   - Add defaulted `store: AppStore? = nil` and `onApplyMarkdown: ((String) -> Void)? = nil` to `ComposeMarkdownPreviewView`.
   - Render the effective Markdown string based on `previewMode` (`.source`, `.translated`, `.interleavedBilingual`) and expose compact Atelier controls in the preview header when `store != nil` (mode toggle, language picker, live AI translate button, integrity indicator, and Studio sheet trigger).
   - Keep `ComposeMarkdownPreviewView.swift` ≤ 500 lines by placing all AI header/action/task helpers in `ComposeMarkdownPreviewView+AiBilingual.swift`.
5. **`apple/Sources/PlumeComposeUI/Views/ComposeMarkdownAiStudioSheetView.swift`**:
   - Build the `820 × 600` Atelier sheet with target language & tone pickers, glossary-lock status chip, live AI run button, Integrity Guard pills (Code Fences / URLs / Numbers), block-by-block Parallel Diff cards, Structural Polish & TL;DR callout card, and footer CTAs (**Replace Draft**, **Insert Interleaved Bilingual**, **Copy Markdown**).
6. **`apple/Sources/PlumeApp/Views/ComposeWindowView+EditorAndActions.swift`**:
   - Pass `store: store` and `onApplyMarkdown` into `ComposeMarkdownPreviewView` inside `composeBodyStudio` (keeping file ≤ 620 lines).

## Verification (Code-Level Self-Audit Only — Zero Compile/Test Runs)
- Verify `ComposeMarkdownPreviewView.init` preserves the exact 2-arg call signature used by `ComposeMailMergeDiagnosticsView.swift`.
- Verify every `import`, `public`/`package` visibility, `@MainActor`/`Sendable` conformance, and line count ≤ 800.
- Verify EN and ZH-Hans dictionaries in `ComposeMarkdownAiL10n.swift` have identical key sets.
