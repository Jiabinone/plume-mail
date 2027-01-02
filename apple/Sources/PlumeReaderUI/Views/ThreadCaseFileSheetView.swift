import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

private struct CaseFileHydrationKey: Equatable {
    let messageIds: [String]
    let viewingDemo: Bool
}

struct ThreadCaseFileSheetView: View {
    @Bindable var store: AppStore
    let currentMessageId: String

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var options = ThreadCaseFileOptions()
    @State private var selectedMessageIds: Set<String> = []
    @State private var hasInitialized: Bool = false
    @State var isViewingDemoSample: Bool = false

    @State private var detailsById: [String: MessageDetail] = [:]
    @State private var isHydrating: Bool = false
    @State private var hydratedCount: Int = 0
    @State private var hydrationTotal: Int = 0

    @State private var isExportingPDF: Bool = false
    @State private var didCopySummary: Bool = false
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    @State var showAiBriefDrawer: Bool = false
    @State var aiAudience: ThreadCaseFileAiAudience = .executiveHandoff
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var includeAiBriefInExport: Bool = true
    @State var includeBilingualCover: Bool = false
    @State var includeAiTurnsInExport: Bool = false
    @State var aiBrief: ThreadCaseFileAiBrief? = nil
    @State var aiSecondaryBrief: ThreadCaseFileAiSecondaryBrief? = nil
    @State var aiTranslatedTurns: [String: ThreadCaseFileTurnTranslation] = [:]
    @State var isRunningAiBrief: Bool = false
    @State var isTranslatingTurns: Bool = false
    @State var aiBriefError: String? = nil
    @State var aiTask: Task<Void, Never>? = nil
    @State var showAiHandoffSheet: Bool = false

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var demoSample: (messages: [MessageSummary], detailsById: [String: MessageDetail]) {
        ThreadCaseFileEngine.demoSampleThread(localeCode: localeCode)
    }

    private var sourceMessages: [MessageSummary] {
        let base = isViewingDemoSample ? demoSample.messages : store.threadMessages
        return ThreadTimelineHelper.orderedChronologically(base)
    }

    private var activeDetailsById: [String: MessageDetail] {
        if isViewingDemoSample { return demoSample.detailsById }
        var merged = detailsById
        if let selected = store.selectedDetail { merged[selected.id] = selected }
        return merged
    }

    var selectedMessages: [MessageSummary] {
        sourceMessages.filter { selectedMessageIds.contains($0.id) }
    }

    var document: ThreadCaseFileDocument {
        ThreadCaseFileEngine.buildDocument(
            messages: selectedMessages, detailsById: activeDetailsById,
            options: options, localeCode: localeCode
        )
    }

