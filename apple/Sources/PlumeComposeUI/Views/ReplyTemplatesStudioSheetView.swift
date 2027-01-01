import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI
import UniformTypeIdentifiers

private struct PendingTemplatesImport: Identifiable {
    let id = UUID()
    let bundle: ReplyTemplateStudioBundle
}

/// 820×580 Atelier two-pane studio for managing reply templates, `/slash` shortcuts,
/// categories, favorites, live `{{variable}}` interpolation preview, starter packs, and JSON bundles.
struct ReplyTemplatesStudioSheetView: View {
    @Bindable var store: AppStore
    @Bindable var studioStore: ReplyTemplatesStudioStore

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchQuery: String = ""
    @State private var selectedCategory: ReplyTemplateCategory? = nil
    @State private var favoritesOnly: Bool = false
    @State private var sortOrder: ReplyTemplateSortOrder = .usage

    @State private var selectedId: String? = nil
    @State private var isCreatingNew: Bool = false
    @State private var pendingDeleteId: String? = nil
    @State private var isSaving: Bool = false

    @State private var draftTitle: String = ""
    @State private var draftShortcut: String = ""
    @State private var draftCategory: ReplyTemplateCategory = .general
    @State private var draftFavorite: Bool = false
    @State private var draftTagsText: String = ""
    @State private var draftBody: String = ""

    @State private var showContextEditor: Bool = false
    @State private var sampleContext: ReplyTemplatePreviewContext = ReplyTemplatePreviewContext.sample(localeCode: "en")
    @State private var pendingImport: PendingTemplatesImport? = nil
    @State private var statusBanner: (message: String, isError: Bool)? = nil

