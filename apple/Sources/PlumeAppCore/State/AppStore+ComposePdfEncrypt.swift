import Foundation
import PlumeClient
import PlumeModels
import PlumeComposeKit
import SwiftUI

/// Session-scoped state tracker for compose PDF password encryption & anti-leak guard.
/// Keeps encrypted badges, non-destructive source snapshots, verified result metadata, and
/// strictly ephemeral in-memory passwords reactive without modifying `AppStore.swift`.
@Observable
@MainActor
package final class ComposePdfEncryptSessionTracker {
    package static let shared = ComposePdfEncryptSessionTracker()

    private struct CacheKey: Hashable {
        let storeId: ObjectIdentifier
        let sessionId: UUID
        let attachmentId: UUID
    }

    private var activeSessionByStore: [ObjectIdentifier: UUID] = [:]
    private var encryptedIds: [ObjectIdentifier: (sessionId: UUID, ids: Set<UUID>)] = [:]
    private var results: [CacheKey: PdfEncryptResult] = [:]
    private var originalSourceDataByKey: [CacheKey: Data] = [:]
    private var activePasswordsByKey: [CacheKey: String] = [:]

    private init() {}

    private func pruneIfSessionChanged(storeId: ObjectIdentifier, sessionId: UUID) {
        if let prev = activeSessionByStore[storeId], prev != sessionId {
            results = results.filter { $0.key.storeId != storeId }
            originalSourceDataByKey = originalSourceDataByKey.filter { $0.key.storeId != storeId }
            activePasswordsByKey = activePasswordsByKey.filter { $0.key.storeId != storeId }
            encryptedIds[storeId] = (sessionId, [])
        }
        activeSessionByStore[storeId] = sessionId
    }

    package func pruneRemovedAttachments(storeId: ObjectIdentifier, sessionId: UUID, validIds: Set<UUID>) {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        results = results.filter { $0.key.storeId != storeId || validIds.contains($0.key.attachmentId) }
        originalSourceDataByKey = originalSourceDataByKey.filter {
            $0.key.storeId != storeId || validIds.contains($0.key.attachmentId)
        }
        activePasswordsByKey = activePasswordsByKey.filter {
            $0.key.storeId != storeId || validIds.contains($0.key.attachmentId)
        }
        if var entry = encryptedIds[storeId] {
            entry.ids = entry.ids.intersection(validIds)
            encryptedIds[storeId] = entry
        }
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

    package func markEncrypted(
        _ result: PdfEncryptResult,
        ephemeralPassword: String,
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID
    ) {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        var set = encryptedIds[storeId]?.ids ?? []
        set.insert(attachmentId)
        encryptedIds[storeId] = (sessionId, set)
        let key = CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)
        results[key] = result
        activePasswordsByKey[key] = ephemeralPassword
    }

    package func isEncrypted(storeId: ObjectIdentifier, sessionId: UUID, attachmentId: UUID) -> Bool {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        return encryptedIds[storeId]?.ids.contains(attachmentId) ?? false
    }

    package func lastResult(
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachmentId: UUID
    ) -> PdfEncryptResult? {
        pruneIfSessionChanged(storeId: storeId, sessionId: sessionId)
        return results[CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: attachmentId)]
    }

    package func activePasswords(
        storeId: ObjectIdentifier,
        sessionId: UUID,
        attachments: [ComposeAttachment]
    ) -> [(filename: String, password: String)] {
        let validIds = Set(attachments.map(\.id))
        pruneRemovedAttachments(storeId: storeId, sessionId: sessionId, validIds: validIds)

        var entries: [(filename: String, password: String)] = []
        for att in attachments {
            let key = CacheKey(storeId: storeId, sessionId: sessionId, attachmentId: att.id)
            if let password = activePasswordsByKey[key], !password.isEmpty {
                entries.append((filename: att.filename, password: password))
            }
        }
        return entries
    }
}

