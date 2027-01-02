import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import PlumeTriageKit
import SwiftUI

/// Atelier Sent Reply-Tracking Radar bar shown at the top of `--view sent`.
/// Provides horizontally scrollable reply-status pills with live counts,
/// oldest-unanswered sort toggle, and one-click Track +3d / Nudge actions.
struct SentReplyRadarBarView: View {
    let summary: SentReplyRadarSummary
    let threadCounts: [String: Int]
    @Binding var filter: SentReplyRadarFilter
    @Binding var sort: SentReplyRadarSort
    let selectedMessage: MessageSummary?
    let localeCode: String
    let onTrack3Days: (MessageSummary) -> Void
    let onNudge: (MessageSummary) -> Void
    var openBounceCount: Int = 0
    var resolveOpenBounceCount: (() -> Int)? = nil
    var bounceSheetContent: (() -> BounceRecoverySheetView)? = nil
    var allSentMessages: [MessageSummary] = []
    var store: AppStore? = nil
    var preferredLanguageResolver: ((String) -> String?)? = nil
    var onOpenAiNudgeDraft: ((SentNudgeDraft) -> Void)? = nil

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace private var filterNamespace
    @State private var hoveredFilter: SentReplyRadarFilter? = nil
    @State private var showBounceRadarSheet: Bool = false
    @State private var liveOpenBounceCount: Int? = nil
    @State var showAiStrategistDrawer: Bool = false
    @State var showAiNudgeSheet: Bool = false
    @State var aiNudgeFocusMessage: MessageSummary? = nil
    @State var aiPortfolioReport: SentReplyPortfolioReport? = nil
    @State var isAuditingAiPortfolio: Bool = false
    @State var aiAuditTask: Task<Void, Never>? = nil

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        VStack(alignment: .leading, spacing: 7) {
            filterSegmentedBar
            actionAndSortRow
            aiStrategistDrawerSection
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
        .sheet(isPresented: $showBounceRadarSheet) {
            if let bounceSheetContent {
                bounceSheetContent()
            }
        }
        .sheet(isPresented: $showAiNudgeSheet) { aiNudgeSheetContent }
        .task(id: aiPortfolioFingerprint) { triggerAiPortfolioAudit(forceRefresh: false) }
        .onAppear {
            if let resolveOpenBounceCount {
                liveOpenBounceCount = resolveOpenBounceCount()
            }
        }
        .onDisappear { aiAuditTask?.cancel() }
        .onReceive(NotificationCenter.default.publisher(for: BounceRecoveryStore.didChangeNotification)) { _ in
            if let resolveOpenBounceCount {
                liveOpenBounceCount = resolveOpenBounceCount()
            }
        }
    }

    // MARK: - Reply Status Filter Pills

