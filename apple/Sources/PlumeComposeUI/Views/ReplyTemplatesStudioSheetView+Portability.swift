import AppKit
import PlumeComposeKit
import PlumeModels
import SwiftUI
import UniformTypeIdentifiers

extension ReplyTemplatesStudioSheetView {
    // MARK: - JSON Import / Export

    func openExportPanel() {
        let panel = NSSavePanel()
        panel.title = l("studio.export.panel_title")
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = l("studio.export.default_name")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let snapshot = allTemplates
            let data = try ReplyTemplatesStudioEngine.exportBundle(
                templates: snapshot,
                metadataById: studioStore.metadataById
            )
            try data.write(to: url, options: .atomic)
            statusBanner = (lf("studio.export.ok", Int64(snapshot.count), url.lastPathComponent), false)
        } catch {
            statusBanner = (lf("studio.export.err", error.localizedDescription), true)
        }
    }

    func openImportPanel() {
        let panel = NSOpenPanel()
        panel.title = l("studio.import.panel_title")
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let bundle = try ReplyTemplatesStudioEngine.decodeBundle(from: data)
            pendingImport = PendingTemplatesImport(bundle: bundle)
        } catch let err as ReplyTemplateStudioImportError {
            statusBanner = (lf("studio.import.err", err.localizedMessage(localeCode: locale)), true)
        } catch {
            statusBanner = (lf("studio.import.err", error.localizedDescription), true)
        }
    }

    func applyImport(bundle: ReplyTemplateStudioBundle, policy: ReplyTemplateImportConflictPolicy) async {
        let plan = ReplyTemplatesStudioEngine.buildImportPlan(
            bundle: bundle,
            existing: allTemplates,
            policy: policy
        )
        var inserted = 0
        var updated = 0

        for item in plan.newItems {
            if let saved = (await persistTemplate(
                id: "",
                title: item.title,
                shortcut: item.shortcut,
                body: item.body
            )).template {
                inserted += 1
                studioStore.upsertMetadata(
                    ReplyTemplateMetadata(
                        templateId: saved.id,
                        category: item.category,
                        isFavorite: item.isFavorite,
                        customTags: item.customTags
                    )
                )
            }
        }
        if policy == .overwriteExisting {
            for conflict in plan.conflicts {
                if let saved = (await persistTemplate(
                    id: conflict.existing.id,
                    title: conflict.incoming.title,
                    shortcut: conflict.incoming.shortcut,
                    body: conflict.incoming.body
                )).template {
                    updated += 1
                    studioStore.upsertMetadata(
                        ReplyTemplateMetadata(
                            templateId: saved.id,
                            category: conflict.incoming.category,
                            isFavorite: conflict.incoming.isFavorite,
                            customTags: conflict.incoming.customTags
                        )
                    )
                }
            }
        }
        if inserted == 0 && updated == 0 {
            statusBanner = (l("studio.import.nothing_to_apply"), false)
        } else {
            statusBanner = (lf("studio.import.ok", Int64(inserted), Int64(updated)), false)
            if let current = selectedId, let refreshed = allTemplates.first(where: { $0.id == current }) {
                selectTemplate(refreshed)
            } else if let first = filteredTemplates.first {
                selectTemplate(first)
            }
        }
    }
}
