import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI
import UniformTypeIdentifiers

/// Modal 840x640 studio sheet compiling scoped multilingual inbox emails into
/// a citation-backed bilingual weekly status report or executive memo.
package struct InboxStatusReportStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var timeWindow: StatusReportTimeWindow = .last7Days
    @State private var template: StatusReportTemplate = .weeklyExecutive
    @State private var outputMode: StatusReportOutputMode = .bilingualParallel
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var keyword: String = ""

    @State private var report: InboxStatusReportResult? = nil
    @State private var includedSections: Set<StatusReportSectionKind> = Set(StatusReportSectionKind.allCases)
    @State private var showMarkdownPreview: Bool = false

    @State private var isCompilingAi: Bool = false
    @State private var fallbackError: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var runGeneration: Int = 0

    package init(store: AppStore, onOpenCompose: @escaping () -> Void) {
        self.store = store
        self.onOpenCompose = onOpenCompose
        let defaultLang = TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
        self._targetLanguage = State(initialValue: defaultLang)
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private var scopedMessages: [MessageSummary] {
        InboxStatusReportEngine.filterScopedMessages(
            messages: store.messages,
            window: timeWindow,
            keyword: keyword
        )
    }

    private var scopeStats: StatusReportScopeStats {
        InboxStatusReportEngine.computeScopeStats(messages: scopedMessages)
    }

    private var citationsByTag: [String: StatusReportCitation] {
        guard let report else { return [:] }
        return Dictionary(uniqueKeysWithValues: report.citations.map { ($0.id, $0) })
    }

    private var renderedMarkdown: String {
        guard let report else { return "" }
        return InboxStatusReportEngine.renderMarkdown(
            report: report,
            includedSections: includedSections,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String {
        InboxStatusReportL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = InboxStatusReportL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            configurationBar
            hairlineDivider

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanner
                    contentBody
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            hairlineDivider
            footerBar
        }
        .frame(minWidth: 780, idealWidth: 840, minHeight: 580, idealHeight: 640)
        .background(palette.canvasDetail)
        .onExitCommand {
            aiTask?.cancel()
            dismiss()
        }
        .onAppear { bootstrapInitialReport() }
        .onDisappear { aiTask?.cancel() }
        .onChange(of: timeWindow) { _, _ in refreshBaselineIfNotAiLocked() }
        .onChange(of: template) { _, _ in refreshBaselineIfNotAiLocked() }
        .onChange(of: outputMode) { _, _ in refreshBaselineIfNotAiLocked() }
        .onChange(of: targetLanguage) { _, _ in refreshBaselineIfNotAiLocked() }
        .onChange(of: keyword) { _, _ in refreshBaselineIfNotAiLocked() }
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - Header & Configuration Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "doc.richtext")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("status_report.studio.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        if report.isDemoData {
                            badgePill(l("status_report.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        } else if report.isAiGenerated {
                            badgePill(l("status_report.badge.ai"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        } else {
                            badgePill(l("status_report.badge.local"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                }

                Text(l("status_report.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            Button {
                compileReport(preferAi: isAiEnabled)
            } label: {
                if isCompilingAi {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small).scaleEffect(0.7)
                        Text(l("status_report.studio.compiling_ai"))
                    }
                } else {
                    Label(
                        l(isAiEnabled ? "status_report.studio.compile_ai" : "status_report.studio.refresh_local"),
                        systemImage: isAiEnabled ? "sparkles" : "arrow.clockwise"
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isCompilingAi || scopedMessages.isEmpty)

            Button(l("status_report.studio.close")) {
                aiTask?.cancel()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var configurationBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                pickerChip(title: l("status_report.control.window")) {
                    Picker("", selection: $timeWindow) {
                        ForEach(StatusReportTimeWindow.allCases) { item in
                            Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }

                pickerChip(title: l("status_report.control.template")) {
                    Picker("", selection: $template) {
                        ForEach(StatusReportTemplate.allCases) { item in
                            Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }

                pickerChip(title: l("status_report.control.output_mode")) {
                    Picker("", selection: $outputMode) {
                        ForEach(StatusReportOutputMode.allCases) { item in
                            Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }

                pickerChip(title: l("status_report.control.target_lang")) {
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .controlSize(.small)
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)

                    TextField(l("status_report.control.keyword_placeholder"), text: $keyword)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)

                    if !keyword.isEmpty {
                        Button {
                            keyword = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                        .help(l("status_report.control.clear_keyword"))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )

                badgePill(
                    lf("status_report.kpi.messages", Int64(scopeStats.messageCount)),
                    fg: scopeStats.messageCount > 0 ? palette.accentPrimary : palette.inkTertiary,
                    bg: scopeStats.messageCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
                )

                if !scopeStats.scriptTags.isEmpty {
                    badgePill(
                        scopeStats.scriptTags.joined(separator: " · "),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    private func pickerChip<Content: View>(
        title: String,
        @ViewBuilder control: () -> Content
    ) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
            control()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Status Banner & Body

    @ViewBuilder
    private var statusBanner: some View {
        if isCompilingAi {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, tint: palette.accentAiSoft) {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(l("status_report.loading.ai"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                }
            }
        } else if let fallbackError, !fallbackError.isEmpty {
            hintBanner(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                message: lf("status_report.hint.fallback_error", fallbackError),
                showSettingsButton: false
            )
        } else if !isAiEnabled && !isDemoActive {
            hintBanner(
                icon: "sparkles",
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                message: l("status_report.hint.ai_disabled"),
                showSettingsButton: true
            )
        }
    }

    private func hintBanner(
        icon: String,
        tint: Color,
        bg: Color,
        message: String,
        showSettingsButton: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if showSettingsButton {
                Button(l("status_report.hint.open_settings")) {
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    @ViewBuilder
    private var contentBody: some View {
        if store.messages.isEmpty {
            emptyStateCard(message: l("status_report.empty.no_messages"), showReset: false)
        } else if scopedMessages.isEmpty {
            emptyStateCard(message: l("status_report.empty.no_scoped_match"), showReset: true)
        } else if let report {
            StatusReportHeadlineCard(
                report: report,
                stats: scopeStats,
                localeCode: localeCode
            )

            ForEach(report.sections) { section in
                StatusReportSectionCard(
                    section: section,
                    template: report.template,
                    outputMode: report.outputMode,
                    citationsByTag: citationsByTag,
                    isIncluded: includedSections.contains(section.kind),
                    localeCode: localeCode,
                    onToggleIncluded: {
                        if includedSections.contains(section.kind) {
                            includedSections.remove(section.kind)
                        } else {
                            includedSections.insert(section.kind)
                        }
                    },
                    onSelectCitation: { citation in
                        jumpToCitation(citation)
                    }
                )
            }

            if !report.citations.isEmpty {
                StatusReportProvenanceCard(
                    citations: report.citations,
                    localeCode: localeCode,
                    onSelectCitation: { citation in
                        jumpToCitation(citation)
                    }
                )
            }

            StatusReportMarkdownPreviewCard(
                markdown: renderedMarkdown,
                localeCode: localeCode,
                isExpanded: $showMarkdownPreview
            )
        }
    }

    private func emptyStateCard(message: String, showReset: Bool) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Text(message)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                if showReset {
                    Button(l("status_report.empty.reset_filters")) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            timeWindow = .allVisible
                            keyword = ""
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space5)
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            let footerText: String = {
                if report?.isDemoData == true { return l("status_report.footer.demo") }
                if report?.isAiGenerated == true { return l("status_report.footer.ai") }
                return l("status_report.footer.local")
            }()

            Text(footerText)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            Spacer(minLength: 8)

            Button {
                saveMarkdownFile()
            } label: {
                Label(l("status_report.action.save_md"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil || scopedMessages.isEmpty)

            Button {
                copyMarkdown()
            } label: {
                Label(l("status_report.action.copy_md"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil || scopedMessages.isEmpty)

            Button {
                draftEmailInCompose()
            } label: {
                Label(l("status_report.action.draft_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(report == nil || scopedMessages.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 4)
        .background(palette.surfaceCard)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .fixedSize()
    }

    // MARK: - Actions & AI Compilation

    private func bootstrapInitialReport() {
        guard report == nil else { return }
        if isDemoActive {
            var initialScoped = scopedMessages
            if initialScoped.isEmpty && !store.messages.isEmpty {
                timeWindow = .allVisible
                initialScoped = store.messages
            }
            report = InboxStatusReportEngine.demoReport(
                messages: initialScoped,
                template: template,
                outputMode: outputMode,
                targetLanguage: targetLanguage,
                uiLocaleCode: localeCode
            )
            return
        }

        report = InboxStatusReportEngine.localBaselineReport(
            messages: scopedMessages,
            template: template,
            outputMode: outputMode,
            targetLanguage: targetLanguage,
            uiLocaleCode: localeCode
        )
    }

    private func refreshBaselineIfNotAiLocked() {
        if isDemoActive && !isAiEnabled {
            report = InboxStatusReportEngine.demoReport(
                messages: scopedMessages,
                template: template,
                outputMode: outputMode,
                targetLanguage: targetLanguage,
                uiLocaleCode: localeCode
            )
            return
        }
        if report?.isAiGenerated != true || report?.isDemoData == true {
            report = isDemoActive
                ? InboxStatusReportEngine.demoReport(
                    messages: scopedMessages,
                    template: template,
                    outputMode: outputMode,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: localeCode
                )
                : InboxStatusReportEngine.localBaselineReport(
                    messages: scopedMessages,
                    template: template,
                    outputMode: outputMode,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: localeCode
                )
        }
    }

    private func compileReport(preferAi: Bool) {
        aiTask?.cancel()
        runGeneration &+= 1
        let gen = runGeneration
        fallbackError = nil

        let currentScoped = scopedMessages
        guard !currentScoped.isEmpty else {
            report = nil
            isCompilingAi = false
            return
        }

        if !preferAi {
            report = isDemoActive
                ? InboxStatusReportEngine.demoReport(
                    messages: currentScoped,
                    template: template,
                    outputMode: outputMode,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: localeCode
                )
                : InboxStatusReportEngine.localBaselineReport(
                    messages: currentScoped,
                    template: template,
                    outputMode: outputMode,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: localeCode
                )
            isCompilingAi = false
            return
        }

        isCompilingAi = true
        let activeTemplate = template
        let activeOutputMode = outputMode
        let activeTargetLang = targetLanguage
        let activeLocale = localeCode
        let activeKeyword = keyword
        let demoActive = isDemoActive

        aiTask = Task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(
                isDemo: demoActive,
                localeCode: activeLocale
            )
            let built = InboxStatusReportEngine.buildPrompts(
                messages: currentScoped,
                template: activeTemplate,
                outputMode: activeOutputMode,
                targetLanguage: activeTargetLang,
                uiLocaleCode: activeLocale,
                keyword: activeKeyword
            )

            do {
                let res = try await store.client.aiCompleteText(
                    system: built.system,
                    prompt: built.prompt,
                    scenario: "analysis",
                    outputLanguage: activeTargetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled, gen == runGeneration else { return }
                if let parsed = InboxStatusReportEngine.parseAiResponse(
                    res.text,
                    messages: currentScoped,
                    template: activeTemplate,
                    outputMode: activeOutputMode,
                    targetLanguage: activeTargetLang,
                    uiLocaleCode: activeLocale
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        report = parsed
                    }
                    isCompilingAi = false
                    return
                }
                fallbackError = "JSON format mismatch"
            } catch {
                guard !Task.isCancelled, gen == runGeneration else { return }
                fallbackError = error.localizedDescription
            }

            guard !Task.isCancelled, gen == runGeneration else { return }
            report = demoActive
                ? InboxStatusReportEngine.demoReport(
                    messages: currentScoped,
                    template: activeTemplate,
                    outputMode: activeOutputMode,
                    targetLanguage: activeTargetLang,
                    uiLocaleCode: activeLocale
                )
                : InboxStatusReportEngine.localBaselineReport(
                    messages: currentScoped,
                    template: activeTemplate,
                    outputMode: activeOutputMode,
                    targetLanguage: activeTargetLang,
                    uiLocaleCode: activeLocale
                )
            isCompilingAi = false
        }
    }

    private func jumpToCitation(_ citation: StatusReportCitation) {
        aiTask?.cancel()
        store.selectSingleMessage(citation.messageId)
        dismiss()
        Task {
            await store.loadMessageDetail(id: citation.messageId, allowRemote: false)
        }
    }

    private func copyMarkdown() {
        guard !renderedMarkdown.isEmpty else { return }
        store.copyWithToast(value: renderedMarkdown, label: l("status_report.toast.copied_md"))
    }

    private func saveMarkdownFile() {
        guard !renderedMarkdown.isEmpty else { return }
        let panel = NSSavePanel()
        panel.title = l("status_report.save_panel.title")
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = l("status_report.save_panel.default_name")

        guard panel.runModal() == .OK, let destURL = panel.url else { return }
        do {
            try renderedMarkdown.write(to: destURL, atomically: true, encoding: .utf8)
            store.showActionToast(lf("status_report.toast.saved_md", destURL.lastPathComponent))
        } catch {
            store.showActionToast(lf("status_report.toast.save_failed", error.localizedDescription))
        }
    }

    private func draftEmailInCompose() {
        guard let report else { return }
        store.prepareNewCompose()
        store.composeState.subject = report.reportTitle
        let body = InboxStatusReportEngine.renderEmailBody(
            report: report,
            includedSections: includedSections,
            localeCode: localeCode
        )
        let sig = store.signatureForAccount(id: store.composeState.accountId)
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: body, signature: sig)
        store.showActionToast(l("status_report.toast.draft_ready"))
        dismiss()
        onOpenCompose()
    }
}
