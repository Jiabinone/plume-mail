# AI Bilingual Audio Briefing & Polyglot Alternating Read-Aloud Studio

## Problem & Motivation
Plume Mail's native macOS Read-Aloud player (`EmailReadAloudService` + `EmailReadAloudBarView`) currently has two major limitations for global users:
1. It only detects two languages (`en-US` and `zh-CN`) — Japanese, Korean, German, French, and Spanish emails are misread with an English voice.
2. It reads raw email prose verbatim (including boilerplate intros, tables, URLs, and verbose foreign paragraphs), offering neither a concise spoken executive briefing in the user's preferred language nor an alternating bilingual listening mode (Original → Translation) with automatic per-utterance voice switching.

## Product Solution
Upgrade Read-Aloud into an end-to-end **AI Bilingual Audio Briefing & Polyglot Alternating Read-Aloud Studio**:
- **7-Language Polyglot Voice Detection**: Expands `EmailReadAloudLanguage` to `enUS`, `zhHans`, `jaJP`, `koKR`, `deDE`, `frFR`, and `esES` with deterministic script/diacritic/keyword detection (preserving full backward compatibility for existing `enUS` and `zhHans` detection thresholds).
- **Three Seamless Listening Modes** right in `EmailReadAloudBarView`:
  1. **Original (`original`)**: Instant zero-latency playback of the sanitized email using the auto-detected polyglot voice.
  2. **AI Executive Audio Brief (`aiBriefing`)**: Calls real daemon AI (`store.client.aiDraftReply` with a structured spoken-script prompt + SQLite `translation.cache_get`/`set` keyed by `audio_brief:<msgId>:<lang>`) to transform a long/foreign email into a crisp, radio-style 30–60s spoken briefing in the user's chosen target listening language (stripping URLs/signatures/legal footers, stating sender, core request, key numbers/deadlines, and next action in natural spoken cues).
  3. **Bilingual Alternating (`bilingualAlternating`)**: Translates extracted source paragraphs into the target listening language via real daemon AI (`store.client.aiTranslateText` with `[SEG N]` marker alignment + SQLite cache `audio_bilingual:<msgId>:<lang>`) and interleaves Original + Translated spoken chunks so `AVSpeechSynthesizer` **automatically switches `AVSpeechSynthesisVoice` per utterance** (e.g., `ja-JP` cue followed immediately by `zh-CN` cue, or `en-US` → `zh-CN`)!
- **Synchronized Bilingual Audio Script Studio Sheet (`EmailAudioScriptSheetView`)**:
  - Triggered from a compact **Script / 文稿** button in `EmailReadAloudBarView`.
  - Displays every spoken cue as an interactive Atelier row with per-cue language pill (`EN` / `中文` / `日本語` / `한국어` / `DE` / `FR` / `ES`), original vs. translation role badge, live active-cue highlight tracking `service.currentChunkIndex`, and click-to-jump playback (`service.jumpToChunk(index:)`).
  - Includes target listening language selector, mode switcher, force-regenerate AI script button, and one-click Copy Audio Script.

## Architecture & Module Boundaries
- **`PlumeReaderKit`** (depends only on `PlumeModels`):
  - `EmailReadAloudModels.swift`: Expand `EmailReadAloudLanguage` with `jaJP` (`ja-JP`), `koKR` (`ko-KR`), `deDE` (`de-DE`), `frFR` (`fr-FR`), `esES` (`es-ES`); add optional per-chunk `language: EmailReadAloudLanguage? = nil`, `role: EmailReadAloudChunkRole = .original`, and `pairedText: String? = nil` on `EmailReadAloudChunk` with backward-compatible default initializer parameters.
  - `EmailAudioBriefModels.swift`: `EmailAudioListeningMode` (`original`, `aiBriefing`, `bilingualAlternating`), `EmailAudioTargetLanguage`, `EmailAudioBriefScript` (headline, estimatedSeconds, targetLanguage, cues: [EmailReadAloudChunk], generatedAtTs, fromCache).
  - `EmailAudioBriefEngine.swift`: Structured spoken-briefing prompt builder, `[SEG N]` batch segment encoder/decoder for alternating bilingual mode, resilient JSON / segment parser, SQLite cache key & serialization helpers, Markdown/plain script exporter, and rich `--demo` offline fixtures in EN/ZH/JA so both `AI Briefing` and `Bilingual Alternating` work smoothly offline under `--demo`.
  - `EmailAudioBriefL10n.swift`: Complete `en` and `zh-Hans` localization tables with 100% key parity.
- **`PlumeAppCore`**:
  - `EmailReadAloudService.swift`: Add `listeningMode: EmailAudioListeningMode`, `targetLanguage: EmailAudioTargetLanguage`, `isGeneratingAiAudio: Bool`, `aiAudioError: String?`, `jumpToChunk(index:)`, `applyCustomDocument(_:mode:messageId:autoPlay:)`, and per-chunk voice resolution (`chunk.language ?? document.language`) inside `speakCurrentChunk()`.
- **`PlumeReaderUI`**:
  - `EmailReadAloudBarView.swift`: Upgrade compact bar with mode switcher capsule (`Original` / `AI Brief` / `Bilingual`), target listening language menu when in AI/Bilingual mode, live language pill for the *active chunk*, inline AI loading spinner/error pill, and `Script` button opening `EmailAudioScriptSheetView`.
  - `EmailAudioScriptSheetView.swift`: 760×560 synchronized script studio sheet with live playback controls, cue list with active-row highlight & click-to-jump, mode/language controls, regenerate, and copy script.
- **`PlumeApp`**:
  - `MessageDetailView+ReadAloud.swift`: Pass `store: store` into `EmailReadAloudBarView` so AI briefing & bilingual translation modes invoke `store.client` directly.

## Offline `--demo` & Graceful Degradation
- Under `--demo`, `AI Briefing` and `Bilingual Alternating` immediately synthesize realistic multi-cue scripts (with alternating EN/ZH or JA/ZH per-chunk languages) with zero network calls or `UserDefaults` writes.
- Outside `--demo`, if AI is disabled or fails, displays a concise localized error pill in the player bar while seamlessly falling back to `.original` polyglot playback.

## Hard Constraints
- Zero third-party Swift packages (100% native `AVFoundation` + SwiftUI).
- All production files strictly ≤ 800 lines (`EmailReadAloudModels.swift` is 634 lines — keep modifications strictly ≤ 80 lines by placing all new AI brief/bilingual logic in sibling `EmailAudioBrief*.swift` files!).
- Fast-dev mode: no unit tests written or executed; verify with `bash scripts/check-file-lines.sh` and fast `swift build`.
