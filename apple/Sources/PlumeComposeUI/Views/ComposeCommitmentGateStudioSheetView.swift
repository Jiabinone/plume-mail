import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Modal studio sheet (`820×620`) for auditing pre-send cross-lingual commitments,
/// legal/commercial over-promises, and subject-vs-body discrepancies.
package struct ComposeCommitmentGateStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: ComposeCommitmentGateReport
    @State private var selectedCategory: CommitmentRiskCategory = .all
    @State private var selectedFindingIds: Set<String> = []
    @State private var includeCaveatFooter: Bool = false
    @State private var isAuditing: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var auditTask: Task<Void, Never>? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    package init(store: AppStore, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.onDraftMutated = onDraftMutated
        let initial = ComposeCommitmentGateEngine.localScan(
            subject: store.composeState.subject,
            body: store.composeState.body,
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            localeCode: store.effectiveLocaleCode
        )
        _report = State(initialValue: initial)
        _selectedFindingIds = State(initialValue: Set(initial.findings.filter(\.isAppliedByDefault).map(\.id)))
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }

    private var isDraftEmpty: Bool {
        ComposeCommitmentGateEngine.stripQuotedAndSignature(store.composeState.body).isEmpty
            && store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredFindings: [CommitmentRiskFinding] {
        report.findings(in: selectedCategory)
    }

    private var previewSafeDraftBody: String {
        let baseBody = ComposeCommitmentGateEngine.stripQuotedAndSignature(store.composeState.body)
        if baseBody.isEmpty {
            let caveat = includeCaveatFooter ? report.caveatFooter : nil
            return ComposeCommitmentGateEngine.applySelectedFindings(
                to: report.fullSafeDraftBody,
                findings: [],
                selectedIds: [],
                appendCaveat: caveat
            )
        }
        return ComposeCommitmentGateEngine.applySelectedFindings(
            to: baseBody,
            findings: report.findings,
            selectedIds: selectedFindingIds,
            appendCaveat: includeCaveatFooter ? report.caveatFooter : nil
        )
    }

    private func l(_ key: String) -> String {
        ComposeCommitmentGateL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeCommitmentGateL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                statusBannerStack
                verdictAndKpiStrip
                categoryFilterBar

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        if filteredFindings.isEmpty {
                            emptyFindingsCard
                        } else {
                            ForEach(filteredFindings) { finding in
                                CommitmentRiskFindingCardView(
                                    finding: finding,
                                    isSelected: selectedFindingIds.contains(finding.id),
                                    localeCode: localeCode,
                                    onToggle: {
                                        toggleFinding(finding.id)
                                    }
                                )
                            }
                        }

                        if !report.fullSafeDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || report.caveatFooter != nil
                        {
                            CommitmentSafeDraftPreviewCardView(
                                previewDraftBody: previewSafeDraftBody,
                                fullSafeDraftBody: report.fullSafeDraftBody,
                                backTranslationSummary: report.fullSafeDraftBackTranslation,
                                caveatFooter: report.caveatFooter,
                                includeCaveatFooter: $includeCaveatFooter,
                                selectedFixCount: selectedFindingIds.count,
                                copiedFeedback: copiedFeedback,
                                localeCode: localeCode,
                                onApplySelected: { applySelectedFixes() },
                                onApplyFullSafeDraft: { applyFullSafeDraft() },
                                onCopySafeDraft: { copySafeDraft() }
                            )
                        }
                    }
                    .padding(.bottom, PlumeMetrics.space2)
                }
            }
            .padding(PlumeMetrics.space4)
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 820, height: 620)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if isDemoActive && isDraftEmpty {
                applyReport(ComposeCommitmentGateEngine.buildDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    localeCode: localeCode
                ))
            }
        }
        .onDisappear {
            auditTask?.cancel()
            auditTask = nil
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(verdictSoftColor)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(verdictColor.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: report.verdict.sfSymbol)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(verdictColor)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("commit_gate.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("commit_gate.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            pillBadge(
                lf("commit_gate.badge.score_fmt", Int64(report.riskScore)),
                icon: report.verdict.sfSymbol,
                fg: verdictColor,
                bg: verdictSoftColor
            )

            modePill

            Button {
                triggerDeepAiAudit()
            } label: {
                HStack(spacing: 5) {
                    if isAuditing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        isAuditing
                            ? l("commit_gate.action.auditing")
                            : (report.isAiEnriched ? l("commit_gate.action.re_audit") : l("commit_gate.action.run_ai"))
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isAuditing)

            Button(l("commit_gate.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var modePill: some View {
        if report.isAiEnriched && isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint
                ? lf("commit_gate.badge.live_local_fmt", endpointHost)
                : lf("commit_gate.badge.live_cloud_fmt", endpointHost)
            pillBadge(text, icon: "sparkles", fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary, bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
        } else if isDemoActive && report.isAiEnriched {
            pillBadge(l("commit_gate.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if !isAiEnabled && !isDemoActive {
            pillBadge(l("commit_gate.badge.ai_off"), icon: "bolt.slash", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else {
            pillBadge(l("commit_gate.badge.local_scan"), icon: "shield.lefthalf.filled", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    // MARK: - Banners, KPI Strip & Category Filter

    @ViewBuilder
    private var statusBannerStack: some View {
        if isCloudBlockedByPrivacy {
            alertBanner(
                icon: "lock.shield",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("commit_gate.banner.privacy_title"),
                subtitle: l("commit_gate.banner.privacy_subtitle")
            )
        } else if !isAiEnabled && !isDemoActive {
            alertBanner(
                icon: "sparkles.rectangle.stack",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("commit_gate.banner.ai_disabled_title"),
                subtitle: l("commit_gate.banner.ai_disabled_subtitle")
            )
        }

        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(2)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
        }
    }

    private func alertBanner(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("commit_gate.banner.open_settings")) { openAiSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(10)
        .background(shape.fill(bg.opacity(0.65)))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var verdictAndKpiStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: report.verdict.sfSymbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(verdictColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(report.verdict.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(verdictColor)
                    Text(report.executiveSummary)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(verdictSoftColor.opacity(0.55)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(verdictColor.opacity(0.28), lineWidth: 1))

            kpiTile(title: l("commit_gate.kpi.score"), value: "\(report.riskScore)/100", tint: verdictColor)
            kpiTile(title: l("commit_gate.kpi.findings"), value: "\(report.findings.count)", tint: palette.inkPrimary)
            kpiTile(title: l("commit_gate.kpi.selected"), value: "\(selectedFindingIds.count)", tint: palette.accentPrimary)
            kpiTile(title: l("commit_gate.kpi.draft_lang"), value: report.draftLanguageDisplayName, tint: palette.accentAi)
        }
    }

    private func kpiTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Text(value)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minWidth: 88, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var categoryFilterBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(CommitmentRiskCategory.allCases) { category in
                        let isSelected = selectedCategory == category
                        let count = report.count(in: category)
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                selectedCategory = category
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: category.sfSymbol)
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(category.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                if count > 0 || category == .all {
                                    Text("\(count)")
                                        .plumeFont(PlumeTypography.badgeCount)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 0.5)
                                        .background(
                                            Capsule().fill(
                                                isSelected
                                                    ? palette.accentPrimary.opacity(0.20)
                                                    : palette.surfaceSubtle
                                            )
                                        )
                                }
                            }
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !report.findings.isEmpty {
                Button(
                    selectedFindingIds.count == report.findings.count
                        ? l("commit_gate.action.clear_selection")
                        : l("commit_gate.action.select_all")
                ) {
                    if selectedFindingIds.count == report.findings.count {
                        selectedFindingIds.removeAll()
                    } else {
                        selectedFindingIds = Set(report.findings.map(\.id))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
    }

    private var emptyFindingsCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: report.findings.isEmpty ? "checkmark.shield.fill" : "line.3.horizontal.decrease.circle")
                    .font(.system(size: 26))
                    .foregroundStyle(report.findings.isEmpty ? palette.accentSuccess : palette.inkTertiary)
                Text(report.findings.isEmpty ? l("commit_gate.empty.safe_title") : l("commit_gate.empty.category_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(report.findings.isEmpty ? l("commit_gate.empty.safe_desc") : l("commit_gate.empty.category_desc"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                if isDraftEmpty {
                    Button(l("commit_gate.action.load_sample")) {
                        loadSampleRiskyDraft()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space4)
        }
    }

    // MARK: - Footer

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                pillBadge(
                    lf("commit_gate.badge.glossary_fmt", Int64(glossaryCount)),
                    icon: "lock.doc",
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }
            if isDemoActive {
                Text(l("commit_gate.footer.demo_note"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("commit_gate.action.load_sample")) {
                loadSampleRiskyDraft()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            if isDemoActive {
                Button(l("commit_gate.action.preview_demo")) {
                    applyReport(ComposeCommitmentGateEngine.buildDemoReport(
                        subject: store.composeState.subject,
                        body: store.composeState.body,
                        localeCode: localeCode
                    ))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
    }

    // MARK: - Actions & AI Execution

    private var verdictColor: Color {
        switch report.verdict {
        case .safe: palette.accentSuccess
        case .caution: palette.accentWarning
        case .highRisk: palette.accentDanger
        }
    }

    private var verdictSoftColor: Color {
        switch report.verdict {
        case .safe: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .highRisk: palette.accentDangerSoft
        }
    }

    private func openAiSettings() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    private func toggleFinding(_ id: String) {
        if selectedFindingIds.contains(id) {
            selectedFindingIds.remove(id)
        } else {
            selectedFindingIds.insert(id)
        }
    }

    private func loadSampleRiskyDraft() {
        let sample = ComposeCommitmentGateEngine.demoSampleDraft(localeCode: localeCode)
        let signatureSplit = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let rebuilt = ComposeSignatureHelper.rejoin(
            editableBody: sample.body,
            trailingSignatureBlock: signatureSplit.trailingSignatureBlock
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.subject = sample.subject
            store.composeState.body = rebuilt
            onDraftMutated()
            applyReport(ComposeCommitmentGateEngine.buildDemoReport(
                subject: sample.subject,
                body: sample.body,
                localeCode: localeCode
            ))
        }
        store.showActionToast(l("commit_gate.toast.loaded_sample"))
    }

    private func triggerDeepAiAudit() {
        auditTask?.cancel()
        auditTask = Task { await runDeepAiAudit() }
    }

    @MainActor
    private func runDeepAiAudit() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let localBaseline = ComposeCommitmentGateEngine.localScan(
            subject: store.composeState.subject,
            body: store.composeState.body,
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            localeCode: localeCode
        )

        if isDraftEmpty {
            if isDemoActive {
                applyReport(ComposeCommitmentGateEngine.buildDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    localeCode: localeCode
                ))
            } else {
                errorMessage = l("commit_gate.banner.empty_draft")
            }
            return
        }

        errorMessage = nil
        isAuditing = true
        defer { isAuditing = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            if isDemoActive {
                applyReport(ComposeCommitmentGateEngine.buildDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    localeCode: localeCode
                ))
            } else {
                applyReport(localBaseline)
                errorMessage = isCloudBlockedByPrivacy
                    ? l("commit_gate.banner.privacy_title")
                    : l("commit_gate.banner.ai_disabled_title")
            }
            return
        }

        do {
            let prompt = ComposeCommitmentGateEngine.buildAiPrompt(
                subject: store.composeState.subject,
                body: store.composeState.body,
                localReport: localBaseline,
                draftLanguageCode: localBaseline.draftLanguageCode,
                outputLocaleCode: localeCode,
                glossaryEntries: glossaryEntries
            )
            let result = try await store.client.aiCompleteText(
                system: prompt.system,
                prompt: prompt.user,
                scenario: "analysis",
                outputLanguage: localBaseline.draftLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            if let parsed = ComposeCommitmentGateEngine.parseAiResponse(
                result.text,
                fallback: localBaseline,
                localeCode: localeCode
            ) {
                applyReport(parsed)
            } else {
                applyReport(localBaseline)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyReport(ComposeCommitmentGateEngine.buildDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    localeCode: localeCode
                ))
            } else {
                errorMessage = lf("commit_gate.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    private func applyReport(_ newReport: ComposeCommitmentGateReport) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report = newReport
            selectedFindingIds = Set(newReport.findings.filter(\.isAppliedByDefault).map(\.id))
            selectedCategory = .all
        }
    }

    private func applySelectedFixes() {
        let currentBody = store.composeState.body
        let caveat = includeCaveatFooter ? report.caveatFooter : nil
        let sourceBody = ComposeCommitmentGateEngine.stripQuotedAndSignature(currentBody).isEmpty
            ? report.fullSafeDraftBody
            : currentBody
        let updated = ComposeCommitmentGateEngine.applySelectedFindings(
            to: sourceBody,
            findings: report.findings,
            selectedIds: selectedFindingIds,
            appendCaveat: caveat,
            activeSignature: store.activeComposeSignature
        )
        let appliedCount = selectedFindingIds.count + (caveat != nil ? 1 : 0)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = updated
            onDraftMutated()
        }
        store.showActionToast(lf("commit_gate.toast.applied_selected_fmt", Int64(appliedCount)))
        dismiss()
    }

    private func applyFullSafeDraft() {
        let trimmedSafe = report.fullSafeDraftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSafe.isEmpty else { return }
        let bodyWithCaveat = ComposeCommitmentGateEngine.applySelectedFindings(
            to: trimmedSafe,
            findings: [],
            selectedIds: [],
            appendCaveat: includeCaveatFooter ? report.caveatFooter : nil
        )
        let finalBody = ComposeSignatureHelper.applyPolishedBody(
            bodyWithCaveat,
            toCurrentBody: store.composeState.body,
            activeSignature: store.activeComposeSignature
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = finalBody
            onDraftMutated()
        }
        store.showActionToast(l("commit_gate.toast.applied_full"))
        dismiss()
    }

    private func copySafeDraft() {
        let text = previewSafeDraftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        copiedFeedback = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedback = false }
        }
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule(style: .continuous).fill(bg))
    }
}
