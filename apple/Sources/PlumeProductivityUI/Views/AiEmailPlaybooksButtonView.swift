import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

/// Self-contained reader toolbar trigger launching the AI Multi-Step Bilingual
/// Email Playbooks & Live Streaming Prompt Chain Studio for the current email.
package struct AiEmailPlaybooksButtonView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail

    @Environment(\.plumePalette) private var palette
    @State private var showStudioSheet: Bool = false

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
    }

    private var localeCode: String { store.effectiveLocaleCode }

    package var body: some View {
        PlumeIconButton(
            systemImage: "flowchart",
            isActive: showStudioSheet,
            activeTint: palette.accentAi,
            helpText: AiEmailPlaybookL10n.string("button.help", localeCode: localeCode),
            accessibilityLabelText: AiEmailPlaybookL10n.string("button.accessibility", localeCode: localeCode)
        ) {
            showStudioSheet = true
        }
        .accessibilityIdentifier("reader.toolbar.aiEmailPlaybooks")
        .sheet(isPresented: $showStudioSheet) {
            AiEmailPlaybooksStudioSheetView(store: store, detail: detail)
        }
    }
}

// MARK: - Studio Subviews (Shared within PlumeProductivityUI)

struct AiEmailPlaybookSidebarView: View {
    let pinnedPlaybooks: [AiEmailPlaybook]
    let unpinnedPlaybooks: [AiEmailPlaybook]
    let selectedPlaybookId: String?
    let isChainRunning: Bool
    let localeCode: String
    let onSelect: (AiEmailPlaybook) -> Void
    let onCreateNew: () -> Void
    let onImport: () -> Void
    let onExport: () -> Void
    let onResetBuiltIns: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiEmailPlaybookL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !pinnedPlaybooks.isEmpty {
                        section(title: t("studio.sidebar.pinned"), items: pinnedPlaybooks)
                    }
                    if !unpinnedPlaybooks.isEmpty {
                        section(title: t("studio.sidebar.all"), items: unpinnedPlaybooks)
                    }
                }
                .padding(PlumeMetrics.space3)
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(spacing: PlumeMetrics.space2) {
                Button(action: onCreateNew) {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                        Text(t("studio.sidebar.new"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
                .disabled(isChainRunning)

                HStack(spacing: PlumeMetrics.space1 + 2) {
                    Button(t("studio.sidebar.import"), action: onImport)
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                        .disabled(isChainRunning)

                    Button(t("studio.sidebar.export"), action: onExport)
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()

                    Spacer(minLength: 0)

                    Button(action: onResetBuiltIns) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .help(t("studio.sidebar.reset_builtins"))
                    .disabled(isChainRunning)
                }
            }
            .padding(PlumeMetrics.space3)
            .background(palette.canvasList.opacity(0.65))
        }
        .frame(width: 256)
        .background(palette.canvasList.opacity(0.45))
    }

    private func section(title: String, items: [AiEmailPlaybook]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .padding(.horizontal, 4)

            ForEach(items) { pb in
                row(pb)
            }
        }
    }

    private func row(_ pb: AiEmailPlaybook) -> some View {
        let isSelected = pb.id == selectedPlaybookId
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            onSelect(pb)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                        .fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                    Image(systemName: pb.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(pb.resolvedName(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        if pb.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                        }
                    }

                    HStack(spacing: 5) {
                        Text(tf("studio.badge.steps_count", Int64(pb.steps.count)))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(palette.inkSecondary)
                        Text(t(pb.isBuiltIn ? "studio.badge.builtin" : "studio.badge.custom"))
                            .plumeFont(PlumeTypography.keycap)
                            .foregroundStyle(pb.isBuiltIn ? palette.inkTertiary : palette.accentPrimary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(pb.isBuiltIn ? palette.surfaceSubtle : palette.accentPrimarySoft))
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(shape.fill(isSelected ? palette.accentAiSoft.opacity(0.55) : Color.clear))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(palette.isDark ? 0.40 : 0.26) : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .disabled(isChainRunning)
    }
}

struct AiEmailPlaybookOrchestrationEditorView: View {
    @Binding var draft: AiEmailPlaybook
    let canDeleteSavedCustom: Bool
    let editorError: String?
    @Binding var pendingDeleteId: String?
    let localeCode: String
    let onAddStep: () -> Void
    let onSave: () -> Void
    let onConfirmDelete: (String) -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiEmailPlaybookL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let err = editorError, !err.isEmpty {
                    AiObservabilityNoticeBanner(text: err, isError: true)
                }

                if draft.isBuiltIn {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.accentPrimary)
                        Text(t("editor.builtin_notice"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(PlumeMetrics.space2 + 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }

                metadataCard

                HStack {
                    Text(tf("editor.steps.section", Int64(draft.steps.count)))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer(minLength: 0)
                    Button(action: onAddStep) {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 10, weight: .semibold))
                            Text(t("editor.steps.add"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(draft.steps.count >= AiEmailPlaybookEngine.maxStepsPerPlaybook)
                }

                ForEach($draft.steps) { $step in
                    let idx = draft.steps.firstIndex(where: { $0.id == step.id }) ?? 0
                    AiEmailPlaybookStepEditorCard(
                        stepIndex: idx,
                        totalSteps: draft.steps.count,
                        step: $step,
                        localeCode: localeCode,
                        onMoveUp: {
                            if let cur = draft.steps.firstIndex(where: { $0.id == step.id }), cur > 0 {
                                draft.steps.swapAt(cur, cur - 1)
                            }
                        },
                        onMoveDown: {
                            if let cur = draft.steps.firstIndex(where: { $0.id == step.id }),
                               cur + 1 < draft.steps.count {
                                draft.steps.swapAt(cur, cur + 1)
                            }
                        },
                        onDelete: {
                            guard draft.steps.count > AiEmailPlaybookEngine.minStepsPerPlaybook,
                                  let cur = draft.steps.firstIndex(where: { $0.id == step.id })
                            else { return }
                            draft.steps.remove(at: cur)
                        }
                    )
                }

                actionBar
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var metadataCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            VStack(alignment: .leading, spacing: 4) {
                Text(t("editor.field.name"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                TextField(
                    t("editor.field.name_placeholder"),
                    text: Binding(
                        get: { draft.name },
                        set: { newVal in
                            draft.name = newVal
                            draft.localizedNameKey = nil
                        }
                    )
                )
                .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(t("editor.field.summary"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                TextField(
                    t("editor.field.summary_placeholder"),
                    text: Binding(
                        get: { draft.summary },
                        set: { newVal in
                            draft.summary = newVal
                            draft.localizedSummaryKey = nil
                        }
                    )
                )
                .textFieldStyle(.roundedBorder)
            }

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 5) {
                    Text(t("editor.field.icon"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    ForEach(AiEmailPlaybookEngine.iconChoices, id: \.self) { iconName in
                        let selected = draft.icon == iconName
                        Button {
                            draft.icon = iconName
                        } label: {
                            Image(systemName: iconName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                                .frame(width: 24, height: 24)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                                        .fill(selected ? palette.accentAiSoft : palette.surfaceSubtle)
                                )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }

                Spacer(minLength: 8)

                Toggle(t("editor.field.pin"), isOn: $draft.isPinned)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var actionBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(t("editor.action.save"), action: onSave)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()

            if canDeleteSavedCustom {
                if pendingDeleteId == draft.id {
                    Button(t("editor.action.delete_confirm")) {
                        onConfirmDelete(draft.id)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))

                    Button(t("editor.action.cancel")) { pendingDeleteId = nil }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                } else {
                    Button(t("editor.action.delete")) { pendingDeleteId = draft.id }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            Spacer(minLength: 0)
        }
    }
}

enum AiEmailPlaybooksJsonPanelHelper {
    @MainActor
    static func exportPlaybooks(store: AiEmailPlaybookStore) -> Result<Int, Error>? {
        do {
            let data = try store.exportJSONData()
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.json]
            panel.nameFieldStringValue = "plume-ai-playbooks.json"
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let url = panel.url else { return nil }
            try data.write(to: url, options: .atomic)
            return .success(store.playbooks.count)
        } catch {
            return .failure(error)
        }
    }

    @MainActor
    static func importPlaybooks(store: AiEmailPlaybookStore) -> Result<AiPlaybookImportResult, Error>? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            let data = try Data(contentsOf: url)
            let result = try store.importPlaybooks(from: data, merging: true)
            return .success(result)
        } catch {
            return .failure(error)
        }
    }
}

struct AiEmailPlaybookHeroControlsCard: View {
    let playbook: AiEmailPlaybook
    let isChainRunning: Bool
    let activeStepIndex: Int?
    let canRunAi: Bool
    let hasStepStates: Bool
    let localeCode: String
    let onTogglePin: () -> Void
    let onDuplicate: () -> Void
    let onRunAll: () -> Void
    let onStop: () -> Void
    let onClear: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiEmailPlaybookL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(playbook.resolvedName(localeCode: localeCode))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                    let summary = playbook.resolvedSummary(localeCode: localeCode)
                    if !summary.isEmpty {
                        Text(summary)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button(action: onTogglePin) {
                    Image(systemName: playbook.isPinned ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(playbook.isPinned ? palette.accentAi : palette.inkSecondary)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Button(action: onDuplicate) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.square.on.square")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(t("editor.action.duplicate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isChainRunning)
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            HStack(spacing: PlumeMetrics.space2) {
                if isChainRunning {
                    Button(action: onStop) {
                        HStack(spacing: 5) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(t("run.stop"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                    .focusEffectDisabled()

                    if let activeIdx = activeStepIndex {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text(tf("run.running", Int64(activeIdx + 1), Int64(playbook.steps.count)))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.accentAi)
                        }
                    }
                } else {
                    Button(action: onRunAll) {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(t("run.all"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(!canRunAi)
                    .keyboardShortcut(.return, modifiers: .command)
                }

                Button(t("run.clear"), action: onClear)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isChainRunning || !hasStepStates)

                Spacer(minLength: 0)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

struct AiEmailPlaybookContextBannerView: View {
    let context: AiPlaybookEmailContext
    let threadCount: Int
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiEmailPlaybookL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let langName = AiEmailPlaybookEngine.languageDisplayName(
            for: context.detectedSenderLanguageCode,
            localeCode: localeCode
        )
        return HStack(spacing: PlumeMetrics.space2) {
            Text(t(context.isSampleDemoContext ? "context.sample_badge" : "context.live_badge"))
                .plumeFont(PlumeTypography.keycap)
                .fontWeight(.semibold)
                .foregroundStyle(context.isSampleDemoContext ? palette.accentWarning : palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(context.isSampleDemoContext ? palette.accentWarningSoft : palette.accentPrimarySoft))

            VStack(alignment: .leading, spacing: 1) {
                Text(context.subject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(context.senderDisplayLine)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Text(tf("context.detected_lang", langName))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.surfaceCard))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))

            if threadCount > 1 {
                Text(tf("context.thread_count", Int64(threadCount)))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}