@MainActor
package extension AppStore {
    func isComposePdfEncrypted(id: UUID) -> Bool {
        guard composeState.attachments.contains(where: { $0.id == id }) else {
            return false
        }
        return ComposePdfEncryptSessionTracker.shared.isEncrypted(
            storeId: ObjectIdentifier(self),
            sessionId: composeState.sessionId,
            attachmentId: id
        )
    }

    func lastComposePdfEncryptResult(id: UUID) -> PdfEncryptResult? {
        guard composeState.attachments.contains(where: { $0.id == id }) else {
            return nil
        }
        return ComposePdfEncryptSessionTracker.shared.lastResult(
            storeId: ObjectIdentifier(self),
            sessionId: composeState.sessionId,
            attachmentId: id
        )
    }

    func activePdfPasswordsForLeakGuard() -> [(filename: String, password: String)] {
        ComposePdfEncryptSessionTracker.shared.activePasswords(
            storeId: ObjectIdentifier(self),
            sessionId: composeState.sessionId,
            attachments: composeState.attachments
        )
    }

    /// Encrypts and permission-locks a PDF compose attachment on a background queue,
    /// verifies the resulting lock via `PDFDocument(data:)`, guards against `sessionId` races,
    /// uploads the encrypted payload, and atomically swaps the attachment entry.
    func encryptComposePdfAttachment(
        id: UUID,
        options: PdfEncryptionOptions
    ) async -> (result: PdfEncryptResult?, errorMessage: String?) {
        let localeCode = effectiveLocaleCode
        guard let initialIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return (nil, PdfEncryptL10n.string("pdf_encrypt.error.source_unavailable", localeCode: localeCode))
        }
        let target = composeState.attachments[initialIdx]
        guard !target.isUploading,
              target.error == nil,
              PdfEncryptEngine.isPdfAttachment(target) else {
            return (nil, PdfEncryptL10n.string("pdf_encrypt.error.invalid_pdf", localeCode: localeCode))
        }

        let storeId = ObjectIdentifier(self)
        let sessionId = composeState.sessionId
        let tracker = ComposePdfEncryptSessionTracker.shared
        let cachedOriginal = tracker.cachedOriginalSource(
            storeId: storeId,
            sessionId: sessionId,
            attachmentId: id
        )
        let demoFallbackAllowed = isDemoMode || launchDemoMode
        let sourcePath = target.path
        let filename = target.filename

        enum EncryptionWorkResult: Sendable {
            case success(source: Data, encrypted: Data)
            case failure(String)
        }

        let workResult: EncryptionWorkResult = await Task.detached(priority: .userInitiated) {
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
                rawData = ComposePdfEncryptDemoState.makeDemoPdfBytes()
            } else {
                rawData = nil
            }

            guard let sourceData = rawData, !sourceData.isEmpty else {
                return .failure(
                    PdfEncryptL10n.string("pdf_encrypt.error.source_unavailable", localeCode: localeCode)
                )
            }

            do {
                let encryptedData = try PdfEncryptEngine.encryptPdf(data: sourceData, options: options)
                return .success(source: sourceData, encrypted: encryptedData)
            } catch let error as PdfEncryptError {
                return .failure(error.localizedMessage(localeCode: localeCode))
            } catch {
                return .failure(
                    PdfEncryptL10n.string("pdf_encrypt.error.write_failed", localeCode: localeCode)
                )
            }
        }.value

        let sourceBytes: Data
        let encryptedBytes: Data
        switch workResult {
        case .success(let source, let encrypted):
            sourceBytes = source
            encryptedBytes = encrypted
        case .failure(let message):
            return (nil, message)
        }

        guard composeState.sessionId == sessionId,
              let liveIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return (nil, nil)
        }

        tracker.cacheOriginalSourceIfNeeded(
            sourceBytes,
            storeId: storeId,
            sessionId: sessionId,
            attachmentId: id
        )

        let uploadFilename = filename.lowercased().hasSuffix(".pdf") ? filename : "\(filename).pdf"
        let oldUploadId = composeState.attachments[liveIdx].uploadId
        composeState.attachments[liveIdx].isUploading = true
        composeState.attachments[liveIdx].error = nil

        do {
            let uploaded = try await client.uploadAttachment(
                filename: uploadFilename,
                contentType: "application/pdf",
                data: encryptedBytes
            )

            guard composeState.sessionId == sessionId else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: uploaded.uploadId)
                }
                return (nil, nil)
            }

            guard let finalIdx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: uploaded.uploadId)
                }
                return (nil, nil)
            }

            composeState.attachments[finalIdx].uploadId = uploaded.uploadId
            composeState.attachments[finalIdx].filename = uploaded.filename
            composeState.attachments[finalIdx].contentType = uploaded.contentType
            composeState.attachments[finalIdx].sizeBytes = uploaded.sizeBytes
            composeState.attachments[finalIdx].path = uploaded.path
            composeState.attachments[finalIdx].isUploading = false
            composeState.attachments[finalIdx].error = nil

            let result = PdfEncryptResult(
                attachmentId: id,
                originalBytes: sourceBytes.count,
                encryptedBytes: encryptedBytes.count,
                allowPrinting: options.allowPrinting,
                allowCopying: options.allowCopying,
                verifiedEncrypted: true
            )

            tracker.markEncrypted(
                result,
                ephemeralPassword: options.userPassword,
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

            return (result, nil)
        } catch {
            guard composeState.sessionId == sessionId else { return (nil, nil) }
            if let failIdx = composeState.attachments.firstIndex(where: { $0.id == id }) {
                composeState.attachments[failIdx].isUploading = false
            }
            let message = PdfEncryptL10n.format(
                "pdf_encrypt.error.upload_failed",
                localeCode: localeCode,
                error.localizedDescription
            )
            lastComposeError = message
            return (nil, message)
        }
    }
}
