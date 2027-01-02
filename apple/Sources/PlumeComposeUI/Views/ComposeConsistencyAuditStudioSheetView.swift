import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Modal studio sheet (`860×660`) for Compose AI Glossary Compliance, Source-Thread Fact
/// Reconciliation & Bilingual Consistency auditing, selective/batch fixing, and 1-click glossary locking.
package struct ComposeConsistencyAuditStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: ComposeConsistencyAuditReport
    @State private var selectedCategory: ConsistencyFindingCategory? = nil
    @State private var isAuditing: Bool = false
    @State private var errorMessage: String? = nil
    @State private var statusFeedback: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var undoSnapshot: (subject: String, body: String)? = nil
    @State private var auditTask: Task<Void, Never>? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    package init(store: AppStore, onDraftMutated: @escaping () -> Void) {
        self.store = store
        self.onDraftMutated = onDraftMutated
        let glossary = TranslationGlossaryStore.shared.enabledEntries
        let initial = ComposeConsistencyAuditEngine.localSummaryReport(
            subject: store.composeState.subject,
            body: store.composeState.body,
            sourceDetail: store.selectedDetail,
            glossaryEntries: glossary,
            activeSignature: store.activeComposeSignature,
            localeCode: store.effectiveLocaleCode
        )
        _report = State(initialValue: initial)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint
    }

    private var isDraftEmpty: Bool {
        let subjEmpty = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let editableEmpty = ComposeConsistencyAuditEngine.stripQuotedAndSignature(
            store.composeState.body,
            activeSignature: store.activeComposeSignature
        ).editable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return subjEmpty && editableEmpty
    }

    private var filteredFindings: [ConsistencyAuditFinding] {
        report.findings(in: selectedCategory)
    }

    private var canUndo: Bool {
        guard let undoSnapshot else { return false }
        return undoSnapshot.subject != store.composeState.subject
            || undoSnapshot.body != store.composeState.body
    }

    private func l(_ key: String) -> String {
        ComposeConsistencyAuditL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeConsistencyAuditL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                statusBanners
                categoryFilterTabs

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ComposeConsistencyScoreBannerView(report: report, localeCode: localeCode)

                        if filteredFindings.isEmpty {
                            emptyFindingsCard
                        } else {
                            ForEach(filteredFindings) { finding in
                                ComposeConsistencyFindingCardView(
                                    finding: finding,
                                    localeCode: localeCode,
                                    onApply: { applySingleFinding(finding) },
                                    onDismiss: { dismissFinding(id: finding.id) },
                                    onRestore: { restoreFinding(id: finding.id) }
                                )
                            }
                        }

                        if !report.glossaryCandidates.isEmpty {
                            ComposeConsistencyGlossaryLockStripView(
                                candidates: report.glossaryCandidates,
                                localeCode: localeCode,
                                onLockCandidate: { lockGlossaryCandidate($0) }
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
        .frame(minWidth: 760, idealWidth: 860, minHeight: 560, idealHeight: 660)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if isDemoActive && isDraftEmpty {
                let demo = ComposeConsistencyAuditEngine.makeDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    sourceDetail: store.selectedDetail,
                    glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
                    activeSignature: store.activeComposeSignature,
                    localeCode: localeCode
                )
                applyReport(demo)
            }
        }
        .onDisappear {
            cancelTasks()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "checklist.checked")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("consistency.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("consistency.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            pillBadge(
                lf("consistency.badge.score_fmt", Int64(report.consistencyScore)),
                icon: "checkmark.seal.fill",
                fg: scoreTint(report.consistencyScore),
                bg: scoreTint(report.consistencyScore).opacity(palette.isDark ? 0.18 : 0.12)
            )

            modeBadge

            Button {
                triggerAudit()
            } label: {
                HStack(spacing: 5) {
                    if isAuditing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        isAuditing
                            ? l("consistency.action.auditing")
                            : (report.sourceMode == .liveAi
                                ? l("consistency.action.re_audit")
                                : l("consistency.action.run_ai"))
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isAuditing)

            Button(l("consistency.sheet.close")) {
                cancelTasks()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.cancelAction)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var modeBadge: some View {
        if report.sourceMode == .liveAi && !report.isDemoData && isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint
                ? lf("consistency.badge.live_local_fmt", endpointHost)
                : lf("consistency.badge.live_cloud_fmt", endpointHost)
            pillBadge(
                text,
                icon: "sparkles",
                fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
            )
        } else if report.isDemoData || isDemoActive {
            pillBadge(l("consistency.badge.local_demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if !isAiEnabled {
            pillBadge(l("consistency.badge.ai_off"), icon: "bolt.slash", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else {
            pillBadge(l("consistency.badge.local_scan"), icon: "bolt.horizontal", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    // MARK: - Banners & Category Filter Tabs

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            settingsBanner(
                icon: "lock.shield",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("consistency.notice.privacy_title"),
                subtitle: l("consistency.notice.privacy_subtitle")
            )
        } else if !isAiEnabled && !isDemoActive {
            settingsBanner(
                icon: "sparkles.rectangle.stack",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("consistency.notice.ai_disabled_title"),
                subtitle: l("consistency.notice.ai_disabled_subtitle")
            )
        }

        if let errorMessage, !errorMessage.isEmpty {
            inlineNotice(
                icon: "exclamationmark.triangle.fill",
                text: errorMessage,
                fg: palette.accentDanger,
                bg: palette.accentDangerSoft
            )
        }
        if let statusFeedback, !statusFeedback.isEmpty {
            inlineNotice(
                icon: "checkmark.circle.fill",
                text: statusFeedback,
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
        }
    }

    private func settingsBanner(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 15, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("consistency.action.open_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(10)
        .background(shape.fill(bg.opacity(0.65)))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private func inlineNotice(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 11.5)).foregroundStyle(fg)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(fg).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
    }

    private var categoryFilterTabs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterPill(category: nil, title: l("consistency.category.all"), icon: "square.grid.2x2")
                ForEach(ConsistencyFindingCategory.allCases) { category in
                    filterPill(
                        category: category,
                        title: category.localizedTitle(localeCode: localeCode),
                        icon: category.sfSymbol
                    )
                }
            }
        }
    }

    private func filterPill(category: ConsistencyFindingCategory?, title: String, icon: String) -> some View {
        let isSelected = selectedCategory == category
        let count = report.count(in: category)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedCategory = category
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                if count > 0 || category == nil {
                    Text("\(count)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(
                                isSelected ? palette.accentPrimary.opacity(0.20) : palette.surfaceSubtle
                            )
                        )
                }
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard))
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
    }

    private var emptyFindingsCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: report.findings.isEmpty ? "checkmark.seal.fill" : "line.3.horizontal.decrease.circle")
                    .font(.system(size: 26))
                    .foregroundStyle(report.findings.isEmpty ? palette.accentSuccess : palette.inkTertiary)
                Text(report.findings.isEmpty ? l("consistency.empty.clean_title") : l("consistency.empty.category_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(report.findings.isEmpty ? l("consistency.empty.clean_desc") : l("consistency.empty.category_desc"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                if isDraftEmpty {
                    Button(l("consistency.action.load_sample")) {
                        loadSampleDraft()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space4)
        }
    }

    // MARK: - Sticky Footer

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if canUndo {
                Button {
                    undoAppliedEdits()
                } label: {
                    Label(l("consistency.action.undo_edits"), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button(l("consistency.action.load_sample")) {
                loadSampleDraft()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(copiedFeedback ? l("consistency.action.copied") : l("consistency.action.copy_summary")) {
                copyAuditSummary()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Spacer(minLength: PlumeMetrics.space2)

            Button(lf("consistency.action.apply_all_fmt", Int64(report.applicableOpenCount))) {
                applyAllFixes()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(report.applicableOpenCount == 0)

            Button(l("consistency.sheet.close")) {
                cancelTasks()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
    }

    // MARK: - Audit & Mutation Actions

    private func triggerAudit() {
        auditTask?.cancel()
        auditTask = Task { await runAudit() }
    }

    @MainActor
    private func runAudit() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let baseline = ComposeConsistencyAuditEngine.localSummaryReport(
            subject: store.composeState.subject,
            body: store.composeState.body,
            sourceDetail: store.selectedDetail,
            glossaryEntries: glossaryEntries,
            activeSignature: store.activeComposeSignature,
            localeCode: localeCode
        )

        if isDraftEmpty {
            if isDemoActive {
                applyReport(ComposeConsistencyAuditEngine.makeDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    sourceDetail: store.selectedDetail,
                    glossaryEntries: glossaryEntries,
                    activeSignature: store.activeComposeSignature,
                    localeCode: localeCode
                ))
            } else {
                errorMessage = l("consistency.notice.empty_draft")
            }
            return
        }

        errorMessage = nil
        statusFeedback = nil
        isAuditing = true
        defer { isAuditing = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            if isDemoActive {
                applyReport(ComposeConsistencyAuditEngine.makeDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    sourceDetail: store.selectedDetail,
                    glossaryEntries: glossaryEntries,
                    activeSignature: store.activeComposeSignature,
                    localeCode: localeCode
                ))
            } else {
                applyReport(baseline)
                errorMessage = isCloudBlockedByPrivacy
                    ? l("consistency.notice.privacy_title")
                    : l("consistency.notice.ai_disabled_title")
            }
            return
        }

        let outputLang = (store.composeState.suggestedTranslateLanguage ?? TranslationTargetLanguage.from(code: localeCode)).aiLanguageCode
        let prompts = ComposeConsistencyAuditEngine.buildAiPrompt(
            subject: store.composeState.subject,
            body: store.composeState.body,
            sourceDetail: store.selectedDetail,
            glossaryEntries: glossaryEntries,
            localFindings: baseline.findings,
            outputLanguage: outputLang,
            localeCode: localeCode
        )

        do {
            let result = try await store.client.aiCompleteText(
                system: prompts.system,
                prompt: prompts.prompt,
                scenario: "compose",
                outputLanguage: outputLang,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            if let parsed = ComposeConsistencyAuditEngine.parseAiReport(
                rawJson: result.text,
                localFindings: baseline.findings,
                glossaryCheckedCount: glossaryEntries.count,
                factChecksCount: baseline.factChecksCount,
                localeCode: localeCode
            ) {
                applyReport(parsed)
            } else {
                applyReport(baseline)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyReport(ComposeConsistencyAuditEngine.makeDemoReport(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    sourceDetail: store.selectedDetail,
                    glossaryEntries: glossaryEntries,
                    activeSignature: store.activeComposeSignature,
                    localeCode: localeCode
                ))
            } else {
                errorMessage = lf("consistency.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    private func applyReport(_ newReport: ComposeConsistencyAuditReport) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report = newReport
            selectedCategory = nil
        }
    }

    private func applySingleFinding(_ finding: ConsistencyAuditFinding) {
        ensureUndoSnapshot()
        let res = ComposeConsistencyAuditEngine.applyFinding(
            finding,
            subject: store.composeState.subject,
            body: store.composeState.body,
            activeSignature: store.activeComposeSignature
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if res.changed {
                store.composeState.subject = res.subject
                store.composeState.body = res.body
                onDraftMutated()
            }
            if let idx = report.findings.firstIndex(where: { $0.id == finding.id }) {
                report.findings[idx].isApplied = true
                report.findings[idx].isDismissed = false
            }
            recomputeScore()
            let toast = l("consistency.toast.applied_one")
            statusFeedback = toast
            store.showActionToast(toast)
        }
    }

    private func applyAllFixes() {
        ensureUndoSnapshot()
        let res = ComposeConsistencyAuditEngine.applyAllOpenFindings(
            report.findings,
            subject: store.composeState.subject,
            body: store.composeState.body,
            activeSignature: store.activeComposeSignature
        )
        guard !res.appliedIds.isEmpty else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.subject = res.subject
            store.composeState.body = res.body
            onDraftMutated()
            for idx in report.findings.indices where res.appliedIds.contains(report.findings[idx].id) {
                report.findings[idx].isApplied = true
                report.findings[idx].isDismissed = false
            }
            recomputeScore()
            let toast = lf("consistency.toast.applied_all_fmt", Int64(res.appliedIds.count))
            statusFeedback = toast
            store.showActionToast(toast)
        }
    }

    private func dismissFinding(id: String) {
        guard let idx = report.findings.firstIndex(where: { $0.id == id }) else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report.findings[idx].isDismissed = true
            recomputeScore()
        }
    }

    private func restoreFinding(id: String) {
        guard let idx = report.findings.firstIndex(where: { $0.id == id }) else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report.findings[idx].isDismissed = false
            recomputeScore()
        }
    }

    private func lockGlossaryCandidate(_ candidate: ConsistencyGlossaryCandidate) {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let saved = TranslationGlossaryStore.shared.addEntry(
            source: candidate.sourceTerm,
            target: candidate.targetTerm,
            preserveOriginal: candidate.preserveOriginal,
            note: candidate.note
        )
        guard saved else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if let idx = report.glossaryCandidates.firstIndex(where: { $0.id == candidate.id }) {
                report.glossaryCandidates[idx].isLocked = true
            }
            let toast = lf("consistency.toast.locked_term_fmt", candidate.sourceTerm)
            statusFeedback = toast
            store.showActionToast(toast)
        }
    }

    private func loadSampleDraft() {
        ensureUndoSnapshot()
        let sample = ComposeConsistencyAuditEngine.demoSampleDraft(localeCode: localeCode)
        let split = ComposeConsistencyAuditEngine.stripQuotedAndSignature(
            store.composeState.body,
            activeSignature: store.activeComposeSignature
        )
        let updatedBody = split.suffix.isEmpty
            ? sample.body
            : "\(sample.body)\(split.suffix.hasPrefix("\n") ? "" : "\n\n")\(split.suffix)"
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.subject = sample.subject
            store.composeState.body = updatedBody
            onDraftMutated()
            let updatedReport = ComposeConsistencyAuditEngine.localSummaryReport(
                subject: sample.subject,
                body: updatedBody,
                sourceDetail: store.selectedDetail,
                glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
                activeSignature: store.activeComposeSignature,
                localeCode: localeCode
            )
            applyReport(updatedReport)
            statusFeedback = l("consistency.toast.loaded_sample")
        }
        store.showActionToast(l("consistency.toast.loaded_sample"))
    }

    private func undoAppliedEdits() {
        guard let snapshot = undoSnapshot else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.subject = snapshot.subject
            store.composeState.body = snapshot.body
            onDraftMutated()
            let refreshed = ComposeConsistencyAuditEngine.localSummaryReport(
                subject: snapshot.subject,
                body: snapshot.body,
                sourceDetail: store.selectedDetail,
                glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
                activeSignature: store.activeComposeSignature,
                localeCode: localeCode
            )
            applyReport(refreshed)
            statusFeedback = l("consistency.toast.undone")
        }
        store.showActionToast(l("consistency.toast.undone"))
    }

    private func copyAuditSummary() {
        var lines: [String] = [
            "\(l("consistency.sheet.title")) — \(report.consistencyScore)/100",
            report.summaryBilingual,
        ]
        for finding in report.findings {
            let status = finding.isApplied ? "[Applied]" : (finding.isDismissed ? "[Ignored]" : "[Open]")
            lines.append("\(status) [\(finding.field.rawValue)] \(finding.title): \(finding.foundText) -> \(finding.suggestedText)")
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(lines.joined(separator: "\n"), forType: .string)
        copiedFeedback = true
        statusFeedback = l("consistency.toast.copied_summary")
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedback = false }
        }
    }

    private func ensureUndoSnapshot() {
        if undoSnapshot == nil {
            undoSnapshot = (store.composeState.subject, store.composeState.body)
        }
    }

    private func recomputeScore() {
        let penalty = report.findings.filter(\.isOpen).reduce(0) { $0 + $1.severity.deductionWeight }
        report.consistencyScore = max(10, min(100, 100 - penalty))
    }

    private func scoreTint(_ score: Int) -> Color {
        if score >= 85 { return palette.accentSuccess }
        if score >= 65 { return palette.accentWarning }
        return palette.accentDanger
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

    private func cancelTasks() {
        auditTask?.cancel()
        auditTask = nil
        copyFeedbackTask?.cancel()
        copyFeedbackTask = nil
    }
}
