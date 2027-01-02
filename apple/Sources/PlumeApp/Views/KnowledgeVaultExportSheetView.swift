import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

/// Native 820×580 dual-pane Atelier studio for compiling emails into an
/// Obsidian-ready Markdown Knowledge Vault with live preview and safe disk export.
struct KnowledgeVaultExportSheetView: View {
    @Bindable var store: AppStore
    let initialMessages: [MessageSummary]?

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var options: KnowledgeVaultOptions
    @State private var detailsById: [String: MessageDetail] = [:]
    @State private var demoDetails: [MessageDetail] = []
    @State var usingDemoDataset: Bool = false
    @State var plan: KnowledgeVaultPlan = .empty
    @State var selectedFilePath: String? = nil

    @State private var hydratingTotal: Int = 0
    @State private var hydratingCompleted: Int = 0
    @State private var copiedPreview: Bool = false
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State var lastWriteResult: KnowledgeVaultWriteResult? = nil
    @State var exportErrorMessage: String? = nil

    @State var showAiDrawer: Bool = false
    @State var aiStyle: KnowledgeVaultAiStyle = .executiveBilingual
    @State var aiTargetLanguage: TranslationTargetLanguage
    @State var aiIncludeFrontmatterTags: Bool = true
    @State var aiPreviewMode: KnowledgeVaultAiPreviewMode = .aiEnriched
    @State var enrichmentsByPath: [String: KnowledgeVaultAiEnrichment] = [:]
    @State var aiBatchProgress: KnowledgeVaultAiBatchProgress = .idle
    @State var aiIsRunningSingle: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var showAiPreviewSheet: Bool = false
    @State var aiSingleTask: Task<Void, Never>? = nil
    @State var aiBatchTask: Task<Void, Never>? = nil

    init(store: AppStore, initialMessages: [MessageSummary]? = nil) {
        self.store = store
        self.initialMessages = initialMessages
        let initialScope: VaultExportScope = initialMessages != nil ? .providedSelection : .currentList
        _options = State(initialValue: KnowledgeVaultOptions(scope: initialScope))
        _aiTargetLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
    }

    var localeCode: String { store.effectiveLocaleCode }

