import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct ScreenerSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var viewMode: ScreenerViewMode = .groupedByDomain
    @State private var activeFilter: ScreenerPendingFilter = .all
    @State private var pendingSearchQuery: String = ""
    @State private var reviewedSearchQuery: String = ""
    @State private var collapsedGroupIds: Set<String> = []
    @FocusState private var isSearchFocused: Bool

    @State var aiVerdictsBySender: [String: ScreenerAiSenderVerdict] = [:]
    @State var aiVerdictFilter: ScreenerAiVerdictFilter = .all
    @State var isAiDecoding: Bool = false
    @State var aiDecodeError: String? = nil
    @State var aiShowEnableHint: Bool = false
    @State var activeDeclineCandidate: ScreenerCandidate? = nil

    var localeCode: String { store.effectiveLocaleCode }

    private var filteredPendingCandidates: [ScreenerCandidate] {
        let base = ScreenerBatchEngine.filter(
            candidates: store.screenerCandidates,
            filter: activeFilter,
            searchQuery: pendingSearchQuery
        )
        return ScreenerAiGatekeeperEngine.filterCandidates(
            base,
            verdicts: aiVerdictsBySender,
            aiFilter: aiVerdictFilter
        )
    }

    private var domainGroups: [ScreenerDomainGroup] {
        ScreenerBatchEngine.groupByDomain(candidates: filteredPendingCandidates)
    }

    private var bulkFeedTargets: [ScreenerCandidate] {
        ScreenerBatchEngine.bulkFeedCandidates(from: filteredPendingCandidates)
    }

    private var topVisibleCandidate: ScreenerCandidate? {
        switch viewMode {
        case .groupedByDomain:
            return domainGroups.first?.candidates.first
        case .flat:
            return filteredPendingCandidates.first
        }
    }

    private var filteredReviewedDecisions: [ScreenerDecisionRecord] {
        ScreenerBatchEngine.filterDecisions(store.screenerDecisions, searchQuery: reviewedSearchQuery)
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            tabBar

            if let error = store.screenerError, !error.isEmpty {
                feedbackStrip(text: error, isError: true)
            } else if let feedback = store.screenerFeedback, !feedback.isEmpty {
                feedbackStrip(text: feedback, isError: false)
            }

            Group {
                switch store.screenerActiveTab {
                case .pending:
                    pendingTabContent
                case .reviewed:
                    reviewedTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            if store.screenerActiveTab == .pending && topVisibleCandidate != nil {
                shortcutFooterBar
            }
        }
        .frame(width: 740, height: 580)
        .background(palette.canvasDetail)
        .background {
            if !isSearchFocused {
                keyboardShortcutTriggers
            }
        }
        .task {
            await store.loadScreenerPending()
            await store.loadScreenerDecisions()
            await hydrateAiVerdictsFromCache()
        }
        .onChange(of: store.screenerCandidates) { _, _ in
            Task { await hydrateAiVerdictsFromCache() }
        }
        .sheet(item: $activeDeclineCandidate) { candidate in
            let key = candidate.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            ScreenerAiPoliteDeclineSheetView(
                store: store,
                candidate: candidate,
                verdict: aiVerdictsBySender[key]
            )
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22),
                        lineWidth: 1
                    )
                Image(systemName: "person.badge.shield.checkmark.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(ScreenerL10n.string("screener.sheet.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(ScreenerL10n.string("screener.sheet.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text(ScreenerL10n.string("screener.sheet.close", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Segmented Tab Bar

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            tabPill(
                tab: .pending,
                title: ScreenerL10n.string("screener.tab.pending", localeCode: localeCode),
                count: store.screenerPendingCount
            )
            tabPill(
                tab: .reviewed,
                title: ScreenerL10n.string("screener.tab.reviewed", localeCode: localeCode),
                count: Int(store.screenerSummary.totalReviewedCount)
            )
            Spacer()
            if store.isLoadingScreener {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.6))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private func tabPill(tab: ScreenerSheetTab, title: String, count: Int) -> some View {
        let isSelected = store.screenerActiveTab == tab
        return Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                store.screenerActiveTab = tab
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                Text("\(count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(
                            isSelected ? palette.accentPrimarySoft : palette.surfaceCard
                        )
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isSelected ? palette.surfaceCard : Color.clear)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isSelected ? palette.borderSubtle : Color.clear,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    private func feedbackStrip(text: String, isError: Bool) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentPrimary)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkPrimary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(isError ? palette.accentDangerSoft : palette.accentPrimarySoft.opacity(0.65))
    }

    // MARK: - Pending Tab

    @ViewBuilder
    private var pendingTabContent: some View {
        if store.screenerCandidates.isEmpty {
            emptyState(
                systemImage: "checkmark.shield.fill",
                title: ScreenerL10n.string("screener.empty.pending.title", localeCode: localeCode),
                subtitle: ScreenerL10n.string("screener.empty.pending.subtitle", localeCode: localeCode)
            )
        } else {
            VStack(spacing: 0) {
                ScreenerPendingToolbarView(
                    searchQuery: $pendingSearchQuery,
                    viewMode: $viewMode,
                    activeFilter: $activeFilter,
                    isSearchFocused: $isSearchFocused,
                    bulkFeedCount: bulkFeedTargets.count,
                    isBulkBusy: !store.busyScreenerSenders.isEmpty,
                    localeCode: localeCode,
                    onFeedAllBulk: {
                        let targets = bulkFeedTargets
                        let scope = ScreenerBatchL10n.string("screener2.bulk_feed.scope", localeCode: localeCode)
                        Task {
                            await store.applyScreenerBatchDecision(
                                candidates: targets,
                                decision: .approvedFeed,
                                scopeLabel: scope
                            )
                        }
                    }
                )

                aiGatekeeperStrip

                if filteredPendingCandidates.isEmpty {
                    filteredEmptyState {
                        activeFilter = .all
                        aiVerdictFilter = .all
                        pendingSearchQuery = ""
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: PlumeMetrics.space3) {
                            switch viewMode {
                            case .groupedByDomain:
                                ForEach(domainGroups) { group in
                                    ScreenerDomainGroupCard(
                                        group: group,
                                        isExpanded: !collapsedGroupIds.contains(group.id),
                                        topCandidateId: topVisibleCandidate?.id,
                                        busySenders: store.busyScreenerSenders,
                                        localeCode: localeCode,
                                        onToggleExpand: {
                                            withAnimation(
                                                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)
                                            ) {
                                                if collapsedGroupIds.contains(group.id) {
                                                    collapsedGroupIds.remove(group.id)
                                                } else {
                                                    collapsedGroupIds.insert(group.id)
                                                }
                                            }
                                        },
                                        onBatchDecision: { decision in
                                            Task {
                                                await store.applyScreenerBatchDecision(
                                                    candidates: group.candidates,
                                                    decision: decision,
                                                    scopeLabel: "@\(group.domain)"
                                                )
                                            }
                                        },
                                        onCandidateDecision: { candidate, decision in
                                            Task {
                                                await store.applyScreenerDecision(
                                                    senderAddress: candidate.senderAddress,
                                                    displayName: candidate.resolvedDisplayName,
                                                    decision: decision
                                                )
                                            }
                                        },
                                        aiVerdicts: aiVerdictsBySender,
                                        onAiDecline: { candidate in
                                            activeDeclineCandidate = candidate
                                        }
                                    )
                                }
                            case .flat:
                                ForEach(filteredPendingCandidates) { candidate in
                                    let verdictKey = candidate.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                                    ScreenerCandidateCardView(
                                        candidate: candidate,
                                        isTopCandidate: candidate.id == topVisibleCandidate?.id,
                                        isBusy: store.busyScreenerSenders.contains(candidate.senderAddress),
                                        showDomainPill: true,
                                        localeCode: localeCode,
                                        onDecision: { decision in
                                            Task {
                                                await store.applyScreenerDecision(
                                                    senderAddress: candidate.senderAddress,
                                                    displayName: candidate.resolvedDisplayName,
                                                    decision: decision
                                                )
                                            }
                                        },
                                        aiVerdict: aiVerdictsBySender[verdictKey],
                                        onAiDecline: {
                                            activeDeclineCandidate = candidate
                                        }
                                    )
                                }
                            }
                        }
                        .padding(PlumeMetrics.space4)
                    }
                }
            }
        }
    }

    // MARK: - Reviewed Tab

    @ViewBuilder
    private var reviewedTabContent: some View {
        if store.screenerDecisions.isEmpty {
            emptyState(
                systemImage: "clock.arrow.circlepath",
                title: ScreenerL10n.string("screener.empty.reviewed.title", localeCode: localeCode),
                subtitle: ScreenerL10n.string("screener.empty.reviewed.subtitle", localeCode: localeCode)
            )
        } else {
            VStack(spacing: 0) {
                ScreenerSearchField(
                    query: $reviewedSearchQuery,
                    isFocused: $isSearchFocused,
                    localeCode: localeCode
                )
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space2 + 2)
                .background(palette.canvasList.opacity(0.45))
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)
                }

                if filteredReviewedDecisions.isEmpty {
                    filteredEmptyState {
                        reviewedSearchQuery = ""
                    }
                } else {
                    ScrollView {
                        LazyVStack(spacing: PlumeMetrics.space2) {
                            ForEach(filteredReviewedDecisions) { record in
                                reviewedRow(record)
                            }
                        }
                        .padding(PlumeMetrics.space4)
                    }
                }
            }
        }
    }

    private func reviewedRow(_ record: ScreenerDecisionRecord) -> some View {
        let isBusy = store.busyScreenerSenders.contains(record.senderAddress)
        let badgeColors: (Color, Color) = switch record.decision {
        case .approvedPrimary:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .approvedFeed:
            (palette.inkPrimary, palette.canvasList)
        case .screenedOut:
            (palette.accentDanger, palette.accentDangerSoft)
        }

        return HStack(spacing: PlumeMetrics.space3) {
            avatarCircle(initials: String(record.resolvedDisplayName.prefix(1)).uppercased())

            VStack(alignment: .leading, spacing: 2) {
                Text(record.resolvedDisplayName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(record.senderAddress)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: record.decision.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(record.decision.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.badgeCount)
            }
            .foregroundStyle(badgeColors.0)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(badgeColors.1))

            Button {
                Task {
                    await store.resetScreenerDecision(senderAddress: record.senderAddress)
                }
            } label: {
                Text(ScreenerL10n.string("screener.action.reset", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.canvasList)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .disabled(isBusy)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Helpers

    private func avatarCircle(initials: String) -> some View {
        ZStack {
            Circle()
                .fill(palette.accentPrimarySoft)
            Text(initials)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
        }
        .frame(width: 34, height: 34)
    }

    private func emptyState(systemImage: String, title: String, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                    .fill(palette.surfaceCard)
                    .frame(width: 52, height: 52)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private func filteredEmptyState(onReset: @escaping () -> Void) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(ScreenerBatchL10n.string("screener2.empty_filter.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(ScreenerBatchL10n.string("screener2.empty_filter.subtitle", localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
            Button(action: onReset) {
                Text(ScreenerBatchL10n.string("screener2.empty_filter.reset", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private var shortcutFooterBar: some View {
        HStack {
            Image(systemName: "keyboard")
                .font(.system(size: 11))
                .foregroundStyle(palette.inkTertiary)
            Text(ScreenerL10n.string("screener.shortcuts.hint", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.8))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private var keyboardShortcutTriggers: some View {
        Group {
            Button("") {
                triggerTopDecision(.approvedPrimary)
            }
            .keyboardShortcut("y", modifiers: [])

            Button("") {
                triggerTopDecision(.approvedFeed)
            }
            .keyboardShortcut("f", modifiers: [])

            Button("") {
                triggerTopDecision(.screenedOut)
            }
            .keyboardShortcut("n", modifiers: [])
        }
        .opacity(0.001)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func triggerTopDecision(_ decision: ScreenerDecision) {
        guard store.screenerActiveTab == .pending,
              let top = topVisibleCandidate
        else { return }
        Task {
            await store.applyScreenerDecision(
                senderAddress: top.senderAddress,
                displayName: top.resolvedDisplayName,
                decision: decision
            )
        }
    }
}