    private var hasUnhydratedSelection: Bool {
        !isViewingDemoSample && selectedMessages.contains { activeDetailsById[$0.id] == nil }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if showAiBriefDrawer {
                aiBriefDrawerSlot
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
            }

            HStack(spacing: 0) {
                configurationSidebar.frame(width: 304)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                previewPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear { initializeIfNeeded() }
        .onDisappear {
            copyResetTask?.cancel(); copyResetTask = nil
            feedbackResetTask?.cancel(); feedbackResetTask = nil
            aiTask?.cancel(); aiTask = nil
        }
        .onChange(of: options.redactPII) { invalidateAiArtifacts() }
        .sheet(isPresented: $showAiHandoffSheet) { aiHandoffSheetSlot }
        .task(id: CaseFileHydrationKey(messageIds: sourceMessages.map(\.id), viewingDemo: isViewingDemoSample)) {
            await hydrateThreadBodies()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "doc.richtext.fill")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("case_file.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if isViewingDemoSample {
                        Text(l("case_file.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Text(l("case_file.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiBriefHeaderButton

            if isDemoActive || store.threadMessages.isEmpty {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { toggleDemoSource() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isViewingDemoSample ? "arrow.uturn.backward" : "sparkles").font(.system(size: 10, weight: .semibold))
                        Text(l(isViewingDemoSample ? "case_file.sheet.use_thread" : "case_file.sheet.use_demo"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: isViewingDemoSample ? .primary : .secondary, compact: true))
                .disabled(isViewingDemoSample && store.threadMessages.isEmpty)
                .fixedSize(horizontal: true, vertical: false)
                .help(l("case_file.sheet.use_demo_help"))
            }

            Button { dismiss() } label: {
                Text(l("case_file.sheet.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false).keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasDetail)
    }

    // MARK: - Left Configuration Sidebar

    private var configurationSidebar: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                presetSection
                metadataSection
                optionsSection
                messagesSection
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasList.opacity(palette.isDark ? 0.55 : 0.72))
    }

    private var presetSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel(l("case_file.preset.section"))
            ForEach(ThreadCaseFilePreset.allCases) { preset in
                let isSelected = options.preset == preset
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { options.preset = preset }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: preset.systemImage)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                            .frame(width: 18)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(preset.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium).foregroundStyle(palette.inkPrimary)
                            Text(preset.localizedDescription(localeCode: localeCode))
                                .font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentPrimary)
                        }
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard.opacity(0.75)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentPrimary.opacity(0.38) : palette.borderSubtle, lineWidth: 0.75))
                    .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                }
                .buttonStyle(.plain).focusEffectDisabled()
            }
        }
    }

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel(l("case_file.meta.section"))
            VStack(alignment: .leading, spacing: 4) {
                Text(l("case_file.meta.title_label")).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary)
                TextField(l("case_file.meta.title_placeholder"), text: $options.caseTitle).textFieldStyle(.roundedBorder).controlSize(.small)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(l("case_file.meta.note_label")).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary)
                TextField(l("case_file.meta.note_placeholder"), text: $options.referenceNote).textFieldStyle(.roundedBorder).controlSize(.small)
            }
        }
    }

    private var optionsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            sectionLabel(l("case_file.options.section"))
            VStack(alignment: .leading, spacing: 5) {
                optionCheckbox(l("case_file.options.cover"), isOn: $options.includeCover)
                optionCheckbox(l("case_file.options.toc"), isOn: $options.includeTOC)
                optionCheckbox(l("case_file.options.participants"), isOn: $options.includeParticipants)
                optionCheckbox(l("case_file.options.attachments"), isOn: $options.includeAttachments)
                optionCheckbox(l("case_file.options.headers"), isOn: $options.includeHeaders)

                HStack(spacing: 6) {
                    Toggle(isOn: $options.redactPII) {
                        HStack(spacing: 4) {
                            Image(systemName: "eye.slash.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(options.redactPII ? palette.accentDanger : palette.inkTertiary)
                            Text(l("case_file.options.redact_pii"))
                                .plumeFont(PlumeTypography.caption).fontWeight(options.redactPII ? .semibold : .regular)
                                .foregroundStyle(palette.inkPrimary).lineLimit(1)
                        }
                    }
                    .toggleStyle(.checkbox).controlSize(.small).help(l("case_file.options.redact_pii_help"))
                    Spacer(minLength: 0)
                    if options.redactPII && document.totalRedactionCount > 0 {
                        Text("\(document.totalRedactionCount)")
                            .font(.system(size: 10, weight: .semibold, design: .rounded)).monospacedDigit()
                            .foregroundStyle(palette.accentDanger).padding(.horizontal, 5.5).padding(.vertical, 1)
                            .background(Capsule().fill(palette.accentDangerSoft))
                    }
                }
                .padding(.top, 2)
            }
            .padding(9)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard.opacity(0.65)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
    }

    private func optionCheckbox(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
        }
        .toggleStyle(.checkbox).controlSize(.small)
    }

    private var messagesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                sectionLabel(l("case_file.messages.section"))
                Text(lf("case_file.messages.selected_ratio", Int64(selectedMessages.count), Int64(sourceMessages.count)))
                    .font(.system(size: 10, weight: .semibold, design: .rounded)).monospacedDigit().foregroundStyle(palette.accentPrimary)
                Spacer(minLength: 0)
                Button(l("case_file.messages.select_all")) { selectedMessageIds = Set(sourceMessages.map(\.id)) }
                    .buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.accentPrimary)
                Text("·").foregroundStyle(palette.inkTertiary).font(.system(size: 10))
                Button(l("case_file.messages.invert")) {
                    selectedMessageIds = Set(sourceMessages.map(\.id)).subtracting(selectedMessageIds)
                }
                .buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary)
            }

            if isHydrating {
                HStack(spacing: 5) {
                    ProgressView().controlSize(.mini)
                    Text(lf("case_file.messages.hydrating", Int64(hydratedCount), Int64(hydrationTotal)))
                        .font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary)
                }
            } else if hasUnhydratedSelection {
                Text(l("case_file.messages.snippet_fallback")).font(.system(size: 10)).foregroundStyle(palette.inkTertiary)
            }

            VStack(spacing: 4) {
                ForEach(Array(sourceMessages.enumerated()), id: \.element.id) { idx, msg in
                    messageCheckRow(index: idx + 1, message: msg)
                }
            }
        }
    }

    private func messageCheckRow(index: Int, message: MessageSummary) -> some View {
        let isChecked = selectedMessageIds.contains(message.id)
        let isCurrent = message.id == currentMessageId && !isViewingDemoSample

        return Button {
            if isChecked { selectedMessageIds.remove(message.id) } else { selectedMessageIds.insert(message.id) }
        } label: {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12)).foregroundStyle(isChecked ? palette.accentPrimary : palette.inkTertiary).padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text("#\(index)").font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(palette.accentPrimary)
                        Text(message.from.displayLabel).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        if isCurrent { Circle().fill(palette.accentPrimary).frame(width: 5, height: 5) }
                        Spacer(minLength: 0)
                        if message.hasAttachments { Image(systemName: "paperclip").font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary) }
                    }
                    Text(message.snippet.isEmpty ? message.subject : message.snippet)
                        .font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(isChecked ? palette.surfaceCard : palette.surfaceSubtle.opacity(0.45)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).strokeBorder(isChecked ? palette.borderSubtle : Color.clear, lineWidth: 0.75))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).focusEffectDisabled()
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary).textCase(.uppercase)
    }

    // MARK: - Right Live Light-Paper Preview Pane

    private var previewPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Image(systemName: "doc.text.viewfinder").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text(l("case_file.preview.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 4)
                badgePill(l("case_file.preview.paper_badge"), icon: "sun.max.fill", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                badgePill(l("case_file.preview.sandbox_badge"), icon: "lock.shield.fill", fg: palette.accentOtp, bg: palette.accentOtpSoft)
            }
            .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 7)
            .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.65))

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if selectedMessages.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "doc.badge.ellipsis").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(l("case_file.messages.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
            } else {
                ThreadCaseFileWebPreview(html: effectiveExportHTML)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white)
            }
        }
    }

    private func badgePill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                kpiChip(lf("case_file.kpi.messages", Int64(document.entries.count)), fg: palette.inkPrimary, bg: palette.surfaceCard)
                kpiChip(lf("case_file.kpi.participants", Int64(document.participants.count)), fg: palette.inkPrimary, bg: palette.surfaceCard)
                kpiChip(lf("case_file.kpi.attachments", Int64(document.attachmentManifest.count)), fg: palette.inkPrimary, bg: palette.surfaceCard)
                if options.redactPII || document.totalRedactionCount > 0 {
                    kpiChip(lf("case_file.kpi.redactions", Int64(document.totalRedactionCount)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                }
            }

            if let feedbackMessage {
                Text(feedbackMessage).font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    .lineLimit(1).truncationMode(.middle)
            }

            Spacer(minLength: 4)

            Button { copySummary() } label: {
                HStack(spacing: 4) {
                    Image(systemName: didCopySummary ? "checkmark" : "doc.on.doc").font(.system(size: 10.5, weight: .semibold))
                    Text(l(didCopySummary ? "case_file.action.copied_summary" : "case_file.action.copy_summary")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedMessages.isEmpty).fixedSize(horizontal: true, vertical: false)

            Button { Task { await runPrint() } } label: {
                HStack(spacing: 4) {
                    Image(systemName: "printer").font(.system(size: 10.5, weight: .semibold))
                    Text(l("case_file.action.print")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedMessages.isEmpty || isExportingPDF).fixedSize(horizontal: true, vertical: false)

            Button { Task { await runExportPDF() } } label: {
                HStack(spacing: 5) {
                    if isExportingPDF { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "arrow.down.doc.fill").font(.system(size: 10.5, weight: .semibold)) }
                    Text(l(isExportingPDF ? "case_file.action.exporting" : "case_file.action.export_pdf")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(selectedMessages.isEmpty || isExportingPDF).fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.canvasDetail)
    }

    private func kpiChip(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10.5, weight: .medium)).monospacedDigit().foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 3).background(Capsule().fill(bg))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75)).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Lifecycle, Hydration & Actions

    private func initializeIfNeeded() {
        guard !hasInitialized else { return }
        hasInitialized = true
        aiTargetLanguage = TranslationTargetLanguage.from(code: localeCode)
        if store.threadMessages.isEmpty && isDemoActive { isViewingDemoSample = true }
        resetSelectionFromSource()
    }

    private func toggleDemoSource() {
        isViewingDemoSample.toggle()
        invalidateAiArtifacts()
        resetSelectionFromSource()
    }

    private func resetSelectionFromSource() {
        let msgs = sourceMessages
        selectedMessageIds = Set(msgs.map(\.id))
        options.caseTitle = msgs.map { $0.subject.trimmingCharacters(in: .whitespacesAndNewlines) }.first { !$0.isEmpty } ?? ""
    }

    private func hydrateThreadBodies() async {
        guard !isViewingDemoSample else { return }
        let targets = sourceMessages.prefix(ThreadCaseFileEngine.maxHydrationCount)
            .filter { detailsById[$0.id] == nil && store.selectedDetail?.id != $0.id }
        guard !targets.isEmpty else { return }

        isHydrating = true; hydratedCount = 0; hydrationTotal = targets.count
        defer { isHydrating = false }

        for msg in targets {
            guard !Task.isCancelled else { return }
            if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false), !Task.isCancelled {
                detailsById[msg.id] = detail
            }
            hydratedCount += 1
        }
    }

    private func copySummary() {
        let summary = effectiveExportMarkdown
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(summary, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopySummary = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            didCopySummary = false
        }
        let msg = l("case_file.toast.copied_summary")
        showFeedback(msg, isError: false)
        store.showActionToast(msg)
    }

    private func runExportPDF() async {
        guard !selectedMessages.isEmpty, !isExportingPDF else { return }
        isExportingPDF = true; defer { isExportingPDF = false }
        let filename = ThreadCaseFileEngine.sanitizeFilename(title: document.title)
        do {
            if let savedURL = try await ThreadCaseFileExportRunner.exportPDF(html: effectiveExportHTML, suggestedFilename: filename) {
                let msg = lf("case_file.toast.exported_pdf", savedURL.lastPathComponent)
                showFeedback(msg, isError: false)
                store.showActionToast(msg)
            }
        } catch {
            let msg = lf("case_file.toast.export_failed", error.localizedDescription)
            showFeedback(msg, isError: true)
            store.showActionToast(msg)
        }
    }

    private func runPrint() async {
        guard !selectedMessages.isEmpty, !isExportingPDF else { return }
        isExportingPDF = true; defer { isExportingPDF = false }
        let jobTitle = ThreadCaseFileEngine.sanitizeFilename(title: document.title)
        do {
            try await ThreadCaseFileExportRunner.printDocument(html: effectiveExportHTML, jobTitle: jobTitle)
        } catch {
            let msg = lf("case_file.toast.print_failed", error.localizedDescription)
            showFeedback(msg, isError: true)
            store.showActionToast(msg)
        }
    }

    func showFeedback(_ message: String, isError: Bool) {
        feedbackResetTask?.cancel()
        feedbackMessage = message; feedbackIsError = isError
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
        }
    }

    private func l(_ key: String) -> String { ThreadCaseFileL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ThreadCaseFileL10n.string(key, localeCode: localeCode), arguments: args)
    }
}

