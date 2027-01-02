# Spec: Newsletter & Attachment AI Studios Cache, State & Chunked Translation Hardening

## Background & Goals
Four closely related UX, cost-efficiency, and scalability gaps in `CLOSING_CLEANUP_QUEUE` affect Plume Mail's **Newsletter AI Reader** and **Attachment AI Studio**:

1. **Newsletter Cross-Issue Digest Re-Billing (`[23]`)**: Reopening `NewsletterCrossIssueDigestSheetView` with unchanged candidates, target language, and glossary re-invokes the LLM every time instead of hitting a short-TTL SQLite cache entry.
2. **Newsletter Card AI State Loss on Filter/Sort (`[24]`)**: `NewsletterAiCardOverlayView` and `SubscriptionFeedView` store brief/bilingual visibility and generated payloads in transient per-card `@State`, so toggling `Unread Only`, switching sender filter, or changing sort order discards already-generated briefs and bilingual views.
3. **Attachment AI Card↔Sheet Sync Lag (`[13]`)**: Generating or refreshing a brief inside `AttachmentAiStudioSheetView` writes `att_brief:<itemId>:<lang>` to SQLite, but the inline `AttachmentAiStudioCardView` underneath does not immediately refresh until the user navigates away and returns.
4. **Long Attachment Silent Truncation (`[12]`)**: `AttachmentAiStudioEngine.splitIntoParagraphs` caps extraction at 28 paragraphs / 12,000 chars and translates in one single RPC call, silently clipping long contracts, whitepapers, and financial reports.

Closing all four in one focused hardening pass delivers 0ms repeat opens, resilient state across feed filters, real-time Card↔Sheet synchronization, and progressive multi-chunk translation for long documents—with zero third-party dependencies and strict `<= 800` line ceilings.

## Functional Design

