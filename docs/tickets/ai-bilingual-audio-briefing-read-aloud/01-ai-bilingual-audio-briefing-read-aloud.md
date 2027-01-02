# Ticket: AI Bilingual Audio Briefing & Polyglot Alternating Read-Aloud Studio (`ai-bilingual-audio-briefing-read-aloud-01`)

## Goal
Upgrade Plume Mail's native Read-Aloud feature into an end-to-end **AI Bilingual Audio Briefing & Polyglot Alternating Read-Aloud Studio** supporting 7-language automatic voice switching (`EN/ZH/JA/KO/DE/FR/ES`), real-AI spoken executive briefings (`ai.draft_reply` + SQLite cache), alternating Original ↔ Translation dual-voice playback (`ai.translate_text` + SQLite cache), and a synchronized clickable Bilingual Audio Script Studio sheet.

## Owned Paths (Strict — Do Not Modify Outside These Paths)
- `apple/Sources/PlumeReaderKit/EmailReadAloudModels.swift` (modify — currently 634 lines; keep final file ≤ 720 lines)
- `apple/Sources/PlumeReaderKit/EmailAudioBriefModels.swift` (new)
- `apple/Sources/PlumeReaderKit/EmailAudioBriefEngine.swift` (new)
- `apple/Sources/PlumeReaderKit/EmailAudioBriefL10n.swift` (new)
- `apple/Sources/PlumeAppCore/Services/EmailReadAloudService.swift` (modify — currently 281 lines; keep final file ≤ 450 lines)
- `apple/Sources/PlumeReaderUI/Views/EmailReadAloudBarView.swift` (modify — currently 248 lines; keep final file ≤ 450 lines)
- `apple/Sources/PlumeReaderUI/Views/EmailAudioScriptSheetView.swift` (new)
- `apple/Sources/PlumeApp/Views/MessageDetailView+ReadAloud.swift` (modify — currently 51 lines; keep final file ≤ 90 lines)

## Implementation Plan
1. **`PlumeReaderKit/EmailReadAloudModels.swift` (minimal, backward-compatible extension)**:
   - Extend `EmailReadAloudLanguage` with `jaJP = "ja-JP"`, `koKR = "ko-KR"`, `deDE = "de-DE"`, `frFR = "fr-FR"`, `esES = "es-ES"`, updating `detect(in:)` so Hiragana/Katakana triggers `.jaJP`, Hangul triggers `.koKR`, CJK ≥ 15% triggers `.zhHans` (preserving exact existing threshold behavior), and distinctive German/French/Spanish diacritics/stopwords map to `.deDE`/`.frFR`/`.esES` while defaulting to `.enUS`.
   - Add `EmailReadAloudChunkRole` (`original`, `briefing`, `translation`) and add optional `language: EmailReadAloudLanguage? = nil`, `role: EmailReadAloudChunkRole = .original`, and `cueLabel: String? = nil` to `EmailReadAloudChunk` with default parameter values so existing `EmailReadAloudChunk(id:text:)` callers remain 100% source-compatible.
   - Update `estimatedSeconds(fromChunkIndex:speed:)` to compute per-chunk speaking duration using `chunk.language ?? language`.
