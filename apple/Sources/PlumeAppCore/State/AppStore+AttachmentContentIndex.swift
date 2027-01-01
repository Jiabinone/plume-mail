import AppKit
import Foundation
import Observation
import PlumeClient
import PlumeModels
import PlumeAttachmentsKit

@MainActor
@Observable
package final class AttachmentContentIndexRuntime {
    package static let visionOcrDefaultsKey = "plume.attachment_index.vision_ocr_enabled"

    package var includeAttachmentContentSearch: Bool = true
    package var isVisionOCREnabled: Bool = true
    package var revision: Int = 0
    package var isIndexing: Bool = false
    package var indexedDone: Int = 0
    package var indexedTotal: Int = 0
    package var baseCatalogItems: [IndexedAttachmentItem] = []

    @ObservationIgnored
    package var activeBatchTask: Task<Void, Never>?

    @ObservationIgnored
    private var store: AttachmentContentIndexStore?

    @ObservationIgnored
    private var configuredDemoMode: Bool?

    @ObservationIgnored
    private var didLoadVisionOcrPreference: Bool = false

    package func resolvedVisionOCREnabled(isDemoMode: Bool) -> Bool {
        if isDemoMode {
            return isVisionOCREnabled
        }
        if !didLoadVisionOcrPreference {
            isVisionOCREnabled = UserDefaults.standard.object(forKey: Self.visionOcrDefaultsKey) as? Bool ?? true
            didLoadVisionOcrPreference = true
        }
        return isVisionOCREnabled
    }

    package func setVisionOCREnabled(_ enabled: Bool, isDemoMode: Bool) {
        isVisionOCREnabled = enabled
        didLoadVisionOcrPreference = true
        if !isDemoMode {
            UserDefaults.standard.set(enabled, forKey: Self.visionOcrDefaultsKey)
        }
        revision &+= 1
    }

    package func resolvedStore(isDemoMode: Bool) -> AttachmentContentIndexStore {
        if let store, configuredDemoMode == isDemoMode {
            return store
        }
        let url = AttachmentContentIndexStore.defaultStorageURL(isDemoMode: isDemoMode)
        let created = AttachmentContentIndexStore(storageURL: url)
        self.store = created
        self.configuredDemoMode = isDemoMode
        return created
    }
}

@MainActor
private enum AttachmentContentRuntimeRegistry {
    static let table = NSMapTable<AppStore, AttachmentContentIndexRuntime>.weakToStrongObjects()

    static func runtime(for store: AppStore) -> AttachmentContentIndexRuntime {
        if let existing = table.object(forKey: store) {
            return existing
        }
        let created = AttachmentContentIndexRuntime()
        table.setObject(created, forKey: store)
        return created
    }
}