// MARK: - Sandboxed Light-Paper WKWebView Preview & Offscreen PDF/Print Runner

private struct ThreadCaseFileWebPreview: NSViewRepresentable {
    let html: String

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> WKWebView {
        let config = ThreadCaseFileExportRunner.makeSandboxedConfig()
        let webView = WKWebView(frame: .zero, configuration: config)
        webView.appearance = NSAppearance(named: .aqua)
        webView.navigationDelegate = context.coordinator
        context.coordinator.lastHTML = html
        ThreadCaseFileExportRunner.attachRemoteBlockRules(to: config.userContentController)
        webView.loadHTMLString(html, baseURL: nil)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        guard context.coordinator.lastHTML != html else { return }
        context.coordinator.lastHTML = html
        context.coordinator.debounceTask?.cancel()
        let latestHTML = html
        let coordinator = context.coordinator
        coordinator.debounceTask = Task { @MainActor [weak coordinator, weak webView] in
            try? await Task.sleep(nanoseconds: 80_000_000)
            guard !Task.isCancelled, let coordinator, let webView, coordinator.lastHTML == latestHTML else { return }
            webView.loadHTMLString(latestHTML, baseURL: nil)
        }
    }

    static func dismantleNSView(_ nsView: WKWebView, coordinator: Coordinator) {
        coordinator.debounceTask?.cancel(); coordinator.debounceTask = nil; nsView.navigationDelegate = nil
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var lastHTML: String = ""
        var debounceTask: Task<Void, Never>? = nil
        deinit { debounceTask?.cancel() }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            let scheme = navigationAction.request.url?.scheme?.lowercased()
            decisionHandler((isMainFrame && (scheme == nil || scheme == "about")) ? .allow : .cancel)
        }
    }
}