### 1. Short-TTL SQLite Cache for Newsletter Cross-Issue Digest
- **`apple/Sources/PlumeReaderKit/NewsletterAiEngine+DigestCache.swift`** *(new file)*:
  - Add a deterministic FNV-1a 64-bit hex helper (`fnv1a64Hex(_:)`) so cache keys are stable across app launches (never use Swift's randomized `Hasher`).
  - Add `NewsletterAiEngine.glossaryFingerprint(for entries: [TranslationGlossaryEntry]) -> String`: sorts normalized `source|target|preserveOriginal` strings and hashes via `fnv1a64Hex` (returning `"none"` when empty).
  - Add `NewsletterAiEngine.digestCacheKey(candidateIds: [String], targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String` -> `"nl_digest:<sortedIdsHash>:<lang>:<glossaryFingerprint>"`.
  - Define `public struct NewsletterCachedDigestEnvelope: Codable, Sendable { public let savedAtTs: Int64; public let digest: NewsletterCrossIssueDigest }` with `defaultDigestCacheTTLSeconds: Int64 = 6 * 3600` (6 hours).
  - Provide `encodeDigestCache(_:nowTs:)` and `decodeDigestCache(_:nowTs:ttlSeconds:)` (returning `nil` if expired or malformed).
- **`apple/Sources/PlumeReaderUI/Views/NewsletterCrossIssueDigestSheetView.swift`** & **`NewsletterAiL10n.swift`**:
  - Add `@State private var digestFromCache: Bool = false`.
  - Update `compileDigest(forceRefresh: Bool = false)`:
    - After computing `candidates` and `glossary`, build `cacheKey`.
    - When `!forceRefresh`, check `store.client.getTranslationCache(key: cacheKey)` and decode via `NewsletterAiEngine.decodeDigestCache(...)`; ignore cached demo-fallback entries if live AI is now enabled (`!(cached.isDemoFallback && isAiEnabled)`). On hit, apply `digest = cached`, `digestFromCache = true`, and return immediately.
    - When compiling fresh (live AI or `--demo`), persist via `store.client.setTranslationCache(key: cacheKey, contentJson: encoded)` and set `digestFromCache = false`.
    - Wire the Recompile button to `compileDigest(forceRefresh: true)`.
    - Display a compact cached pill in `mastheadBar` / `statusBadge` when `digestFromCache == true` using localized EN/ZH strings in `NewsletterAiL10n.swift`.

### 2. Lift Newsletter Per-Card AI Brief & Bilingual State into `SubscriptionFeedController`
- **`apple/Sources/PlumeAppCore/State/SubscriptionFeedController.swift`**:
  - Add controller-owned dictionaries & sets that survive feed filter/sort recomputations:
    - `package var aiShowBriefIds: Set<String> = []`
    - `package var aiShowBilingualIds: Set<String> = []`
    - `package var aiTargetLanguageById: [String: TranslationTargetLanguage] = [:]`
    - `package var aiDisplayModeById: [String: NewsletterBilingualDisplayMode] = [:]`
    - `package var aiBriefByKey: [String: NewsletterAiBrief] = [:]` (key `"\(itemId)|\(lang.rawValue)"`)
    - `package var aiBilingualByKey: [String: NewsletterBilingualIssue] = [:]`
  - Add clean accessors (`aiBrief(for:targetLanguage:)`, `setAiBrief(_:for:targetLanguage:)`, `aiBilingual(for:targetLanguage:)`, `setAiBilingual(_:for:targetLanguage:)`, `aiTargetLanguage(for:defaultLanguage:)`, `aiDisplayMode(for:)`).
- **`apple/Sources/PlumeReaderUI/Views/SubscriptionFeedView.swift`** & **`NewsletterAiCardOverlayView.swift`**:
  - Bind card Brief / Bilingual toggles, target language, and display mode to `controller` (via `Binding(get:set:)` keyed by `item.id`) instead of ephemeral per-card `@State`.
  - In `NewsletterAiCardOverlayView`, read/write generated `NewsletterAiBrief` and `NewsletterBilingualIssue` through `controller` so switching filters (`Unread Only`, sender filter) or sort order preserves open panels and cached payloads with zero flash or re-fetch.

### 3. Attachment AI Studio Card↔Sheet Live Refresh Bus
- **`apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioCacheBus.swift`** *(new file)*:
  - Define `@MainActor @Observable package final class AttachmentAiStudioCacheBus` (`package static let shared`) tracking `package var briefUpdateRevision: Int = 0` and `package var latestBriefByCacheKey: [String: AttachmentAiBrief] = [:]` with `package func publishBrief(_ brief: AttachmentAiBrief, itemId: String, language: String)` (stores by `AttachmentAiStudioEngine.briefCacheKey(itemId:language:)` and increments `briefUpdateRevision`).
- **`apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView.swift`** & **`AttachmentAiStudioCardView.swift`**:
  - Whenever `AttachmentAiStudioSheetView.loadOrGenerateBrief` produces a new/refreshed brief (live AI or `--demo`), call `AttachmentAiStudioCacheBus.shared.publishBrief(parsed, itemId: item.id, language: lang)`.
  - In `AttachmentAiStudioCardView`, observe `AttachmentAiStudioCacheBus.shared.briefUpdateRevision` via `.onChange(of:)` and sync `brief` / `isFromCache = true` whenever the published key matches `AttachmentAiStudioEngine.briefCacheKey(itemId: item.id, language: preferredLanguage.rawValue)`.

### 4. Progressive Multi-Chunk Long-Document Translation in Attachment AI Studio
- **`apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioEngine+Chunking.swift`** *(new file; keeps `AttachmentAiStudioEngine.swift` untouched)*:
  - Add constants: `longDocMaxParagraphs = 84`, `longDocMaxTotalChars = 36_000`, `chunkMaxParagraphs = 18`, `chunkMaxChars = 8_000`.
  - Define `public struct AttachmentTranslationChunk: Sendable, Equatable` (`chunkIndex`, `totalChunks`, `startParagraphIndex`, `paragraphs`) and `public struct AttachmentChunkedPlan: Sendable, Equatable` (`allParagraphs`, `chunks`, `wasTruncated`).
  - Add `AttachmentAiStudioEngine.planChunkedTranslation(_ rawText: String, maxParagraphs: Int = longDocMaxParagraphs, maxTotalChars: Int = longDocMaxTotalChars, chunkMaxParagraphs: Int = chunkMaxParagraphs, chunkMaxChars: Int = chunkMaxChars) -> AttachmentChunkedPlan`.
  - Add `AttachmentAiStudioEngine.mergeTranslatedChunk(into currentParagraphs: [AttachmentBilingualParagraph], chunk: AttachmentTranslationChunk, translatedBody: String) -> [AttachmentBilingualParagraph]` so each finished chunk updates its exact `[startParagraphIndex ..< end]` slice in place while leaving upcoming chunks cleanly pending.
- **`apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView+ChunkedTranslation.swift`** *(new file; keeps `AttachmentAiStudioSheetView.swift <= 760` lines)* & **`AttachmentAiStudioL10n.swift`**:
  - Add chunked progress state (`activeChunkIndex`, `totalChunks`, `translatedParagraphCount`, `chunkTranslationWasTruncated`, `translationTask: Task<Void, Never>?`) to `AttachmentAiStudioSheetView`.
  - Replace single-shot translation in `loadOrTranslateDocument` with chunked progressive execution:
    - Immediately seed `bilingualDoc` with placeholder/original paragraphs (or progressively append completed chunks) and iterate chunks `0..<plan.chunks.count`:
      - Live AI: translate title on chunk 0 (`subject: item.filename`, subsequent chunks `subject: ""`) with `encodeSegments(chunk.paragraphs)`, merge into `bilingualDoc` immediately so the user reads translated paragraphs while remaining chunks stream in.
      - `--demo`: iterate the exact same chunk plan with deterministic `demoBilingualDocument` paragraph translations so `--demo` exercises multi-chunk progress cleanly.
    - Render a compact inline progress bar in the Bilingual tab header (`"Translating chunk %lld/%lld · %lld/%lld paragraphs"`) with a **Stop** button that cancels `translationTask` while preserving already-translated chunks.
    - When all chunks finish without cancellation, persist the full `AttachmentBilingualDocument` to SQLite cache `att_tr:<itemId>:<lang>`. If `plan.wasTruncated`, display a calm localized footnote indicating the document exceeded the 84-paragraph / 36,000-char safety cap.

## Non-Goals & Redlines
- Zero third-party Swift dependencies; pure SwiftUI + Foundation + existing Plume modules only.
- Strict file-size redline: keep every modified and new `.swift` file `<= 800` lines (`AttachmentAiStudioEngine.swift` stays untouched; `AttachmentAiStudioSheetView.swift` delegates chunking to `AttachmentAiStudioSheetView+ChunkedTranslation.swift`).
- 100% EN / ZH-Hans L10n key parity across all newly added keys in `NewsletterAiL10n.swift` and `AttachmentAiStudioL10n.swift`.
- Fast zero-compile development mode: do NOT write unit tests and do NOT run `cargo test`, `swift test`, `cargo check`, `swift build`, or `scripts/check-file-lines.sh`; verify syntax, Swift 6 access control (`package`/`public`/`internal`), `--demo` paths, and line budgets carefully by code inspection.