package extension AppStore {
    var isAttachmentDemoActive: Bool {
        isDemoMode || launchDemoMode
    }

    var attachmentContentRuntime: AttachmentContentIndexRuntime {
        AttachmentContentRuntimeRegistry.runtime(for: self)
    }

    var includeAttachmentContentSearch: Bool {
        get { attachmentContentRuntime.includeAttachmentContentSearch }
        set {
            guard attachmentContentRuntime.includeAttachmentContentSearch != newValue else { return }
            attachmentContentRuntime.includeAttachmentContentSearch = newValue
            attachmentContentRuntime.revision &+= 1
        }
    }

    var isVisionOCREnabled: Bool {
        get {
            _ = attachmentContentRuntime.revision
            return attachmentContentRuntime.resolvedVisionOCREnabled(isDemoMode: isAttachmentDemoActive)
        }
        set {
            let current = attachmentContentRuntime.resolvedVisionOCREnabled(isDemoMode: isAttachmentDemoActive)
            guard current != newValue else { return }
            attachmentContentRuntime.setVisionOCREnabled(newValue, isDemoMode: isAttachmentDemoActive)
        }
    }

    var isIndexingAttachmentContents: Bool {
        attachmentContentRuntime.isIndexing
    }

    var attachmentIndexingProgress: (done: Int, total: Int) {
        (attachmentContentRuntime.indexedDone, attachmentContentRuntime.indexedTotal)
    }

    var attachmentContentIndexStats: AttachmentIndexStats {
        _ = attachmentContentRuntime.revision
        let indexStore = attachmentContentRuntime.resolvedStore(isDemoMode: isAttachmentDemoActive)
        return indexStore.stats()
    }

    func attachmentContentRecord(for itemId: String) -> AttachmentContentRecord? {
        _ = attachmentContentRuntime.revision
        let indexStore = attachmentContentRuntime.resolvedStore(isDemoMode: isAttachmentDemoActive)
        return indexStore.record(for: itemId)
    }

    func matchedContentSnippet(for itemId: String, query: String) -> AttachmentContentMatch? {
        _ = attachmentContentRuntime.revision
        guard includeAttachmentContentSearch else { return nil }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let indexStore = attachmentContentRuntime.resolvedStore(isDemoMode: isAttachmentDemoActive)
        guard let match = indexStore.search(query: trimmed, among: Set([itemId]))[itemId] else {
            return nil
        }
        let record = indexStore.record(for: itemId)
        return match.withProvenance(
            extractionMethod: record?.extractionMethod,
            ocrPageCount: record?.ocrPageCount
        )
    }

    func seedDemoAttachmentContentIfNeeded(items: [IndexedAttachmentItem]) {
        guard isAttachmentDemoActive, !items.isEmpty else { return }
        let indexStore = attachmentContentRuntime.resolvedStore(isDemoMode: true)
        let seeded = indexStore.seedDemoExcerptsIfEmpty(for: items, isDemoMode: true)
        var enriched = false

        for item in items {
            guard var record = indexStore.record(for: item.id),
                  record.extractionMethod == nil else {
                continue
            }
            let lowerName = item.filename.lowercased()
            if AttachmentVisionOCR.isImageSupported(filename: item.filename, contentType: item.contentType) {
                if record.extractedText.contains("Demo indexed document for") {
                    let ocrText = """
                    Plume Mail Studio — App Icon & Visual Asset (Apple Vision OCR)
                    Preview: macOS 15 Liquid Glass Icon | 1024×1024 PNG
                    Reference: INV-2026-4419 | 差旅报销与视觉素材归档示例
                    """
                    record.extractedText = ocrText
                    record.characterCount = ocrText.count
                }
                record.extractionMethod = .visionOCR
                record.ocrPageCount = nil
                indexStore.upsert(record)
                enriched = true
            } else if item.partId == "cloudops-invoice-pdf" || lowerName.contains("cloudops") {
                record.extractionMethod = .visionOCR
                record.ocrPageCount = record.pageCount ?? 2
                indexStore.upsert(record)
                enriched = true
            } else {
                record.extractionMethod = .nativeText
                indexStore.upsert(record)
                enriched = true
            }
        }

        if enriched {
            indexStore.flush()
        }
        if seeded > 0 || enriched {
            attachmentContentRuntime.revision &+= 1
        }
    }

    func cacheBaseAttachmentCatalog(_ items: [IndexedAttachmentItem]) {
        attachmentContentRuntime.baseCatalogItems = items
        seedDemoAttachmentContentIfNeeded(items: items)
    }

    func refreshBaseAttachmentCatalogIfNeeded() async {
        guard includeAttachmentContentSearch else { return }
        let trimmed = attachmentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            cacheBaseAttachmentCatalog(indexedAttachments)
            return
        }
        do {
            let base = try await client.listAttachments(
                category: attachmentCategoryFilter,
                accountId: attachmentAccountFilter,
                query: nil,
                limit: 200,
                offset: 0
            )
            guard !Task.isCancelled else { return }
            cacheBaseAttachmentCatalog(base)
            attachmentContentRuntime.revision &+= 1
        } catch {
            // Non-fatal: continue with whatever items are already in memory.
        }
    }

    func combinedVisibleAttachments(query: String? = nil) -> [IndexedAttachmentItem] {
        let runtime = attachmentContentRuntime
        _ = runtime.revision

        let activeQuery = (query ?? attachmentSearchQuery).trimmingCharacters(in: .whitespacesAndNewlines)
        guard includeAttachmentContentSearch, !activeQuery.isEmpty else {
            return indexedAttachments
        }

        let catalogPool = mergedFilteredCatalogPool()
        seedDemoAttachmentContentIfNeeded(items: catalogPool)

        let indexStore = runtime.resolvedStore(isDemoMode: isAttachmentDemoActive)
        let candidateIds = Set(catalogPool.map(\.id))
        let contentMatches = indexStore.search(query: activeQuery, among: candidateIds)
        guard !contentMatches.isEmpty else {
            return indexedAttachments
        }

        var combined = indexedAttachments
        var seenIds = Set(combined.map(\.id))
        for item in catalogPool where contentMatches[item.id] != nil && !seenIds.contains(item.id) {
            seenIds.insert(item.id)
            combined.append(item)
        }
        return combined
    }

    func quickLookAndIndexAttachment(_ item: IndexedAttachmentItem) async {
        await quickLookAttachment(item)
        await indexAttachmentContent(for: item, force: false)
    }

    func indexAttachmentContent(for item: IndexedAttachmentItem, force: Bool = false) async {
        let runtime = attachmentContentRuntime
        let indexStore = runtime.resolvedStore(isDemoMode: isAttachmentDemoActive)

        if !force, let existing = indexStore.record(for: item.id),
           existing.status == .indexed || existing.status == .noText {
            return
        }

        let record = await extractContentRecord(for: item)
        indexStore.upsert(record)
        indexStore.flush()
        runtime.revision &+= 1
    }

    func startOrToggleBatchAttachmentContentIndexing() {
        let runtime = attachmentContentRuntime
        if runtime.isIndexing {
            cancelAttachmentContentIndexing()
            return
        }
        runtime.activeBatchTask = Task { [weak self] in
            await self?.indexVisibleAttachmentsBatch()
        }
    }

    func cancelAttachmentContentIndexing() {
        let runtime = attachmentContentRuntime
        runtime.activeBatchTask?.cancel()
        runtime.activeBatchTask = nil
        runtime.isIndexing = false
    }

    func indexVisibleAttachmentsBatch() async {
        let runtime = attachmentContentRuntime
        guard !runtime.isIndexing else { return }

        let indexStore = runtime.resolvedStore(isDemoMode: isAttachmentDemoActive)
        let visible = combinedVisibleAttachments()
        seedDemoAttachmentContentIfNeeded(items: visible)
        let ocrEnabled = isVisionOCREnabled

        let candidates = visible.filter { item in
            let safety = AttachmentSafetyAnalyzer.assess(
                filename: item.filename,
                contentType: item.contentType,
                sizeBytes: item.sizeBytes
            )
            guard safety.level != .highRisk else { return false }
            if !ocrEnabled && AttachmentVisionOCR.isImageSupported(filename: item.filename, contentType: item.contentType) {
                return false
            }
            guard AttachmentContentExtractor.isSupported(filename: item.filename, contentType: item.contentType) else {
                return false
            }
            guard item.sizeBytes <= UInt64(AttachmentContentLimits.maxInputBytes) else {
                return false
            }
            if let existing = indexStore.record(for: item.id) {
                return existing.status == .failed
            }
            return true
        }

        guard !candidates.isEmpty else {
            showActionToast(
                AttachmentContentIndexL10n.string(
                    "attachment_index.toast.batch_none",
                    localeCode: effectiveLocaleCode
                )
            )
            return
        }

        runtime.isIndexing = true
        runtime.indexedDone = 0
        runtime.indexedTotal = candidates.count
        defer {
            indexStore.flush()
            runtime.isIndexing = false
            runtime.activeBatchTask = nil
        }

        var nextIndex = 0
        var succeededOrProcessed = 0
        let maxConcurrency = 2

        await withTaskGroup(of: AttachmentContentRecord?.self) { group in
            let initialBatch = min(maxConcurrency, candidates.count)
            for _ in 0..<initialBatch {
                let item = candidates[nextIndex]
                nextIndex += 1
                group.addTask { [weak self] in
                    guard let self, !Task.isCancelled else { return nil }
                    return await self.extractContentRecord(for: item, enableVisionOCR: ocrEnabled)
                }
            }

            while let completedRecord = await group.next() {
                if Task.isCancelled {
                    group.cancelAll()
                    break
                }
                if let completedRecord {
                    indexStore.upsert(completedRecord)
                    succeededOrProcessed += 1
                }
                runtime.indexedDone = min(runtime.indexedTotal, runtime.indexedDone + 1)
                runtime.revision &+= 1

                if nextIndex < candidates.count && !Task.isCancelled {
                    let item = candidates[nextIndex]
                    nextIndex += 1
                    group.addTask { [weak self] in
                        guard let self, !Task.isCancelled else { return nil }
                        return await self.extractContentRecord(for: item, enableVisionOCR: ocrEnabled)
                    }
                }
            }
        }

        if !Task.isCancelled && succeededOrProcessed > 0 {
            showActionToast(
                AttachmentContentIndexL10n.format(
                    "attachment_index.toast.batch_done",
                    localeCode: effectiveLocaleCode,
                    Int64(succeededOrProcessed)
                )
            )
        }
    }

    func copyExtractedAttachmentText(for item: IndexedAttachmentItem) {
        guard let record = attachmentContentRecord(for: item.id),
              !record.extractedText.isEmpty else {
            return
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(record.extractedText, forType: .string)
        showActionToast(
            AttachmentContentIndexL10n.format(
                "attachment_index.toast.copied",
                localeCode: effectiveLocaleCode,
                Int64(record.extractedText.count)
            )
        )
    }

    // MARK: - Private Helpers

    private func mergedFilteredCatalogPool() -> [IndexedAttachmentItem] {
        var combined = indexedAttachments
        var seen = Set(combined.map(\.id))
        for item in attachmentContentRuntime.baseCatalogItems where !seen.contains(item.id) {
            if attachmentCategoryFilter != .all && item.category != attachmentCategoryFilter {
                continue
            }
            if let accountId = attachmentAccountFilter, item.accountId != accountId {
                continue
            }
            seen.insert(item.id)
            combined.append(item)
        }
        return combined
    }

    private func extractContentRecord(
        for item: IndexedAttachmentItem,
        enableVisionOCR: Bool? = nil
    ) async -> AttachmentContentRecord {
        let ocrEnabled = enableVisionOCR ?? isVisionOCREnabled
        let safety = AttachmentSafetyAnalyzer.assess(
            filename: item.filename,
            contentType: item.contentType,
            sizeBytes: item.sizeBytes
        )
        if safety.level == .highRisk {
            return AttachmentContentRecord(
                id: item.id,
                filename: item.filename,
                contentType: item.contentType,
                extractedText: "",
                characterCount: 0,
                pageCount: nil,
                status: .skippedUnsafe
            )
        }
        if !ocrEnabled && AttachmentVisionOCR.isImageSupported(filename: item.filename, contentType: item.contentType) {
            return AttachmentContentRecord(
                id: item.id,
                filename: item.filename,
                contentType: item.contentType,
                extractedText: "",
                characterCount: 0,
                pageCount: nil,
                status: .skippedUnsupported
            )
        }
        if !AttachmentContentExtractor.isSupported(filename: item.filename, contentType: item.contentType) {
            return AttachmentContentRecord(
                id: item.id,
                filename: item.filename,
                contentType: item.contentType,
                extractedText: "",
                characterCount: 0,
                pageCount: nil,
                status: .skippedUnsupported
            )
        }
        if item.sizeBytes > UInt64(AttachmentContentLimits.maxInputBytes) {
            return AttachmentContentRecord(
                id: item.id,
                filename: item.filename,
                contentType: item.contentType,
                extractedText: "",
                characterCount: 0,
                pageCount: nil,
                status: .skippedTooLarge
            )
        }

        do {
            let download = try await client.downloadAttachment(messageId: item.messageId, partId: item.partId)
            guard !Task.isCancelled else {
                return AttachmentContentRecord(
                    id: item.id,
                    filename: item.filename,
                    contentType: item.contentType,
                    extractedText: "",
                    characterCount: 0,
                    pageCount: nil,
                    status: .failed
                )
            }
            guard let rawData = Data(base64Encoded: download.dataBase64, options: .ignoreUnknownCharacters) else {
                return AttachmentContentRecord(
                    id: item.id,
                    filename: item.filename,
                    contentType: item.contentType,
                    extractedText: "",
                    characterCount: 0,
                    pageCount: nil,
                    status: .failed
                )
            }
            let effectiveFilename = download.filename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? item.filename
                : download.filename
            let effectiveMime = download.contentType.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? item.contentType
                : download.contentType

            let result = await Task.detached(priority: .utility) {
                AttachmentContentExtractor.extract(
                    data: rawData,
                    filename: effectiveFilename,
                    contentType: effectiveMime,
                    enableVisionOCR: ocrEnabled
                )
            }.value

            return AttachmentContentRecord(
                id: item.id,
                filename: item.filename,
                contentType: item.contentType,
                extractedText: result.text,
                characterCount: result.text.count,
                pageCount: result.pageCount,
                status: result.status,
                extractionMethod: result.extractionMethod,
                ocrPageCount: result.ocrPageCount
            )
        } catch {
            return AttachmentContentRecord(
                id: item.id,
                filename: item.filename,
                contentType: item.contentType,
                extractedText: "",
                characterCount: 0,
                pageCount: nil,
                status: .failed
            )
        }
    }
}
