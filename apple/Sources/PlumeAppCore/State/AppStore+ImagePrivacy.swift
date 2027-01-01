import Foundation
import PlumeClient
import PlumeModels
import PlumeComposeKit
import SwiftUI

/// Session-scoped state tracker for compose attachment image privacy inspection and scrubbing,
/// keeping cleaned badges and optimization summaries reactive without mutating `AppStore.swift`.
@Observable
@MainActor
package final class ComposeImagePrivacySessionTracker {
    package static let shared = ComposeImagePrivacySessionTracker()

    private struct CacheKey: Hashable {
        let storeId: ObjectIdentifier
        let sessionId: UUID
        let attachmentId: UUID
    }

    private struct CachedSummary {
        let path: String
        let byteSize: Int
        let summary: ImagePrivacyMetadataSummary
    }

    private var activeSessionByStore: [ObjectIdentifier: UUID] = [:]
    private var summaries: [CacheKey: CachedSummary] = [:]
    private var cleanedIds: [ObjectIdentifier: (sessionId: UUID, ids: Set<UUID>)] = [:]
    private var results: [CacheKey: ImageOptimizationResult] = [:]

    private init() {}

    private func pruneIfSessionChanged(storeId: ObjectIdentifier, sessionId: UUID) {
        if let prev = activeSessionByStore[storeId], prev != sessionId {
            summaries = summaries.filter { $0.key.storeId != storeId }
            results = results.filter { $0.key.storeId != storeId }
            cleanedIds[storeId] = (sessionId, [])
        }
        activeSessionByStore[storeId] = sessionId
    }

    package func cachedSummary(
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachment: ComposeAttachment
    ) -> ImagePrivacyMetadataSummary? {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        let key = CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachment.id)
        guard let cached = summaries[key],
              cached.path == (attachment.path ?? ""),
              cached.byteSize == attachment.sizeBytes else {
            return nil
        }
        return cached.summary
    }

    package func storeSummary(
        _ summary: ImagePrivacyMetadataSummary,
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachment: ComposeAttachment
    ) {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        let key = CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachment.id)
        summaries[key] = CachedSummary(
            path: attachment.path ?? "",
            byteSize: attachment.sizeBytes,
            summary: summary
        )
    }

    package func markCleaned(
        _ result: ImageOptimizationResult,
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID,
        updatedPath: String,
        updatedByteSize: Int
    ) {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        var set = cleanedIds[storeId]?.ids ?? []
        set.insert(attachmentId)
        cleanedIds[storeId] = (sessionId, set)

        let key = CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)
        results[key] = result
        summaries[key] = CachedSummary(
            path: updatedPath,
            byteSize: updatedByteSize,
            summary: result.after
        )
    }

    package func isCleaned(storeId: ObjectIdentifier, sessionId: UUID, attachmentId: UUID) -> Bool {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        return cleanedIds[storeId]?.ids.contains(attachmentId) ?? false
    }

    package func lastResult(
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID
    ) -> ImageOptimizationResult? {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        return results[CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)]
    }
}

