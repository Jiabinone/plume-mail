import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Custom AI Prompt Templates Studio Sheet (760×560)

package struct AiCustomPromptsStudioSheetView: View {
    @Bindable package var store: AppStore
    package let initialSelectedId: String?
    package let startInNewDraft: Bool

    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var promptStore = AiCustomPromptStore.shared
    @State private var searchQuery: String = ""
    @State private var selectedCategory: AiPromptCategory? = nil
    @State private var pinnedOnly: Bool = false

    @State var selectedId: String? = nil
    @State var isCreatingNew: Bool = false
    @State var pendingDeleteId: String? = nil

    @State var draftName: String = ""
    @State var draftIcon: String = "sparkles"
    @State var draftCategory: AiPromptCategory = .custom
    @State var draftMode: AiPromptActionMode = .draftReply
    @State var draftInstruction: String = ""
    @State var draftPinned: Bool = false

    @State var statusMessage: String? = nil
    @State var errorMessage: String? = nil

    @State var showAiArchitectDrawer: Bool = false
    @State var showAiSandboxSheet: Bool = false
    @State var architectTab: AiPromptArchitectTab = .architect
    @State var architectGoal: String = ""
    @State var architectTargetLang: TranslationTargetLanguage = .en
    @State var architectLangInitialized: Bool = false
    @State var architectCategory: AiPromptCategory = .custom
    @State var architectMode: AiPromptActionMode = .draftReply
    @State var architectProposal: AiPromptArchitectProposal? = nil
    @State var isRunningArchitect: Bool = false
    @State var architectError: String? = nil
    @State var architectTask: Task<Void, Never>? = nil
    @State var localizeTargetLang: TranslationTargetLanguage = .en
    @State var localizeBackTranslation: Bool = true
    @State var localizationResult: AiPromptLocalizationResult? = nil
    @State var isRunningLocalize: Bool = false
    @State var localizeError: String? = nil
    @State var localizeTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        initialSelectedId: String? = nil,
        startInNewDraft: Bool = false
    ) {
        self.store = store
        self.initialSelectedId = initialSelectedId
        self.startInNewDraft = startInNewDraft
    }

    var locale: String { store.effectiveLocaleCode }
    func t(_ key: String) -> String { AiCustomPromptsL10n.string(key, localeCode: locale) }
    func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    var filteredTemplates: [AiCustomPromptTemplate] {
        AiCustomPromptEngine.filter(
            templates: promptStore.templates,
            category: selectedCategory,
            query: searchQuery,
            pinnedOnly: pinnedOnly,
            localeCode: locale
        )
    }

    var selectedTemplate: AiCustomPromptTemplate? {
        guard !isCreatingNew, let selectedId else { return nil }
        return promptStore.templates.first(where: { $0.id == selectedId })
    }

    private var hasUnsavedEdits: Bool {
        if isCreatingNew {
            return !draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !draftInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard let current = selectedTemplate else { return false }
        return draftName != current.resolvedName(localeCode: locale)
            || draftIcon != current.icon
            || draftCategory != current.category
            || draftMode != current.mode
            || draftInstruction != current.resolvedInstruction(localeCode: locale)
            || draftPinned != current.isPinned
    }

    var previewContext: AiPromptRenderContext {
        if let detail = store.selectedDetail {
            return AiPromptRenderContext(
                detail: detail,
                outputLanguage: store.settings.ai.outputLanguage,
                localeCode: locale
            )
        }
        return AiCustomPromptEngine.demoSampleContext(
            localeCode: locale,
            outputLanguageSetting: store.settings.ai.outputLanguage
        )
    }

    var liveRenderedPreview: String {
        let previewTemplate = AiCustomPromptTemplate(
            id: selectedTemplate?.id ?? "draft-preview",
            name: draftName,
            localizedNameKey: nil,
            icon: draftIcon,
            category: draftCategory,
            mode: draftMode,
            instructionTemplate: draftInstruction,
            localizedInstructionKey: nil,
            isBuiltIn: selectedTemplate?.isBuiltIn ?? false,
            isPinned: draftPinned
        )
        return AiCustomPromptEngine.renderInstruction(
            template: previewTemplate,
            context: previewContext,
            localeCode: locale
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            HStack(spacing: 0) {
                sidebarPane
                    .frame(width: 266)
                    .background(palette.canvasList.opacity(0.72))

                Rectangle().fill(palette.borderSubtle).frame(width: 1)

                editorPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            SettingsFooterBar {
                footerContent
            }
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            promptStore.configureDemoModeIfNeeded(isDemo: isDemoActive)
            initializeSelection()
        }
        .onChange(of: store.effectiveLocaleCode) { _, _ in
            if !isCreatingNew, let current = selectedTemplate, !hasUnsavedEdits {
                loadDraft(from: current)
            }
        }
        .onDisappear {
            architectTask?.cancel()
            localizeTask?.cancel()
        }
        .sheet(isPresented: $showAiSandboxSheet) {
            aiSandboxSheetSlot
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                toggleAiArchitectDrawer()
            } label: {
                Label(
                    AiPromptArchitectL10n.string("studio.btn.architect", localeCode: locale),
                    systemImage: "sparkles"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showAiArchitectDrawer ? .primary : .secondary, compact: true))
            .focusEffectDisabled()

            Button {
                showAiSandboxSheet = true
            } label: {
                Label(
                    AiPromptArchitectL10n.string("studio.btn.sandbox", localeCode: locale),
                    systemImage: "play.rectangle"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()

            Button(t("studio.done")) {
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

    // MARK: - Left Sidebar

    private var sidebarPane: some View {
        VStack(spacing: 0) {
            VStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(t("studio.search_placeholder"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        AiCustomPromptsFilterChip(title: t("studio.filter.pinned_only"), systemImage: "pin.fill", isSelected: pinnedOnly, reduceMotion: reduceMotion) {
                            pinnedOnly.toggle()
                        }
                        AiCustomPromptsFilterChip(title: t("category.all"), isSelected: selectedCategory == nil, reduceMotion: reduceMotion) {
                            selectedCategory = nil
                        }
                        ForEach(AiPromptCategory.allCases) { category in
                            AiCustomPromptsFilterChip(title: category.localizedTitle(localeCode: locale), isSelected: selectedCategory == category, reduceMotion: reduceMotion) {
                                selectedCategory = (selectedCategory == category) ? nil : category
                            }
                        }
                    }
                    .padding(.vertical, 1)
                }
            }
            .padding(PlumeMetrics.space3)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if filteredTemplates.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "sparkles")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(t("studio.empty_list.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Text(t("studio.empty_list.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                    Spacer()
                }
                .padding(PlumeMetrics.space4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(filteredTemplates) { item in
                            AiCustomPromptSidebarRow(
                                item: item,
                                isSelected: !isCreatingNew && selectedId == item.id,
                                locale: locale
                            ) {
                                selectTemplate(item)
                            }
                        }
                    }
                    .padding(PlumeMetrics.space2)
                }
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            Button {
                beginNewTemplateDraft()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                    Text(t("studio.new_prompt"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentAi)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.6)))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
            .focusEffectDisabled()
            .padding(PlumeMetrics.space2 + 2)
        }
    }

    // MARK: - Right Editor & Preview Pane

    private var editorPane: some View {
        VStack(spacing: 0) {
            AiCustomPromptsEditorToolbar(
                isCreatingNew: isCreatingNew,
                selectedTemplate: selectedTemplate,
                pendingDeleteId: $pendingDeleteId,
                locale: locale,
                onTogglePin: {
                    guard let current = selectedTemplate else { return }
                    promptStore.togglePin(id: current.id)
                    draftPinned.toggle()
                    pendingDeleteId = nil
                },
                onDuplicate: {
                    if let current = selectedTemplate { duplicateCurrentTemplate(current) }
                },
                onConfirmDelete: confirmDeleteTemplate
            )
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if showAiArchitectDrawer {
                        aiArchitectDrawerSlot
                    }

                    if let current = selectedTemplate, current.isBuiltIn {
                        builtInNoticeBanner
                    }

                    if let errorMessage {
                        inlineBanner(text: errorMessage, isError: true)
                    } else if let statusMessage {
                        inlineBanner(text: statusMessage, isError: false)
                    }

                    nameAndIconRow
                    categoryAndModeSection
                    instructionEditorSection
                    pinRow
                    livePreviewCard
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private var builtInNoticeBanner: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 1)
            Text(t("studio.editor.builtin_notice"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.55)))
    }

    private func inlineBanner(text: String, isError: Bool) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3 - 2)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
        )
    }

    private var nameAndIconRow: some View {
        HStack(alignment: .bottom, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 5) {
                Text(t("studio.field.name"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                TextField(t("studio.field.name_placeholder"), text: $draftName)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(t("studio.field.icon"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Menu {
                    ForEach(AiCustomPromptEngine.curatedIcons, id: \.self) { iconName in
                        Button {
                            draftIcon = iconName
                        } label: {
                            Label(iconName, systemImage: iconName)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: draftIcon)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
    }

    private var categoryAndModeSection: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 5) {
                Text(t("studio.field.category"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $draftCategory) {
                    ForEach(AiPromptCategory.allCases) { category in
                        Text(category.localizedTitle(localeCode: locale)).tag(category)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 150, alignment: .leading)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text(t("studio.field.mode"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                HStack(spacing: 6) {
                    ForEach(AiPromptActionMode.allCases) { mode in
                        let selected = draftMode == mode
                        Button {
                            draftMode = mode
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: mode.systemImage)
                                    .font(.system(size: 11, weight: .semibold))
                                Text(mode.localizedTitle(localeCode: locale))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(selected ? .semibold : .medium)
                            }
                            .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(selected ? palette.accentAiSoft : palette.surfaceCard)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
                Text(draftMode.localizedDescription(localeCode: locale))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var instructionEditorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t("studio.field.instruction"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            TextEditor(text: $draftInstruction)
                .font(.system(size: 12.5))
                .foregroundStyle(palette.inkPrimary)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 108, maxHeight: 144)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: 6) {
                Text(t("studio.field.variables"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(AiPromptPlaceholder.allCases) { placeholder in
                            Button {
                                appendPlaceholder(placeholder)
                            } label: {
                                Text(placeholder.token)
                                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.accentAi)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(palette.accentAiSoft.opacity(0.75)))
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .focusEffectDisabled()
                            .help("\(placeholder.localizedTitle(localeCode: locale)) — \(placeholder.localizedDescription(localeCode: locale))")
                        }
                    }
                }
            }
        }
    }

    private var pinRow: some View {
        SettingsToggleRow(label: t("studio.field.pin_toggle"), isOn: $draftPinned)
    }

    private var livePreviewCard: some View {
        let sourceLabel: String = {
            if let detail = store.selectedDetail {
                let subj = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                return tf("studio.preview.source_selected", subj.isEmpty ? t("fallback.no_subject") : subj)
            }
            return t("studio.preview.source_sample")
        }()

        return AiCustomPromptsLivePreviewCard(
            sourceLabel: sourceLabel,
            renderedPreview: liveRenderedPreview,
            mode: draftMode,
            canRunOnEmail: store.selectedDetail != nil,
            locale: locale,
            onCopyPreview: {
                store.copyWithToast(value: liveRenderedPreview, label: t("toast.copied_prompt"))
            },
            onRunOnEmail: {
                if let detail = store.selectedDetail {
                    runOnEmail(detail)
                }
            }
        )
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerContent: some View {
        Button {
            importPromptsFromPanel()
        } label: {
            Label(t("studio.import"), systemImage: "square.and.arrow.down")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .focusEffectDisabled()

        Button {
            exportPromptsToPanel()
        } label: {
            Label(t("studio.export"), systemImage: "square.and.arrow.up")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .focusEffectDisabled()

        Button(t("studio.restore_builtins")) {
            promptStore.restoreBuiltIns()
            if !isCreatingNew, let current = selectedTemplate {
                loadDraft(from: current)
            }
            errorMessage = nil
            statusMessage = t("toast.restored_builtins")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .focusEffectDisabled()

        Spacer(minLength: PlumeMetrics.space2)

        if hasUnsavedEdits && !isCreatingNew, let current = selectedTemplate {
            Button(t("studio.action.discard")) {
                loadDraft(from: current)
                errorMessage = nil
                statusMessage = nil
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }

        Button(t(isCreatingNew ? "studio.action.create" : "studio.action.save")) {
            saveDraft()
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        .focusEffectDisabled()
        .disabled(!hasUnsavedEdits && !isCreatingNew)
    }

    // MARK: - Actions

    private func initializeSelection() {
        if startInNewDraft {
            beginNewTemplateDraft()
            return
        }
        if let initialSelectedId,
           let target = promptStore.templates.first(where: { $0.id == initialSelectedId })
        {
            selectTemplate(target)
            return
        }
        if let first = filteredTemplates.first ?? promptStore.templates.first {
            selectTemplate(first)
        } else {
            beginNewTemplateDraft()
        }
    }

    func selectTemplate(_ item: AiCustomPromptTemplate) {
        isCreatingNew = false
        selectedId = item.id
        pendingDeleteId = nil
        errorMessage = nil
        statusMessage = nil
        loadDraft(from: item)
    }

    func loadDraft(from item: AiCustomPromptTemplate) {
        draftName = item.resolvedName(localeCode: locale)
        draftIcon = item.icon
        draftCategory = item.category
        draftMode = item.mode
        draftInstruction = item.resolvedInstruction(localeCode: locale)
        draftPinned = item.isPinned
    }

    func beginNewTemplateDraft() {
        isCreatingNew = true
        selectedId = nil
        pendingDeleteId = nil
        errorMessage = nil
        statusMessage = nil
        draftName = ""
        draftIcon = "sparkles"
        draftCategory = .custom
        draftMode = .draftReply
        draftInstruction = ""
        draftPinned = false
    }

    private func appendPlaceholder(_ placeholder: AiPromptPlaceholder) {
        if draftInstruction.isEmpty {
            draftInstruction = placeholder.token
        } else if draftInstruction.hasSuffix(" ") || draftInstruction.hasSuffix("\n") {
            draftInstruction.append(placeholder.token)
        } else {
            draftInstruction.append(" \(placeholder.token)")
        }
    }
}
