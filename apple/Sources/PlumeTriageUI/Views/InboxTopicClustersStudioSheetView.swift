import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Modal studio sheet presenting AI cross-language semantic topic clusters,
/// bilingual storyboards, cited message jump links, and cluster-level triage actions.
package struct InboxTopicClustersStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: InboxTopicClustersReport? = nil
    @State private var activeFilter: TopicClusterFilterMode = .all
    @State private var isRunningAi: Bool = false
    @State private var busyClusterId: String? = nil
    @State private var fallbackError: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var runGeneration: Int = 0

    package init(store: AppStore, onOpenCompose: @escaping () -> Void) {
        self.store = store
        self.onOpenCompose = onOpenCompose
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private func l(_ key: String) -> String {
        InboxTopicClustersL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = InboxTopicClustersL10n.resolvedLocaleCode(from: localeCode)
        let locale = Locale(identifier: resolved == "zh-Hans" ? "zh_Hans" : "en")
        return String(format: l(key), locale: locale, arguments: args)
    }

    private var visibleClusters: [InboxTopicCluster] {
        guard let report else { return [] }
        return report.clusters.filter { activeFilter.matches($0) }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            filterControlsBar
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
        .frame(minWidth: 740, idealWidth: 800, minHeight: 560, idealHeight: 620)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onAppear { bootstrapClustersIfNeeded() }
        .onDisappear { aiTask?.cancel() }
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - Header & Filter Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "rectangle.3.group")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("clusters.studio.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        if isDemoActive && !isAiEnabled {
                            badgePill(l("clusters.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        } else if report.isAiEnriched {
                            badgePill(l("clusters.badge.ai_enriched"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        } else {
                            badgePill(l("clusters.badge.local_preview"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                }

                Text(report?.headline ?? l("clusters.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            Button {
                triggerClusteringRun(preferAi: isAiEnabled)
            } label: {
                if isRunningAi {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small).scaleEffect(0.7)
                        Text(l("clusters.studio.running_ai"))
                    }
                } else {
                    Label(
                        l(isAiEnabled ? "clusters.studio.run_ai" : "clusters.studio.refresh"),
                        systemImage: isAiEnabled ? "sparkles" : "arrow.clockwise"
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isRunningAi || store.messages.isEmpty)

            Button(l("clusters.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var filterControlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(TopicClusterFilterMode.allCases) { mode in
                        filterPill(mode)
                    }
                }
            }

            Spacer(minLength: 8)

            if let report {
                badgePill(
                    lf("clusters.kpi.analyzed", Int64(report.totalMessagesAnalyzed)),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
                badgePill(
                    lf("clusters.kpi.clusters", Int64(report.clusters.count)),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )
                if report.crossLanguageClusterCount > 0 {
                    badgePill(
                        lf("clusters.kpi.cross_lang", Int64(report.crossLanguageClusterCount)),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList)
    }

    private func filterPill(_ mode: TopicClusterFilterMode) -> some View {
        let isSelected = activeFilter == mode
        let count = report?.clusters.filter { mode.matches($0) }.count ?? 0

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                activeFilter = mode
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: mode.sfSymbol)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                Text(mode.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                if report != nil {
                    Text("\(count)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                }
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.38 : 0.26)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Banners & Content

    @ViewBuilder
    private var statusBanner: some View {
        if isRunningAi {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, tint: palette.accentAiSoft) {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(l("clusters.loading.ai"))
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
                message: lf("clusters.hint.fallback_error", fallbackError),
                showSettingsButton: false
            )
        } else if !isAiEnabled && !isDemoActive {
            hintBanner(
                icon: "sparkles",
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                message: l("clusters.hint.ai_disabled"),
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
                Button(l("clusters.hint.open_settings")) {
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
            emptyStateCard(
                message: l("clusters.empty.no_messages"),
                showResetFilter: false
            )
        } else if visibleClusters.isEmpty {
            emptyStateCard(
                message: l("clusters.empty.filter_no_match"),
                showResetFilter: activeFilter != .all
            )
        } else {
            ForEach(visibleClusters) { cluster in
                InboxTopicClusterCardView(
                    cluster: cluster,
                    localeCode: localeCode,
                    isBusy: busyClusterId == cluster.id,
                    onJumpToMessage: { msgId in jumpToMessage(msgId) },
                    onMarkRead: { Task { await markClusterRead(cluster) } },
                    onStar: { Task { await starCluster(cluster) } },
                    onArchive: { Task { await archiveCluster(cluster) } },
                    onCopyBrief: { copyClusterBrief(cluster) },
                    onDraftUpdate: { draftClusterUpdate(cluster) }
                )
            }
        }
    }

    private func emptyStateCard(message: String, showResetFilter: Bool) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Text(message)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                if showResetFilter {
                    Button(l("clusters.empty.show_all")) {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            activeFilter = .all
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space5)
        }
    }

    private var footerBar: some View {
        HStack {
            let text: String = {
                if isDemoActive && !isAiEnabled { return l("clusters.footer.demo") }
                if report?.isAiEnriched == true { return l("clusters.footer.ai") }
                return l("clusters.footer.local")
            }()
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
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

    // MARK: - Clustering Execution & Triage Actions

    private func bootstrapClustersIfNeeded() {
        guard report == nil else { return }
        if isDemoActive {
            report = InboxTopicClustersEngine.buildDemoReport(
                messages: store.messages,
                localeCode: localeCode
            )
            return
        }
        report = InboxTopicClustersEngine.buildLocalPreClusters(
            messages: store.messages,
            localeCode: localeCode
        )
        if isAiEnabled && !store.messages.isEmpty {
            triggerClusteringRun(preferAi: true)
        }
    }

    private func triggerClusteringRun(preferAi: Bool) {
        aiTask?.cancel()
        runGeneration &+= 1
        let gen = runGeneration
        fallbackError = nil

        if !preferAi || store.messages.isEmpty {
            report = isDemoActive
                ? InboxTopicClustersEngine.buildDemoReport(messages: store.messages, localeCode: localeCode)
                : InboxTopicClustersEngine.buildLocalPreClusters(messages: store.messages, localeCode: localeCode)
            isRunningAi = false
            return
        }

        isRunningAi = true
        let snapshotMessages = store.messages
        let currentLocale = localeCode
        let demoActive = isDemoActive

        aiTask = Task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(
                isDemo: demoActive,
                localeCode: currentLocale
            )
            let built = InboxTopicClustersEngine.buildAiPrompt(
                messages: snapshotMessages,
                uiLocaleCode: currentLocale
            )
            do {
                let result = try await store.client.aiCompleteText(
                    system: built.system,
                    prompt: built.prompt,
                    scenario: "triage",
                    outputLanguage: currentLocale,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled, gen == runGeneration else { return }
                if let parsed = InboxTopicClustersEngine.parseAiResponse(
                    result.text,
                    sourceMessages: snapshotMessages,
                    localeCode: currentLocale
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        report = parsed
                    }
                    isRunningAi = false
                    return
                }
                fallbackError = "JSON format mismatch"
            } catch {
                guard !Task.isCancelled, gen == runGeneration else { return }
                fallbackError = error.localizedDescription
            }

            guard !Task.isCancelled, gen == runGeneration else { return }
            report = demoActive
                ? InboxTopicClustersEngine.buildDemoReport(messages: snapshotMessages, localeCode: currentLocale)
                : InboxTopicClustersEngine.buildLocalPreClusters(messages: snapshotMessages, localeCode: currentLocale)
            isRunningAi = false
        }
    }

    private func matchingSummaries(for cluster: InboxTopicCluster) -> [MessageSummary] {
        let ids = Set(cluster.citedMessages.map(\.id))
        return store.messages.filter { ids.contains($0.id) }
    }

    private func jumpToMessage(_ messageId: String) {
        store.selectSingleMessage(messageId)
        dismiss()
        Task {
            await store.loadMessageDetail(id: messageId, allowRemote: false)
        }
    }

    private func markClusterRead(_ cluster: InboxTopicCluster) async {
        let targets = matchingSummaries(for: cluster).filter { !$0.isRead }
        guard !targets.isEmpty, busyClusterId == nil else { return }
        busyClusterId = cluster.id
        defer { busyClusterId = nil }

        let ok = await store.setMessagesRead(targets, isRead: true)
        if ok, var current = report,
           let idx = current.clusters.firstIndex(where: { $0.id == cluster.id }) {
            current.clusters[idx].markAllCitedRead()
            report = current
            store.showActionToast(lf("clusters.toast.marked_read", Int64(targets.count)))
        }
    }

    private func starCluster(_ cluster: InboxTopicCluster) async {
        let targets = matchingSummaries(for: cluster)
        guard !targets.isEmpty, busyClusterId == nil else { return }
        busyClusterId = cluster.id
        defer { busyClusterId = nil }

        await store.toggleStar(targets)
        store.showActionToast(lf("clusters.toast.starred", Int64(targets.count)))
    }

    private func archiveCluster(_ cluster: InboxTopicCluster) async {
        let targets = matchingSummaries(for: cluster)
        guard !targets.isEmpty, busyClusterId == nil else { return }
        busyClusterId = cluster.id
        defer { busyClusterId = nil }

        let ok = await store.archiveMessages(targets)
        if ok, var current = report {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                current.clusters.removeAll { $0.id == cluster.id }
                current.recomputeCounts()
                report = current
            }
            store.showActionToast(lf("clusters.toast.archived", Int64(targets.count)))
        }
    }

    private func copyClusterBrief(_ cluster: InboxTopicCluster) {
        let brief = InboxTopicClustersEngine.formatClusterBrief(cluster, localeCode: localeCode)
        store.copyWithToast(value: brief, label: l("clusters.toast.copied_brief"))
    }

    private func draftClusterUpdate(_ cluster: InboxTopicCluster) {
        store.prepareNewCompose()
        store.composeState.subject = cluster.title
        let brief = InboxTopicClustersEngine.formatClusterBrief(cluster, localeCode: localeCode)
        let sig = store.signatureForAccount(id: store.composeState.accountId, context: .newMessage)
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: brief, signature: sig)
        store.showActionToast(l("clusters.toast.draft_ready"))
        dismiss()
        onOpenCompose()
    }
}
