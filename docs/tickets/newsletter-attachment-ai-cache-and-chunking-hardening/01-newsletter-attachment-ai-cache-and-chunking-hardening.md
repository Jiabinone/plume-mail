# Ticket 01: Newsletter & Attachment AI Studios Cache, State & Chunked Translation Hardening

- **ID**: `newsletter-attachment-ai-cache-and-chunking-hardening-01`
- **Spec**: `docs/specs/newsletter-attachment-ai-cache-and-chunking-hardening.md`
- **Type**: Cleanup / Hardening (`is_cleanup: true`)
- **Complexity**: `standard`
- **Touches UI**: `true` (`--view unified_inbox`, `--view subscriptions`, `--view attachments`)

## Owned Paths (Strict Exclusivity)
- `apple/Sources/PlumeAppCore/State/SubscriptionFeedController.swift`
- `apple/Sources/PlumeReaderKit/NewsletterAiEngine+DigestCache.swift` *(new)*
- `apple/Sources/PlumeReaderKit/NewsletterAiL10n.swift`
- `apple/Sources/PlumeReaderUI/Views/SubscriptionFeedView.swift`
- `apple/Sources/PlumeReaderUI/Views/NewsletterAiCardOverlayView.swift`
- `apple/Sources/PlumeReaderUI/Views/NewsletterCrossIssueDigestSheetView.swift`
- `apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioEngine+Chunking.swift` *(new)*
- `apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioL10n.swift`
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioCacheBus.swift` *(new)*
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioCardView.swift`
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView.swift`
- `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView+ChunkedTranslation.swift` *(new)*

> Do NOT modify any file outside the list above (in particular, leave `NewsletterAiEngine.swift` and `AttachmentAiStudioEngine.swift` untouched; put new engine helpers in the sibling `+DigestCache.swift` and `+Chunking.swift` files).

## Implementation Tasks

### 1. Newsletter Cross-Issue Digest Short-TTL SQLite Cache
1. Create `apple/Sources/PlumeReaderKit/NewsletterAiEngine+DigestCache.swift`:
   - Implement `public struct NewsletterCachedDigestEnvelope: Codable, Sendable` (`savedAtTs: Int64`, `digest: NewsletterCrossIssueDigest`).
   - Add `extension NewsletterAiEngine`:
     - `public static let defaultDigestCacheTTLSeconds: Int64 = 6 * 3600`
     - `public static func glossaryFingerprint(for entries: [TranslationGlossaryEntry]) -> String` using a deterministic FNV-1a 64-bit hex hash (UTF-8 bytes of sorted normalized `source|target|preserveOriginal` entries; returns `"none"` if empty).
     - `public static func digestCacheKey(candidateIds: [String], targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String` using sorted deduplicated IDs hashed via the same deterministic FNV-1a 64-bit hex hash (`"nl_digest:<idsHash>:<lang>:<glossaryFingerprint>"`).
     - `public static func encodeDigestCache(_ digest: NewsletterCrossIssueDigest, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> String?`
     - `public static func decodeDigestCache(_ rawJson: String, nowTs: Int64 = Int64(Date().timeIntervalSince1970), ttlSeconds: Int64 = defaultDigestCacheTTLSeconds) -> NewsletterCrossIssueDigest?` (returns `nil` when expired: `nowTs - env.savedAtTs > ttlSeconds`).
2. Update `apple/Sources/PlumeReaderUI/Views/NewsletterCrossIssueDigestSheetView.swift`:
   - Add `@State private var digestFromCache: Bool = false`.
   - Update `compileDigest(forceRefresh: Bool = false)` to check `store.client.getTranslationCache(key: cacheKey)` when `!forceRefresh`, rejecting demo-fallback cache hits when `isAiEnabled == true`, and setting `digestFromCache = true` on cache hit.
   - Persist compiled digests (both live AI and `--demo`) via `store.client.setTranslationCache(key: cacheKey, contentJson: encoded)` and reset `digestFromCache = false`.
   - Update the Recompile button to call `compileDigest(forceRefresh: true)`.
   - Show a localized cached badge pill in the masthead when `digestFromCache == true` (add/verify symmetric EN/ZH key in `NewsletterAiL10n.swift`, e.g. `nl_ai.digest.badge.cached`).

### 2. Persist Newsletter Card AI State Across Filter & Sort Changes
1. Update `apple/Sources/PlumeAppCore/State/SubscriptionFeedController.swift`:
   - Add `package var aiShowBriefIds: Set<String> = []`, `package var aiShowBilingualIds: Set<String> = []`, `package var aiTargetLanguageById: [String: TranslationTargetLanguage] = [:]`, `package var aiDisplayModeById: [String: NewsletterBilingualDisplayMode] = [:]`, `package var aiBriefByKey: [String: NewsletterAiBrief] = [:]`, `package var aiBilingualByKey: [String: NewsletterBilingualIssue] = [:]`.
   - Provide helper methods `aiCacheKey(itemId:targetLanguage:)`, `aiBrief(for:targetLanguage:)`, `setAiBrief(_:for:targetLanguage:)`, `aiBilingual(for:targetLanguage:)`, `setAiBilingual(_:for:targetLanguage:)`, `aiTargetLanguage(for:defaultLanguage:)`, `aiDisplayMode(for:)`.
2. Update `apple/Sources/PlumeReaderUI/Views/SubscriptionFeedView.swift` and `apple/Sources/PlumeReaderUI/Views/NewsletterAiCardOverlayView.swift`:
   - Back `showAiBrief`, `showBilingualRead`, `aiTargetLanguage`, and `bilingualDisplayMode` via `controller` keyed by `item.id` so toggling `Unread Only`, changing sender filter, or changing sort preserves open AI panels.
   - In `NewsletterAiCardOverlayView.swift`, read/write `brief` and `bilingualIssue` via `controller.aiBrief(for:targetLanguage:)` / `controller.setAiBrief(...)` and `controller.aiBilingual(for:targetLanguage:)` / `controller.setAiBilingual(...)` so already-generated briefs and bilingual views restore instantaneously with zero re-loading.

### 3. Attachment AI Studio Card↔Sheet Live Refresh Bus
1. Create `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioCacheBus.swift`:
   - `@MainActor @Observable package final class AttachmentAiStudioCacheBus` with `package static let shared = AttachmentAiStudioCacheBus()`, `package var briefUpdateRevision: Int = 0`, `package var latestBriefByCacheKey: [String: AttachmentAiBrief] = [:]`, and `package func publishBrief(_ brief: AttachmentAiBrief, itemId: String, language: String)`.
2. Update `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView.swift`:
   - After live AI or `--demo` brief generation succeeds in `loadOrGenerateBrief`, call `AttachmentAiStudioCacheBus.shared.publishBrief(brief, itemId: item.id, language: lang)`.
3. Update `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioCardView.swift`:
   - Observe `AttachmentAiStudioCacheBus.shared.briefUpdateRevision` via `.onChange(of:)` and immediately update `self.brief` + `self.isFromCache = true` when the published dictionary contains `AttachmentAiStudioEngine.briefCacheKey(itemId: item.id, language: preferredLanguage.rawValue)`.

### 4. Progressive Multi-Chunk Long-Document Translation in Attachment AI Studio
1. Create `apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioEngine+Chunking.swift`:
   - Add `AttachmentTranslationChunk` and `AttachmentChunkedPlan` (`public`, `Sendable`, `Equatable`).
   - Add `AttachmentAiStudioEngine.planChunkedTranslation(_ rawText: String, maxParagraphs: Int = 84, maxTotalChars: Int = 36_000, chunkMaxParagraphs: Int = 18, chunkMaxChars: Int = 8_000) -> AttachmentChunkedPlan` reusing `splitIntoParagraphs` with expanded ceiling (detecting `wasTruncated` by comparing against a `+1` probe or raw paragraph/char length) and partitioning paragraphs into sequential chunks respecting both `chunkMaxParagraphs` and `chunkMaxChars`.
   - Add `AttachmentAiStudioEngine.mergeTranslatedChunk(into currentParagraphs: [AttachmentBilingualParagraph], chunk: AttachmentTranslationChunk, translatedBody: String) -> [AttachmentBilingualParagraph]` calling `decodeTranslatedSegments` and updating the `[chunk.startParagraphIndex ..< chunk.startParagraphIndex + chunk.paragraphs.count]` slice safely.
2. Create `apple/Sources/PlumeAttachmentsUI/Views/AttachmentAiStudioSheetView+ChunkedTranslation.swift` and wire it cleanly from `AttachmentAiStudioSheetView.swift` (keeping `AttachmentAiStudioSheetView.swift <= 760` lines; change only necessary `@State` properties from `private` to `internal` so the sibling extension can access them):
   - Add chunk progress state (`activeChunkIndex`, `totalChunks`, `translatedParagraphCount`, `chunkTranslationWasTruncated`, `translationTask: Task<Void, Never>?`) and cancel `translationTask` in `.onDisappear`.
   - Translate chunk-by-chunk, updating `bilingualDoc` after each chunk so translated paragraphs appear progressively without waiting for the entire long document.
   - Support a compact progress strip with a **Stop** button (`cancelChunkedTranslation()`) that halts remaining chunks while retaining already-translated paragraphs; cache the complete document to `att_tr:<itemId>:<lang>` upon full completion.
   - Ensure `--demo` mode runs through the chunk loop deterministically.
   - Add matching EN & ZH-Hans strings to `apple/Sources/PlumeAttachmentsKit/AttachmentAiStudioL10n.swift` for chunk progress (`att_ai.bilingual.chunk_progress`), stop button (`att_ai.action.stop`), stopped notice (`att_ai.bilingual.chunk_stopped`), and truncation footnote (`att_ai.bilingual.truncated_note`).

## Constraints & Zero-Compile Delivery Contract
- **极速零编译模式（必须严格遵守）**：**严禁编写单元测试、严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**。全仓编译、行数红线与实景 AI/UI 验收将在集中验收轮统一执行。
- 工人交付前须人工逐文件核对：
  1. Swift 6 `Sendable` / `@MainActor` / `public` / `package` / `internal` 访问控制与 `import` 完整无缺；
  2. 所有新增与改动 `.swift` 文件严格控制 **≤ 800 行**；
  3. `NewsletterAiL10n.swift` 与 `AttachmentAiStudioL10n.swift` 中新增键 EN / ZH-Hans 100% 对称、占位符格式一致（如 `%lld`）；
  4. `--demo` 模式下通讯跨刊缓存、筛选切换保留卡片 AI 状态、附件 Sheet↔Card 同步及分块翻译进度条均逻辑闭环、无假按钮或占位符。
- 完成后直接按流式交付契约提交打包。