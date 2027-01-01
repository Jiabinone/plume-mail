import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

// MARK: - Settings Card Entry for Custom Labels Manager & Health Studio

package struct LabelManagerSettingsCardView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette

    private var locale: String { store.effectiveLocaleCode }

    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func t(_ key: String) -> String { LabelManagerL10n.string(key, localeCode: locale) }

    package var body: some View {
        let overview = LabelManagerEngine.overview(for: store.labels)
        let topLabels = Array(LabelManagerEngine.sortedLabels(store.labels, by: .countDesc).prefix(5))

        SettingsSectionCard(
            title: t("labels.manager.card_title"),
            headerAccessory: {
                Button {
                    store.openLabelManagerStudio()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "tag")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t("labels.manager.card_manage_button"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(t("labels.manager.card_subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: PlumeMetrics.space2) {
                    Text(
                        LabelManagerL10n.formatted(
                            "labels.manager.card_summary",
                            localeCode: locale,
                            Int64(overview.totalLabels),
                            Int64(overview.totalAssignments),
                            Int64(overview.emptyLabelCount),
                            Int64(overview.duplicateGroupCount)
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                    Spacer(minLength: 4)

                    if overview.emptyLabelCount > 0 || overview.duplicateGroupCount > 0 {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                    } else if overview.totalLabels > 0 {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                    }
                }

                if !topLabels.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(topLabels) { label in
                                MailLabelPillView(label: label, compact: true)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            if store.labels.isEmpty {
                Task { await store.loadLabels() }
            }
        }
    }
}

// MARK: - Merge & Import Preview Dialogs

struct LabelStudioStatCapsule: View {
    let value: String
    let title: String
    let tint: Color
    let soft: Color

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(tint)
                .monospacedDigit()
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(soft))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

struct MergeLabelsDialogView: View {
    @Bindable var store: AppStore
    let locale: String
    @State var selectedSources: Set<String>
    @State var targetId: String
    @State var deleteSources: Bool = true
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette

    init(
        store: AppStore,
        locale: String,
        initialSources: Set<String>,
        initialTargetId: String,
        onClose: @escaping () -> Void
    ) {
        self.store = store
        self.locale = locale
        self._selectedSources = State(initialValue: initialSources)
        self._targetId = State(initialValue: initialTargetId)
        self.onClose = onClose
    }

    private func t(_ key: String) -> String { LabelManagerL10n.string(key, localeCode: locale) }

    private var effectiveSources: [String] {
        selectedSources.filter { $0 != targetId }.sorted()
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(t("labels.studio.merge.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("labels.studio.merge.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space4)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(t("labels.studio.merge.target_label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetId) {
                        ForEach(store.labels) { label in
                            Text("\(label.name) (\(label.messageCount))").tag(label.id)
                        }
                    }
                    .labelsHidden()
                    .onChange(of: targetId) { _, newTarget in
                        selectedSources.remove(newTarget)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(t("labels.studio.merge.sources_label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(store.labels.filter { $0.id != targetId }) { label in
                                Toggle(
                                    isOn: Binding(
                                        get: { selectedSources.contains(label.id) },
                                        set: { isOn in
                                            if isOn { selectedSources.insert(label.id) }
                                            else { selectedSources.remove(label.id) }
                                        }
                                    )
                                ) {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(plumeLabelColor(label.color, palette: palette))
                                            .frame(width: 9, height: 9)
                                        Text(label.name).plumeFont(PlumeTypography.callout)
                                        Spacer()
                                        Text("\(label.messageCount)")
                                            .plumeFont(PlumeTypography.caption)
                                            .foregroundStyle(palette.inkTertiary)
                                            .monospacedDigit()
                                    }
                                }
                                .toggleStyle(.checkbox)
                            }
                        }
                    }
                    .frame(maxHeight: 160)
                }

                Toggle(t("labels.studio.merge.delete_sources"), isOn: $deleteSources)
                    .plumeFont(PlumeTypography.callout)

                if effectiveSources.isEmpty {
                    Text(t("labels.studio.merge.pick_source_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentWarning)
                }
            }
            .padding(PlumeMetrics.space4)

            SettingsFooterBar {
                Spacer()
                Button(t("labels.studio.cancel")) { onClose() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                Button(t("labels.studio.merge.confirm")) {
                    Task {
                        if await store.mergeLabels(
                            sourceIds: effectiveSources,
                            targetId: targetId,
                            deleteSources: deleteSources
                        ) != nil {
                            onClose()
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .disabled(effectiveSources.isEmpty || store.isLabelManagerBusy)
            }
        }
        .frame(width: 440, height: 390)
        .background(palette.canvasList)
    }
}

struct LabelImportPreviewDialogView: View {
    @Bindable var store: AppStore
    let preview: LabelImportPreview
    let locale: String
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String { LabelManagerL10n.string(key, localeCode: locale) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("labels.studio.import_preview.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(tf("labels.studio.import_preview.subtitle", Int64(preview.schemaVersion)))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                PlumeIconButton(systemImage: "xmark", size: 24, iconSize: 10.5, action: onClose)
            }
            .padding(PlumeMetrics.space4)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    LabelStudioStatCapsule(
                        value: "\(preview.labelsToImport.count)",
                        title: t("labels.studio.import_preview.stat_new"),
                        tint: palette.accentPrimary,
                        soft: palette.accentPrimarySoft
                    )
                    LabelStudioStatCapsule(
                        value: "\(preview.duplicateSkippedCount)",
                        title: t("labels.studio.import_preview.stat_duplicate"),
                        tint: palette.inkSecondary,
                        soft: palette.surfaceSubtle
                    )
                    LabelStudioStatCapsule(
                        value: "\(preview.invalidSkippedCount)",
                        title: t("labels.studio.import_preview.stat_invalid"),
                        tint: preview.invalidSkippedCount > 0 ? palette.accentWarning : palette.inkSecondary,
                        soft: preview.invalidSkippedCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
                    )
                }

                if preview.labelsToImport.isEmpty {
                    VStack(spacing: 6) {
                        Text(t("labels.studio.import_preview.empty_title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(t("labels.studio.import_preview.empty_desc"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 6) {
                            ForEach(Array(preview.labelsToImport.enumerated()), id: \.offset) { _, label in
                                HStack(spacing: 8) {
                                    Circle()
                                        .fill(plumeLabelColor(label.color, palette: palette))
                                        .frame(width: 10, height: 10)
                                    Text(label.name)
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkPrimary)
                                    Spacer()
                                    Text(label.color)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkTertiary)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            }
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SettingsFooterBar {
                Spacer()
                Button(t("labels.studio.cancel"), action: onClose)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                Button(tf("labels.studio.import_preview.confirm", Int64(preview.labelsToImport.count))) {
                    Task {
                        _ = await store.commitImportedLabels(preview)
                        onClose()
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .disabled(preview.labelsToImport.isEmpty || store.isLabelManagerBusy)
            }
        }
        .frame(width: 480, height: 400)
        .background(palette.canvasList)
    }
}
