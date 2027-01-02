#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct SyncActivityAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let report: SyncActivityAiReport
    @Binding package var targetLanguage: SyncActivityAiLanguage
    @Binding package var showBilingualSecondary: Bool
    @Binding package var selectedAudience: SyncActivityTicketAudience
    package let ticketDraft: SyncActivityAiTicketDraft?
    package let isRunningForensics: Bool
    package let isGeneratingTicket: Bool
    package let ticketError: String?
    package let isDemoActive: Bool
    package let onRefreshForensics: () -> Void
    package let onRegenerateTicket: () -> Void
    package let onRetrySafeAccounts: ([String]) -> Void
    package let onOpenCompose: (_ subject: String, _ body: String, _ targetLanguage: SyncActivityAiLanguage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var copiedTag: String? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }

    package init(
        store: AppStore,
        report: SyncActivityAiReport,
        targetLanguage: Binding<SyncActivityAiLanguage>,
        showBilingualSecondary: Binding<Bool>,
        selectedAudience: Binding<SyncActivityTicketAudience>,
        ticketDraft: SyncActivityAiTicketDraft?,
        isRunningForensics: Bool,
        isGeneratingTicket: Bool,
        ticketError: String?,
        isDemoActive: Bool,
        onRefreshForensics: @escaping () -> Void,
        onRegenerateTicket: @escaping () -> Void,
        onRetrySafeAccounts: @escaping ([String]) -> Void,
        onOpenCompose: @escaping (_ subject: String, _ body: String, _ targetLanguage: SyncActivityAiLanguage) -> Void
    ) {
        self.store = store
        self.report = report
        self._targetLanguage = targetLanguage
        self._showBilingualSecondary = showBilingualSecondary
        self._selectedAudience = selectedAudience
        self.ticketDraft = ticketDraft
        self.isRunningForensics = isRunningForensics
        self.isGeneratingTicket = isGeneratingTicket
        self.ticketError = ticketError
        self.isDemoActive = isDemoActive
        self.onRefreshForensics = onRefreshForensics
        self.onRegenerateTicket = onRegenerateTicket
        self.onRetrySafeAccounts = onRetrySafeAccounts
        self.onOpenCompose = onOpenCompose
        self._editedSubject = State(initialValue: ticketDraft?.subject ?? "")
        self._editedBody = State(initialValue: ticketDraft?.body ?? "")
    }

    private func t(_ key: String) -> String {
        SyncActivityAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                leftForensicsPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                hairlineVerticalDivider

                rightEscalationPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 620)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onAppear {
            syncEditorFromDraft()
        }
        .onChange(of: ticketDraft) { _, _ in
            syncEditorFromDraft()
        }
        .onDisappear {
            copyResetTask?.cancel()
        }
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    private var hairlineVerticalDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(width: 1)
    }

    // MARK: - Top Header

    private var headerBar: some View {
        let style = verdictColors(report.verdict)
        return HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(t("sync_ai.studio.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(t("sync_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: PlumeMetrics.space2)

            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    pillBadge(
                        report.verdict.localizedTitle(localeCode: localeCode),
                        icon: report.verdict.symbolName,
                        tint: style.fg,
                        background: style.bg
                    )

                    let scrubText = report.redactedSecretCount > 0
                        ? tf("sync_ai.drawer.redacted_badge", Int64(report.redactedSecretCount))
                        : t("sync_ai.drawer.clean_badge")
                    pillBadge(
                        scrubText,
                        icon: "lock.shield.fill",
                        tint: palette.accentAi,
                        background: palette.accentAiSoft
                    )
                }

                let fgText = report.factGuard.passed
                    ? tf(
                        "sync_ai.drawer.fact_guard.passed",
                        Int64(report.factGuard.verifiedAccountCount),
                        Int64(report.factGuard.verifiedCodes.count)
                    )
                    : tf("sync_ai.drawer.fact_guard.warn", Int64(max(1, report.factGuard.notes.count)))
                pillBadge(
                    fgText,
                    icon: report.factGuard.passed ? "checkmark.seal.fill" : "exclamationmark.shield.fill",
                    tint: report.factGuard.passed ? palette.accentSuccess : palette.accentWarning,
                    background: report.factGuard.passed ? palette.accentSuccessSoft : palette.accentWarningSoft
                )
            }

            Button(t("sync_ai.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Pane: Clusters & Runbook

    private var leftForensicsPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                sectionCard(title: t("sync_ai.studio.narrative_section")) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(report.headlinePrimary)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Spacer(minLength: 4)
                            Button {
                                onRefreshForensics()
                            } label: {
                                if isRunningForensics {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .disabled(isRunningForensics)
                        }

                        Text(report.narrativePrimary)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)

                        if showBilingualSecondary && !report.narrativeSecondary.isEmpty {
                            hairlineDivider
                            Text("\(report.secondaryLanguage.nativeName): \(report.headlineSecondary)")
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text(report.narrativeSecondary)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }

                sectionCard(title: t("sync_ai.studio.clusters_section")) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(report.clusters) { cluster in
                            clusterDetailRow(cluster)
                        }
                    }
                }

                sectionCard(title: t("sync_ai.studio.runbook_section")) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(report.remediationSteps) { step in
                            remediationStepRow(step)
                        }
                    }
                }
            }
        }
    }

    private func clusterDetailRow(_ cluster: SyncActivityCluster) -> some View {
        let style = patternColors(cluster.pattern)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: cluster.pattern.symbolName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(style.fg)
                Text(cluster.displayName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                pillBadge(cluster.protocolBadge, icon: nil, tint: palette.accentPrimary, background: palette.accentPrimarySoft)
                Spacer(minLength: 4)
                pillBadge(
                    cluster.safeToRetryNow ? t("sync_ai.drawer.cluster.safe_retry") : t("sync_ai.drawer.cluster.wait_backoff"),
                    icon: nil,
                    tint: cluster.safeToRetryNow ? palette.accentSuccess : palette.accentDanger,
                    background: cluster.safeToRetryNow ? palette.accentSuccessSoft : palette.accentDangerSoft
                )
            }

            Text(cluster.bilingualSummaryPrimary)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !cluster.extractedCodes.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                    ForEach(cluster.extractedCodes, id: \.self) { code in
                        Text(code)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(style.fg)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(style.bg))
                    }
                }
            }

            if !cluster.redactedSampleError.isEmpty {
                Text(cluster.redactedSampleError)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .padding(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            }
        }
        .padding(8)
        .background(shape.fill(palette.canvasList.opacity(0.55)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func remediationStepRow(_ step: SyncActivityRemediationStep) -> some View {
        let badgeTint = step.isImmediateSafeAction ? palette.accentSuccess : palette.accentWarning
        let badgeBg = step.isImmediateSafeAction ? palette.accentSuccessSoft : palette.accentWarningSoft
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 8) {
                Text("\(step.order)")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(palette.accentPrimary)
                    .frame(width: 18, height: 18)
                    .background(Circle().fill(palette.accentPrimarySoft))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(step.titlePrimary)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        pillBadge(
                            t(step.isImmediateSafeAction ? "sync_ai.studio.runbook.immediate_badge" : "sync_ai.studio.runbook.caution_badge"),
                            icon: nil,
                            tint: badgeTint,
                            background: badgeBg
                        )
                    }
                    Text(step.instructionPrimary)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let actionButtonTitle = actionTitle(for: step.actionKind) {
                HStack {
                    Spacer()
                    Button(actionButtonTitle) {
                        triggerRunbookAction(step.actionKind)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
        }
        .padding(8)
        .background(shape.fill(palette.canvasList.opacity(0.45)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Right Pane: Cross-Language Escalation Ticket

    private var rightEscalationPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                sectionCard(title: t("sync_ai.studio.ticket_section")) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                        audienceSelector

                        HStack(spacing: PlumeMetrics.space2) {
                            Text(t("sync_ai.studio.ticket.language"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)

                            Picker(t("sync_ai.studio.ticket.language"), selection: $targetLanguage) {
                                ForEach(SyncActivityAiLanguage.allCases) { lang in
                                    Text(lang.nativeName).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .frame(maxWidth: 150)

                            Spacer(minLength: 4)

                            Button {
                                onRegenerateTicket()
                            } label: {
                                HStack(spacing: 5) {
                                    if isGeneratingTicket {
                                        ProgressView().controlSize(.mini)
                                    } else {
                                        Image(systemName: "sparkles")
                                            .font(.system(size: 11, weight: .semibold))
                                    }
                                    Text(t(isGeneratingTicket ? "sync_ai.studio.ticket.generating" : "sync_ai.studio.ticket.refresh"))
                                }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .disabled(isGeneratingTicket)
                        }

                        if let ticketError, !ticketError.isEmpty {
                            Text(ticketError)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.accentWarning)
                                .padding(6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(t("sync_ai.studio.ticket.subject_label"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkSecondary)
                            TextField("", text: $editedSubject)
                                .textFieldStyle(.roundedBorder)
                                .plumeFont(PlumeTypography.callout)
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(t("sync_ai.studio.ticket.body_label"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkSecondary)
                            TextEditor(text: $editedBody)
                                .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                                .scrollContentBackground(.hidden)
                                .padding(6)
                                .frame(minHeight: 165, maxHeight: 200)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                        }
                    }
                }

                if let draft = ticketDraft {
                    sectionCard(title: "\(t("sync_ai.studio.ticket.back_translation_label")) · \(draft.backTranslationLanguage.nativeName)") {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(t("sync_ai.studio.ticket.back_translation_hint"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)

                            Text(draft.backTranslationSubject)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)

                            Text(draft.backTranslationBody)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    private var audienceSelector: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(t("sync_ai.studio.ticket.audience"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 6) {
                ForEach(SyncActivityTicketAudience.allCases) { audience in
                    let active = selectedAudience == audience
                    Button {
                        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                            selectedAudience = audience
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: audience.symbolName)
                                .font(.system(size: 10, weight: .semibold))
                            Text(audience.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(active ? .semibold : .medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(active ? palette.accentPrimary : palette.surfaceSubtle))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }

            Text(selectedAudience.localizedSubtitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
    }

    // MARK: - Bottom Action Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                let md = SyncActivityAiEngine.buildMarkdownExport(
                    report: report,
                    ticket: ticketDraft,
                    localeCode: localeCode
                )
                copyToClipboard(md, tag: "md", toast: t("sync_ai.studio.toast.copied_md"))
            } label: {
                Label(
                    copiedTag == "md" ? t("sync_ai.drawer.copied") : t("sync_ai.studio.action.copy_md"),
                    systemImage: copiedTag == "md" ? "checkmark" : "doc.text"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                let fullTicket = "\(editedSubject)\n\n\(editedBody)"
                copyToClipboard(fullTicket, tag: "ticket", toast: t("sync_ai.toast.copied_ticket"))
            } label: {
                Label(
                    copiedTag == "ticket" ? t("sync_ai.drawer.copied") : t("sync_ai.studio.action.copy_ticket"),
                    systemImage: copiedTag == "ticket" ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button {
                onOpenCompose(editedSubject, editedBody, targetLanguage)
                dismiss()
            } label: {
                Label(t("sync_ai.studio.action.open_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Helpers

    private func syncEditorFromDraft() {
        guard let ticketDraft else { return }
        editedSubject = ticketDraft.subject
        editedBody = ticketDraft.body
    }

    private func actionTitle(for kind: SyncActivityRemediationActionKind) -> String? {
        switch kind {
        case .retrySafeSync: return t("sync_ai.studio.runbook.action.retry_safe")
        case .openAccountsSettings: return t("sync_ai.studio.runbook.action.accounts")
        case .openConnectionSettings: return t("sync_ai.studio.runbook.action.connection")
        case .none, .waitBackoff: return nil
        }
    }

    private func triggerRunbookAction(_ kind: SyncActivityRemediationActionKind) {
        switch kind {
        case .retrySafeSync:
            let safeIds = report.clusters
                .filter { $0.safeToRetryNow && $0.pattern != .healthySteadyState }
                .map(\.accountId)
            onRetrySafeAccounts(safeIds)
        case .openAccountsSettings:
            store.selectedSettingsTab = .accounts
            openSettings()
            dismiss()
        case .openConnectionSettings:
            store.selectedSettingsTab = .connection
            openSettings()
            dismiss()
        case .none, .waitBackoff:
            break
        }
    }

    private func copyToClipboard(_ text: String, tag: String, toast: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        copiedTag = tag
        store.showActionToast(toast)
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_600))
            if !Task.isCancelled {
                copiedTag = nil
            }
        }
    }

    private func sectionCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            content()
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func verdictColors(_ verdict: SyncActivityForensicVerdict) -> (fg: Color, bg: Color) {
        switch verdict {
        case .healthy:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .transientFlapping:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .rateLimited, .authActionRequired, .networkOrServerDegraded:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func patternColors(_ pattern: SyncActivityPatternKind) -> (fg: Color, bg: Color) {
        switch pattern {
        case .healthySteadyState:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .idleFlapping, .latencySpike:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .authExpiryCascade, .providerRateLimit, .tlsOrDnsFailure:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func pillBadge(_ text: String, icon: String?, tint: Color, background: Color) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(background))
        .fixedSize(horizontal: true, vertical: false)
    }
}
