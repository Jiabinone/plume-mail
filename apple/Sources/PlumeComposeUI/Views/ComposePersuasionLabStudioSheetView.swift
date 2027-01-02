import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Full modal studio sheet for simulating cross-cultural recipient reactions, predicting top 3
/// objections, inserting selectable preemption clauses, or applying a strengthened bilingual draft
/// with automatic signature preservation and one-click undo.
package struct ComposePersuasionLabStudioSheetView: View {
    package let store: AppStore
    @Binding package var undoSnapshot: ComposePersuasionApplyUndoSnapshot?
    package let onApplyDraft: (_ newSubject: String?, _ newEditableBody: String) -> Void
    package let onRestoreSnapshot: (_ subject: String, _ body: String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPersona: ComposeReaderPersona = .busyExecutive
    @State private var targetLanguage: PersuasionTargetLanguageOption = .auto
    @State private var report: ComposePersuasionLabReport? = nil
    @State private var selectedObjectionIds: Set<String> = []
    @State private var isSideBySide: Bool = true
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var copiedObjectionId: String? = nil
    @State private var copiedDraft: Bool = false
    @State private var simulationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        undoSnapshot: Binding<ComposePersuasionApplyUndoSnapshot?>,
        onApplyDraft: @escaping (_ newSubject: String?, _ newEditableBody: String) -> Void,
        onRestoreSnapshot: @escaping (_ subject: String, _ body: String) -> Void
    ) {
        self.store = store
        self._undoSnapshot = undoSnapshot
        self.onApplyDraft = onApplyDraft
        self.onRestoreSnapshot = onRestoreSnapshot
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
    private var glossaryCount: Int { TranslationGlossaryStore.shared.enabledCount }

    private var editableDraftBody: String {
        ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        ).editableBody
    }

    private var localMetrics: ComposePersuasionLocalMetrics {
        ComposePersuasionLabEngine.analyzeLocally(
            subject: store.composeState.subject,
            editableBody: editableDraftBody,
            localeCode: localeCode
        )
    }

    private var canUndoApply: Bool {
        guard let snap = undoSnapshot else { return false }
        return snap.afterSubject == store.composeState.subject
            && snap.afterBody == store.composeState.body
    }

    private var selectedClauses: [String] {
        guard let report else { return [] }
        return report.objections
            .filter { selectedObjectionIds.contains($0.id) }
            .map(\.preemptionClauseTarget)
    }

    private func l(_ key: String) -> String {
        ComposePersuasionLabL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposePersuasionLabL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            statusBanners
            controlsSection
            Divider().overlay(palette.borderSubtle)
            resultsScrollArea
            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 760, idealWidth: 880, minHeight: 580, idealHeight: 650)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            let trimmed = editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty && isDemoActive {
                loadSamplePitchAndSimulate()
            } else if !trimmed.isEmpty && report == nil {
                triggerSimulation()
            }
        }
        .onDisappear {
            simulationTask?.cancel()
            simulationTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Status Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "person.wave.2.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("persuasion.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("persuasion.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if glossaryCount > 0 {
                badgePill(
                    lf("persuasion.badge.glossary_fmt", Int64(glossaryCount)),
                    icon: "lock.doc",
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            sourceBadge

            if let report, report.latencyMs > 0 {
                badgePill(
                    lf("persuasion.badge.latency_fmt", Int64(report.latencyMs)),
                    icon: "bolt",
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
            }

            Button(l("persuasion.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var sourceBadge: some View {
        if let report {
            if report.isAiEnriched {
                let host = endpointHost.isEmpty ? (isLocalEndpoint ? "Local" : "Cloud") : endpointHost
                badgePill(
                    lf(isLocalEndpoint ? "persuasion.badge.local_ai_fmt" : "persuasion.badge.cloud_ai_fmt", host),
                    icon: isLocalEndpoint ? "desktopcomputer" : "cloud",
                    fg: isLocalEndpoint ? palette.accentSuccess : palette.accentWarning,
                    bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentWarningSoft
                )
            } else if report.isDemoFallback || isDemoActive {
                badgePill(l("persuasion.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                badgePill(l("persuasion.badge.offline"), icon: "bolt.horizontal", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        } else if isDemoActive && !isAiEnabled {
            badgePill(l("persuasion.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        }
    }

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerStrip(
                title: l("persuasion.banner.privacy_title"),
                subtitle: l("persuasion.banner.privacy_subtitle"),
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                icon: "lock.shield",
                showSettingsButton: true
            )
        } else if !isAiEnabled && !isDemoActive {
            bannerStrip(
                title: l("persuasion.banner.disabled_title"),
                subtitle: l("persuasion.banner.disabled_subtitle"),
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                icon: "cpu",
                showSettingsButton: true
            )
        }
        if let errorMessage {
            bannerStrip(
                title: lf("persuasion.banner.error_fmt", errorMessage),
                subtitle: nil,
                tint: palette.accentDanger,
                bg: palette.accentDangerSoft,
                icon: "exclamationmark.triangle.fill",
                showSettingsButton: false
            )
        }
        if let feedbackMessage {
            bannerStrip(
                title: feedbackMessage,
                subtitle: nil,
                tint: palette.accentSuccess,
                bg: palette.accentSuccessSoft,
                icon: "checkmark.circle.fill",
                showSettingsButton: false
            )
        }
    }

    private func bannerStrip(
        title: String,
        subtitle: String?,
        tint: Color,
        bg: Color,
        icon: String,
        showSettingsButton: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
            if showSettingsButton {
                Button(l("persuasion.banner.open_settings")) {
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(bg.opacity(palette.isDark ? 0.45 : 0.72))
        .overlay(Rectangle().fill(palette.borderSubtle).frame(height: 1), alignment: .bottom)
    }

    // MARK: - Controls & Local Metrics

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("persuasion.controls.persona_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Text(l("persuasion.lang.picker_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(PersuasionTargetLanguageOption.allCases) { option in
                            Text(option.localizedTitle(localeCode: localeCode)).tag(option)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 155)
                }

                Button(l("persuasion.controls.load_sample")) {
                    loadSamplePitchAndSimulate()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isLoading)
                .focusEffectDisabled()

                Button {
                    triggerSimulation()
                } label: {
                    HStack(spacing: 5) {
                        if isLoading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        }
                        Text(isLoading ? l("persuasion.controls.simulating") : l("persuasion.controls.simulate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isLoading || editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .focusEffectDisabled()
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(ComposeReaderPersona.allCases) { persona in
                    personaChip(persona)
                }
            }

            PersuasionLocalMetricsStripView(metrics: localMetrics, localeCode: localeCode)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.62))
    }

    private func personaChip(_ persona: ComposeReaderPersona) -> some View {
        let isSelected = selectedPersona == persona
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            selectedPersona = persona
            if !editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                triggerSimulation()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: persona.sfSymbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(persona.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    Text(persona.localizedSubtitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.48) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
    }

    // MARK: - Results Area

    private var resultsScrollArea: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if isLoading && report == nil {
                    loadingCard
                } else if let report {
                    PersuasionVerdictCardView(report: report, localeCode: localeCode)

                    objectionsHeader(report)

                    ForEach(Array(report.objections.enumerated()), id: \.element.id) { idx, objection in
                        PersuasionObjectionCardView(
                            objection: objection,
                            index: idx,
                            isSelected: selectedObjectionIds.contains(objection.id),
                            isCopied: copiedObjectionId == objection.id,
                            localeCode: localeCode,
                            onToggleSelect: {
                                if selectedObjectionIds.contains(objection.id) {
                                    selectedObjectionIds.remove(objection.id)
                                } else {
                                    selectedObjectionIds.insert(objection.id)
                                }
                            },
                            onCopyClause: {
                                copyToPasteboard(objection.preemptionClauseTarget, objectionId: objection.id)
                            }
                        )
                    }

                    PersuasionUpgradedDraftCardView(
                        report: report,
                        localeCode: localeCode,
                        isSideBySide: $isSideBySide,
                        copiedDraft: copiedDraft,
                        onCopyDraft: {
                            let full = report.upgradedSubject.isEmpty
                                ? report.upgradedBodyTarget
                                : "\(report.upgradedSubject)\n\n\(report.upgradedBodyTarget)"
                            copyToPasteboard(full, objectionId: nil)
                        }
                    )
                } else {
                    emptyStateCard
                }
            }
            .padding(PlumeMetrics.space4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func objectionsHeader(_ report: ComposePersuasionLabReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("persuasion.objections.title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            Text(lf("persuasion.objections.selected_fmt", Int64(selectedClauses.count), Int64(report.objections.count)))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))

            Spacer(minLength: 0)

            Button(l("persuasion.objections.select_all")) {
                selectedObjectionIds = Set(report.objections.map(\.id))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedObjectionIds.count == report.objections.count)
            .focusEffectDisabled()

            Button(l("persuasion.objections.clear_all")) {
                selectedObjectionIds.removeAll()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(selectedObjectionIds.isEmpty)
            .focusEffectDisabled()
        }
    }

    private var loadingCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            ProgressView().controlSize(.regular)
            Text(l("persuasion.loading.title"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(PlumeMetrics.space5)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var emptyStateCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "person.2.wave.2")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(palette.accentAi)
            Text(l("persuasion.empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(l("persuasion.empty.subtitle"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 500)
            HStack(spacing: PlumeMetrics.space2) {
                Button(l("persuasion.controls.load_sample")) {
                    loadSamplePitchAndSimulate()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
                if !editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button(l("persuasion.empty.cta_simulate")) {
                        triggerSimulation()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                }
            }
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer Bar

    @ViewBuilder
    private var footerContent: some View {
        Text(l("persuasion.footer.signature_hint"))
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)
            .lineLimit(1)

        Spacer(minLength: PlumeMetrics.space2)

        if canUndoApply, let snap = undoSnapshot {
            Button {
                onRestoreSnapshot(snap.beforeSubject, snap.beforeBody)
                undoSnapshot = nil
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    feedbackMessage = l("persuasion.banner.undone")
                }
            } label: {
                Label(l("persuasion.footer.undo"), systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .focusEffectDisabled()
        }

        Button {
            applySelectedPreemptionClauses()
        } label: {
            Text(lf("persuasion.footer.insert_clauses_fmt", Int64(selectedClauses.count)))
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
        .disabled(report == nil || selectedClauses.isEmpty)
        .focusEffectDisabled()

        Button {
            applyFullStrengthenedDraft()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                Text(l("persuasion.footer.apply_full"))
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
        .disabled(report == nil || (report?.upgradedBodyTarget.isEmpty ?? true))
        .focusEffectDisabled()
    }

    // MARK: - Actions & AI Simulation

    private func loadSamplePitchAndSimulate() {
        let sample = ComposePersuasionLabEngine.samplePitchDraft(
            persona: selectedPersona,
            localeCode: localeCode
        )
        if store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.composeState.to = sample.to
        }
        onApplyDraft(sample.subject, sample.body)
        feedbackMessage = nil
        triggerSimulation()
    }

    private func applySelectedPreemptionClauses() {
        guard !selectedClauses.isEmpty else { return }
        let beforeSubject = store.composeState.subject
        let beforeBody = store.composeState.body
        let mergedEditable = ComposePersuasionLabEngine.mergeSelectedClauses(
            into: editableDraftBody,
            clauses: selectedClauses
        )
        onApplyDraft(nil, mergedEditable)
        undoSnapshot = ComposePersuasionApplyUndoSnapshot(
            beforeSubject: beforeSubject,
            beforeBody: beforeBody,
            afterSubject: store.composeState.subject,
            afterBody: store.composeState.body,
            appliedKind: "clauses"
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = l("persuasion.banner.applied_clauses")
        }
    }

    private func applyFullStrengthenedDraft() {
        guard let report else { return }
        let targetBody = report.upgradedBodyTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !targetBody.isEmpty else { return }
        let beforeSubject = store.composeState.subject
        let beforeBody = store.composeState.body
        let nextSubject = report.upgradedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        onApplyDraft(nextSubject.isEmpty ? nil : nextSubject, targetBody)
        undoSnapshot = ComposePersuasionApplyUndoSnapshot(
            beforeSubject: beforeSubject,
            beforeBody: beforeBody,
            afterSubject: store.composeState.subject,
            afterBody: store.composeState.body,
            appliedKind: "full_draft"
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = l("persuasion.banner.applied_full")
        }
    }

    private func triggerSimulation() {
        simulationTask?.cancel()
        simulationTask = Task { await runSimulation() }
    }

    @MainActor
    private func runSimulation() async {
        let draftBody = editableDraftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !draftBody.isEmpty else { return }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let metrics = localMetrics
        let resolvedTargetCode = ComposePersuasionLabEngine.resolveTargetLanguageCode(
            option: targetLanguage,
            metrics: metrics
        )
        let persona = selectedPersona
        let subj = store.composeState.subject
        let recipientsSummary = [store.composeState.to, store.composeState.cc]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        errorMessage = nil
        feedbackMessage = nil
        isLoading = true
        defer { isLoading = false }

        let startTime = Date()

        guard isAiEnabled, !isCloudBlockedByPrivacy else {
            let demoReport = ComposePersuasionLabEngine.buildDemoReport(
                subject: subj,
                editableBody: draftBody,
                persona: persona,
                targetLanguageCode: resolvedTargetCode,
                localeCode: localeCode,
                latencyMs: 135
            )
            applyReport(demoReport)
            return
        }

        do {
            let (systemPrompt, userPrompt) = ComposePersuasionLabEngine.buildAiPrompt(
                subject: subj,
                editableBody: draftBody,
                recipientsSummary: recipientsSummary,
                persona: persona,
                targetLanguageOption: targetLanguage,
                localMetrics: metrics,
                uiLocaleCode: localeCode,
                glossaryEntries: glossaryEntries
            )
            let res = try await store.client.aiCompleteText(
                system: systemPrompt,
                prompt: userPrompt,
                scenario: "compose",
                outputLanguage: localeCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }
            let elapsedMs = max(1, Int(Date().timeIntervalSince(startTime) * 1000))
            if let parsed = ComposePersuasionLabEngine.parseAiResponse(
                res.text,
                persona: persona,
                targetLanguageCode: resolvedTargetCode,
                latencyMs: elapsedMs
            ) {
                applyReport(parsed)
            } else {
                let fallback = ComposePersuasionLabEngine.buildDemoReport(
                    subject: subj,
                    editableBody: draftBody,
                    persona: persona,
                    targetLanguageCode: resolvedTargetCode,
                    localeCode: localeCode,
                    latencyMs: elapsedMs
                )
                applyReport(fallback)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                let demoReport = ComposePersuasionLabEngine.buildDemoReport(
                    subject: subj,
                    editableBody: draftBody,
                    persona: persona,
                    targetLanguageCode: resolvedTargetCode,
                    localeCode: localeCode,
                    latencyMs: 135
                )
                applyReport(demoReport)
            } else {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func applyReport(_ nextReport: ComposePersuasionLabReport) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            report = nextReport
            selectedObjectionIds = Set(nextReport.objections.map(\.id))
        }
    }

    private func copyToPasteboard(_ text: String, objectionId: String?) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        if let objectionId {
            copiedObjectionId = objectionId
        } else {
            copiedDraft = true
        }
        copyResetTask?.cancel()
        copyResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            if let objectionId, copiedObjectionId == objectionId {
                copiedObjectionId = nil
            } else if objectionId == nil {
                copiedDraft = false
            }
        }
    }

    private func badgePill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        Label(text, systemImage: icon)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}