    private func l(_ key: String) -> String {
        KnowledgeVaultL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var availableScopes: [VaultExportScope] {
        if initialMessages != nil {
            return VaultExportScope.allCases
        }
        return [.currentList, .unreadOnly, .starredOnly]
    }

    private var activeSummaries: [MessageSummary] {
        if usingDemoDataset {
            return demoDetails.map(\.summary)
        }
        return initialMessages ?? store.messages
    }

    private var selectedPreviewFile: KnowledgeVaultNote? {
        let activePlan = displayedPreviewPlan
        if let selectedFilePath,
           let matched = activePlan.allFiles.first(where: { $0.relativePath == selectedFilePath })
        {
            return matched
        }
        return activePlan.allFiles.first
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                leftConfigPane
                    .frame(width: 290)
                    .background(palette.canvasList)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1)

                rightPreviewPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .task {
            await prepareSourceAndHydrate()
        }
        .onChange(of: options) { oldValue, newValue in
            lastWriteResult = nil
            exportErrorMessage = nil
            if oldValue.redactSensitiveData != newValue.redactSensitiveData {
                enrichmentsByPath.removeAll()
            }
            recomputePlan()
        }
        .onChange(of: localeCode) { _, _ in
            if usingDemoDataset {
                demoDetails = KnowledgeVaultEngine.demoDetails(localeCode: localeCode)
            }
            recomputePlan()
        }
        .sheet(isPresented: $showAiPreviewSheet) {
            aiPreviewSheetSlot
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
            cancelAiTasks()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "books.vertical.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("vault.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if usingDemoDataset {
                        Text(l("vault.sheet.demo_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAi.opacity(palette.isDark ? 0.18 : 0.10)))
                    }
                }

                Text(l("vault.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: PlumeMetrics.space2) {
                aiHeaderToggleButton

                if !usingDemoDataset {
                    Button {
                        loadDemoDataset()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles.rectangle.stack")
                                .font(.system(size: 11, weight: .semibold))
                            Text(l("vault.sheet.load_demo"))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }

                Button {
                    dismiss()
                } label: {
                    Text(l("vault.sheet.done"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Left Configuration Pane (~290pt)

    private var leftConfigPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                sectionHeader(l("vault.section.scope"))
                scopeSelectorGrid

                Divider().overlay(palette.borderSubtle)

                sectionHeader(l("vault.section.structure"))
                labeledSegmentedControl(
                    label: l("vault.label.grouping"),
                    selection: $options.groupingMode,
                    items: VaultGroupingMode.allCases
                ) { mode in
                    mode.localizedTitle(localeCode: localeCode)
                }

                labeledSegmentedControl(
                    label: l("vault.label.link_style"),
                    selection: $options.linkStyle,
                    items: VaultLinkStyle.allCases
                ) { style in
                    style.localizedTitle(localeCode: localeCode)
                }

                labeledSegmentedControl(
                    label: l("vault.label.filename_pattern"),
                    selection: $options.filenamePattern,
                    items: VaultFilenamePattern.allCases
                ) { pattern in
                    pattern.localizedTitle(localeCode: localeCode)
                }

                Divider().overlay(palette.borderSubtle)

                sectionHeader(l("vault.section.options"))
                VStack(alignment: .leading, spacing: 8) {
                    optionToggleRow(l("vault.toggle.frontmatter"), isOn: $options.includeFrontmatter)
                    optionToggleRow(l("vault.toggle.strip_quotes"), isOn: $options.stripQuotedReplies)
                    optionToggleRow(l("vault.toggle.attachments"), isOn: $options.includeAttachmentsTable)
                    optionToggleRow(l("vault.toggle.deep_link"), isOn: $options.includeDeepLink)
                    optionToggleRow(l("vault.toggle.index_moc"), isOn: $options.generateIndexMOC)
                    optionToggleRow(l("vault.toggle.redact_pii"), isOn: $options.redactSensitiveData, isAccent: true)
                }

                Divider().overlay(palette.borderSubtle)

                summaryCapsules
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.inkSecondary)
    }

    private var scopeSelectorGrid: some View {
        let providedCount = Int64((initialMessages ?? []).count)
        return VStack(spacing: 5) {
            ForEach(availableScopes) { scope in
                let isSelected = options.scope == scope
                let labelText = scope == .providedSelection
                    ? lf("vault.scope.provided_selection", providedCount)
                    : scope.localizedTitle(localeCode: localeCode)

                Button {
                    options.scope = scope
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: scope.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                            .frame(width: 14)

                        Text(labelText)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(palette.accentPrimary)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                isSelected ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
                    .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func labeledSegmentedControl<T: Hashable & Identifiable>(
        label: String,
        selection: Binding<T>,
        items: [T],
        titleFor: @escaping (T) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 3) {
                ForEach(items) { item in
                    let isSelected = selection.wrappedValue == item
                    Button {
                        selection.wrappedValue = item
                    } label: {
                        Text(titleFor(item))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .regular)
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                            )
                            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
        }
    }

    private func optionToggleRow(_ title: String, isOn: Binding<Bool>, isAccent: Bool = false) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isAccent && isOn.wrappedValue ? palette.accentPrimary : palette.inkPrimary)
                .lineLimit(1)
            Spacer(minLength: 4)
            Toggle("", isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
        }
    }

    private var summaryCapsules: some View {
        let formattedSize = ByteCountFormatter.string(fromByteCount: Int64(effectiveVaultPlan.totalBytes), countStyle: .file)
        return PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            statCapsule(icon: "doc.plaintext", text: lf("vault.stats.notes", Int64(effectiveVaultPlan.notes.count)))
            statCapsule(icon: "envelope", text: lf("vault.stats.messages", Int64(effectiveVaultPlan.totalMessages)))
            statCapsule(icon: "internaldrive", text: lf("vault.stats.bytes", formattedSize))
        }
    }

    private func statCapsule(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(palette.surfaceCard))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Right Live Preview Pane (~530pt)

    private var rightPreviewPane: some View {
        VStack(spacing: 0) {
            previewToolbar
            Divider().overlay(palette.borderSubtle)

            if showAiDrawer {
                aiDrawerSlot
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                Divider().overlay(palette.borderSubtle)
            }

            if let file = selectedPreviewFile {
                ScrollView([.vertical, .horizontal]) {
                    Text(file.markdownContent)
                        .font(.system(size: 12, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(PlumeMetrics.space4)
                }
                .background(palette.surfaceCard)
                .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .padding(PlumeMetrics.space3)
            } else {
                emptyPreviewState
            }
        }
    }

    private var previewToolbar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !plan.allFiles.isEmpty {
                Picker(l("vault.preview.file_picker"), selection: Binding(
                    get: { selectedPreviewFile?.relativePath ?? "" },
                    set: { selectedFilePath = $0 }
                )) {
                    ForEach(plan.allFiles) { file in
                        Text(previewDisplayLabel(for: file))
                            .tag(file.relativePath)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 340, alignment: .leading)
            } else {
                Text(l("vault.preview.file_picker"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiPreviewTogglePill

            Button {
                copySelectedPreview()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedPreview ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(copiedPreview ? palette.accentSuccess : palette.inkSecondary)
                    Text(l(copiedPreview ? "vault.preview.copied" : "vault.preview.copy"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedPreviewFile == nil)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private func previewDisplayLabel(for file: KnowledgeVaultNote) -> String {
        if file.relativePath == "index.md" {
            return l("vault.preview.index_label")
        }
        return "\(file.relativePath) — \(file.title)"
    }

    private var emptyPreviewState: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            Text(l("vault.preview.empty_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Text(l("vault.preview.empty_desc"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)

            Button {
                loadDemoDataset()
            } label: {
                Text(l("vault.sheet.load_demo"))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        SettingsFooterBar {
            statusTextView

            Spacer(minLength: PlumeMetrics.space2)

            if let result = lastWriteResult {
                Button {
                    let revealURL = result.indexFileURL ?? result.rootDirectoryURL
                    NSWorkspace.shared.activateFileViewerSelecting([revealURL])
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "folder")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l("vault.action.reveal_finder"))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button {
                chooseFolderAndExport()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l("vault.action.export"))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(plan.isEmpty)
        }
    }

    @ViewBuilder
    private var statusTextView: some View {
        if let exportErrorMessage {
            Label {
                Text(lf("vault.status.error", exportErrorMessage))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(1)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.accentDanger)
            }
        } else if let result = lastWriteResult {
            let sizeStr = ByteCountFormatter.string(fromByteCount: Int64(result.totalBytes), countStyle: .file)
            Label {
                Text(lf("vault.status.exported", Int64(result.filesWritten), sizeStr, result.rootDirectoryURL.lastPathComponent))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
                    .lineLimit(1)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.accentSuccess)
            }
        } else if hydratingTotal > 0 && hydratingCompleted < hydratingTotal {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.75)
                Text(lf("vault.preview.hydrating", Int64(hydratingCompleted), Int64(hydratingTotal)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        } else {
            Text(lf("vault.status.ready", Int64(plan.allFiles.count)))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
    }

    // MARK: - Actions & Compilation

    private func prepareSourceAndHydrate() async {
        let summaries = initialMessages ?? store.messages
        if summaries.isEmpty {
            loadDemoDataset()
            return
        }

        usingDemoDataset = false
        if let activeDetail = store.selectedDetail {
            detailsById[activeDetail.id] = activeDetail
        }
        recomputePlan()

        let missingIds = summaries.map(\.id).filter { detailsById[$0] == nil }
        guard !missingIds.isEmpty else { return }

        let targetIds = Array(missingIds.prefix(60))
        hydratingTotal = targetIds.count
        hydratingCompleted = 0

        for id in targetIds {
            if Task.isCancelled { break }
            if let detail = try? await store.client.readMessage(id: id, allowRemote: false) {
                detailsById[id] = detail
            }
            hydratingCompleted += 1
            if hydratingCompleted % 5 == 0 || hydratingCompleted == targetIds.count {
                recomputePlan()
            }
        }
    }

    private func loadDemoDataset() {
        demoDetails = KnowledgeVaultEngine.demoDetails(localeCode: localeCode)
        usingDemoDataset = true
        if options.scope == .providedSelection {
            options.scope = .currentList
        }
        lastWriteResult = nil
        exportErrorMessage = nil
        recomputePlan()
    }

    private func recomputePlan() {
        let compiled: KnowledgeVaultPlan
        if usingDemoDataset {
            compiled = KnowledgeVaultEngine.compile(
                details: demoDetails,
                options: options,
                localeCode: localeCode
            )
        } else {
            compiled = KnowledgeVaultEngine.compile(
                summaries: activeSummaries,
                detailsById: detailsById,
                options: options,
                localeCode: localeCode
            )
        }

        plan = compiled
        if let current = selectedFilePath,
           compiled.allFiles.contains(where: { $0.relativePath == current })
        {
            selectedFilePath = current
        } else {
            selectedFilePath = compiled.allFiles.first?.relativePath
        }
    }

    private func copySelectedPreview() {
        guard let file = selectedPreviewFile else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(file.markdownContent, forType: .string)

        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedPreview = true
        }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedPreview = false
            }
        }
    }

    private func chooseFolderAndExport() {
        let exportPlan = effectiveVaultPlan
        guard !exportPlan.isEmpty else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = l("vault.action.export")
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            let planSnapshot = exportPlan
            Task {
                let result = await Task.detached(priority: .userInitiated) { () -> Result<KnowledgeVaultWriteResult, Error> in
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    return Result {
                        try KnowledgeVaultEngine.writeVault(plan: planSnapshot, to: url)
                    }
                }.value
                await MainActor.run {
                    switch result {
                    case .success(let writeResult):
                        lastWriteResult = writeResult
                        exportErrorMessage = nil
                    case .failure(let error):
                        lastWriteResult = nil
                        exportErrorMessage = error.localizedDescription
                    }
                }
            }
        }
    }
}
