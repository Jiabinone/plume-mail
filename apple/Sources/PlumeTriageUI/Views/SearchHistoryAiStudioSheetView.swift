#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// 680×560 Atelier Studio Sheet for cross-language search query rewriting,
/// zero-hit diagnostics, and Search Memory -> Smart View clustering.
package struct SearchHistoryAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let initialMode: SearchHistoryAiMode
    package let initialReport: SearchHistoryAiReport?
    package let initialTargetLanguage: SearchHistoryAiTargetLanguage
    package let onApplyQueryAndClose: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedMode: SearchHistoryAiMode
    @State private var focusQuery: String
    @State private var targetLanguage: SearchHistoryAiTargetLanguage
    @State private var report: SearchHistoryAiReport?
    @State private var isLoading: Bool = false
    @State private var savedClusterIds: Set<String> = []
    @State private var savingClusterIds: Set<String> = []
    @State private var loadGeneration: Int = 0
    @State private var loadTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    package init(
        store: AppStore,
        initialMode: SearchHistoryAiMode,
        initialReport: SearchHistoryAiReport?,
        initialTargetLanguage: SearchHistoryAiTargetLanguage,
        onApplyQueryAndClose: @escaping (String) -> Void
    ) {
        self.store = store
        self.initialMode = initialMode
        self.initialReport = initialReport
        self.initialTargetLanguage = initialTargetLanguage
        self.onApplyQueryAndClose = onApplyQueryAndClose

        let active = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedFocus: String
        if let reportFocus = initialReport?.focusQuery.trimmingCharacters(in: .whitespacesAndNewlines),
           !reportFocus.isEmpty {
            resolvedFocus = reportFocus
        } else if !active.isEmpty {
            resolvedFocus = active
        } else {
            resolvedFocus = store.recentSearchEntries().first?.query ?? ""
        }

        self._selectedMode = State(initialValue: initialMode)
        self._focusQuery = State(initialValue: resolvedFocus)
        self._targetLanguage = State(initialValue: initialTargetLanguage)
        self._report = State(initialValue: initialReport)
    }

    private func t(_ key: String) -> String {
        SearchHistoryAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let pattern = t(key)
        let resolved = SearchHistoryAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: pattern, locale: Locale(identifier: resolved), arguments: args)
    }

    private var recentEntries: [RecentSearchEntry] {
        store.recentSearchEntries()
    }

    private var effectiveHitCount: Int {
        let activeTrimmed = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let focusTrimmed = focusQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if focusTrimmed.caseInsensitiveCompare(activeTrimmed) == .orderedSame {
            return store.messages.count
        }
        return focusTrimmed.isEmpty ? store.messages.count : 0
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            controlsBar
            hairlineDivider
            tabBar
            hairlineDivider

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if isLoading && report == nil {
                        loadingCard
                    } else if let report {
                        tabContent(for: report)
                    } else {
                        loadingCard
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            hairlineDivider
            footerBar
        }
        .frame(width: 680, height: 560)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onAppear {
            if report == nil {
                scheduleLoad(forceRefresh: false)
            }
        }
        .onDisappear {
            loadTask?.cancel()
        }
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t("search_ai.studio.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        let sourceText: String = if report.usedLiveAi {
                            t("search_ai.badge.live")
                        } else if report.isDemo || isDemoActive {
                            t("search_ai.badge.demo")
                        } else {
                            t("search_ai.badge.local")
                        }
                        badgePill(sourceText, fg: palette.accentAi, bg: palette.accentAiSoft)

                        if report.glossaryAppliedCount > 0 {
                            badgePill(
                                tf("search_ai.badge.glossary", Int64(report.glossaryAppliedCount)),
                                fg: palette.accentPrimary,
                                bg: palette.accentPrimarySoft
                            )
                        }
                    }
                }

                Text(t("search_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            .layoutPriority(1)

            Spacer(minLength: 8)

            Button(t("search_ai.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(t("search_ai.studio.focus_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Menu {
                    let active = store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !active.isEmpty {
                        Button(tf("search_ai.studio.focus_active", active)) { selectFocusQuery(active) }
                    }
                    ForEach(recentEntries) { entry in
                        Button(entry.query) { selectFocusQuery(entry.query) }
                    }
                    Divider()
                    Button(t("search_ai.studio.focus_empty")) { selectFocusQuery("") }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                        Text(focusQuery.isEmpty ? t("search_ai.studio.focus_empty") : focusQuery)
                            .font(.system(size: 11.5, weight: .medium, design: focusQuery.isEmpty ? .default : .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .frame(maxWidth: 260, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }
                .menuStyle(.borderlessButton)
            }

            HStack(spacing: 6) {
                Text(t("search_ai.studio.target_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Picker("", selection: Binding(
                    get: { targetLanguage },
                    set: { nextLang in
                        targetLanguage = nextLang
                        scheduleLoad(forceRefresh: false)
                    }
                )) {
                    ForEach(SearchHistoryAiTargetLanguage.allCases) { lang in
                        Text("\(lang.badgeCode) · \(lang.nativeName)").tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 145)
            }

            Spacer(minLength: 4)

            Button {
                scheduleLoad(forceRefresh: true)
            } label: {
                HStack(spacing: 5) {
                    if isLoading {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(t("search_ai.studio.refresh"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(SearchHistoryAiMode.allCases) { mode in
                let isSelected = selectedMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedMode = mode
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAiSoft : .clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(0.32) : .clear, lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    // MARK: - Tab Contents

    @ViewBuilder
    private func tabContent(for report: SearchHistoryAiReport) -> some View {
        switch selectedMode {
        case .bilingualRewrite:
            rewritesTab(report)
        case .zeroHitDoctor:
            zeroHitTab(report)
        case .topicClusters:
            clustersTab(report)
        }
    }

    private func rewritesTab(_ report: SearchHistoryAiReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            Text(t("search_ai.rewrites.section_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if report.rewrites.isEmpty {
                emptyStateCard(t("search_ai.rewrites.empty"), icon: "globe.badge.chevron.backward")
            } else {
                ForEach(report.rewrites) { suggestion in
                    suggestionCard(suggestion, primaryActionLabel: t("search_ai.rewrites.run_search"))
                }
            }
        }
    }

    private func zeroHitTab(_ report: SearchHistoryAiReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            if let diagnosis = report.zeroHitDiagnosis {
                let statusColor = effectiveHitCount == 0
                    ? palette.accentDanger
                    : (effectiveHitCount <= 2 ? palette.accentWarning : palette.accentSuccess)
                let statusSoft = effectiveHitCount == 0
                    ? palette.accentDangerSoft
                    : (effectiveHitCount <= 2 ? palette.accentWarningSoft : palette.accentSuccessSoft)
                let statusLabel: String = if effectiveHitCount == 0 {
                    t("search_ai.zero_hit.status_zero")
                } else if effectiveHitCount <= 2 {
                    tf("search_ai.zero_hit.status_narrow", Int64(effectiveHitCount))
                } else {
                    tf("search_ai.zero_hit.status_healthy", Int64(effectiveHitCount))
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        badgePill(statusLabel, fg: statusColor, bg: statusSoft)
                        Spacer()
                    }

                    Text(diagnosis.issueSummary)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    if !diagnosis.rootCauses.isEmpty {
                        Text(t("search_ai.zero_hit.causes_title"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)

                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(diagnosis.rootCauses, id: \.self) { cause in
                                HStack(alignment: .top, spacing: 6) {
                                    Image(systemName: "exclamationmark.circle.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(palette.accentWarning)
                                        .padding(.top, 2)
                                    Text(cause)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Text(t("search_ai.zero_hit.recovery_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                ForEach(diagnosis.recoveryQueries) { item in
                    suggestionCard(item, primaryActionLabel: t("search_ai.zero_hit.try_query"))
                }
            } else {
                emptyStateCard(t("search_ai.zero_hit.empty"), icon: "stethoscope")
            }
        }
    }

    private func clustersTab(_ report: SearchHistoryAiReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            Text(t("search_ai.clusters.section_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if report.topicClusters.isEmpty {
                emptyStateCard(t("search_ai.clusters.empty"), icon: "square.stack.3d.up")
            } else {
                ForEach(report.topicClusters) { cluster in
                    clusterCard(cluster)
                }
            }
        }
    }

    // MARK: - Cards

    private func suggestionCard(
        _ item: SearchHistoryAiRewriteSuggestion,
        primaryActionLabel: String
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(item.title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Spacer(minLength: 4)

                badgePill(item.languageBadge, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                badgePill(item.expectedRecallLabel, fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            }

            queryBox(item.query)

            if !item.operatorsUsed.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                    Text(t("search_ai.rewrites.operators_prefix"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(item.operatorsUsed, id: \.self) { op in
                        badgePill(op, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                }
            }

            Text(item.rationale)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    dismiss()
                    onApplyQueryAndClose(item.query)
                } label: {
                    Label(primaryActionLabel, systemImage: "play.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

                Button {
                    copyToPasteboard(item.query, toastKey: "search_ai.toast.copied_query")
                } label: {
                    Label(t("search_ai.rewrites.copy_query"), systemImage: "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func clusterCard(_ cluster: SearchHistoryAiTopicCluster) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let isAlreadySaved = savedClusterIds.contains(cluster.id)
            || store.savedSearches.contains(where: {
                $0.query.caseInsensitiveCompare(cluster.combinedQuery) == .orderedSame
            })
        let isSaving = savingClusterIds.contains(cluster.id)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: cluster.suggestedSmartViewIcon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .frame(width: 24, height: 24)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))

                VStack(alignment: .leading, spacing: 1) {
                    Text(cluster.topicTitle)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(cluster.bilingualSubtitle)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }

                Spacer()

                badgePill(
                    tf("search_ai.clusters.smart_view_label", cluster.suggestedSmartViewName),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            if !cluster.sourceQueries.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                    Text(t("search_ai.clusters.sources_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(cluster.sourceQueries, id: \.self) { q in
                        badgePill(q, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(t("search_ai.clusters.combined_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                queryBox(cluster.combinedQuery)
            }

            HStack(spacing: 8) {
                Button {
                    dismiss()
                    onApplyQueryAndClose(cluster.combinedQuery)
                } label: {
                    Label(t("search_ai.clusters.run_cluster"), systemImage: "magnifyingglass")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

                Button {
                    Task { await saveClusterAsSmartView(cluster) }
                } label: {
                    if isSaving {
                        ProgressView().controlSize(.mini)
                    } else {
                        Label(
                            isAlreadySaved ? t("search_ai.clusters.saved_view") : t("search_ai.clusters.save_view"),
                            systemImage: isAlreadySaved ? "checkmark.circle.fill" : "bookmark.fill"
                        )
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isSaving || isAlreadySaved)

                Button {
                    copyToPasteboard(cluster.suggestedAskPrompt, toastKey: "search_ai.toast.copied_ask")
                } label: {
                    Label(t("search_ai.clusters.copy_ask"), systemImage: "text.bubble")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func queryBox(_ query: String) -> some View {
        Text(query)
            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
            .foregroundStyle(palette.accentAi)
            .textSelection(.enabled)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private var loadingCard: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(t("search_ai.studio.loading"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
    }

    private func emptyStateCard(_ message: String, icon: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(message)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
    }

    private var footerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: isAiEnabled && !isDemoActive ? "sparkles" : "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(isAiEnabled && !isDemoActive ? palette.accentAi : palette.inkSecondary)

            let footerText: String = if isAiEnabled && !isDemoActive {
                t("search_ai.studio.footer_live")
            } else if isDemoActive {
                t("search_ai.studio.footer_demo")
            } else {
                t("search_ai.studio.footer_local")
            }

            Text(footerText)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Spacer()

            if !isAiEnabled && !isDemoActive {
                Button(t("search_ai.studio.open_ai_settings")) {
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button(t("search_ai.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    // MARK: - Actions & Async AI Execution

    private func selectFocusQuery(_ query: String) {
        focusQuery = query
        scheduleLoad(forceRefresh: false)
    }

    private func scheduleLoad(forceRefresh: Bool) {
        loadTask?.cancel()
        loadGeneration &+= 1
        let generation = loadGeneration
        let entries = recentEntries
        let query = focusQuery
        let hitCount = effectiveHitCount
        let targetLang = targetLanguage
        let demo = isDemoActive
        let aiEnabled = isAiEnabled

        loadTask = Task { @MainActor in
            let fetched = await SearchHistoryAiReportLoader.fetchReport(
                store: store,
                focusQuery: query,
                recentEntries: entries,
                currentHitCount: hitCount,
                targetLanguage: targetLang,
                isDemoActive: demo,
                isAiEnabled: aiEnabled,
                forceRefresh: forceRefresh,
                onLoadingChanged: { loading in
                    if generation == loadGeneration {
                        isLoading = loading
                    }
                }
            )
            guard generation == loadGeneration, !Task.isCancelled, let fetched else { return }
            report = fetched
        }
    }

    @MainActor
    private func saveClusterAsSmartView(_ cluster: SearchHistoryAiTopicCluster) async {
        savingClusterIds.insert(cluster.id)
        defer { savingClusterIds.remove(cluster.id) }

        let nextPosition = (store.savedSearches.map(\.position).max() ?? -1) + 1
        let draft = SavedSearch(
            id: "",
            name: cluster.suggestedSmartViewName,
            query: cluster.combinedQuery,
            icon: cluster.suggestedSmartViewIcon,
            color: cluster.suggestedSmartViewColor,
            position: nextPosition
        )

        do {
            let created = try await store.client.upsertSavedSearch(draft)
            if !store.savedSearches.contains(where: { $0.id == created.id }) {
                store.savedSearches.append(created)
            }
            savedClusterIds.insert(cluster.id)
            store.showActionToast(tf("search_ai.toast.saved_view", created.name))
        } catch {
            if isDemoActive && !store.isConnected {
                var localDemo = draft
                localDemo.id = "demo-view-\(cluster.id)"
                if !store.savedSearches.contains(where: { $0.id == localDemo.id }) {
                    store.savedSearches.append(localDemo)
                }
                savedClusterIds.insert(cluster.id)
                store.showActionToast(tf("search_ai.toast.saved_view", localDemo.name))
            } else {
                store.showError(tf("search_ai.error.save_view", error.localizedDescription))
            }
        }
    }

    private func copyToPasteboard(_ text: String, toastKey: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        store.showActionToast(t(toastKey))
    }
}
