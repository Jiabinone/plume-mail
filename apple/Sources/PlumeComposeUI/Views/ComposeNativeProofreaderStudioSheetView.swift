import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Modal studio sheet (`840×640`) for surgical AI Native-Fluency Proofreading,
/// L1-interference detection, honorific/register alignment, selective apply, and undo.
package struct ComposeNativeProofreaderStudioSheetView: View {
    @Bindable package var store: AppStore
    @Binding package var undoBodySnapshot: String?
    package let onDraftMutated: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedL1: WriterNativeBackground = .auto
    @State private var targetRegister: TargetRegisterProfile
    @State private var selectedCategory: ProofreadIssueCategory = .all
    @State private var report: ComposeNativeProofreadReport
    @State private var selectedFindingIds: Set<String>
    @State private var showFullRewriteTab: Bool = false
    @State private var isProofreading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var statusFeedback: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var proofreadTask: Task<Void, Never>? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        undoBodySnapshot: Binding<String?>,
        onDraftMutated: @escaping () -> Void
    ) {
        self.store = store
        self._undoBodySnapshot = undoBodySnapshot
        self.onDraftMutated = onDraftMutated

        let inferredReg = ComposeNativeProofreaderEngine.inferDefaultRegister(
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            subject: store.composeState.subject,
            body: store.composeState.body,
            fallbackLocale: store.effectiveLocaleCode
        )
        let initial = ComposeNativeProofreaderEngine.localScan(
            subject: store.composeState.subject,
            body: store.composeState.body,
            nativeL1: .auto,
            register: inferredReg,
            localeCode: store.effectiveLocaleCode
        )
        _targetRegister = State(initialValue: inferredReg)
        _report = State(initialValue: initial)
        _selectedFindingIds = State(initialValue: Set(initial.findings.filter(\.isAppliedByDefault).map(\.id)))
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

    private var editableDraftBody: String {
        ComposeNativeProofreaderEngine.stripQuotedAndSignature(
            store.composeState.body,
            activeSignature: store.activeComposeSignature
        ).editable
    }

    private var isDraftEmpty: Bool {
        editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var filteredFindings: [ProofreadSpanFinding] {
        report.findings(in: selectedCategory)
    }

    private var selectivePreviewEditable: String {
        let baseEditable = editableDraftBody
        if baseEditable.isEmpty {
            return ComposeNativeProofreaderEngine.applyFindingsToEditable(
                report.fullNativeRewrite,
                findings: [],
                selectedIds: []
            )
        }
        return ComposeNativeProofreaderEngine.applyFindingsToEditable(
            baseEditable,
            findings: report.findings,
            selectedIds: selectedFindingIds
        )
    }

    private var activeFactGuard: ProofreadFactGuardResult {
        let baseline = editableDraftBody.isEmpty ? report.fullNativeRewrite : editableDraftBody
        let candidate = showFullRewriteTab && !report.fullNativeRewrite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? report.fullNativeRewrite
            : selectivePreviewEditable
        return ComposeNativeProofreaderEngine.verifyFactPreservation(original: baseline, candidate: candidate)
    }

    private var canRestoreOriginal: Bool {
        guard let snapshot = undoBodySnapshot else { return false }
        return snapshot != store.composeState.body
    }

    private func l(_ key: String) -> String {
        ComposeNativeProofreaderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeNativeProofreaderL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                statusBanners
                controlsAndFilterStrip

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ComposeNativeFluencyScorecardView(
                            scores: report.scores,
                            detectedLanguageName: report.detectedLanguageDisplayName,
                            summaryVerdict: report.summaryVerdict,
                            localeCode: localeCode
                        )

                        if filteredFindings.isEmpty {
                            emptyFindingsCard
                        } else {
                            ForEach(filteredFindings) { finding in
                                ComposeNativeProofreadFindingCardView(
                                    finding: finding,
                                    isSelected: selectedFindingIds.contains(finding.id),
                                    localeCode: localeCode,
                                    onToggle: { toggleFinding(finding.id) }
                                )
                            }
                        }

                        if !selectivePreviewEditable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || !report.fullNativeRewrite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        {
                            ComposeNativeLivePreviewCardView(
                                selectivePreviewText: selectivePreviewEditable,
                                fullRewriteText: report.fullNativeRewrite,
                                factGuard: activeFactGuard,
                                showFullRewriteTab: $showFullRewriteTab,
                                localeCode: localeCode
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
        .frame(width: 840, height: 640)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if isDemoActive && isDraftEmpty {
                applyReport(ComposeNativeProofreaderEngine.demoReport(
                    for: editableDraftBody,
                    nativeL1: selectedL1,
                    register: targetRegister,
                    localeCode: localeCode
                ))
            }
        }
        .onDisappear {
            cancelAndCloseTasks()
        }
        .onChange(of: selectedL1) { _, _ in
            refreshLocalReportIfNotAiAudited()
        }
        .onChange(of: targetRegister) { _, _ in
            refreshLocalReportIfNotAiAudited()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("native_proof.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("native_proof.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            pillBadge(
                lf("native_proof.badge.overall_fmt", Int64(report.scores.overall)),
                icon: "gauge.medium",
                fg: scoreTint(report.scores.overall),
                bg: scoreTint(report.scores.overall).opacity(palette.isDark ? 0.18 : 0.12)
            )

            modeBadge

            Button {
                triggerAiProofread()
            } label: {
                HStack(spacing: 5) {
                    if isProofreading {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        isProofreading
                            ? l("native_proof.action.proofreading")
                            : (report.isAiAudited ? l("native_proof.action.re_run_ai") : l("native_proof.action.run_ai"))
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isProofreading)

            Button(l("native_proof.sheet.done")) {
                cancelAndCloseTasks()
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
        if report.isAiAudited && !report.isDemoData && isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint
                ? lf("native_proof.badge.live_local_fmt", endpointHost)
                : lf("native_proof.badge.live_cloud_fmt", endpointHost)
            pillBadge(
                text,
                icon: "sparkles",
                fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
            )
        } else if report.isDemoData || (isDemoActive && report.isAiAudited) {
            pillBadge(l("native_proof.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if !isAiEnabled && !isDemoActive {
            pillBadge(l("native_proof.badge.ai_off"), icon: "bolt.slash", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else {
            pillBadge(l("native_proof.badge.local_scan"), icon: "bolt.horizontal", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    // MARK: - Banners & Controls

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            settingsBanner(
                icon: "lock.shield",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("native_proof.banner.privacy_title"),
                subtitle: l("native_proof.banner.privacy_subtitle")
            )
        } else if !isAiEnabled && !isDemoActive {
            settingsBanner(
                icon: "sparkles.rectangle.stack",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("native_proof.banner.ai_disabled_title"),
                subtitle: l("native_proof.banner.ai_disabled_subtitle")
            )
        }

        if let errorMessage, !errorMessage.isEmpty {
            inlineNotice(icon: "exclamationmark.triangle.fill", text: errorMessage, fg: palette.accentDanger, bg: palette.accentDangerSoft)
        }
        if let statusFeedback, !statusFeedback.isEmpty {
            inlineNotice(icon: "checkmark.circle.fill", text: statusFeedback, fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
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
            Button(l("native_proof.banner.open_settings")) {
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

    private var controlsAndFilterStrip: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(l("native_proof.control.l1_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker(l("native_proof.control.l1_label"), selection: $selectedL1) {
                        ForEach(WriterNativeBackground.allCases) { item in
                            Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                HStack(spacing: 6) {
                    Text(l("native_proof.control.register_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker(l("native_proof.control.register_label"), selection: $targetRegister) {
                        ForEach(TargetRegisterProfile.allCases) { item in
                            Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if !report.findings.isEmpty {
                    Button(l("native_proof.action.select_all")) {
                        selectedFindingIds = Set(report.findings.map(\.id))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                    Button(l("native_proof.action.critical_only")) {
                        selectedFindingIds = Set(report.findings.filter { $0.severity == .critical }.map(\.id))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                    Button(l("native_proof.action.clear")) {
                        selectedFindingIds.removeAll()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ProofreadIssueCategory.allCases) { category in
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
        }
    }

    private var emptyFindingsCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: report.findings.isEmpty ? "checkmark.seal.fill" : "line.3.horizontal.decrease.circle")
                    .font(.system(size: 26))
                    .foregroundStyle(report.findings.isEmpty ? palette.accentSuccess : palette.inkTertiary)
                Text(report.findings.isEmpty ? l("native_proof.empty.clean_title") : l("native_proof.empty.category_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(report.findings.isEmpty ? l("native_proof.empty.clean_desc") : l("native_proof.empty.category_desc"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
                if isDraftEmpty {
                    Button(l("native_proof.action.load_sample")) {
                        loadSampleDraft()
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
            if canRestoreOriginal {
                Button {
                    restoreOriginalDraft()
                } label: {
                    Label(l("native_proof.action.restore_original"), systemImage: "arrow.uturn.backward")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button(l("native_proof.action.load_sample")) {
                loadSampleDraft()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(copiedFeedback ? l("native_proof.action.copied") : l("native_proof.action.copy_corrected")) {
                copyCorrectedText()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectivePreviewEditable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && report.fullNativeRewrite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Spacer(minLength: PlumeMetrics.space2)

            Button(l("native_proof.action.apply_full")) {
                applyFullRewrite()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report.fullNativeRewrite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button(lf("native_proof.action.apply_selected_fmt", Int64(selectedFindingIds.count))) {
                applySelectedFixes()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(selectedFindingIds.isEmpty)
        }
    }

    // MARK: - AI Execution & Mutations

    private func triggerAiProofread() {
        proofreadTask?.cancel()
        proofreadTask = Task { await runAiProofread() }
    }

    @MainActor
    private func runAiProofread() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let localBaseline = ComposeNativeProofreaderEngine.localScan(
            subject: store.composeState.subject,
            body: store.composeState.body,
            nativeL1: selectedL1,
            register: targetRegister,
            localeCode: localeCode
        )

        if isDraftEmpty {
            if isDemoActive {
                applyReport(ComposeNativeProofreaderEngine.demoReport(
                    for: editableDraftBody,
                    nativeL1: selectedL1,
                    register: targetRegister,
                    localeCode: localeCode
                ))
            } else {
                errorMessage = l("native_proof.banner.empty_draft")
            }
            return
        }

        errorMessage = nil
        statusFeedback = nil
        isProofreading = true
        defer { isProofreading = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            if isDemoActive {
                applyReport(ComposeNativeProofreaderEngine.demoReport(
                    for: editableDraftBody,
                    nativeL1: selectedL1,
                    register: targetRegister,
                    localeCode: localeCode
                ))
            } else {
                applyReport(localBaseline)
                errorMessage = isCloudBlockedByPrivacy
                    ? l("native_proof.banner.privacy_title")
                    : l("native_proof.banner.ai_disabled_title")
            }
            return
        }

        do {
            let prompts = ComposeNativeProofreaderEngine.buildProofreadPrompts(
                subject: store.composeState.subject,
                editableBody: editableDraftBody,
                nativeL1: selectedL1,
                targetLanguage: targetRegister.targetLanguage,
                register: targetRegister,
                uiLocaleCode: localeCode
            )
            let result = try await store.client.aiCompleteText(
                system: prompts.system,
                prompt: prompts.prompt,
                scenario: "polish",
                outputLanguage: targetRegister.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            if let parsed = ComposeNativeProofreaderEngine.parseAiResponse(
                result.text,
                editableBody: editableDraftBody,
                nativeL1: selectedL1,
                register: targetRegister,
                localeCode: localeCode
            ) {
                applyReport(parsed)
            } else {
                applyReport(localBaseline)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyReport(ComposeNativeProofreaderEngine.demoReport(
                    for: editableDraftBody,
                    nativeL1: selectedL1,
                    register: targetRegister,
                    localeCode: localeCode
                ))
            } else {
                errorMessage = lf("native_proof.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    private func applyReport(_ newReport: ComposeNativeProofreadReport) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report = newReport
            selectedFindingIds = Set(newReport.findings.filter(\.isAppliedByDefault).map(\.id))
            selectedCategory = .all
        }
    }

    private func toggleFinding(_ id: String) {
        if selectedFindingIds.contains(id) {
            selectedFindingIds.remove(id)
        } else {
            selectedFindingIds.insert(id)
        }
    }

    private func loadSampleDraft() {
        let sample = ComposeNativeProofreaderEngine.demoSampleDraft(
            nativeL1: selectedL1,
            register: targetRegister,
            localeCode: localeCode
        )
        let split = ComposeNativeProofreaderEngine.stripQuotedAndSignature(
            store.composeState.body,
            activeSignature: store.activeComposeSignature
        )
        let suffix = split.suffix
        let updatedBody = suffix.isEmpty ? sample.body : "\(sample.body)\(suffix.hasPrefix("\n") ? "" : "\n\n")\(suffix)"
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBodySnapshot = store.composeState.body
            store.composeState.subject = sample.subject
            store.composeState.body = updatedBody
            onDraftMutated()
            applyReport(ComposeNativeProofreaderEngine.demoReport(
                for: sample.body,
                nativeL1: selectedL1,
                register: targetRegister,
                localeCode: localeCode
            ))
            statusFeedback = l("native_proof.toast.loaded_sample")
        }
        store.showActionToast(l("native_proof.toast.loaded_sample"))
    }

    private func applySelectedFixes() {
        let count = selectedFindingIds.count
        guard count > 0 else { return }
        let currentBody = store.composeState.body
        let baseBody = isDraftEmpty ? report.fullNativeRewrite : currentBody
        let updated = ComposeNativeProofreaderEngine.applySelectedFixes(
            to: baseBody,
            findings: report.findings,
            selectedIds: selectedFindingIds,
            activeSignature: store.activeComposeSignature
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if undoBodySnapshot == nil || store.composeState.body == undoBodySnapshot {
                undoBodySnapshot = currentBody
            }
            store.composeState.body = updated
            onDraftMutated()
            let toast = lf("native_proof.toast.applied_selected_fmt", Int64(count))
            statusFeedback = toast
            store.showActionToast(toast)
        }
    }

    private func applyFullRewrite() {
        let rewrite = report.fullNativeRewrite.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rewrite.isEmpty else { return }
        let currentBody = store.composeState.body
        let updated = ComposeNativeProofreaderEngine.applyFullRewrite(
            to: currentBody,
            rewrite: rewrite,
            activeSignature: store.activeComposeSignature
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if undoBodySnapshot == nil || store.composeState.body == undoBodySnapshot {
                undoBodySnapshot = currentBody
            }
            store.composeState.body = updated
            onDraftMutated()
            let toast = l("native_proof.toast.applied_full")
            statusFeedback = toast
            store.showActionToast(toast)
        }
    }

    private func restoreOriginalDraft() {
        guard let snapshot = undoBodySnapshot else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            store.composeState.body = snapshot
            onDraftMutated()
            let updatedLocal = ComposeNativeProofreaderEngine.localScan(
                subject: store.composeState.subject,
                body: snapshot,
                nativeL1: selectedL1,
                register: targetRegister,
                localeCode: localeCode
            )
            applyReport(updatedLocal)
            statusFeedback = l("native_proof.toast.restored")
        }
        store.showActionToast(l("native_proof.toast.restored"))
    }

    private func copyCorrectedText() {
        let candidate = showFullRewriteTab && !report.fullNativeRewrite.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? report.fullNativeRewrite
            : selectivePreviewEditable
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(trimmed, forType: .string)
        copiedFeedback = true
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedback = false }
        }
    }

    private func cancelAndCloseTasks() {
        proofreadTask?.cancel()
        proofreadTask = nil
        copyFeedbackTask?.cancel()
        copyFeedbackTask = nil
    }

    private func refreshLocalReportIfNotAiAudited() {
        guard !report.isAiAudited else { return }
        let rescanned = ComposeNativeProofreaderEngine.localScan(
            subject: store.composeState.subject,
            body: store.composeState.body,
            nativeL1: selectedL1,
            register: targetRegister,
            localeCode: localeCode
        )
        applyReport(rescanned)
    }

    private func scoreTint(_ value: Int) -> Color {
        if value >= 85 { return palette.accentSuccess }
        if value >= 65 { return palette.accentWarning }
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
}