@MainActor
private enum ThreadCaseFileExportRunner {
    private static let blockRemoteRuleJSON = #"[{"trigger":{"url-filter":"^https?://.*"},"action":{"type":"block"}}]"#
    private static var cachedRuleList: WKContentRuleList? = nil
    private static var activeJobs: [UUID: RetainedJob] = [:]

    private final class RetainedJob {
        let webView: WKWebView
        let delegate: NavigationWaiter
        init(webView: WKWebView, delegate: NavigationWaiter) { self.webView = webView; self.delegate = delegate }
    }

    @MainActor
    private final class NavigationWaiter: NSObject, WKNavigationDelegate {
        private var continuation: CheckedContinuation<Void, Error>?
        private var timeoutTask: Task<Void, Never>?

        func waitForLoad(webView: WKWebView, html: String, timeoutSeconds: TimeInterval = 12) async throws {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
                self.continuation = cont
                self.timeoutTask = Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(max(1.0, timeoutSeconds) * 1_000_000_000))
                    guard !Task.isCancelled else { return }
                    self?.finish(with: .failure(MessageExportError.navigationTimedOut))
                }
                webView.loadHTMLString(html, baseURL: nil)
            }
        }

        private func finish(with result: Result<Void, Error>) {
            timeoutTask?.cancel(); timeoutTask = nil
            guard let cont = continuation else { return }
            continuation = nil; cont.resume(with: result)
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void) {
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            let scheme = navigationAction.request.url?.scheme?.lowercased()
            decisionHandler((isMainFrame && (scheme == nil || scheme == "about")) ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finish(with: .success(())) }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { finish(with: .failure(MessageExportError.navigationFailed(error.localizedDescription))) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { finish(with: .failure(MessageExportError.navigationFailed(error.localizedDescription))) }
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { finish(with: .failure(MessageExportError.navigationFailed("Web content process terminated."))) }
    }

    static func makeSandboxedConfig() -> WKWebViewConfiguration {
        let config = WKWebViewConfiguration()
        config.defaultWebpagePreferences.allowsContentJavaScript = false
        config.websiteDataStore = .nonPersistent()
        return config
    }

    static func attachRemoteBlockRules(to controller: WKUserContentController) {
        controller.removeAllContentRuleLists()
        if let cachedRuleList { controller.add(cachedRuleList); return }
        WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "plume.case_file.block.remote", encodedContentRuleList: blockRemoteRuleJSON) { list, _ in
            Task { @MainActor in
                if let list { Self.cachedRuleList = list; controller.removeAllContentRuleLists(); controller.add(list) }
            }
        }
    }

    static func exportPDF(html: String, suggestedFilename: String) async throws -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedFilename
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        let response: NSApplication.ModalResponse = if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            await panel.beginSheetModal(for: window)
        } else { await panel.begin() }
        guard response == .OK, let destURL = panel.url else { return nil }

        let (jobId, job) = await makeOffscreenJob()
        defer { activeJobs.removeValue(forKey: jobId) }
        try await job.delegate.waitForLoad(webView: job.webView, html: html)
        let pdfData = try await job.webView.pdf(configuration: WKPDFConfiguration())
        try pdfData.write(to: destURL, options: .atomic)
        return destURL
    }

    static func printDocument(html: String, jobTitle: String) async throws {
        let (jobId, job) = await makeOffscreenJob()
        defer { activeJobs.removeValue(forKey: jobId) }
        try await job.delegate.waitForLoad(webView: job.webView, html: html)

        let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        printInfo.topMargin = 36; printInfo.bottomMargin = 36; printInfo.leftMargin = 36; printInfo.rightMargin = 36
        printInfo.isHorizontallyCentered = true; printInfo.isVerticallyCentered = false
        printInfo.horizontalPagination = .fit; printInfo.verticalPagination = .automatic

        let operation = job.webView.printOperation(with: printInfo)
        operation.showsPrintPanel = true; operation.showsProgressPanel = true; operation.jobTitle = jobTitle
        _ = operation.run()
    }

    private static func makeOffscreenJob() async -> (UUID, RetainedJob) {
        let config = makeSandboxedConfig()
        if let cachedRuleList { config.userContentController.add(cachedRuleList) }
        else {
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                WKContentRuleListStore.default().compileContentRuleList(forIdentifier: "plume.case_file.block.remote", encodedContentRuleList: blockRemoteRuleJSON) { list, _ in
                    Task { @MainActor in
                        if let list { Self.cachedRuleList = list; config.userContentController.add(list) }
                        cont.resume()
                    }
                }
            }
        }
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 612, height: 792), configuration: config)
        webView.appearance = NSAppearance(named: .aqua)
        let delegate = NavigationWaiter()
        webView.navigationDelegate = delegate
        let id = UUID()
        let job = RetainedJob(webView: webView, delegate: delegate)
        activeJobs[id] = job
        return (id, job)
    }
}