2. **`PlumeReaderKit/EmailAudioBriefModels.swift` & `EmailAudioBriefEngine.swift` & `EmailAudioBriefL10n.swift`**:
   - Define `EmailAudioListeningMode` (`original`, `aiBriefing`, `bilingualAlternating`) and `EmailAudioTargetLanguage` (`zhHans`, `enUS`, `jaJP`, `koKR`, `deDE`, `frFR`, `esES`) mapped cleanly to `EmailReadAloudLanguage` and daemon translation codes (`zh-Hans`, `en`, `ja`, `ko`, `de`, `fr`, `es`).
   - Implement `EmailAudioBriefEngine`:
     - `buildAudioBriefPrompt(detail:targetLanguage:)`: asks daemon AI (`ai.draft_reply`) for strict JSON `{ "headline": "...", "cues": [{ "label": "Context", "text": "..." }, ...] }` written specifically for natural spoken listening (no raw URLs, no markdown symbols, short punchy spoken sentences, key deadlines/numbers stated clearly).
     - `parseAudioBriefResponse(rawText:targetLanguage:)`: strips `<think>` tags / code fences, parses JSON cues into `[EmailReadAloudChunk]` tagged with `language: targetLanguage.speechLanguage, role: .briefing`, with clean plain-text sentence fallback if JSON is malformed.
     - `encodeSegmentsForBilingualTranslation(chunks:)` & `buildAlternatingDocument(sourceChunks:sourceLanguage:translatedPayload:targetLanguage:)`: uses `[SEG N]` markers via `ai.translate_text` (capping up to 16 source chunks for crisp latency) and interleaves each `.original` chunk (with `sourceLanguage`) followed immediately by its `.translation` chunk (with `targetLanguage.speechLanguage`) so `AVSpeechSynthesizer` switches voices seamlessly!
     - `cacheKey(messageId:mode:targetLanguage:)`: `audio_brief:<id>:<lang>` / `audio_bilingual:<id>:<lang>`.
     - `demoDocument(for:mode:targetLanguage:localeCode:)`: generates realistic multi-cue offline scripts for both `.aiBriefing` and `.bilingualAlternating` (preserving original chunks paired with idiomatic ZH/EN/JA translations) under `--demo`.
     - `exportPlainScript(document:subject:localeCode:)`: formats a clean copyable transcript with language/role tags.
   - `EmailAudioBriefL10n.swift`: 100% EN/ZH key parity for all 7 language badges, 3 modes, script studio labels, loading/error states, and tooltips.
3. **`PlumeAppCore/Services/EmailReadAloudService.swift`**:
   - Track `listeningMode: EmailAudioListeningMode = .original`, `targetLanguage: EmailAudioTargetLanguage`, `isGeneratingAiAudio: Bool = false`, `aiAudioError: String? = nil`.
   - Update `speakCurrentChunk()` to resolve `let voiceLang = chunk.language ?? document.language` so every utterance in `.bilingualAlternating` automatically picks the matching macOS `AVSpeechSynthesisVoice`.
   - Add `jumpToChunk(index: Int)` (jumps and speaks if playing or starts speaking immediately) and `applyDocument(_ doc: EmailReadAloudDocument, mode: EmailAudioListeningMode, for messageId: String, autoPlay: Bool)`.
   - Keep `start(for:)` and `setIncludeQuotes(_:for:)` working seamlessly for `.original` mode (resetting `listeningMode = .original` when starting fresh raw playback).
4. **`PlumeReaderUI/Views/EmailReadAloudBarView.swift` & `EmailAudioScriptSheetView.swift`**:
   - Pass `store: AppStore` into `EmailReadAloudBarView`.
   - Add compact Atelier mode menu/pill (`Original` / `AI Brief` / `Bilingual`), target listening language menu (when in AI Brief or Bilingual mode), active-chunk language badge (showing the *currently speaking* chunk's language, e.g. `EN` flipping to `中文` in alternating mode!), inline spinner/error badge, and `Script` icon button opening `EmailAudioScriptSheetView`.
   - Implement real AI orchestration cleanly inside the view/helper: checks SQLite cache via `store.client.getTranslationCache`, calls `store.client.aiDraftReply` (for `.aiBriefing`) or `store.client.aiTranslateText` (for `.bilingualAlternating`), persists via `store.client.setTranslationCache`, and handles `--demo` offline path cleanly.
   - Build `EmailAudioScriptSheetView` (760×560): live playback transport bar, mode & target language pickers, Force Refresh AI script button, scrollable list of `document.chunks` highlighting `service.currentChunkIndex` with animated speaking indicator, per-cue language & role pills, click-to-jump playback, and Copy Script button.
5. **`PlumeApp/Views/MessageDetailView+ReadAloud.swift`**:
   - Pass `store: store` into `EmailReadAloudBarView(store: store, service: readAloudService, detail: detail, localeCode: store.effectiveLocaleCode)`.

## Verification (Fast-Dev Mode — No Unit Tests)
- Do **not** write unit tests or run `swift test` / `cargo test`.
- Run and verify zero errors:
  1. `bash scripts/check-file-lines.sh` (all modified/created files strictly ≤ 800 lines)
  2. `swift build --package-path apple --disable-index-store -debug-info-format none`
