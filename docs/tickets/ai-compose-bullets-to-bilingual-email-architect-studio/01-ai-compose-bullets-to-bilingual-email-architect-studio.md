# Ticket 01: Compose Native-Notes to Idiomatic Foreign Email Architect & Bilingual Builder Studio

- **ID**: `ai-compose-bullets-to-bilingual-email-architect-studio-01`
- **Spec**: `docs/specs/ai-compose-bullets-to-bilingual-email-architect-studio.md`
- **Complexity**: `standard`
- **Touches UI**: `true`

## Owned Paths
- `apple/Sources/PlumeComposeKit/ComposeBulletsArchitectModels.swift`
- `apple/Sources/PlumeComposeKit/ComposeBulletsArchitectL10n.swift`
- `apple/Sources/PlumeComposeKit/ComposeBulletsArchitectEngine.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeBulletsArchitectTriggerBarView.swift`
- `apple/Sources/PlumeComposeUI/Views/ComposeBulletsArchitectStudioSheetView.swift`
- `apple/Sources/PlumeApp/Views/ComposeWindowView+EditorAndActions.swift`

## Implementation Checklist
1. **Models (`ComposeBulletsArchitectModels.swift`)**:
   - Define `ComposeAudienceRelationship`, `ComposeCulturalStyle`, `ComposeDraftBrevity`, `ComposeBulletPreset`, `ComposeBulletCoverageItem`, `ComposeBilingualParagraphPair`, `ComposeNumericFactCheckItem`, `ComposeBulletsArchitectResult`, and `ComposeBulletsArchitectSource` (`public`, `Sendable`, `Codable`, `Identifiable`, `Equatable`).
3. **Localization (`ComposeBulletsArchitectL10n.swift`)**:
   - Implement symmetric `en` and `zh-Hans` dictionaries (`public enum ComposeBulletsArchitectL10n`) covering all trigger labels, presets, audience/culture/brevity options, coverage & fact-guard badges, back-translation headers, and insert actions.
4. **Engine (`ComposeBulletsArchitectEngine.swift`)**:
   - Implement `parseUserBullets(from:)`, `demoPresets(localeCode:)`, `buildPrompt(...)`, `parseResponse(...)`, deterministic numeric/date/currency `auditNumericFacts(bullets:generatedText:)`, glossary term match detector, and deterministic local fallback (`fallbackResult(...)`) so offline/demo sessions render rich, realistic bilingual output.
   - Provide `assembleTargetBody(from:)` joining generated paragraphs cleanly.
5. **Trigger Bar & Studio Sheet (`PlumeComposeUI/Views/`)**:
   - `ComposeBulletsArchitectTriggerBarView.swift`: `package struct ComposeBulletsArchitectTriggerBarView` rendering a sleek, unobtrusive trigger bar with quick button to open `ComposeBulletsArchitectStudioSheetView` (and auto-detecting if draft body already contains short bullet lines to offer one-click import).
   - `ComposeBulletsArchitectStudioSheetView.swift`: `880×640` Atelier split-studio calling `store.client.aiCompleteText(system:prompt:scenario:"draft", outputLanguage:..., responseFormat:"json", glossary: glossaryParams)` with bullet editor, 3 bilingual quick presets, target language / relationship / cultural style / brevity selectors, glossary badge, side-by-side target-language & native back-translation paragraph cards, bullet coverage checklist, numeric fact-guard strip, and "Insert into Composer" callback.
6. **Minimal Mount (`ComposeWindowView+EditorAndActions.swift`)**:
   - Mount `ComposeBulletsArchitectTriggerBarView` inside `composeBodyStudio` (top strip above the editor/preview `HStack`, ≤ 22 lines added), applying returned subject & body into `store.composeState` while preserving the active signature via `ComposeSignatureHelper.splitBodyAndSignature` / `applyInitialSignature`, setting `store.composeState.suggestedTranslateLanguage = result.targetLanguage`, and calling `scheduleDraftAutosave()`.
   - Do **NOT** touch `ComposeWindowView.swift`, `ComposeWindowView+Header.swift`, or `ComposeWindowView+Toolbar.swift`.

## Zero-Compile Fast Mode Rules (Mandatory)
- **严禁编写单元测试文件**，**严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。
- 确保所有 Swift 6 语法、模块 `import`、`package`/`public` 权限修饰符准确无误，单文件严格 ≤ 800 行，EN/ZH 100% 对称，`--demo` 模式下打开写信窗即可体验完整要点架构闭环。
