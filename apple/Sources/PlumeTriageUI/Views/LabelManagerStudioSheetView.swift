import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Custom Labels Manager & Health Studio Sheet (780×560)

package struct LabelManagerStudioSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var searchText: String = ""
    @State private var sortOrder: LabelManagerSortOrder = .manual
    @State private var showCreateBar: Bool = false
    @State private var newLabelName: String = ""
    @State private var newLabelColor: String = "indigo"

    @State private var renamingLabelId: String? = nil
    @State private var renameDraft: String = ""
    @State private var colorPickerLabelId: String? = nil

    @State private var pendingDeleteLabel: MailLabel? = nil
    @State private var showCleanupConfirm: Bool = false
    @State var mergeSheetState: MergeSheetContext? = nil
    @State private var pendingImportPreview: LabelImportPreview? = nil

    @State var showAiDrawer: Bool = false
    @State var aiDrawerTab: LabelAiDrawerTab = .taxonomy
    @State var aiTargetLanguage: TranslationTargetLanguage = .zhHans
    @State var aiTaxonomyAudit: LabelAiTaxonomyAudit? = nil
    @State var aiBilingualGloss: LabelAiBilingualGlossReport? = nil
    @State var isRunningAiTaxonomy: Bool = false
    @State var isRunningAiBilingual: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var showAiAutoTaggerSheet: Bool = false
    @State var aiTaxonomyTask: Task<Void, Never>? = nil
    @State var aiBilingualTask: Task<Void, Never>? = nil

    struct MergeSheetContext: Identifiable {
        let id = UUID()
        var sourceIds: Set<String>
        var targetId: String
        var deleteSources: Bool = true
    }

    var locale: String { store.effectiveLocaleCode }

    package init(
        store: AppStore
    ) {
        self.store = store
        self._aiTargetLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
    }
    private func t(_ key: String) -> String { LabelManagerL10n.string(key, localeCode: locale) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    private var overview: LabelHealthOverview { LabelManagerEngine.overview(for: store.labels) }
    private var emptyLabels: [MailLabel] { LabelManagerEngine.detectEmptyLabels(store.labels) }
    private var duplicateGroups: [LabelDuplicateGroup] {
        LabelManagerEngine.detectNearDuplicateGroups(store.labels)
    }
    private var visibleLabels: [MailLabel] {
        LabelManagerEngine.sortedLabels(store.labels, by: sortOrder, query: searchText)
    }
    private var canReorderInline: Bool {
        sortOrder == .manual && searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                headerBar
                Rectangle().fill(palette.borderSubtle).frame(height: 1)

                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statsRow
                    healthBanner
                    feedbackStrip

                    if showCreateBar {
                        createLabelBar
                            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }

                    toolbarRow
                    labelListArea
                }
                .padding(PlumeMetrics.space4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }

            if showAiDrawer {
                aiTaxonomyDrawerPane
            }
        }
        .frame(width: showAiDrawer ? 1100 : 780, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            Task { await store.loadLabels() }
        }
        .onDisappear {
            cancelAiTaxonomyTasks()
        }
        .sheet(item: $mergeSheetState) { ctx in
            mergeLabelsSheet(initial: ctx)
        }
        .sheet(item: $pendingImportPreview) { preview in
            importPreviewSheet(preview)
        }
        .sheet(isPresented: $showAiAutoTaggerSheet) {
            aiAutoTaggerSheetContent
        }
        .alert(
            t("labels.studio.delete_confirm.title"),
            isPresented: Binding(
                get: { pendingDeleteLabel != nil },
                set: { if !$0 { pendingDeleteLabel = nil } }
            ),
            presenting: pendingDeleteLabel
        ) { label in
            Button(t("labels.studio.cancel"), role: .cancel) { pendingDeleteLabel = nil }
            Button(t("labels.studio.delete_confirm.action"), role: .destructive) {
                let id = label.id
                pendingDeleteLabel = nil
                Task { await store.deleteLabel(id: id) }
            }
        } message: { label in
            Text(tf("labels.studio.delete_confirm.message", label.name, Int64(label.messageCount)))
        }
        .alert(
            t("labels.studio.cleanup_confirm.title"),
            isPresented: $showCleanupConfirm
        ) {
            Button(t("labels.studio.cancel"), role: .cancel) {}
            Button(t("labels.studio.cleanup_confirm.action"), role: .destructive) {
                Task { await store.cleanupEmptyLabels() }
            }
        } message: {
            Text(tf("labels.studio.cleanup_confirm.message", Int64(emptyLabels.count)))
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22),
                        lineWidth: 1
                    )
                Image(systemName: "tag.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("labels.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(t("labels.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiTaxonomyToggleButton

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showCreateBar.toggle()
                }
            } label: {
                Label(t("labels.studio.new_label"), systemImage: showCreateBar ? "xmark" : "plus")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()

            Button {
                openImportPanel()
            } label: {
                Label(t("labels.studio.import"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button {
                openExportPanel()
            } label: {
                Label(t("labels.studio.export"), systemImage: "square.and.arrow.up")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(store.labels.isEmpty)

            Button(t("labels.studio.done")) {
                store.dismissLabelManagerStudio()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Stats Row

    private var statsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            statCapsule(
                value: "\(overview.totalLabels)",
                title: t("labels.studio.stat.total"),
                tint: palette.accentPrimary,
                soft: palette.accentPrimarySoft
            )
            statCapsule(
                value: "\(overview.totalAssignments)",
                title: t("labels.studio.stat.tagged"),
                tint: palette.accentOtp,
                soft: palette.accentOtpSoft
            )
            statCapsule(
                value: "\(overview.emptyLabelCount)",
                title: t("labels.studio.stat.empty"),
                tint: overview.emptyLabelCount > 0 ? palette.accentWarning : palette.inkSecondary,
                soft: overview.emptyLabelCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
            )
            statCapsule(
                value: "\(overview.duplicateGroupCount)",
                title: t("labels.studio.stat.duplicates"),
                tint: overview.duplicateGroupCount > 0 ? palette.accentDanger : palette.accentSuccess,
                soft: overview.duplicateGroupCount > 0 ? palette.accentDangerSoft : palette.accentSuccessSoft
            )
        }
    }

    private func statCapsule(value: String, title: String, tint: Color, soft: Color) -> some View {
        LabelStudioStatCapsule(value: value, title: title, tint: tint, soft: soft)
    }

    // MARK: - Health Banner

    @ViewBuilder
    private var healthBanner: some View {
        if !emptyLabels.isEmpty || !duplicateGroups.isEmpty {
            VStack(spacing: 6) {
                if !emptyLabels.isEmpty {
                    bannerRow(
                        icon: "tray",
                        text: tf("labels.studio.health.empty_banner", Int64(emptyLabels.count)),
                        tint: palette.accentWarning,
                        background: palette.accentWarningSoft,
                        actionTitle: t("labels.studio.health.clean_empty")
                    ) {
                        showCleanupConfirm = true
                    }
                }
                if let firstGroup = duplicateGroups.first {
                    bannerRow(
                        icon: "arrow.triangle.merge",
                        text: tf("labels.studio.health.dup_banner", Int64(duplicateGroups.count)),
                        tint: palette.accentPrimary,
                        background: palette.accentPrimarySoft,
                        actionTitle: t("labels.studio.health.review_merge")
                    ) {
                        guard let target = firstGroup.labels.first else { return }
                        let sources = Set(firstGroup.labels.dropFirst().map(\.id))
                        mergeSheetState = MergeSheetContext(sourceIds: sources, targetId: target.id)
                    }
                }
            }
        } else if !store.labels.isEmpty {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(t("labels.studio.health.all_good"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentSuccessSoft.opacity(0.65))
            )
        }
    }

    private func bannerRow(
        icon: String,
        text: String,
        tint: Color,
        background: Color,
        actionTitle: String,
        action: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)
            Button(actionTitle, action: action)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(store.isLabelManagerBusy)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(tint.opacity(0.26), lineWidth: 1))
    }

    @ViewBuilder
    private var feedbackStrip: some View {
        if let err = store.labelManagerErrorMessage, !err.isEmpty {
            inlineToast(err, icon: "exclamationmark.triangle.fill", tint: palette.accentDanger, bg: palette.accentDangerSoft) {
                store.labelManagerErrorMessage = nil
            }
        } else if let ok = store.labelManagerStatusMessage, !ok.isEmpty {
            inlineToast(ok, icon: "checkmark.circle.fill", tint: palette.accentSuccess, bg: palette.accentSuccessSoft) {
                store.labelManagerStatusMessage = nil
            }
        }
    }

    private func inlineToast(_ text: String, icon: String, tint: Color, bg: Color, dismiss: @escaping () -> Void) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tint)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
            Spacer(minLength: 4)
            Button(action: dismiss) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 5)
        .background(shape.fill(bg))
        .overlay(shape.strokeBorder(tint.opacity(0.25), lineWidth: 1))
    }

    // MARK: - Create Bar

    private var createLabelBar: some View {
        let canAdd = MailLabel.isValidName(newLabelName) && !store.isLabelManagerBusy
        return HStack(spacing: PlumeMetrics.space2) {
            colorMenuButton(current: newLabelColor) { picked in
                newLabelColor = picked
            }

            TextField(t("labels.studio.create_placeholder"), text: $newLabelName)
                .textFieldStyle(.roundedBorder)
                .plumeFont(PlumeTypography.callout)
                .onSubmit {
                    if canAdd { submitNewLabel() }
                }

            Button(t("labels.studio.create_save")) {
                submitNewLabel()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
            .disabled(!canAdd)

            Button(t("labels.studio.cancel")) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showCreateBar = false
                    newLabelName = ""
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
        .padding(PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Search & Sort Toolbar

    private var toolbarRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkTertiary)
                TextField(t("labels.studio.search_placeholder"), text: $searchText)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Picker(t("labels.studio.sort.label"), selection: $sortOrder) {
                Text(t("labels.studio.sort.manual")).tag(LabelManagerSortOrder.manual)
                Text(t("labels.studio.sort.count")).tag(LabelManagerSortOrder.countDesc)
                Text(t("labels.studio.sort.name")).tag(LabelManagerSortOrder.nameAsc)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 240)
        }
    }

    // MARK: - Label List

    @ViewBuilder
    private var labelListArea: some View {
        if store.labels.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "tag")
                    .font(.system(size: 24, weight: .regular))
                    .foregroundStyle(palette.inkTertiary)
                Text(t("labels.studio.empty.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("labels.studio.empty.desc"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if visibleLabels.isEmpty {
            Text(t("labels.studio.empty.filtered"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(Array(visibleLabels.enumerated()), id: \.element.id) { index, label in
                        labelRow(label, index: index, total: visibleLabels.count)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func labelRow(_ label: MailLabel, index: Int, total: Int) -> some View {
        let ratio = LabelManagerEngine.shareRatio(for: label, in: store.labels)
        let pct = Int64((ratio * 100.0).rounded())
        let tint = plumeLabelColor(label.color, palette: palette)
        let isRenaming = renamingLabelId == label.id
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: PlumeMetrics.space2 + 2) {
            Button {
                colorPickerLabelId = (colorPickerLabelId == label.id) ? nil : label.id
            } label: {
                Circle()
                    .fill(tint)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().strokeBorder(palette.inkPrimary.opacity(0.18), lineWidth: 1))
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(t("labels.studio.row.color_help"))
            .popover(
                isPresented: Binding(
                    get: { colorPickerLabelId == label.id },
                    set: { if !$0 && colorPickerLabelId == label.id { colorPickerLabelId = nil } }
                ),
                arrowEdge: .bottom
            ) {
                colorSwatchPopover(selected: label.color) { picked in
                    colorPickerLabelId = nil
                    var updated = label
                    updated.color = picked
                    Task { await store.upsertLabel(updated) }
                }
            }

            if isRenaming {
                TextField("", text: $renameDraft)
                    .textFieldStyle(.roundedBorder)
                    .plumeFont(PlumeTypography.callout)
                    .frame(minWidth: 140, maxWidth: 220)
                    .onSubmit { commitRename(label) }
                Button(t("labels.studio.create_save")) { commitRename(label) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(!MailLabel.isValidName(renameDraft))
                Button(t("labels.studio.cancel")) { renamingLabelId = nil }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            } else {
                Text(label.name)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .frame(minWidth: 110, maxWidth: 190, alignment: .leading)
            }

            Spacer(minLength: PlumeMetrics.space2)

            // Share bar + count
            HStack(spacing: 8) {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceSubtle)
                        Capsule()
                            .fill(tint.opacity(palette.isDark ? 0.8 : 0.72))
                            .frame(width: max(ratio > 0 ? 4 : 0, geo.size.width * ratio))
                    }
                }
                .frame(width: 84, height: 6)

                Text(tf("labels.studio.row.count", Int64(label.messageCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(label.messageCount == 0 ? palette.accentWarning : palette.inkSecondary)
                    .monospacedDigit()
                    .frame(width: 56, alignment: .trailing)

                Text(tf("labels.studio.row.share", pct))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .monospacedDigit()
                    .frame(width: 34, alignment: .trailing)
            }

            // Actions
            HStack(spacing: 2) {
                if canReorderInline {
                    PlumeIconButton(
                        systemImage: "chevron.up",
                        size: 24,
                        iconSize: 10,
                        helpText: t("labels.studio.row.move_up")
                    ) {
                        Task { await store.moveLabel(id: label.id, offset: -1) }
                    }
                    .disabled(index == 0 || store.isLabelManagerBusy)
                    .focusEffectDisabled()

                    PlumeIconButton(
                        systemImage: "chevron.down",
                        size: 24,
                        iconSize: 10,
                        helpText: t("labels.studio.row.move_down")
                    ) {
                        Task { await store.moveLabel(id: label.id, offset: 1) }
                    }
                    .disabled(index >= total - 1 || store.isLabelManagerBusy)
                    .focusEffectDisabled()
                }

                PlumeIconButton(
                    systemImage: "arrow.triangle.merge",
                    size: 24,
                    iconSize: 10.5,
                    helpText: t("labels.studio.row.merge")
                ) {
                    if let target = store.labels.first(where: { $0.id != label.id }) {
                        mergeSheetState = MergeSheetContext(sourceIds: [label.id], targetId: target.id)
                    }
                }
                .disabled(store.labels.count < 2 || store.isLabelManagerBusy)
                .focusEffectDisabled()

                PlumeIconButton(
                    systemImage: "pencil",
                    size: 24,
                    iconSize: 10.5,
                    helpText: t("labels.studio.row.rename")
                ) {
                    renamingLabelId = label.id
                    renameDraft = label.name
                }
                .focusEffectDisabled()

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    size: 24,
                    iconSize: 10.5,
                    helpText: t("labels.studio.row.delete")
                ) {
                    pendingDeleteLabel = label
                }
                .disabled(store.isLabelManagerBusy)
                .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Color Helpers

    private func colorMenuButton(current: String, onSelect: @escaping (String) -> Void) -> some View {
        Menu {
            ForEach(MailLabel.presetColors, id: \.self) { colorKey in
                Button {
                    onSelect(colorKey)
                } label: {
                    Text(colorKey.capitalized)
                }
            }
        } label: {
            Circle()
                .fill(plumeLabelColor(current, palette: palette))
                .frame(width: 14, height: 14)
                .frame(width: 24, height: 24)
        }
        .menuStyle(.borderlessButton)
        .frame(width: 28)
    }

    private func colorSwatchPopover(selected: String, onPick: @escaping (String) -> Void) -> some View {
        LazyVGrid(
            columns: Array(repeating: GridItem(.fixed(24), spacing: 8), count: 5),
            spacing: 8
        ) {
            ForEach(MailLabel.presetColors, id: \.self) { key in
                Button { onPick(key) } label: {
                    ZStack {
                        Circle().fill(plumeLabelColor(key, palette: palette)).frame(width: 18, height: 18)
                        if key == selected {
                            Circle().strokeBorder(palette.inkPrimary, lineWidth: 2).frame(width: 23, height: 23)
                        }
                    }
                    .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel(key)
            }
        }
        .padding(10)
        .background(palette.surfaceCard)
    }

    // MARK: - Merge Sheet

    private func mergeLabelsSheet(initial: MergeSheetContext) -> some View {
        MergeLabelsDialogView(
            store: store,
            locale: locale,
            initialSources: initial.sourceIds,
            initialTargetId: initial.targetId,
            onClose: { mergeSheetState = nil }
        )
    }

    // MARK: - Import Preview Sheet

    private func importPreviewSheet(_ preview: LabelImportPreview) -> some View {
        LabelImportPreviewDialogView(
            store: store,
            preview: preview,
            locale: locale,
            onClose: { pendingImportPreview = nil }
        )
    }

    // MARK: - Actions

    private func submitNewLabel() {
        let trimmed = newLabelName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MailLabel.isValidName(trimmed) else { return }
        let draft = MailLabel(
            id: "",
            name: trimmed,
            color: newLabelColor,
            position: Int64(store.labels.count)
        )
        Task {
            if await store.upsertLabel(draft) != nil {
                newLabelName = ""
                showCreateBar = false
            }
        }
    }

    private func commitRename(_ label: MailLabel) {
        let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MailLabel.isValidName(trimmed) else { return }
        var updated = label
        updated.name = trimmed
        renamingLabelId = nil
        Task { await store.upsertLabel(updated) }
    }

    private func openExportPanel() {
        guard !store.labels.isEmpty else {
            store.labelManagerErrorMessage = t("labels.studio.error.export_empty")
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "plume-labels.json"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try store.exportLabelsJSONData()
            try data.write(to: url, options: .atomic)
            store.labelManagerErrorMessage = nil
            store.labelManagerStatusMessage = tf(
                "labels.studio.toast.exported",
                Int64(store.labels.count),
                url.lastPathComponent
            )
        } catch {
            store.labelManagerErrorMessage = tf("labels.studio.error.save_failed", error.localizedDescription)
        }
    }

    private func openImportPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            pendingImportPreview = try store.previewImportLabels(from: data)
            store.labelManagerErrorMessage = nil
        } catch {
            store.labelManagerErrorMessage = tf("labels.studio.error.invalid_json", error.localizedDescription)
        }
    }
}