    private var filterSegmentedBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) {
                ForEach(SentReplyRadarFilter.allCases) { item in
                    filterPillButton(for: item, stretch: true)
                }
            }
            .padding(2.5)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            )

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(SentReplyRadarFilter.allCases) { item in
                            filterPillButton(for: item, stretch: false)
                                .id(item)
                        }
                    }
                    .padding(2.5)
                }
                .onAppear {
                    proxy.scrollTo(filter, anchor: .center)
                }
                .onChange(of: filter) { _, newFilter in
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        proxy.scrollTo(newFilter, anchor: .center)
                    }
                }
            }
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .clipShape(Capsule())
        }
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: filter
        )
    }

    private func filterPillButton(for item: SentReplyRadarFilter, expandToFill: Bool = false) -> some View {
        filterPillButton(for: item, stretch: expandToFill)
    }

    private func filterPillButton(for item: SentReplyRadarFilter, stretch: Bool) -> some View {
        let isActive = filter == item
        let isHovered = hoveredFilter == item
        let count = summary.count(for: item)
        let tint = filterAccent(for: item)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                filter = item
            }
        } label: {
            HStack(spacing: 3) {
                Text(item.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(
                        isActive
                            ? palette.inkPrimary
                            : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if count > 0 || item == .all {
                    Text(count > 99 ? "99+" : "\(count)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            isActive || (item == .awaiting && summary.overdue > 0)
                                ? tint
                                : palette.inkTertiary
                        )
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 0.5)
                        .background {
                            if isActive || (item == .awaiting && summary.overdue > 0) {
                                Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.12))
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, stretch ? 5 : 7)
            .padding(.vertical, 2)
            .frame(maxWidth: stretch ? .infinity : nil, minHeight: 22)
            .background {
                if isActive {
                    let activePill = Capsule()
                        .fill(palette.surfaceCardElevated)
                        .overlay(
                            Capsule().fill(tint.opacity(palette.isDark ? 0.10 : 0.06))
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                tint.opacity(palette.isDark ? 0.34 : 0.22),
                                lineWidth: 0.75
                            )
                        )
                    if stretch {
                        activePill.matchedGeometryEffect(id: "sentFilterPill", in: filterNamespace)
                    } else {
                        activePill
                    }
                } else if isHovered {
                    Capsule().fill(palette.surfaceHover)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: !stretch, vertical: false)
        .onHover { hovering in
            hoveredFilter = hovering ? item : (hoveredFilter == item ? nil : hoveredFilter)
        }
        .accessibilityLabel(item.localizedTitle(localeCode: localeCode))
        .accessibilityValue(Text("\(count)"))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - Selected Message Context Row & Sort Toggle

    @ViewBuilder
    private var actionAndSortRow: some View {
        if let msg = selectedMessage {
            let threadCount = SentReplyRadarEngine.resolvedThreadCount(for: msg, threadCounts: threadCounts)
            let status = SentReplyRadarEngine.classify(msg, threadCount: threadCount)
            let badgeText = SentReplyRadarEngine.statusBadgeLabel(
                for: msg,
                threadCount: threadCount,
                localeCode: localeCode
            )
            let statusColor = statusAccent(for: status)
            let statusSoft = statusSoftFill(for: status)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    statusBadge(
                        badgeText: badgeText,
                        statusColor: statusColor,
                        statusSoft: statusSoft,
                        allowCompression: false
                    )
                    Spacer(minLength: 2)
                    if msg.followUpAtTs == nil && status != .replied {
                        trackActionPill(for: msg)
                    }
                    nudgeActionPill(for: msg)
                    aiStrategistTriggerButton
                    if bounceSheetContent != nil {
                        bounceRadarButton
                    }
                    sortToggleButton(compact: true)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        statusBadge(
                            badgeText: badgeText,
                            statusColor: statusColor,
                            statusSoft: statusSoft,
                            allowCompression: true
                        )
                        Spacer(minLength: 2)
                        aiStrategistTriggerButton
                        if bounceSheetContent != nil {
                            bounceRadarButton
                        }
                        sortToggleButton(compact: true)
                    }

                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        if msg.followUpAtTs == nil && status != .replied {
                            trackActionPill(for: msg)
                        }
                        nudgeActionPill(for: msg)
                    }
                }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                emptySelectionRow(compactSort: false)
                emptySelectionRow(compactSort: true)
            }
        }
    }

    private func statusBadge(
        badgeText: String,
        statusColor: Color,
        statusSoft: Color,
        allowCompression: Bool
    ) -> some View {
        HStack(spacing: 3.5) {
            Circle()
                .fill(statusColor)
                .frame(width: 5.5, height: 5.5)
            Text(badgeText)
                .font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .truncationMode(.tail)
        }
        .foregroundStyle(statusColor)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(statusSoft))
        .fixedSize(horizontal: !allowCompression, vertical: false)
    }

    private func trackActionPill(for msg: MessageSummary) -> some View {
        compactActionPill(
            systemImage: "bell.badge",
            title: SentReplyRadarL10n.string("sent.radar.action.track_3d", localeCode: localeCode),
            help: SentReplyRadarL10n.string("sent.radar.action.track_3d_help", localeCode: localeCode),
            foreground: palette.inkPrimary,
            background: palette.surfaceSubtle,
            border: palette.borderSubtle
        ) {
            onTrack3Days(msg)
        }
    }

    private func nudgeActionPill(for msg: MessageSummary) -> some View {
        compactActionPill(
            systemImage: "paperplane.fill",
            title: SentReplyRadarL10n.string("sent.radar.action.nudge", localeCode: localeCode),
            help: SentReplyRadarL10n.string("sent.radar.action.nudge_help", localeCode: localeCode),
            foreground: palette.accentPrimary,
            background: palette.accentPrimarySoft,
            border: palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24)
        ) {
            onNudge(msg)
        }
    }

    private func emptySelectionRow(compactSort: Bool) -> some View {
        HStack(spacing: 6) {
            if summary.count(for: filter) > 0 {
                ViewThatFits(in: .horizontal) {
                    Text(SentReplyRadarL10n.string("sent.radar.select_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize()
                    PlumeKeycapBadge(text: SentReplyRadarL10n.string("sent.radar.shortcut.nav_badge", localeCode: localeCode))
                }
                .help(SentReplyRadarL10n.string("sent.radar.shortcut.nav_help", localeCode: localeCode))
            }

            Spacer(minLength: 4)

            aiStrategistTriggerButton

            if bounceSheetContent != nil {
                bounceRadarButton
            }

            sortToggleButton(compact: compactSort)
        }
    }

    private func compactActionPill(
        systemImage: String,
        title: String,
        help: String,
        foreground: Color,
        background: Color,
        border: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(background))
            .overlay(Capsule().strokeBorder(border, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(help)
        .accessibilityLabel(help)
    }

    private var bounceRadarButton: some View {
        let effectiveCount = liveOpenBounceCount ?? openBounceCount
        let hasOpen = effectiveCount > 0
        let fg = hasOpen ? palette.accentDanger : palette.inkSecondary
        let bg = hasOpen ? palette.accentDangerSoft : palette.surfaceSubtle
        let border = hasOpen
            ? palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.24)
            : palette.borderSubtle

        return Button {
            showBounceRadarSheet = true
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(BounceRecoveryL10n.string("bounce.radar.button", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                if hasOpen {
                    Text(effectiveCount > 99 ? "99+" : "\(effectiveCount)")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .padding(.horizontal, 4)
                        .padding(.vertical, 0.5)
                        .background(Capsule().fill(palette.accentDanger.opacity(palette.isDark ? 0.24 : 0.14)))
                }
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(bg))
            .overlay(Capsule().strokeBorder(border, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(BounceRecoveryL10n.string("bounce.radar.button_help", localeCode: localeCode))
        .accessibilityLabel(BounceRecoveryL10n.string("bounce.radar.button_help", localeCode: localeCode))
    }

    private func sortToggleButton(compact: Bool) -> some View {
        let isOldestFirst = sort == .oldestUnanswered
        let title = sort.localizedTitle(localeCode: localeCode)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sort = isOldestFirst ? .newestSent : .oldestUnanswered
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                if !compact {
                    Text(title)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isOldestFirst ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, compact ? 6.5 : 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isOldestFirst ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isOldestFirst ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help("\(SentReplyRadarL10n.string("sent.radar.sort.tooltip", localeCode: localeCode)): \(title)")
        .accessibilityLabel("\(SentReplyRadarL10n.string("sent.radar.sort.tooltip", localeCode: localeCode)): \(title)")
    }

    private func filterAccent(for filter: SentReplyRadarFilter) -> Color {
        switch filter {
        case .all: palette.inkPrimary
        case .awaiting: summary.overdue > 0 ? palette.accentDanger : palette.accentWarning
        case .tracking: palette.accentAi
        case .replied: palette.accentSuccess
        }
    }

    private func statusAccent(for status: SentReplyStatus) -> Color {
        switch status {
        case .awaitingOverdue: palette.accentDanger
        case .awaitingRecent: palette.accentWarning
        case .tracking: palette.accentAi
        case .replied: palette.accentSuccess
        }
    }

    private func statusSoftFill(for status: SentReplyStatus) -> Color {
        switch status {
        case .awaitingOverdue: palette.accentDangerSoft
        case .awaitingRecent: palette.accentWarningSoft
        case .tracking: palette.accentAiSoft
        case .replied: palette.accentSuccessSoft
        }
    }
}

// MARK: - MessageListView Sent Reply Radar Wiring

extension MessageListView {
    var sentReplyRadarBar: some View {
        let selectedSent = displayedMessages.first(where: { store.selectedMessageIds.contains($0.id) })
            ?? store.selectedMessages.first
        let computeOpenBounceCount: () -> Int = {
            let isDemo = store.isDemoMode || store.launchDemoMode
            let ownAddresses = Set(store.accounts.map { BounceRecoveryStore.normalizeRecipient($0.email.address) })
            let hygiene = BounceRecoveryStore.shared(isDemoMode: isDemo).snapshot()
            let scannedBounces = BounceRecoveryEngine.scanMessages(
                store.messages + store.recentUnreadMessages,
                ownAddresses: ownAddresses,
                hygieneState: hygiene
            )
            let effectiveBounces = (scannedBounces.isEmpty && isDemo)
                ? BounceRecoveryEngine.demoShowcaseItems(localeCode: store.effectiveLocaleCode, hygieneState: hygiene)
                : scannedBounces
            return effectiveBounces.filter { $0.resolutionState == .open }.count
        }
        let openBounceCount = computeOpenBounceCount()

        return SentReplyRadarBarView(
            summary: SentReplyRadarEngine.summarize(store.messages, threadCounts: sentThreadCounts),
            threadCounts: sentThreadCounts,
            filter: $sentFilter,
            sort: $sentSort,
            selectedMessage: selectedSent,
            localeCode: store.effectiveLocaleCode,
            onTrack3Days: { msg in
                Task { await store.setFollowUp(msg, days: 3) }
            },
            onNudge: { msg in
                nudgeSentMessage(msg)
            },
            openBounceCount: openBounceCount,
            resolveOpenBounceCount: computeOpenBounceCount,
            bounceSheetContent: {
                BounceRecoverySheetView(store: store)
            },
            allSentMessages: store.messages,
            store: store,
            preferredLanguageResolver: { addr in
                sentLanguageHint(for: addr)
            },
            onOpenAiNudgeDraft: { draft in
                openSentAiNudgeDraft(draft)
            }
        )
        .task(id: sentThreadProbeKey) {
            await refreshSentThreadCounts()
        }
    }

    private var sentThreadProbeKey: String {
        let ids = store.messages.map(\.id).joined(separator: ",")
        return "\(isSentView):\(store.isConnected):\(ids)"
    }

    private func refreshSentThreadCounts() async {
        guard isSentView, store.isConnected, !store.messages.isEmpty else {
            sentThreadCounts = [:]
            return
        }
        let snapshot = store.messages
        let client = store.client
        let counts = await SentReplyRadarEngine.probeThreadCounts(
            for: snapshot,
            maxConcurrency: 6
        ) { messageId in
            let thread = (try? await client.getThread(messageId: messageId)) ?? []
            return max(1, thread.count)
        }
        guard !Task.isCancelled, isSentView else { return }
        sentThreadCounts = counts
    }

    func nudgeSentMessage(_ msg: MessageSummary) {
        store.cancelActiveDraftStream()
        let ownAddresses = Set(
            store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let draft = SentReplyRadarEngine.buildNudgeDraft(
            for: msg,
            localeCode: store.effectiveLocaleCode,
            ownAddresses: ownAddresses
        )
        let accountId = store.accounts.contains(where: { $0.id == msg.accountId })
            ? msg.accountId
            : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: draft.body,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: draft.recipientAddress,
            cc: "",
            bcc: "",
            subject: draft.subject,
            body: bodyWithSignature,
            inReplyTo: draft.inReplyTo,
            references: draft.inReplyTo.map { [$0] } ?? []
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
    }
}
