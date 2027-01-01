import AppKit
import Foundation
import Observation
import PlumeClient
import PlumeModels
import PlumeTriageKit

@MainActor
@Observable
package final class LabelManagerRuntime {
    package var isStudioPresented: Bool = false
    package var isBusy: Bool = false
    package var statusMessage: String? = nil
    package var errorMessage: String? = nil
}

@MainActor
private enum LabelManagerRuntimeRegistry {
    static let table = NSMapTable<AppStore, LabelManagerRuntime>.weakToStrongObjects()

    static func runtime(for store: AppStore) -> LabelManagerRuntime {
        if let existing = table.object(forKey: store) {
            return existing
        }
        let created = LabelManagerRuntime()
        table.setObject(created, forKey: store)
        return created
    }
}

package extension AppStore {
    var labelManagerRuntime: LabelManagerRuntime {
        LabelManagerRuntimeRegistry.runtime(for: self)
    }

    var isLabelManagerPresented: Bool {
        get { labelManagerRuntime.isStudioPresented }
        set { labelManagerRuntime.isStudioPresented = newValue }
    }

    var isLabelManagerBusy: Bool {
        labelManagerRuntime.isBusy
    }

    var labelManagerStatusMessage: String? {
        get { labelManagerRuntime.statusMessage }
        set { labelManagerRuntime.statusMessage = newValue }
    }

    var labelManagerErrorMessage: String? {
        get { labelManagerRuntime.errorMessage }
        set { labelManagerRuntime.errorMessage = newValue }
    }

    func openLabelManagerStudio() {
        labelManagerRuntime.statusMessage = nil
        labelManagerRuntime.errorMessage = nil
        labelManagerRuntime.isStudioPresented = true
        Task { await loadLabels() }
    }

    func dismissLabelManagerStudio() {
        labelManagerRuntime.isStudioPresented = false
    }

    // MARK: - Label Studio Mutations

    @discardableResult
    func mergeLabels(
        sourceIds: [String],
        targetId: String,
        deleteSources: Bool = true
    ) async -> LabelMergeResult? {
        let runtime = labelManagerRuntime
        guard !runtime.isBusy else { return nil }
        runtime.isBusy = true
        runtime.errorMessage = nil
        runtime.statusMessage = nil
        defer { runtime.isBusy = false }

        let locale = effectiveLocaleCode
        let cleanSources = sourceIds.filter { $0 != targetId }
        guard !cleanSources.isEmpty else {
            runtime.errorMessage = LabelManagerL10n.string(
                "labels.studio.merge.pick_source_hint",
                localeCode: locale
            )
            return nil
        }

        let result: LabelMergeResult
        if !isConnected && (isDemoMode || launchDemoMode) {
            guard let simulated = LabelManagerEngine.simulateDemoMerge(
                labels: labels,
                sourceIds: cleanSources,
                targetId: targetId,
                deleteSources: deleteSources
            ) else {
                return nil
            }
            result = simulated
        } else {
            do {
                result = try await client.mergeLabels(
                    sourceIds: cleanSources,
                    targetId: targetId,
                    deleteSources: deleteSources
                )
            } catch {
                runtime.errorMessage = LabelManagerL10n.formatted(
                    "labels.studio.error.save_failed",
                    localeCode: locale,
                    error.localizedDescription
                )
                showError(error.localizedDescription)
                return nil
            }
        }

        labels = result.labels
        let sourceSet = Set(cleanSources)
        applyLocalLabelMerge(
            sourceIds: sourceSet,
            targetLabel: result.targetLabel,
            deleteSources: deleteSources
        )

        if deleteSources, case .label(let activeId) = selection, sourceSet.contains(activeId) {
            selection = .label(targetId)
            await loadMessages(preservingMessageId: selectedMessageId)
        } else if case .label(let activeId) = selection, activeId == targetId {
            await loadMessages(preservingMessageId: selectedMessageId)
        }

        let toast = LabelManagerL10n.formatted(
            "labels.studio.toast.merged",
            localeCode: locale,
            Int64(result.mergedSourceCount),
            Int64(result.migratedLinks)
        )
        runtime.statusMessage = toast
        showActionToast(toast)
        return result
    }

    func reorderLabels(ids: [String]) async {
        let runtime = labelManagerRuntime
        guard !runtime.isBusy else { return }
        runtime.isBusy = true
        runtime.errorMessage = nil
        defer { runtime.isBusy = false }

        let previous = labels
        let optimistic = LabelManagerEngine.simulateDemoReorder(labels: labels, orderedIds: ids)
        labels = optimistic

        if !isConnected && (isDemoMode || launchDemoMode) {
            runtime.statusMessage = LabelManagerL10n.string(
                "labels.studio.toast.reordered",
                localeCode: effectiveLocaleCode
            )
            return
        }

        do {
            labels = try await client.reorderLabels(ids: ids)
            runtime.statusMessage = LabelManagerL10n.string(
                "labels.studio.toast.reordered",
                localeCode: effectiveLocaleCode
            )
        } catch {
            labels = previous
            runtime.errorMessage = LabelManagerL10n.formatted(
                "labels.studio.error.save_failed",
                localeCode: effectiveLocaleCode,
                error.localizedDescription
            )
            showError(error.localizedDescription)
        }
    }

    func moveLabel(id: String, offset: Int) async {
        let ordered = LabelManagerEngine.sortedLabels(labels, by: .manual)
        guard let idx = ordered.firstIndex(where: { $0.id == id }) else { return }
        let dest = idx + offset
        guard ordered.indices.contains(dest) else { return }
        var ids = ordered.map(\.id)
        ids.swapAt(idx, dest)
        await reorderLabels(ids: ids)
    }

    @discardableResult
    func cleanupEmptyLabels() async -> Int {
        let empty = LabelManagerEngine.detectEmptyLabels(labels)
        guard !empty.isEmpty else { return 0 }
        let runtime = labelManagerRuntime
        guard !runtime.isBusy else { return 0 }
        runtime.isBusy = true
        runtime.errorMessage = nil
        defer { runtime.isBusy = false }

        var removed = 0
        for label in empty {
            if await deleteLabel(id: label.id) {
                removed += 1
            }
        }
        if removed > 0 {
            let msg = LabelManagerL10n.formatted(
                "labels.studio.toast.cleaned",
                localeCode: effectiveLocaleCode,
                Int64(removed)
            )
            runtime.statusMessage = msg
            showActionToast(msg)
        }
        return removed
    }

    func exportLabelsJSONData() throws -> Data {
        let bundle = LabelManagerEngine.makeExportBundle(from: labels)
        return try LabelManagerEngine.encodeExportBundle(bundle)
    }

    func previewImportLabels(from data: Data) throws -> LabelImportPreview {
        try LabelManagerEngine.previewImport(from: data, existingLabels: labels)
    }

    @discardableResult
    func commitImportedLabels(_ preview: LabelImportPreview) async -> Int {
        guard !preview.labelsToImport.isEmpty else { return 0 }
        let runtime = labelManagerRuntime
        guard !runtime.isBusy else { return 0 }
        runtime.isBusy = true
        runtime.errorMessage = nil
        defer { runtime.isBusy = false }

        var imported = 0
        for label in preview.labelsToImport {
            if await upsertLabel(label) != nil {
                imported += 1
            }
        }
        if imported > 0 {
            let msg = LabelManagerL10n.formatted(
                "labels.studio.toast.imported",
                localeCode: effectiveLocaleCode,
                Int64(imported)
            )
            runtime.statusMessage = msg
            showActionToast(msg)
        }
        return imported
    }

    private func applyLocalLabelMerge(
        sourceIds: Set<String>,
        targetLabel: MailLabel,
        deleteSources: Bool
    ) {
        func transform(_ list: [MailLabel]) -> [MailLabel] {
            let hadSource = list.contains { sourceIds.contains($0.id) }
            var out: [MailLabel] = []
            var seen = Set<String>()

            for item in list {
                if deleteSources && sourceIds.contains(item.id) {
                    continue
                }
                if item.id == targetLabel.id {
                    if seen.insert(targetLabel.id).inserted {
                        out.append(targetLabel)
                    }
                    continue
                }
                if seen.insert(item.id).inserted {
                    out.append(item)
                }
            }
            if hadSource && seen.insert(targetLabel.id).inserted {
                out.append(targetLabel)
            }
            return out
        }

        for idx in messages.indices {
            messages[idx].labels = transform(messages[idx].labels)
        }
        for idx in threadMessages.indices {
            threadMessages[idx].labels = transform(threadMessages[idx].labels)
        }
        if let detail = selectedDetail {
            selectedDetail?.summary.labels = transform(detail.summary.labels)
        }
    }
}
