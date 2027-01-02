import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 840×640 Atelier modal studio for Cross-Language Contact Entity Resolution,
/// Transliteration Deduplication, Homonym Trap Guard, and Reversible Safe Merge.
@MainActor
package struct ContactsEntityResolutionStudioSheetView: View {
    @Bindable package var store: AppStore
    package let contactStore: ContactAutocompleteStore
    package let records: [DirectoryContactRecord]
    package let exclusionStore: ContactsEntityExclusionStore
    package let isDemoMode: Bool
    package let onContactsChanged: () -> Void
    package let onFeedback: (String, Bool) -> Void
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var outputLanguage: TranslationTargetLanguage
    @State private var selectedFilter: ContactEntityVerdictFilter = .all
    @State private var report: ContactsEntityResolutionReport? = nil
    @State private var editableNames: [String: String] = [:]
    @State private var editablePrimaries: [String: String] = [:]
    @State private var mergedClusterIds: Set<String> = []
    @State private var sessionMergedCount: Int = 0
    @State private var lastUndoSnapshot: ContactMergeUndoSnapshot? = nil
    @State private var isAuditing: Bool = false
    @State private var bannerWarning: String? = nil
    @State private var localFeedback: String? = nil
    @State private var localFeedbackIsError: Bool = false
    @State private var aiTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        contactStore: ContactAutocompleteStore,
        records: [DirectoryContactRecord],
        exclusionStore: ContactsEntityExclusionStore,
        isDemoMode: Bool,
        onContactsChanged: @escaping () -> Void,
        onFeedback: @escaping (String, Bool) -> Void,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.contactStore = contactStore
        self.records = records
        self.exclusionStore = exclusionStore
        self.isDemoMode = isDemoMode
        self.onContactsChanged = onContactsChanged
        self.onFeedback = onFeedback
        self.onOpenCompose = onOpenCompose
        _outputLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint
    }

    private func s(_ key: String) -> String {
        ContactsEntityResolutionL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let template = s(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var currentDirectoryRecords: [DirectoryContactRecord] {
        let vipEmails = Set(store.senderPreferences.filter { $0.isVip == true }.map(\.senderAddr))
        let live = ContactsDirectoryBuilder.merge(contacts: contactStore.allContacts(), vipEmails: vipEmails)
        return live.isEmpty ? records : live
    }

    private func activeClusters() -> [ContactDuplicateCluster] {
        ContactsEntityResolutionEngine.detectCandidateClusters(
            records: currentDirectoryRecords,
            excludedPairs: exclusionStore.excludedPairs(),
            isDemoMode: isDemoMode
        ).filter { !mergedClusterIds.contains($0.id) }
    }

    private var filteredClusters: [ContactDuplicateCluster] {
        guard let report else { return [] }
        return report.clusters.filter { cluster in
            let verdict = report.assessment(for: cluster.id)?.verdict ?? .likelyAliasOrMove
            return selectedFilter.matches(verdict)
        }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            toolbarBar
            Divider().overlay(palette.borderSubtle)
            statusBannerStrip
            mainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let localFeedback {
                Divider().overlay(palette.borderSubtle)
                feedbackStrip(message: localFeedback, isError: localFeedbackIsError)
            }
        }
        .frame(width: 840, height: 640)
        .background(palette.canvasDetail)
        .onExitCommand {
            aiTask?.cancel()
            dismiss()
        }
        .task {
            bootstrapInitialScan()
        }
        .onChange(of: outputLanguage) { _, _ in
            refreshDeterministicReport()
            if !isDemoMode && isAiEnabled && !isCloudBlockedByPrivacy && !activeClusters().isEmpty {
                triggerAiAudit()
            }
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
        }
    }

    // MARK: - Header & Toolbar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(s("cer.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("cer.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                triggerAiAudit()
            } label: {
                HStack(spacing: 5) {
                    if isAuditing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text(s(isAuditing ? "cer.studio.reauditing" : "cer.studio.reaudit"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isAuditing || activeClusters().isEmpty)

            Button(s("cer.studio.close")) {
                aiTask?.cancel()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var toolbarBar: some View {
        let activeReport = report
        return HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                filterPill(.all, title: sf("cer.filter.all", Int64(activeReport?.totalClusters ?? 0)))
                filterPill(.safeToMerge, title: sf("cer.filter.safe", Int64(activeReport?.safeMergeCount ?? 0)))
                filterPill(.needsCheck, title: sf("cer.filter.check", Int64(activeReport?.needsCheckCount ?? 0)))
                filterPill(.homonymWarning, title: sf("cer.filter.homonym", Int64(activeReport?.homonymTrapCount ?? 0)))
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Text(s("cer.studio.language_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $outputLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(minWidth: 112)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.6))
    }

    private func filterPill(_ filter: ContactEntityVerdictFilter, title: String) -> some View {
        let active = selectedFilter == filter
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedFilter = filter
            }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(active ? .semibold : .medium)
                .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceCard))
                .overlay(
                    Capsule().strokeBorder(
                        active ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    @ViewBuilder
    private var statusBannerStrip: some View {
        if isCloudBlockedByPrivacy {
            infoBanner(text: s("cer.banner.local_only"), icon: "lock.shield.fill", tint: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else if isDemoMode {
            infoBanner(text: s("cer.banner.demo"), icon: "sparkles", tint: palette.accentAi, bg: palette.accentAiSoft)
        } else if !isAiEnabled {
            infoBanner(text: s("cer.banner.ai_disabled"), icon: "cpu", tint: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else if let report, report.usedAi {
            let model = report.modelName ?? store.settings.ai.model
            let ms = Int64(report.latencyMs ?? 0)
            infoBanner(text: sf("cer.banner.ai_live", model, ms), icon: "sparkles", tint: palette.accentAi, bg: palette.accentAiSoft)
        } else if let bannerWarning {
            infoBanner(text: bannerWarning, icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, bg: palette.accentWarningSoft)
        }
    }

    private func infoBanner(text: String, icon: String, tint: Color, bg: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(bg.opacity(0.75))
    }

    // MARK: - Main Content

    private var mainContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let activeReport = report {
                    ContactsEntityMetricsStripView(
                        totalClusters: activeReport.totalClusters,
                        safeMergeCount: activeReport.safeMergeCount,
                        needsCheckCount: activeReport.needsCheckCount,
                        homonymTrapCount: activeReport.homonymTrapCount,
                        mergedSessionCount: sessionMergedCount,
                        localeCode: localeCode
                    )
                }

                if let snapshot = lastUndoSnapshot {
                    ContactsEntityUndoBannerView(
                        snapshot: snapshot,
                        localeCode: localeCode,
                        onUndo: { executeUndo(snapshot) }
                    )
                }

                if let activeReport = report, activeReport.clusters.isEmpty {
                    emptyStateView(
                        icon: "checkmark.seal",
                        title: s("cer.empty.title"),
                        subtitle: s("cer.empty.subtitle")
                    )
                } else if filteredClusters.isEmpty {
                    emptyStateView(
                        icon: "line.3.horizontal.decrease.circle",
                        title: s("cer.empty.filtered_title"),
                        subtitle: s("cer.empty.filtered_subtitle")
                    )
                } else if let activeReport = report {
                    ForEach(filteredClusters) { cluster in
                        if let assessment = activeReport.assessment(for: cluster.id) {
                            ContactsEntityClusterCardView(
                                cluster: cluster,
                                assessment: assessment,
                                canonicalName: canonicalNameBinding(for: cluster, assessment: assessment),
                                primaryEmail: primaryEmailBinding(for: cluster, assessment: assessment),
                                localeCode: localeCode,
                                onMergeSafely: { executeMerge(cluster: cluster, assessment: assessment) },
                                onMarkDistinct: { markDistinct(cluster: cluster) },
                                onDraftCheckEmail: { draftCheckEmail(cluster: cluster, assessment: assessment) },
                                onCopyCheckNote: { copyCheckNote(cluster: cluster, assessment: assessment) }
                            )
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func emptyStateView(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            Spacer(minLength: 48)
            Image(systemName: icon)
                .font(.system(size: 30, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Spacer(minLength: 48)
        }
        .frame(maxWidth: .infinity)
    }

    private func feedbackStrip(message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkSecondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.surfaceCard)
    }

    // MARK: - Bindings & Actions

    private func canonicalNameBinding(
        for cluster: ContactDuplicateCluster,
        assessment: ContactClusterAiAssessment
    ) -> Binding<String> {
        Binding(
            get: { editableNames[cluster.id] ?? assessment.canonicalDisplayName },
            set: { editableNames[cluster.id] = $0 }
        )
    }

    private func primaryEmailBinding(
        for cluster: ContactDuplicateCluster,
        assessment: ContactClusterAiAssessment
    ) -> Binding<String> {
        Binding(
            get: { editablePrimaries[cluster.id] ?? assessment.recommendedPrimaryEmail },
            set: { editablePrimaries[cluster.id] = $0 }
        )
    }

    private func bootstrapInitialScan() {
        refreshDeterministicReport()
        if !isDemoMode && isAiEnabled && !isCloudBlockedByPrivacy && !activeClusters().isEmpty {
            triggerAiAudit()
        }
    }

    private func refreshDeterministicReport() {
        let clusters = activeClusters()
        let deterministic = ContactsEntityResolutionEngine.buildDeterministicAssessment(
            clusters: clusters,
            outputLanguage: outputLanguage
        )
        applyReport(deterministic)
    }

    private func applyReport(_ next: ContactsEntityResolutionReport) {
        report = next
        for cluster in next.clusters {
            if let assessment = next.assessment(for: cluster.id) {
                if editableNames[cluster.id] == nil || !next.usedAi {
                    editableNames[cluster.id] = assessment.canonicalDisplayName
                }
                if editablePrimaries[cluster.id] == nil || !next.usedAi {
                    editablePrimaries[cluster.id] = assessment.recommendedPrimaryEmail
                }
            }
        }
    }

    private func triggerAiAudit() {
        aiTask?.cancel()
        bannerWarning = nil

        let clusters = activeClusters()
        guard !clusters.isEmpty else {
            refreshDeterministicReport()
            return
        }

        if isCloudBlockedByPrivacy || !isAiEnabled || isDemoMode {
            refreshDeterministicReport()
            return
        }

        isAuditing = true
        let targetLang = outputLanguage
        let modelLabel = store.settings.ai.model
        let client = store.client
        let promptPair = ContactsEntityResolutionEngine.buildPrompt(
            clusters: clusters,
            outputLanguage: targetLang
        )

        aiTask = Task { @MainActor in
            let startedAt = Date()
            do {
                let completed = try await client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "analysis",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: nil
                )
                guard !Task.isCancelled else { return }
                let latencyMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
                if let parsed = ContactsEntityResolutionEngine.parseResponse(
                    completed.text,
                    clusters: clusters,
                    outputLanguage: targetLang,
                    usedAi: true,
                    modelName: modelLabel,
                    latencyMs: latencyMs
                ) {
                    applyReport(parsed)
                } else {
                    refreshDeterministicReport()
                }
            } catch {
                guard !Task.isCancelled else { return }
                bannerWarning = sf("cer.error.ai_failed", error.localizedDescription)
                refreshDeterministicReport()
            }
            isAuditing = false
        }
    }

    private func executeMerge(cluster: ContactDuplicateCluster, assessment: ContactClusterAiAssessment) {
        guard assessment.verdict != .distinctHomonym else { return }
        let chosenName = (editableNames[cluster.id] ?? assessment.canonicalDisplayName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let chosenPrimary = editablePrimaries[cluster.id] ?? assessment.recommendedPrimaryEmail

        guard let snapshot = ContactsEntityResolutionEngine.executeSafeMerge(
            cluster: cluster,
            canonicalName: chosenName,
            primaryEmail: chosenPrimary,
            contactStore: contactStore
        ) else {
            return
        }

        mergedClusterIds.insert(cluster.id)
        sessionMergedCount += 1
        lastUndoSnapshot = snapshot

        if snapshot.inheritedVip && !store.isSenderVip(address: snapshot.primaryEmail) {
            let primaryAddr = snapshot.primaryEmail
            let primaryName = snapshot.canonicalName
            Task {
                await store.setSenderVip(
                    address: primaryAddr,
                    displayName: primaryName.isEmpty ? nil : primaryName,
                    isVip: true
                )
            }
        }

        onContactsChanged()
        refreshDeterministicReport()

        let mergedCount = max(1, cluster.members.count - 1)
        let message = sf("cer.feedback.merged", Int64(mergedCount), snapshot.primaryEmail)
        localFeedback = message
        localFeedbackIsError = false
        onFeedback(message, false)
    }

    private func executeUndo(_ snapshot: ContactMergeUndoSnapshot) {
        ContactsEntityResolutionEngine.undoMerge(snapshot, contactStore: contactStore)
        mergedClusterIds.remove(snapshot.clusterId)
        sessionMergedCount = max(0, sessionMergedCount - 1)
        lastUndoSnapshot = nil

        if snapshot.inheritedVip && !snapshot.previousVipEmails.contains(snapshot.primaryEmail) {
            let addr = snapshot.primaryEmail
            Task {
                await store.setSenderVip(address: addr, displayName: nil, isVip: false)
            }
        }

        onContactsChanged()
        refreshDeterministicReport()

        let message = sf(
            "cer.feedback.undone",
            snapshot.primaryEmail,
            Int64(snapshot.removedSuggestions.count)
        )
        localFeedback = message
        localFeedbackIsError = false
        onFeedback(message, false)
    }

    private func markDistinct(cluster: ContactDuplicateCluster) {
        exclusionStore.markDistinct(emails: cluster.members.map(\.email))
        onContactsChanged()
        refreshDeterministicReport()

        let label = cluster.members.first?.effectiveTitle ?? cluster.id
        let message = sf("cer.feedback.marked_distinct", label)
        localFeedback = message
        localFeedbackIsError = false
        onFeedback(message, false)
    }

    private func resolvedVerificationDraft(
        cluster: ContactDuplicateCluster,
        assessment: ContactClusterAiAssessment
    ) -> (subject: String, body: String) {
        let canonical = editableNames[cluster.id] ?? assessment.canonicalDisplayName
        let primary = editablePrimaries[cluster.id] ?? assessment.recommendedPrimaryEmail
        let fallback = ContactsEntityResolutionEngine.buildVerificationDraft(
            cluster: cluster,
            canonicalName: canonical,
            primaryEmail: primary,
            outputLanguage: outputLanguage
        )
        if let aiNote = assessment.verificationNoteDraft, !aiNote.isEmpty {
            return (subject: fallback.subject, body: aiNote)
        }
        return fallback
    }

    private func copyCheckNote(cluster: ContactDuplicateCluster, assessment: ContactClusterAiAssessment) {
        let draft = resolvedVerificationDraft(cluster: cluster, assessment: assessment)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(draft.body, forType: .string)
        localFeedback = s("cer.feedback.copied_note")
        localFeedbackIsError = false
    }

    private func draftCheckEmail(cluster: ContactDuplicateCluster, assessment: ContactClusterAiAssessment) {
        let draft = resolvedVerificationDraft(cluster: cluster, assessment: assessment)
        store.prepareNewCompose()
        store.composeState.to = cluster.members.map(\.formattedRecipient).joined(separator: ", ")
        store.composeState.subject = draft.subject
        store.composeState.body = draft.body
        let msg = s("cer.feedback.opened_compose")
        onFeedback(msg, false)
        dismiss()
        onOpenCompose()
    }
}
