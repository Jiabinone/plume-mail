import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Compact Atelier settings card inside Settings → General summarizing reply templates,
/// favorites, top `/slash` shortcuts, and launching `ReplyTemplatesStudioSheetView`.
package struct ReplyTemplatesStudioSettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var studioStore = ReplyTemplatesStudioStore.shared
    @State private var showStudioSheet: Bool = false

    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func l(_ key: String) -> String {
        ReplyTemplatesStudioL10n.string(key, localeCode: locale)
    }

    private var effectiveTemplates: [ReplyTemplate] {
        studioStore.effectiveTemplates(
            base: store.replyTemplates,
            isDemoMode: isDemoActive,
            localeCode: locale
        )
    }

    private var favoriteCount: Int {
        effectiveTemplates.filter { studioStore.metadata(for: $0.id).isFavorite }.count
    }

    private var topShortcuts: [ReplyTemplate] {
        let withShortcuts = effectiveTemplates.filter {
            !ReplyTemplatesStudioEngine.sanitizeShortcut($0.shortcut).isEmpty
        }
        return ReplyTemplatesStudioEngine.filterAndSort(
            templates: withShortcuts,
            metadataById: studioStore.metadataById,
            category: nil,
            favoritesOnly: false,
            query: "",
            sortOrder: .usage,
            pinFavoritesFirst: false
        )
        .prefix(3)
        .map { $0 }
    }

    private var statusPills: [(text: String, fg: Color, bg: Color)] {
        let resolved = ReplyTemplatesStudioL10n.resolvedLocaleCode(from: locale)
        var pills: [(String, Color, Color)] = []
        pills.append((
            String(format: l("card.count_badge"), locale: Locale(identifier: resolved), Int64(effectiveTemplates.count)),
            palette.accentPrimary,
            palette.accentPrimarySoft
        ))
        pills.append((
            String(format: l("card.fav_badge"), locale: Locale(identifier: resolved), Int64(favoriteCount)),
            favoriteCount > 0 ? palette.accentWarning : palette.inkSecondary,
            favoriteCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
        ))
        if isDemoActive {
            pills.append((l("card.demo_badge"), palette.accentAi, palette.accentAiSoft))
        }
        return pills
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("card.section"),
            footer: l("card.footer")
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "text.insert")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(l("card.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("card.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(l("card.open_studio")) {
                    showStudioSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
            }
            .padding(.vertical, 2)

            SettingsRowDivider()

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    ForEach(Array(statusPills.enumerated()), id: \.offset) { _, pill in
                        Text(pill.text)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(pill.fg)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule(style: .continuous).fill(pill.bg))
                            .overlay(
                                Capsule(style: .continuous)
                                    .strokeBorder(pill.fg.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 1)
                            )
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }

                if topShortcuts.isEmpty {
                    Text(l("card.no_shortcuts"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack(spacing: 6) {
                        Text(l("card.top_shortcuts"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)

                        ForEach(topShortcuts) { tpl in
                            let slug = ReplyTemplatesStudioEngine.sanitizeShortcut(tpl.shortcut)
                            HStack(spacing: 4) {
                                Text("/\(slug)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(palette.accentPrimary)
                                Text(tpl.title)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .task(id: isDemoActive) {
            studioStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
        }
        .sheet(isPresented: $showStudioSheet) {
            ReplyTemplatesStudioSheetView(store: store, studioStore: studioStore)
        }
    }
}

// MARK: - Studio Subviews (Shared within Owned Views)

struct ReplyTemplatesStudioFilterChip: View {
    let title: String
    var icon: String? = nil
    let isSelected: Bool
    let reduceMotion: Bool
    let action: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                action()
            }
        } label: {
            HStack(spacing: 4) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(isSelected ? palette.accentPrimary.opacity(0.38) : palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
    }
}

struct ReplyTemplatesStudioSidebarRow: View {
    let template: ReplyTemplate
    let metadata: ReplyTemplateMetadata
    let isSelected: Bool
    let localeCode: String
    let onSelect: () -> Void
    let onToggleFavorite: () -> Void

    @Environment(\.plumePalette) private var palette

    private var usesLabel: String {
        ReplyTemplatesStudioL10n.format("studio.row.uses", localeCode: localeCode, Int64(template.usageCount))
    }

    var body: some View {
        let normShortcut = ReplyTemplatesStudioEngine.sanitizeShortcut(template.shortcut)
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        HStack(spacing: 6) {
            Button(action: onSelect) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text(template.title)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 0)

                        if template.usageCount > 0 {
                            Text(usesLabel)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                        }
                    }

                    HStack(spacing: 5) {
                        if !normShortcut.isEmpty {
                            Text("/\(normShortcut)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft))
                        }

                        Text(metadata.category.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))

                        Spacer(minLength: 0)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            Button(action: onToggleFavorite) {
                Image(systemName: metadata.isFavorite ? "star.fill" : "star")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(metadata.isFavorite ? palette.accentWarning : palette.inkTertiary.opacity(0.65))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.90))
            .focusEffectDisabled()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            rowShape.fill(
                isSelected
                    ? palette.accentPrimarySoft.opacity(palette.isDark ? 0.45 : 0.72)
                    : palette.surfaceCard
            )
        )
        .overlay(
            rowShape.strokeBorder(
                isSelected ? palette.accentPrimary.opacity(0.55) : palette.borderSubtle,
                lineWidth: isSelected ? 1.2 : 1
            )
        )
    }
}

struct ReplyTemplatesStudioVariableChips: View {
    let localeCode: String
    let onInsert: (String) -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        ReplyTemplatesStudioL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l("studio.editor.variables_label"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 145), spacing: 6)],
                alignment: .leading,
                spacing: 6
            ) {
                ForEach(ReplyTemplatesStudioEngine.availableVariables) { descriptor in
                    Button {
                        onInsert(descriptor.token)
                    } label: {
                        HStack(spacing: 5) {
                            Text(descriptor.token)
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accentPrimary)
                            Text(l(descriptor.labelKey))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                    .help(l(descriptor.descriptionKey))
                }
            }
        }
    }
}

