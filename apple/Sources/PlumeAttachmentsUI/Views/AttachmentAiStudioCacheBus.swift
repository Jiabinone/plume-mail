import Foundation
import Observation
import PlumeAttachmentsKit

/// Lightweight in-memory notification bus syncing newly generated Attachment AI briefs
/// from `AttachmentAiStudioSheetView` back to `AttachmentAiStudioCardView` in real time.
@MainActor
@Observable
package final class AttachmentAiStudioCacheBus {
    package static let shared = AttachmentAiStudioCacheBus()

    package var briefUpdateRevision: Int = 0
    package var latestBriefByCacheKey: [String: AttachmentAiBrief] = [:]

    private init() {}

    package func publishBrief(_ brief: AttachmentAiBrief, itemId: String, language: String) {
        let key = AttachmentAiStudioEngine.briefCacheKey(itemId: itemId, language: language)
        latestBriefByCacheKey[key] = brief
        briefUpdateRevision &+= 1
    }
}
