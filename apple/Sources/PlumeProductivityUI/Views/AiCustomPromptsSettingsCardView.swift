import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

/// Compact AI Settings card summarizing the local Custom AI Prompt Library
/// and launching `AiCustomPromptsStudioSheetView`.
package struct AiCustomPromptsSettingsCardView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var promptStore = AiCustomPromptStore.shared
    @State private var playbookStore = AiEmailPlaybookStore.shared
    @State private var showStudioSheet: Bool = false
    @State private var showPlaybooksSheet: Bool = false
    @State private var studioInitialId: String? = nil
    @State private var studioNewDraft: Bool = false

    private var locale: String { store.effectiveLocaleCode }

    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func t(_ key: String) -> String { AiCustomPromptsL10n.string(key, localeCode: locale) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    package var body: some View {
        let pinned = promptStore.pinnedTemplates(localeCode: locale)
        let totalCount = promptStore.templates.count

        SettingsSectionCard(
            title: t("settings.card.title"),
            footer: t("settings.card.footer"),
            headerAccessory: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                    Text(tf("settings.card.count_badge", Int64(totalCount), Int64(pinned.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentAiSoft))
            }
        ) {
            Text(t("settings.card.description"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            SettingsRowDivider()

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(t("settings.card.pinned_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                if pinned.isEmpty {
                    Text(t("settings.card.no_pinned"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                } else {
                    LazyVGrid(
                        columns: [
                            GridItem(.flexible(), spacing: PlumeMetrics.space2),
                            GridItem(.flexible(), spacing: PlumeMetrics.space2),
                        ],
                        spacing: PlumeMetrics.space2
                    ) {
                        ForEach(pinned.prefix(4)) { template in
                            pinnedPillButton(template)
                        }
                    }
                }
            }

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    studioInitialId = pinned.first?.id ?? promptStore.templates.first?.id
                    studioNewDraft = false
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("settings.card.manage"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Button {
                    studioInitialId = nil
                    studioNewDraft = true
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("settings.card.new_prompt"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Button {
                    showPlaybooksSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "flowchart")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(AiEmailPlaybookL10n.string("settings.entry.button", localeCode: locale))
                        let pinnedPlaybookCount = playbookStore.pinnedPlaybooks.count
                        if pinnedPlaybookCount > 0 {
                            Text(AiEmailPlaybookL10n.format("settings.entry.badge", localeCode: locale, Int64(pinnedPlaybookCount)))
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentAiSoft))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Spacer(minLength: 0)
            }
        }
        .onAppear {
            promptStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
            playbookStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
        }
        .sheet(isPresented: $showStudioSheet) {
            AiCustomPromptsStudioSheetView(
                store: store,
                initialSelectedId: studioInitialId,
                startInNewDraft: studioNewDraft
            )
        }
        .sheet(isPresented: $showPlaybooksSheet) {
            AiEmailPlaybooksStudioSheetView(store: store, detail: nil)
        }
    }

    private func pinnedPillButton(_ template: AiCustomPromptTemplate) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            studioInitialId = template.id
            studioNewDraft = false
            showStudioSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: template.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(template.resolvedName(localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: template.mode.systemImage)
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
    }
}

// MARK: - Studio Subviews (Shared within Owned Views)

struct AiCustomPromptSidebarRow: View {
    let item: AiCustomPromptTemplate
    let isSelected: Bool
    let locale: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String { AiCustomPromptsL10n.string(key, localeCode: locale) }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                    Image(systemName: item.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(item.resolvedName(localeCode: locale))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if item.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                        }
                    }

                    HStack(spacing: 5) {
                        Image(systemName: item.mode.systemImage)
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.inkTertiary)
                        Text(item.mode.localizedTitle(localeCode: locale))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                        if item.isBuiltIn {
                            Text(t("studio.badge.builtin"))
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.surfaceSubtle))
                        }
                        if item.usageCount > 0 {
                            Text(String(format: t("studio.badge.uses"), locale: Locale(identifier: locale), Int64(item.usageCount)))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                        }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 7)
            .background(shape.fill(isSelected ? palette.accentAiSoft.opacity(0.55) : Color.clear))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(palette.isDark ? 0.35 : 0.24) : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

struct AiCustomPromptsLivePreviewCard: View {
    let sourceLabel: String
    let renderedPreview: String
    let mode: AiPromptActionMode
    let canRunOnEmail: Bool
    let locale: String
    let onCopyPreview: () -> Void
    let onRunOnEmail: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String { AiCustomPromptsL10n.string(key, localeCode: locale) }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("studio.preview.header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Text(sourceLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button(action: onCopyPreview) {
                    Label(t("studio.preview.copy"), systemImage: "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                if canRunOnEmail {
                    Button(action: onRunOnEmail) {
                        Label(t("studio.preview.run"), systemImage: mode.systemImage)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                }
            }

            Text(renderedPreview)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkSecondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(PlumeMetrics.space3 - 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }
}

struct AiCustomPromptsEditorToolbar: View {
    let isCreatingNew: Bool
    let selectedTemplate: AiCustomPromptTemplate?
    @Binding var pendingDeleteId: String?
    let locale: String
    let onTogglePin: () -> Void
    let onDuplicate: () -> Void
    let onConfirmDelete: (String) -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String { AiCustomPromptsL10n.string(key, localeCode: locale) }

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(t(isCreatingNew ? "studio.editor.new_title" : "studio.editor.edit_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: PlumeMetrics.space2)

            if let current = selectedTemplate {
                Button(action: onTogglePin) {
                    Label(t(current.isPinned ? "studio.action.unpin" : "studio.action.pin"),
                          systemImage: current.isPinned ? "pin.slash" : "pin")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Button(action: onDuplicate) {
                    Label(t("studio.action.duplicate"), systemImage: "plus.square.on.square")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                if !current.isBuiltIn {
                    if pendingDeleteId == current.id {
                        Button(t("studio.action.delete_confirm")) { onConfirmDelete(current.id) }
                            .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                            .focusEffectDisabled()
                        Button(t("studio.action.cancel")) { pendingDeleteId = nil }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                    } else {
                        Button(t("studio.action.delete")) { pendingDeleteId = current.id }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.45))
    }
}

struct AiCustomPromptsFilterChip: View {
    let title: String
    var systemImage: String? = nil
    let isSelected: Bool
    let reduceMotion: Bool
    let action: () -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) { action() }
        } label: {
            HStack(spacing: 4) {
                if let systemImage { Image(systemName: systemImage).font(.system(size: 9.5, weight: .semibold)) }
                Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(isSelected ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }
}

enum AiCustomPromptsJsonPanelHelper {
    @MainActor
    static func exportPrompts(promptStore: AiCustomPromptStore, locale: String) -> Result<Int, Error>? {
        do {
            let data = try promptStore.exportJSONData()
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "plume-ai-prompts.json"
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return nil }
            try data.write(to: url, options: .atomic)
            return .success(promptStore.templates.count)
        } catch {
            return .failure(error)
        }
    }

    @MainActor
    static func importPrompts(promptStore: AiCustomPromptStore) -> Result<AiPromptImportResult, Error>? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let data = try Data(contentsOf: url)
            let result = try promptStore.importTemplates(from: data, merging: true)
            return .success(result)
        } catch {
            return .failure(error)
        }
    }
}