    private var locale: String { store.effectiveLocaleCode }
    private var resolvedLocale: String { ReplyTemplatesStudioL10n.resolvedLocaleCode(from: locale) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private func l(_ key: String) -> String {
        ReplyTemplatesStudioL10n.string(key, localeCode: locale)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: resolvedLocale), arguments: args)
    }

    private var allTemplates: [ReplyTemplate] {
        studioStore.effectiveTemplates(
            base: store.replyTemplates,
            isDemoMode: isDemoActive,
            localeCode: locale
        )
    }

    private var filteredTemplates: [ReplyTemplate] {
        ReplyTemplatesStudioEngine.filterAndSort(
            templates: allTemplates,
            metadataById: studioStore.metadataById,
            category: selectedCategory,
            favoritesOnly: favoritesOnly,
            query: searchQuery,
            sortOrder: sortOrder,
            pinFavoritesFirst: true
        )
    }

    private var totalFavoritesCount: Int {
        allTemplates.filter { studioStore.metadata(for: $0.id).isFavorite }.count
    }

    private var totalUsageCount: UInt64 {
        allTemplates.reduce(0) { $0 + $1.usageCount }
    }

    private var selectedTemplate: ReplyTemplate? {
        guard !isCreatingNew, let selectedId else { return nil }
        return allTemplates.first(where: { $0.id == selectedId })
    }

    private var sanitizedDraftShortcut: String {
        ReplyTemplatesStudioEngine.sanitizeShortcut(draftShortcut)
    }

    private var shortcutConflict: ReplyTemplate? {
        ReplyTemplatesStudioEngine.detectShortcutConflict(
            shortcut: sanitizedDraftShortcut,
            excludingId: isCreatingNew ? nil : selectedId,
            in: allTemplates
        )
    }

    private var canSaveDraft: Bool {
        !isSaving
            && shortcutConflict == nil
            && !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var liveRenderedPreview: String {
        ReplyTemplatesStudioEngine.renderPreview(body: draftBody, sampleContext: sampleContext)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isDemoActive {
                demoBanner
                Divider().overlay(palette.borderSubtle)
            }

            HStack(spacing: 0) {
                sidebarPane
                    .frame(width: 292)
                    .background(palette.canvasList.opacity(0.74))

                Rectangle().fill(palette.borderSubtle).frame(width: 1)

                editorPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            SettingsFooterBar {
                footerContent
            }
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            studioStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
            seedInitialSampleContext()
            selectInitialTemplateIfNeeded()
        }
        .sheet(item: $pendingImport) { pending in
            ReplyTemplatesImportPreviewSheet(
                bundle: pending.bundle,
                existing: allTemplates,
                localeCode: locale,
                onConfirm: { policy in
                    pendingImport = nil
                    Task { await applyImport(bundle: pending.bundle, policy: policy) }
                },
                onCancel: { pendingImport = nil }
            )
        }
    }

    // MARK: - Header & Demo Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "text.insert")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                startCreatingNew()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "plus").font(.system(size: 10.5, weight: .bold))
                    Text(l("studio.new_template"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button {
                Task { await installStarterPack() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                    Text(l("studio.starter_pack"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button(l("studio.import_json")) { openImportPanel() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

            Button(l("studio.export_json")) { openExportPanel() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

            Button(l("studio.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var demoBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("studio.demo_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.accentAiSoft.opacity(0.75))
    }

    // MARK: - Left Sidebar

    private var sidebarPane: some View {
        VStack(spacing: 0) {
            VStack(spacing: PlumeMetrics.space2) {
                statsStrip
                searchAndSortRow
                categoryFilterStrip
            }
            .padding(PlumeMetrics.space3)

            Divider().overlay(palette.borderSubtle)

            if filteredTemplates.isEmpty {
                emptySidebarView
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(spacing: 5) {
                        ForEach(filteredTemplates) { tpl in
                            ReplyTemplatesStudioSidebarRow(
                                template: tpl,
                                metadata: studioStore.metadata(for: tpl.id),
                                isSelected: !isCreatingNew && selectedId == tpl.id,
                                localeCode: locale,
                                onSelect: { selectTemplate(tpl) },
                                onToggleFavorite: {
                                    studioStore.toggleFavorite(for: tpl.id)
                                    if !isCreatingNew && selectedId == tpl.id {
                                        draftFavorite = studioStore.metadata(for: tpl.id).isFavorite
                                    }
                                }
                            )
                        }
                    }
                    .padding(PlumeMetrics.space2 + 2)
                }
            }
        }
    }

    private var statsStrip: some View {
        HStack(spacing: 6) {
            statBadge(lf("studio.stats.total", Int64(allTemplates.count)), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
            statBadge(
                lf("studio.stats.favorites", Int64(totalFavoritesCount)),
                fg: totalFavoritesCount > 0 ? palette.accentWarning : palette.inkSecondary,
                bg: totalFavoritesCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
            )
            statBadge(lf("studio.stats.uses", Int64(totalUsageCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            Spacer(minLength: 0)
        }
    }

    private func statBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1)
    }

    private var searchAndSortRow: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("studio.search_placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            Menu {
                ForEach(ReplyTemplateSortOrder.allCases) { order in
                    Button { sortOrder = order } label: {
                        HStack {
                            Text(order.localizedTitle(localeCode: locale))
                            if sortOrder == order { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 26, height: 26)
                    .background(shape.fill(palette.surfaceSubtle))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(sortOrder.localizedTitle(localeCode: locale))
        }
    }

    private var categoryFilterStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ReplyTemplatesStudioFilterChip(
                    title: l("studio.filter.all"),
                    isSelected: selectedCategory == nil && !favoritesOnly,
                    reduceMotion: reduceMotion
                ) {
                    selectedCategory = nil
                    favoritesOnly = false
                }
                ReplyTemplatesStudioFilterChip(
                    title: l("studio.filter.favorites"),
                    icon: "star.fill",
                    isSelected: favoritesOnly,
                    reduceMotion: reduceMotion
                ) {
                    favoritesOnly.toggle()
                }
                ForEach(ReplyTemplateCategory.allCases) { cat in
                    ReplyTemplatesStudioFilterChip(
                        title: cat.localizedTitle(localeCode: locale),
                        icon: cat.systemImage,
                        isSelected: selectedCategory == cat,
                        reduceMotion: reduceMotion
                    ) {
                        selectedCategory = (selectedCategory == cat) ? nil : cat
                    }
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var emptySidebarView: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Image(systemName: "text.badge.plus")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(l("studio.empty_list.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
            Text(l("studio.empty_list.subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button(l("studio.empty_list.new")) { startCreatingNew() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                Button(l("studio.empty_list.starter")) { Task { await installStarterPack() } }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(.top, 4)
            Spacer()
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Right Editor & Live Preview Pane

    @ViewBuilder
    private var editorPane: some View {
        if !isCreatingNew && selectedTemplate == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Spacer()
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("studio.editor.empty_selection_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("studio.editor.empty_selection_subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                Spacer()
            }
            .padding(PlumeMetrics.space6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 0) {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ReplyTemplatesStudioEditorFields(
                            isCreatingNew: isCreatingNew,
                            draftTitle: $draftTitle,
                            draftShortcut: $draftShortcut,
                            draftCategory: $draftCategory,
                            draftFavorite: $draftFavorite,
                            draftTagsText: $draftTagsText,
                            draftBody: $draftBody,
                            sanitizedShortcut: sanitizedDraftShortcut,
                            shortcutConflict: shortcutConflict,
                            localeCode: locale
                        ) { newFav in
                            if !isCreatingNew, let id = selectedId {
                                studioStore.setFavorite(newFav, for: id)
                            }
                        }
                        ReplyTemplatesStudioVariableChips(localeCode: locale) { token in
                            insertVariableToken(token)
                        }
                        ReplyTemplatesStudioLivePreviewCard(
                            draftBody: draftBody,
                            renderedPreview: liveRenderedPreview,
                            showContextEditor: $showContextEditor,
                            sampleContext: $sampleContext,
                            localeCode: locale,
                            reduceMotion: reduceMotion
                        )
                    }
                    .padding(PlumeMetrics.space4)
                }

                Divider().overlay(palette.borderSubtle)
                ReplyTemplatesStudioActionBar(
                    selectedTemplate: selectedTemplate,
                    pendingDeleteTarget: pendingDeleteId.flatMap { id in allTemplates.first(where: { $0.id == id }) },
                    isCreatingNew: isCreatingNew,
                    isSaving: isSaving,
                    canSave: canSaveDraft,
                    localeCode: locale,
                    onRequestDelete: { pendingDeleteId = $0 },
                    onCancelDelete: { pendingDeleteId = nil },
                    onConfirmDelete: { deleteId in
                        pendingDeleteId = nil
                        Task { await deleteTemplate(id: deleteId) }
                    },
                    onDuplicate: { duplicateSelected($0) },
                    onSave: { Task { await saveDraft() } }
                )
            }
        }
    }

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let statusBanner {
                Image(systemName: statusBanner.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(statusBanner.isError ? palette.accentDanger : palette.accentSuccess)
                Text(statusBanner.message)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(statusBanner.isError ? palette.accentDanger : palette.inkPrimary)
                    .lineLimit(1)
            } else {
                Text(lf("studio.stats.total", Int64(allTemplates.count)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
            Spacer()
        }
    }

    // MARK: - Actions

    private func seedInitialSampleContext() {
        let fallback = ReplyTemplatePreviewContext.sample(localeCode: locale)
        let detail = store.selectedDetail
        let myAccount = store.accounts.first
        sampleContext = ReplyTemplatePreviewContext(
            recipientName: detail?.summary.from.name ?? fallback.recipientName,
            recipientEmail: detail?.summary.from.address ?? fallback.recipientEmail,
            subject: detail?.summary.subject ?? fallback.subject,
            myName: myAccount?.email.name ?? myAccount?.displayName ?? fallback.myName,
            date: Date(),
            customValues: fallback.customValues
        )
    }

    private func selectInitialTemplateIfNeeded() {
        if selectedId == nil, let first = filteredTemplates.first {
            selectTemplate(first)
        }
    }

    private func selectTemplate(_ tpl: ReplyTemplate) {
        isCreatingNew = false
        pendingDeleteId = nil
        selectedId = tpl.id
        let meta = studioStore.metadata(for: tpl.id)
        draftTitle = tpl.title
        draftShortcut = ReplyTemplatesStudioEngine.sanitizeShortcut(tpl.shortcut)
        draftCategory = meta.category
        draftFavorite = meta.isFavorite
        draftTagsText = meta.customTags.joined(separator: ", ")
        draftBody = tpl.body
    }

    private func startCreatingNew() {
        pendingDeleteId = nil
        isCreatingNew = true
        selectedId = nil
        draftTitle = ""
        draftShortcut = ""
        draftCategory = selectedCategory ?? .general
        draftFavorite = false
        draftTagsText = ""
        draftBody = ""
    }

    private func duplicateSelected(_ tpl: ReplyTemplate) {
        let dup = ReplyTemplatesStudioEngine.makeDuplicate(
            of: tpl,
            metadata: studioStore.metadata(for: tpl.id),
            existing: allTemplates,
            localeCode: locale
        )
        pendingDeleteId = nil
        isCreatingNew = true
        selectedId = nil
        draftTitle = dup.draft.title
        draftShortcut = dup.draft.shortcut
        draftCategory = dup.category
        draftFavorite = false
        draftTagsText = studioStore.metadata(for: tpl.id).customTags.joined(separator: ", ")
        draftBody = dup.draft.body
        statusBanner = (lf("studio.status.duplicated", dup.draft.title), false)
    }

    private func insertVariableToken(_ token: String) {
        if draftBody.isEmpty || draftBody.hasSuffix(" ") || draftBody.hasSuffix("\n") {
            draftBody.append(token)
        } else {
            draftBody.append(" \(token)")
        }
    }

    private func parsedTags() -> [String] {
        draftTagsText
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func saveDraft() async {
        guard canSaveDraft else { return }
        isSaving = true
        defer { isSaving = false }

        let targetId = isCreatingNew ? "" : (selectedId ?? "")
        let cleanTitle = draftTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanShortcut = sanitizedDraftShortcut
        let cleanBody = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let saved = await persistTemplate(id: targetId, title: cleanTitle, shortcut: cleanShortcut, body: cleanBody)

        guard let resolved = saved.template else {
            statusBanner = (l("studio.error.save_failed"), true)
            return
        }

        studioStore.upsertMetadata(
            ReplyTemplateMetadata(
                templateId: resolved.id,
                category: draftCategory,
                isFavorite: draftFavorite,
                customTags: parsedTags()
            )
        )
        isCreatingNew = false
        selectedId = resolved.id
        draftShortcut = resolved.shortcut
        statusBanner = (
            lf(saved.usedDemoFallback ? "studio.status.saved_demo" : "studio.status.saved", resolved.title),
            false
        )
    }

    private func deleteTemplate(id: String) async {
        let isSyntheticDemo = id.hasPrefix("demo-var-") || studioStore.demoOverlayTemplates.contains(where: { $0.id == id })
        if store.replyTemplates.contains(where: { $0.id == id }) {
            await store.deleteReplyTemplate(id: id)
        }
        let stillExistsInStore = store.replyTemplates.contains(where: { $0.id == id })
        if stillExistsInStore && !isDemoActive {
            statusBanner = (l("studio.error.delete_failed"), true)
            return
        }
        if isSyntheticDemo || stillExistsInStore {
            studioStore.dismissDemoTemplate(id: id)
            statusBanner = (l("studio.status.deleted_demo"), false)
        } else {
            studioStore.removeMetadata(for: id)
            statusBanner = (l("studio.status.deleted"), false)
        }
        if selectedId == id {
            selectedId = nil
            if let next = filteredTemplates.first { selectTemplate(next) }
        }
    }

    private func installStarterPack() async {
        let packs = ReplyTemplatesStudioEngine.starterPacks(localeCode: locale)
        var existing = allTemplates
        var existingShortcuts = Set(existing.map { ReplyTemplatesStudioEngine.sanitizeShortcut($0.shortcut) }.filter { !$0.isEmpty })
        var installed = 0
        var skipped = 0

        for item in packs {
            let slug = ReplyTemplatesStudioEngine.sanitizeShortcut(item.shortcut)
            if !slug.isEmpty && existingShortcuts.contains(slug) {
                skipped += 1
                continue
            }
            let res = await persistTemplate(id: "", title: item.title, shortcut: slug, body: item.body)
            if let saved = res.template {
                installed += 1
                existing.append(saved)
                if !slug.isEmpty { existingShortcuts.insert(slug) }
                studioStore.upsertMetadata(
                    ReplyTemplateMetadata(
                        templateId: saved.id,
                        category: item.category,
                        isFavorite: item.isFavorite,
                        customTags: item.customTags
                    )
                )
                if selectedId == nil { selectTemplate(saved) }
            }
        }
        statusBanner = installed == 0
            ? (l("studio.starter.all_present"), false)
            : (lf("studio.starter.installed", Int64(installed), Int64(skipped)), false)
    }

    private func persistTemplate(id: String, title: String, shortcut: String, body: String) async -> (template: ReplyTemplate?, usedDemoFallback: Bool) {
        if let saved = await store.saveReplyTemplate(id: id, title: title, shortcut: shortcut, body: body) {
            return (saved, false)
        }
        if isDemoActive {
            let fallback = studioStore.saveDemoFallbackTemplate(
                ReplyTemplate(id: id, title: title, shortcut: shortcut, body: body)
            )
            return (fallback, true)
        }
        return (nil, false)
    }

    // MARK: - JSON Import / Export

    private func openExportPanel() {
        let panel = NSSavePanel()
        panel.title = l("studio.export.panel_title")
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = l("studio.export.default_name")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let snapshot = allTemplates
            let data = try ReplyTemplatesStudioEngine.exportBundle(templates: snapshot, metadataById: studioStore.metadataById)
            try data.write(to: url, options: .atomic)
            statusBanner = (lf("studio.export.ok", Int64(snapshot.count), url.lastPathComponent), false)
        } catch {
            statusBanner = (lf("studio.export.err", error.localizedDescription), true)
        }
    }

    private func openImportPanel() {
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

    private func applyImport(bundle: ReplyTemplateStudioBundle, policy: ReplyTemplateImportConflictPolicy) async {
        let plan = ReplyTemplatesStudioEngine.buildImportPlan(bundle: bundle, existing: allTemplates, policy: policy)
        var inserted = 0
        var updated = 0

        for item in plan.newItems {
            if let saved = (await persistTemplate(id: "", title: item.title, shortcut: item.shortcut, body: item.body)).template {
                inserted += 1
                studioStore.upsertMetadata(
                    ReplyTemplateMetadata(templateId: saved.id, category: item.category, isFavorite: item.isFavorite, customTags: item.customTags)
                )
            }
        }
        if policy == .overwriteExisting {
            for conflict in plan.conflicts {
                if let saved = (await persistTemplate(id: conflict.existing.id, title: conflict.incoming.title, shortcut: conflict.incoming.shortcut, body: conflict.incoming.body)).template {
                    updated += 1
                    studioStore.upsertMetadata(
                        ReplyTemplateMetadata(templateId: saved.id, category: conflict.incoming.category, isFavorite: conflict.incoming.isFavorite, customTags: conflict.incoming.customTags)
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