struct ReplyTemplatesStudioLivePreviewCard: View {
    let draftBody: String
    let renderedPreview: String
    @Binding var showContextEditor: Bool
    @Binding var sampleContext: ReplyTemplatePreviewContext
    let localeCode: String
    let reduceMotion: Bool

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        ReplyTemplatesStudioL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isBodyEmpty = draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "eye")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(l("studio.editor.preview_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                }

                Spacer()

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showContextEditor.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showContextEditor ? "chevron.up" : "slider.horizontal.3")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(l("studio.editor.preview_context_toggle"))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
            }

            if showContextEditor {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        contextField(l("studio.editor.preview_name"), text: $sampleContext.recipientName)
                        contextField(l("studio.editor.preview_email"), text: $sampleContext.recipientEmail)
                    }
                    HStack(spacing: 6) {
                        contextField(l("studio.editor.preview_subject"), text: $sampleContext.subject)
                        contextField(l("studio.editor.preview_my_name"), text: $sampleContext.myName)
                    }
                }
                .padding(8)
                .background(cardShape.fill(palette.surfaceSubtle.opacity(0.65)))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            Text(isBodyEmpty ? l("studio.editor.preview_empty") : renderedPreview)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isBodyEmpty ? palette.inkTertiary : palette.inkPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(cardShape.fill(palette.surfaceCard))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func contextField(_ placeholder: String, text: Binding<String>) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
        return TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4.5)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

struct ReplyTemplatesImportPreviewSheet: View {
    let bundle: ReplyTemplateStudioBundle
    let existing: [ReplyTemplate]
    let localeCode: String
    let onConfirm: (ReplyTemplateImportConflictPolicy) -> Void
    let onCancel: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var policy: ReplyTemplateImportConflictPolicy = .skipConflicts