@MainActor
package extension AppStore {
    /// Returns cached or freshly inspected metadata for a supported compose image attachment.
    func imagePrivacySummary(for attachment: ComposeAttachment) -> ImagePrivacyMetadataSummary? {
        guard ImagePrivacyHelper.isImageAttachment(attachment) else {
            return nil
        }

        let tracker = ComposeImagePrivacySessionTracker.shared
        let storeId = ObjectIdentifier(self)
        let sessionId = composeState.sessionId

        if let cached = tracker.cachedSummary(storeId: storeId, sessionId: sessionId, attachment: attachment) {
            return cached
        }

        if let path = attachment.path,
           !path.isEmpty,
           FileManager.default.isReadableFile(atPath: path) {
            let summary = ComposeImagePrivacyEngine.inspect(fileURL: URL(fileURLWithPath: path))
            if summary.isSupportedImage {
                tracker.storeSummary(summary, storeId: storeId, sessionId: sessionId, attachment: attachment)
                return summary
            }
        }

        if isDemoMode || launchDemoMode {
            let demoSummary = ComposeImagePrivacyEngine.inspect(
                data: ComposeImagePrivacyEngine.makeDemoImageWithGPS(),
                filename: attachment.filename
            )
            tracker.storeSummary(demoSummary, storeId: storeId, sessionId: sessionId, attachment: attachment)
            return demoSummary
        }

        let cleaned = tracker.isCleaned(storeId: storeId, sessionId: sessionId, attachmentId: attachment.id)
        let fallback = ImagePrivacyMetadataSummary(
            isSupportedImage: true,
            formatIdentifier: "",
            pixelWidth: 0,
            pixelHeight: 0,
            byteSize: attachment.sizeBytes,
            hasGps: false,
            gpsSummary: nil,
            cameraModel: nil,
            captureTimestamp: nil,
            sensitiveTagCount: 0,
            isAlreadyCleaned: cleaned
        )
        tracker.storeSummary(fallback, storeId: storeId, sessionId: sessionId, attachment: attachment)
        return fallback
    }

    func isComposeImagePrivacyCleaned(id: UUID) -> Bool {
        ComposeImagePrivacySessionTracker.shared.isCleaned(
            storeId: ObjectIdentifier(self),
            sessionId: composeState.sessionId,
            attachmentId: id
        )
    }

    func lastComposeImageOptimizationResult(id: UUID) -> ImageOptimizationResult? {
        ComposeImagePrivacySessionTracker.shared.lastResult(
            storeId: ObjectIdentifier(self),
            sessionId: composeState.sessionId,
            attachmentId: id
        )
    }

    /// Scrubs metadata and optionally resizes/recompresses a compose image attachment, then
    /// uploads the clean bytes and atomically replaces the attachment entry in `composeState`.
    @discardableResult
    func optimizeComposeAttachment(
        id: UUID,
        options: ImagePrivacyOptions = ImagePrivacyOptions()
    ) async -> ImageOptimizationResult? {
        guard let initialIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        let target = composeState.attachments[initialIdx]
        guard !target.isUploading,
              target.error == nil,
              ImagePrivacyHelper.isImageAttachment(target) else {
            return nil
        }

        let sessionId = composeState.sessionId
        let demoFallbackAllowed = isDemoMode || launchDemoMode
        let sourcePath = target.path
        let filename = target.filename
        let contentType = target.contentType

        let optimized: ImageOptimizationResult? = await Task.detached(priority: .userInitiated) {
            let sourceData: Data?
            if let sourcePath,
               !sourcePath.isEmpty,
               FileManager.default.isReadableFile(atPath: sourcePath),
               let fileData = try? Data(contentsOf: URL(fileURLWithPath: sourcePath)),
               !fileData.isEmpty {
                sourceData = fileData
            } else if demoFallbackAllowed {
                sourceData = ComposeImagePrivacyEngine.makeDemoImageWithGPS()
            } else {
                sourceData = nil
            }

            guard let data = sourceData else { return nil }
            return ComposeImagePrivacyEngine.scrubAndOptimize(
                data: data,
                filename: filename,
                contentType: contentType,
                options: options
            )
        }.value

        guard let result = optimized,
              composeState.sessionId == sessionId,
              let liveIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return nil
        }

        let oldUploadId = composeState.attachments[liveIdx].uploadId
        composeState.attachments[liveIdx].isUploading = true
        composeState.attachments[liveIdx].error = nil

        do {
            let uploaded = try await client.uploadAttachment(
                filename: result.filename,
                contentType: result.contentType,
                data: result.data
            )

            guard composeState.sessionId == sessionId else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: uploaded.uploadId)
                }
                return nil
            }

            guard let finalIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: uploaded.uploadId)
                }
                return nil
            }

            composeState.attachments[finalIdx].uploadId = uploaded.uploadId
            composeState.attachments[finalIdx].filename = uploaded.filename
            composeState.attachments[finalIdx].contentType = uploaded.contentType
            composeState.attachments[finalIdx].sizeBytes = uploaded.sizeBytes
            composeState.attachments[finalIdx].path = uploaded.path
            composeState.attachments[finalIdx].isUploading = false
            composeState.attachments[finalIdx].error = nil

            ComposeImagePrivacySessionTracker.shared.markCleaned(
                result,
                storeId: ObjectIdentifier(self),
                sessionId: sessionId,
                attachmentId: id,
                updatedPath: uploaded.path,
                updatedByteSize: uploaded.sizeBytes
            )

            if let oldUploadId,
               !oldUploadId.isEmpty,
               oldUploadId != uploaded.uploadId,
               !sentDraftCache.values.contains(where: { $0.attachments.contains(where: { $0.uploadId == oldUploadId }) }) {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: oldUploadId)
                }
            }

            return result
        } catch {
            guard composeState.sessionId == sessionId else { return nil }
            if let failIdx = composeState.attachments.firstIndex(where: { $0.id == id }) {
                composeState.attachments[failIdx].isUploading = false
            }
            lastComposeError = error.localizedDescription
            return nil
        }
    }

    /// Sequentially scrubs and optimizes all eligible image attachments in the current compose session.
    @discardableResult
    func optimizeAllComposeImages(
        options: ImagePrivacyOptions = ImagePrivacyOptions()
    ) async -> (processed: Int, savedBytes: Int) {
        let sessionId = composeState.sessionId
        let candidateIds = composeState.attachments
            .filter { ImagePrivacyHelper.isImageAttachment($0) && !$0.isUploading && $0.error == nil }
            .map(\.id)

        var processed = 0
        var savedBytes = 0

        for id in candidateIds {
            guard composeState.sessionId == sessionId else { break }
            if let res = await optimizeComposeAttachment(id: id, options: options) {
                processed += 1
                savedBytes += res.savedBytes
            }
        }

        return (processed, savedBytes)
    }
}
