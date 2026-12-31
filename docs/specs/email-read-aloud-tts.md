# Spec: Native Email Read-Aloud TTS Player (`email-read-aloud-tts`)

## 1. Problem & Product Goal
Heavy email users receive long newsletters, technical RFCs, weekly digests, and multi-paragraph updates daily. Reading dense emails on screen causes eye fatigue, while Electron mail clients lack clean native speech synthesis. Plume Mail can leverage macOS's native `AVFoundation` (`AVSpeechSynthesizer`) with zero third-party dependencies to offer instant, offline, privacy-preserving email read-aloud that **automatically strips quoted reply chains and email signatures** so users only hear the fresh message content.

## 2. Core User Experience
1. **Trigger**: A compact speaker icon button (`speaker.wave.2` / `speaker.wave.2.fill` when active) in the `MessageDetailView` top utility action bar starts or toggles Read-Aloud for the currently displayed message (disabled on drafts or empty bodies).
2. **Inline Atelier Player Bar (`EmailReadAloudBarView`)**: Appears smoothly below the detail header only when playback is active or paused for the current message:
   - Play / Pause button (`play.fill` / `pause.fill`)
   - Previous / Next paragraph step buttons (`backward.end.fill` / `forward.end.fill`)
   - Paragraph progress indicator (`2 / 8`) + live truncated preview of the currently spoken paragraph
   - Remaining estimated listening time badge (e.g. `~1m 20s` / `约 1 分 20 秒`)
   - Playback speed selector pill cycling or menu-picking `0.85x`, `1.0x`, `1.25x`, `1.5x`, `2.0x` (persisted in `UserDefaults`)
   - "Include quotes" toggle chip (default `false` — strips quoted replies & signatures; toggling re-extracts chunks cleanly)
   - Close / Stop button (`xmark`)
3. **Lifecycle Safety**:
   - Switching to another email (`selectedDetail?.summary.id` change) or disappearing (`onDisappear`) immediately stops playback and resets player state so audio never bleeds across messages.
   - Respects `@Environment(\.accessibilityReduceMotion)` for transitions.

## 3. Deterministic Extraction & Bilingual Voice Engine (`PlumeModels`)
Implemented as pure, testable structs/enums in `EmailReadAloudModels.swift`:
- `EmailReadAloudSpeed`: enum (`0.85x`, `1.0x`, `1.25x`, `1.5x`, `2.0x`) mapping cleanly to `AVSpeechUtterance` rate multiplier and `UserDefaults` persistence key (`plume.readAloud.speed`).
- `EmailReadAloudLanguage`: `.zhHans` (`"zh-CN"`) vs `.enUS` (`"en-US"`), auto-detected from CJK Unified Ideograph character ratio (if ≥ 15% of non-whitespace scalar characters are CJK, select `.zhHans`, else `.enUS`).
- `EmailReadAloudExtractor.extract(subject:textBody:htmlBody:includeQuotes:) -> EmailReadAloudDocument`:
  - Prefers `textBody` when non-empty; otherwise strips `<script>`, `<style>`, `<blockquote>` (when `includeQuotes == false`), and HTML tags from `htmlBody`, decoding common HTML entities (`&nbsp;`, `&amp;`, `&lt;`, `&gt;`, `&quot;`, `&#39;`).
  - When `includeQuotes == false`:
    - Removes lines starting with `>` (quoted reply lines).
    - Truncates at standard reply-header delimiters (`On ... wrote:`, `-----Original Message-----`, `--- 原始邮件 ---`, `发件人: ...` quote blocks) and standard signature delimiter (`-- ` on its own line).
  - Strips raw long URLs (`https://...` > 40 chars) or replaces with concise host mention so TTS does not spell out tracking URLs.
  - Splits cleaned text into non-empty navigable `EmailReadAloudChunk` items (paragraphs capped at ~320 chars at sentence boundaries `.`, `!`, `?`, `。`, `！`, `？`, `\n`).
  - Computes estimated duration in seconds based on language (EN ~155 wpm, ZH ~240 chars/min) scaled by playback speed.

## 4. Speech Service (`PlumeApp/Services/EmailReadAloudService.swift`)
- `@MainActor @Observable final class EmailReadAloudService: NSObject, AVSpeechSynthesizerDelegate`
- Manages `AVSpeechSynthesizer` instance, current `messageId`, `document: EmailReadAloudDocument?`, `currentChunkIndex`, `isPlaying`, `isPaused`, `speed`, `includeQuotes`.
- Speaks chunk-by-chunk so `nextChunk()`, `previousChunk()`, and live `speed` changes take effect immediately without losing place.
- Delegate callbacks (`didFinish`, `didCancel`) safely hop back to `@MainActor` via `Task { @MainActor in ... }` and guard against stale utterance callbacks using an utterance generation token (`playbackToken: UUID`).

## 5. Localization & Redlines
- Self-contained `EmailReadAloudL10n` enum in `PlumeModels` with 100% EN / ZH-Hans key parity (`enTable.keys == zhHansTable.keys`).
- Zero third-party dependencies (only `AVFoundation`, `Foundation`, `SwiftUI`).
- All modified files stay strictly ≤ 800 lines (`MessageDetailView+Header.swift` adds only a single helper call `readAloudToolbarButton(detail)` defined in `MessageDetailView+ReadAloud.swift`).

## 6. Verification
- Swift unit tests in `EmailReadAloudTests.swift`:
  - HTML stripping & entity decoding
  - Quote & signature stripping (`includeQuotes: false` vs `true`)
  - Long URL sanitization for speech
  - EN vs ZH language detection
  - Paragraph chunking & duration estimation across speeds
  - EN/ZH localization parity check
- Compile verification (`swift build --package-path apple && swift test --package-path apple --disable-xctest`) + Zero-Hijack visual verification in `--demo` mode (`--view unified_inbox`).
