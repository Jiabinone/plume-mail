import Foundation
import PlumeClient
import PlumeModels
import PlumeComposeKit
import SwiftUI

/// Session-scoped state tracker for compose attachment confidential watermarking,
/// keeping applied badges, non-destructive source snapshots, and result summaries reactive
/// without modifying `AppStore.swift`.
@Observable
@MainActor
package final class ComposeWatermarkSessionTracker {
    package static let shared = ComposeWatermarkSessionTracker()

    private struct CacheKey: Hashable {
        let storeId: ObjectIdentifier
        let sessionId: UUID
        let attachmentId: UUID
    }

    private var activeSessionByStore: [ObjectIdentifier: UUID] = [:]
    private var watermarkedIds: [ObjectIdentifier: (sessionId: UUID, ids: Set<UUID>)] = [:]
    private var results: [CacheKey: WatermarkResult] = [:]
    private var originalSourceDataByKey: [CacheKey: Data] = [:]

    private init() {}

    private func pruneIfSessionChanged(storeId: ObjectIdentifier, sessionId: UUID) {
        if let prev = activeSessionByStore[storeId], prev != sessionId {
            results = results.filter { $0.key.storeId != storeId }
            originalSourceDataByKey = originalSourceDataByKey.filter { $0.key.storeId != storeId }
            watermarkedIds[storeId] = (sessionId, [])
        }
        activeSessionByStore[storeId] = sessionId
    }

    package func cacheOriginalSourceIfNeeded(
        _ data: Data,
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID
    ) {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        let key = CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)
        if originalSourceDataByKey[key] == nil, !data.isEmpty {
            originalSourceDataByKey[key] = data
        }
    }

    package func cachedOriginalSource(
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID
    ) -> Data? {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        return originalSourceDataByKey[CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)]
    }

    package func markWatermarked(
        _ result: WatermarkResult,
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID
    ) {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        var set = watermarkedIds[storeId]?.ids ?? []
        set.insert(attachmentId)
        watermarkedIds[storeId] = (sessionId, set)
        results[CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)] = result
    }

    package func isWatermarked(storeId: ObjectIdentifier, sessionId: UUID, attachmentId: UUID) -> Bool {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        return watermarkedIds[storeId]?.ids.contains(attachmentId) ?? false
    }

    package func lastResult(
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID
    ) -> WatermarkResult? {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        return results[CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)]
    }
}

@MainActor
package extension AppStore {
    /// Extracts the primary recipient email address from the compose `To` field for provenance stamping.
    func watermarkRecipientHint() -> String? {
        ComposeWatermarkHelper.extractFirstRecipientHint(from: composeState.to)
    }

    func isComposeAttachmentWatermarked(id: UUID) -> Bool {
        ComposeWatermarkSessionTracker.shared.isWatermarked(
            storeId: ObjectIdentifier(self),
            sessionId: composeState.sessionId,
            attachmentId: id
        )
    }

    func lastComposeWatermarkResult(id: UUID) -> WatermarkResult? {
        ComposeWatermarkSessionTracker.shared.lastResult(
            storeId: ObjectIdentifier(self),
            sessionId: composeState.sessionId,
            attachmentId: id
        )
    }

    /// Resolves source bytes for live watermark preview without mutating attachment state.
    func watermarkSourceData(for attachment: ComposeAttachment) -> Data? {
        let storeId = ObjectIdentifier(self)
        let sessionId = composeState.sessionId
        let tracker = ComposeWatermarkSessionTracker.shared

        if let cached = tracker.cachedOriginalSource(
            storeId: storeId,
            sessionId: sessionId,
            attachmentId: attachment.id
        ) {
            return cached
        }

        if let path = attachment.path,
           !path.isEmpty,
           FileManager.default.isReadableFile(atPath: path),
           let diskData = try? Data(contentsOf: URL(fileURLWithPath: path)),
           !diskData.isEmpty {
            tracker.cacheOriginalSourceIfNeeded(
                diskData,
                storeId: storeId,
                sessionId: sessionId,
                attachmentId: attachment.id
            )
            return diskData
        }

        if isDemoMode || launchDemoMode {
            if ComposeWatermarkHelper.isPDFAttachment(attachment) {
                return ComposeWatermarkEngine.makeDemoConfidentialPDF()
            }
            if ComposeWatermarkHelper.isImageAttachment(attachment) {
                return ComposeImagePrivacyEngine.makeDemoImageWithGPS()
            }
        }

        return nil
    }

    /// Renders a confidential watermark onto a PDF or image compose attachment on a background queue,
    /// verifies `composeState.sessionId` stability, uploads the new bytes, and atomically replaces the item.
    @discardableResult
    func applyWatermarkToComposeAttachment(
        id: UUID,
        options: WatermarkOptions = WatermarkOptions()
    ) async -> WatermarkResult? {
        guard let initialIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        let target = composeState.attachments[initialIdx]
        guard !target.isUploading,
              target.error == nil,
              ComposeWatermarkHelper.isWatermarkSupported(target) else {
            return nil
        }

        let storeId = ObjectIdentifier(self)
        let sessionId = composeState.sessionId
        let tracker = ComposeWatermarkSessionTracker.shared
        let cachedOriginal = tracker.cachedOriginalSource(
            storeId: storeId,
            sessionId: sessionId,
            attachmentId: id
        )
        let demoFallbackAllowed = isDemoMode || launchDemoMode
        let sourcePath = target.path
        let filename = target.filename
        let contentType = target.contentType
        let isPDF = ComposeWatermarkHelper.isPDFAttachment(target)
        let recipientHint = watermarkRecipientHint()
        let localeCode = effectiveLocaleCode

        let sourceBytesAndWatermark: (source: Data, result: WatermarkResult)? =
            await Task.detached(priority: .userInitiated) {
                let rawData: Data?
                if let cachedOriginal, !cachedOriginal.isEmpty {
                    rawData = cachedOriginal
                } else if let sourcePath,
                          !sourcePath.isEmpty,
                          FileManager.default.isReadableFile(atPath: sourcePath),
                          let fileData = try? Data(contentsOf: URL(fileURLWithPath: sourcePath)),
                          !fileData.isEmpty {
                    rawData = fileData
                } else if demoFallbackAllowed {
                    rawData = isPDF
                        ? ComposeWatermarkEngine.makeDemoConfidentialPDF()
                        : ComposeImagePrivacyEngine.makeDemoImageWithGPS()
                } else {
                    rawData = nil
                }

                guard let data = rawData else { return nil }
                guard let result = ComposeWatermarkEngine.apply(
                    data: data,
                    filename: filename,
                    contentType: contentType,
                    options: options,
                    recipientHint: recipientHint,
                    date: Date(),
                    localeCode: localeCode
                ) else {
                    return nil
                }
                return (data, result)
            }.value

        guard let (sourceBytes, result) = sourceBytesAndWatermark,
              composeState.sessionId == sessionId,
              let liveIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return nil
        }

        tracker.cacheOriginalSourceIfNeeded(
            sourceBytes,
            storeId: storeId,
            sessionId: sessionId,
            attachmentId: id
        )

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

            tracker.markWatermarked(
                result,
                storeId: storeId,
                sessionId: sessionId,
                attachmentId: id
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
}