    private func l(_ key: String) -> String { ReplyTemplatesStudioL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = ReplyTemplatesStudioL10n.resolvedLocaleCode(from: localeCode)
        return String(format: l(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var plan: ReplyTemplateImportPlan {
        ReplyTemplatesStudioEngine.buildImportPlan(bundle: bundle, existing: existing, policy: policy)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l("studio.import.preview_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("studio.import.preview_subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            HStack(spacing: 6) {
                summaryPill(lf("studio.import.summary_total", Int64(plan.totalItems)), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                summaryPill(lf("studio.import.summary_new", Int64(plan.insertCount)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                summaryPill(lf("studio.import.summary_conflicts", Int64(plan.conflictCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                summaryPill(
                    policy == .skipConflicts
                        ? lf("studio.import.summary_skip", Int64(plan.skippedCount))
                        : lf("studio.import.summary_update", Int64(plan.updateCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            if !plan.conflicts.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("studio.import.policy_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $policy) {
                        Text(l("studio.import.policy_skip")).tag(ReplyTemplateImportConflictPolicy.skipConflicts)
                        Text(l("studio.import.policy_overwrite")).tag(ReplyTemplateImportConflictPolicy.overwriteExisting)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(plan.conflicts) { conflict in
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.accentWarning)
                                Text(
                                    conflict.reason == .shortcut
                                        ? lf("studio.import.conflict_shortcut", conflict.incoming.shortcut, conflict.existing.title)
                                        : lf("studio.import.conflict_title", conflict.existing.title)
                                )
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                Spacer()
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        }
                    }
                }
                .frame(maxHeight: 150)
            }

            Spacer(minLength: 0)

            HStack {
                Button(l("studio.editor.cancel"), action: onCancel)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                Spacer()
                Button(lf("studio.import.confirm", Int64(plan.actionableCount(for: policy)))) {
                    onConfirm(policy)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(plan.actionableCount(for: policy) == 0)
            }
        }
        .padding(PlumeMetrics.space4)
        .frame(width: 480, height: plan.conflicts.isEmpty ? 220 : 380)
        .background(palette.canvasDetail)
    }

    private func summaryPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule(style: .continuous).fill(bg))
    }
}

struct ReplyTemplatesStudioEditorFields: View {
    let isCreatingNew: Bool
    @Binding var draftTitle: String
    @Binding var draftShortcut: String
    @Binding var draftCategory: ReplyTemplateCategory
    @Binding var draftFavorite: Bool
    @Binding var draftTagsText: String
    @Binding var draftBody: String
    let sanitizedShortcut: String
    let shortcutConflict: ReplyTemplate?
    let localeCode: String
    let onToggleFavorite: (Bool) -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String { ReplyTemplatesStudioL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = ReplyTemplatesStudioL10n.resolvedLocaleCode(from: localeCode)
        return String(format: l(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(isCreatingNew ? l("studio.editor.new_title") : l("studio.editor.edit_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentPrimary)
                Spacer()
                Button {
                    draftFavorite.toggle()
                    onToggleFavorite(draftFavorite)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: draftFavorite ? "star.fill" : "star").font(.system(size: 11, weight: .semibold))
                        Text(draftFavorite ? l("studio.editor.favorite_on") : l("studio.editor.favorite_off"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(draftFavorite ? palette.accentWarning : palette.inkSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(Capsule(style: .continuous).fill(draftFavorite ? palette.accentWarningSoft : palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            }

            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("studio.editor.title_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    TextField(l("studio.editor.title_placeholder"), text: $draftTitle)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 6.5)
                        .background(fieldShape.fill(palette.surfaceSubtle))
                        .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("studio.editor.category_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $draftCategory) {
                        ForEach(ReplyTemplateCategory.allCases) { cat in
                            Text(cat.localizedTitle(localeCode: localeCode)).tag(cat)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 140)
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("studio.editor.shortcut_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 4) {
                        Text("/").font(.system(size: 12.5, weight: .bold, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                        TextField(l("studio.editor.shortcut_placeholder"), text: $draftShortcut)
                            .textFieldStyle(.plain).font(.system(size: 12.5, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(fieldShape.fill(palette.surfaceSubtle))
                    .overlay(fieldShape.strokeBorder(shortcutConflict != nil ? palette.accentDanger : palette.borderSubtle, lineWidth: shortcutConflict != nil ? 1.2 : 1))

                    if let conflict = shortcutConflict {
                        HStack(spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 10))
                            Text(lf("studio.editor.shortcut_conflict", conflict.title)).plumeFont(PlumeTypography.timestamp)
                        }
                        .foregroundStyle(palette.accentDanger)
                    } else if !sanitizedShortcut.isEmpty {
                        Text(lf("studio.editor.shortcut_hint", sanitizedShortcut))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("studio.editor.tags_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    TextField(l("studio.editor.tags_placeholder"), text: $draftTagsText)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 6.5)
                        .background(fieldShape.fill(palette.surfaceSubtle))
                        .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .frame(width: 210)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("studio.editor.body_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                ZStack(alignment: .topLeading) {
                    if draftBody.isEmpty {
                        Text(l("studio.editor.body_placeholder"))
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 9).padding(.vertical, 8).allowsHitTesting(false)
                    }
                    TextEditor(text: $draftBody)
                        .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden).padding(.horizontal, 5).padding(.vertical, 5)
                }
                .frame(height: 122)
                .background(fieldShape.fill(palette.surfaceSubtle))
                .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }
}

struct ReplyTemplatesStudioActionBar: View {
    let selectedTemplate: ReplyTemplate?
    let pendingDeleteTarget: ReplyTemplate?
    let isCreatingNew: Bool
    let isSaving: Bool
    let canSave: Bool
    let localeCode: String
    let onRequestDelete: (String) -> Void
    let onCancelDelete: () -> Void
    let onConfirmDelete: (String) -> Void
    let onDuplicate: (ReplyTemplate) -> Void
    let onSave: () -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String { ReplyTemplatesStudioL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = ReplyTemplatesStudioL10n.resolvedLocaleCode(from: localeCode)
        return String(format: l(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let target = pendingDeleteTarget {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "trash.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(lf("studio.editor.delete_confirm_title", target.title))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        Text(l("studio.editor.delete_confirm_message"))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                    Button(l("studio.editor.cancel"), action: onCancelDelete)
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    Button(l("studio.editor.delete_confirm_action")) { onConfirmDelete(target.id) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
                .background(palette.accentDangerSoft.opacity(0.75))
                Divider().overlay(palette.borderSubtle)
            }

            HStack(spacing: PlumeMetrics.space2) {
                if !isCreatingNew, let current = selectedTemplate {
                    Button(l("studio.editor.delete")) { onRequestDelete(current.id) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                        .focusEffectDisabled()
                    Button(l("studio.editor.duplicate")) { onDuplicate(current) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                }
                Spacer()
                Button(isSaving ? l("studio.editor.saving") : l("studio.editor.save"), action: onSave)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(!canSave)
                    .focusEffectDisabled()
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
            .background(palette.canvasList.opacity(0.6))
        }
    }
}
