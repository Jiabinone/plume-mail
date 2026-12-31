# Ticket 01: Native Email Read-Aloud TTS Player (`email-read-aloud-tts-01`)

## Objective
Implement an end-to-end native macOS Read-Aloud TTS player for `MessageDetailView` using Apple's built-in `AVFoundation` (`AVSpeechSynthesizer`), with deterministic quote/signature/URL stripping, EN/ZH language auto-detection, paragraph navigation, playback speed control, and full EN/ZH localization parity.

## Owned Paths (Strict Scope)
- `apple/Sources/PlumeModels/EmailReadAloudModels.swift` (new)
- `apple/Sources/PlumeModels/EmailReadAloudL10n.swift` (new)
- `apple/Sources/PlumeApp/Services/EmailReadAloudService.swift` (new)
- `apple/Sources/PlumeApp/Views/EmailReadAloudBarView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+ReadAloud.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift` (edit — add `@State var readAloudService`, stop on message change/disappear, render `EmailReadAloudBarView`)
- `apple/Sources/PlumeApp/Views/MessageDetailView+Header.swift` (edit — add 1-line call to `readAloudToolbarButton(detail)` in `detailActionUtilityCluster`, keeping file ≤ 800 lines)
- `apple/Tests/PlumeModelsTests/EmailReadAloudTests.swift` (new)

## Implementation Checklist
1. **Models & Text Extractor (`EmailReadAloudModels.swift`)**:
   - Define `EmailReadAloudSpeed`, `EmailReadAloudLanguage`, `EmailReadAloudChunk`, `EmailReadAloudDocument`.
   - Implement `EmailReadAloudExtractor.extract(subject:textBody:htmlBody:includeQuotes:)` with:
     - HTML tag + `<style>`/`<script>`/`<blockquote>` stripping and entity decoding
     - Quoted reply (`>`, `On ... wrote:`, `-----Original Message-----`, `--- 原始邮件 ---`) and `-- ` signature stripping when `includeQuotes == false`
     - Long URL cleanup so TTS doesn't read raw tracking URLs
     - Sentence-aware paragraph chunking (≤ 320 chars per chunk)
     - CJK ratio language auto-detection (`zh-CN` vs `en-US`)
     - Estimated remaining duration calculation (`estimatedSeconds(fromChunkIndex:speed:)`)
2. **Bilingual Localization (`EmailReadAloudL10n.swift`)**:
   - Self-contained `enTable` and `zhHansTable` with `l(_:localeCode:)` and `lf(_:localeCode:_:)` helpers.
   - Keys for button tooltip, play/pause/stop/prev/next, speed labels, include-quotes toggle, empty-content notice, and remaining time format.
3. **Speech Service (`EmailReadAloudService.swift`)**:
   - `@MainActor @Observable` service wrapping `AVSpeechSynthesizer` + delegate.
   - Generation token (`UUID`) to prevent stale `didFinish` callbacks after stop/skip/speed change.
   - Methods: `toggle(for detail: MessageDetail)`, `togglePlayPause()`, `nextChunk()`, `previousChunk()`, `setSpeed(_:)`, `setIncludeQuotes(_:for:)`, `stop()`.
   - Persist preferred speed in `UserDefaults`.
4. **SwiftUI Integration**:
   - `EmailReadAloudBarView.swift`: Compact Atelier control bar matching `PlumeMetrics` / `plumePalette`, honoring `accessibilityReduceMotion`.
   - `MessageDetailView+ReadAloud.swift`: `readAloudToolbarButton(_ detail:)` + helper to wire `EmailReadAloudBarView`.
   - `MessageDetailView+Header.swift`: Insert `readAloudToolbarButton(detail)` into `detailActionUtilityCluster` (keep total lines strictly ≤ 800).
   - `MessageDetailView.swift`: Add `@State var readAloudService = EmailReadAloudService()`, render `EmailReadAloudBarView` when `readAloudService.isActive(for: detail.summary.id)`, and call `readAloudService.stop()` on `selectedDetail?.summary.id` change and `.onDisappear`.
5. **Unit Tests (`EmailReadAloudTests.swift`)**:
   - Verify HTML stripping, quote/signature stripping, URL cleanup, EN & ZH detection, chunking, duration calculation, speed persistence defaults, and `Set(EmailReadAloudL10n.enTable.keys) == Set(EmailReadAloudL10n.zhHansTable.keys)`.

## Acceptance Criteria
- `swift test --package-path apple --disable-xctest` passes with new `EmailReadAloudTests`.
- `bash scripts/check-file-lines.sh` passes (every file ≤ 800 lines).
- In `--demo` mode (`--view unified_inbox`), clicking the speaker icon opens the inline Read-Aloud bar and starts speaking the selected email cleanly without quotes; switching emails stops playback cleanly.
- Zero third-party Swift dependencies added.
