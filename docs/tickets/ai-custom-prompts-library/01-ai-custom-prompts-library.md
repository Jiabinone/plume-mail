# Ticket: ai-custom-prompts-library-01

**Spec**: [ai-custom-prompts-library.md](../../specs/ai-custom-prompts-library.md)
**Complexity**: `standard`
**Touches UI**: `true` (`--open-settings ai`, `--view unified_inbox`)

## Owned Paths
- `apple/Sources/PlumeModels/AiCustomPromptModels.swift` (new)
- `apple/Sources/PlumeModels/AiCustomPromptEngine.swift` (new)
- `apple/Sources/PlumeModels/AiCustomPromptStore.swift` (new)
- `apple/Sources/PlumeModels/AiCustomPromptsL10n.swift` (new)
- `apple/Sources/PlumeApp/Views/AiCustomPromptsStudioSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/AiCustomPromptsSettingsCardView.swift` (new)
- `apple/Sources/PlumeApp/Views/SettingsView+AI.swift` (edit — +~4 lines inside SettingsScrollContainer before SettingsFooterBar, 741 → ~745 lines)
- `apple/Sources/PlumeApp/Views/MessageDetailView+AI.swift` (edit — +~22 lines inside inlineAiCapsule, 536 → ~558 lines)
- `apple/Tests/PlumeModelsTests/AiCustomPromptsTests.swift` (new)

## Acceptance Criteria
1. Create `AiCustomPromptModels.swift`, `AiCustomPromptEngine.swift`, `AiCustomPromptStore.swift`, and `AiCustomPromptsL10n.swift` in `PlumeModels` with zero third-party deps and zero Rust changes.
2. Provide 6 built-in starter templates whose titles/instructions resolve dynamically by active locale (`en` / `zh-Hans`), never frozen at init time.
3. Support `{{sender}}`, `{{subject}}`, `{{date}}`, `{{output_language}}`, and `{{snippet}}` variable interpolation with safe length capping.
4. Support two real execution modes: `.draftReply` (calls existing `store.startAiDraftReplyStream(detail:instruction:)`) and `.copyPrompt` (copies ready-to-paste prompt with toast, zero cloud call).
5. Enforce strict `--demo` memory isolation in `AiCustomPromptStore`, inline confirmation before deleting custom templates, built-in delete protection, and validated JSON import/export (`schemaVersion: 1`).
6. Build `AiCustomPromptsStudioSheetView` (760×560) and `AiCustomPromptsSettingsCardView`, and wire both `SettingsView+AI.swift` (~4 lines) and `MessageDetailView+AI.swift` (~22 lines) well under 800 lines.
7. Guarantee 100% EN / ZH-Hans key/placeholder parity in `AiCustomPromptsL10n.swift`.
8. Verify `bash scripts/check-file-lines.sh`, `swift test --package-path apple --disable-xctest --filter AiCustomPromptsTests`, and `swift build --package-path apple --disable-index-store`.
