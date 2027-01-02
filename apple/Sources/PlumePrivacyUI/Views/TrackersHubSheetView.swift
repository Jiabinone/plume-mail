import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package struct TrackersHubSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.openWindow) var openWindow
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var allItems: [TrackerHubItem] = []
    @State private var selectedCategory: TrackersHubCategory = .all
    @State private var searchQuery: String = ""
    @State private var showHidden: Bool = false
    @State private var isLoading: Bool = false
    @State private var dismissalStore: TrackersHubDismissalStore
    @State private var copiedTokenId: String? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil

    @State var showAiConciergeDrawer: Bool = false
    @State var aiConciergeReport: TrackersAiConciergeReport? = nil
    @State var isGeneratingAiConcierge: Bool = false
    @State var aiConciergeError: String? = nil
    @State var aiTargetLanguage: TrackersAiLanguage = .zhHans
    @State var hasInitializedAiLanguage: Bool = false
    @State var activeAiOutreachRequest: TrackersAiOutreachRequest? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    var isAiLive: Bool { store.settings.ai.enabled }

    package init(store: AppStore) {
        self.store = store
        let demo = store.isDemoMode || store.launchDemoMode
        _dismissalStore = State(initialValue: TrackersHubDismissalStore(isDemo: demo))
    }

    private var summary: TrackersHubSummary {
        TrackersHubEngine.summarize(items: allItems)
    }

    private var visibleItems: [TrackerHubItem] {
        let base = showHidden ? allItems : allItems.filter { !$0.isDismissed }
        return TrackersHubEngine.filter(
            items: base,
            category: selectedCategory,
            query: searchQuery,
            localeCode: localeCode
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            aiConciergeDrawerSlot

            kpiStrip
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space2)

            TrackersHubControlsBarView(
                selectedCategory: $selectedCategory,
                searchQuery: $searchQuery,
                showHidden: $showHidden,
                summary: summary,
                localeCode: localeCode,
                onClearFilters: {
                    selectedCategory = .all
                    searchQuery = ""
                    showHidden = false
                }
            )
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.bottom, PlumeMetrics.space3)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            contentBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 780, height: 590)
        .background(palette.canvasDetail)
        .task { await reloadTrackers() }
        .onChange(of: isDemoActive) { _, demo in
            dismissalStore = TrackersHubDismissalStore(isDemo: demo)
            Task { await reloadTrackers() }
        }
        .onChange(of: localeCode) { _, _ in
            if isDemoActive { Task { await reloadTrackers() } }
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
        .sheet(item: $activeAiOutreachRequest) { request in
            TrackersAiOutreachSheetView(
                store: store,
                request: request,
                onOpenInCompose: { subject, body, targetLanguage in
                    openAiOutreachInCompose(
                        item: request.item,
                        subject: subject,
                        body: body,
                        targetLanguage: targetLanguage
                    )
                }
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
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shippingbox")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("trackers.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if isDemoActive {
                        Text(l("trackers.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentOtp)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentOtpSoft))
                    }
                }

                Text(l("trackers.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiConciergeToggleButton

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 28,
                iconSize: 12,
                helpText: l("trackers.sheet.refresh"),
                accessibilityLabelText: l("trackers.sheet.refresh")
            ) {
                Task { await reloadTrackers() }
            }

            Button {
                dismiss()
            } label: {
                Text(l("trackers.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(trackersHubRoundedPill(fill: palette.surfaceCard, border: palette.borderSubtle))
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel(l("trackers.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - KPI Strip

    private var kpiStrip: some View {
        let cards: [(String, String, String, String, Color, TrackersHubCategory)] = [
            (l("trackers.kpi.total"), "\(summary.totalCount)", lf("trackers.kpi.total_sub", Int64(summary.dismissedCount)), "square.grid.2x2.fill", palette.accentPrimary, .all),
            (l("trackers.kpi.parcels"), "\(summary.inTransitParcelCount)", lf("trackers.kpi.parcels_sub", Int64(summary.parcelCount)), "shippingbox.fill", palette.accentOtp, .parcel),
            (l("trackers.kpi.trips"), "\(summary.upcomingTravelCount)", l("trackers.kpi.trips_sub"), "airplane", palette.accentAi, .travel),
            (l("trackers.kpi.bills"), "\(summary.dueBillCount)", lf("trackers.kpi.bills_sub", Int64(summary.billCount)), "doc.text.fill", summary.dueBillCount > 0 ? palette.accentWarning : palette.accentSuccess, .bill),
        ]
        return HStack(spacing: PlumeMetrics.space2 + 2) {
            ForEach(cards, id: \.5) { card in
                kpiCard(title: card.0, value: card.1, subtitle: card.2, icon: card.3, accent: card.4, targetCategory: card.5)
            }
        }
    }

    private func kpiCard(
        title: String,
        value: String,
        subtitle: String,
        icon: String,
        accent: Color,
        targetCategory: TrackersHubCategory
    ) -> some View {
        let isActive = selectedCategory == targetCategory
        let fill = isActive ? accent.opacity(palette.isDark ? 0.14 : 0.08) : palette.surfaceCard
        let border = isActive ? accent.opacity(palette.isDark ? 0.55 : 0.35) : palette.borderSubtle

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedCategory = targetCategory
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(accent)
                    Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Spacer(minLength: 0)
                }
                Text(value).font(.system(size: 19, weight: .bold).monospacedDigit()).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(trackersHubRoundedPill(radius: PlumeMetrics.radiusMd, fill: fill, border: border))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .focusEffectDisabled()
    }

    // MARK: - Content Body

    @ViewBuilder
    private var contentBody: some View {
        if isLoading && allItems.isEmpty {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.small)
                Text(l("trackers.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if allItems.isEmpty {
            emptyStateView(icon: "shippingbox", title: l("trackers.empty.title"), subtitle: l("trackers.empty.subtitle"), showReset: false)
        } else if visibleItems.isEmpty {
            emptyStateView(icon: "line.3.horizontal.decrease.circle", title: l("trackers.empty.filtered.title"), subtitle: l("trackers.empty.filtered.subtitle"), showReset: true)
        } else {
            ScrollView(.vertical) {
                LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                    ForEach(visibleItems) { item in
                        TrackersHubCardView(
                            item: item,
                            localeCode: localeCode,
                            formattedTimestamp: formattedTimestamp(item.receivedDate),
                            copiedTokenId: copiedTokenId,
                            aiAnnotation: aiConciergeReport?.annotationsByDedupKey[item.dedupKey],
                            onCopy: { value, tokenId in copyValue(value, tokenId: tokenId) },
                            onOpenEmail: {
                                Task {
                                    await store.openTrackerSourceMessage(id: item.messageId)
                                    dismiss()
                                }
                            },
                            onToggleDismissal: { toggleDismissal(for: item) },
                            onOpenAiSupport: { openAiOutreach(for: item) }
                        )
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space4)
            }
            .scrollIndicators(.automatic)
        }
    }

    private func emptyStateView(
        icon: String,
        title: String,
        subtitle: String,
        showReset: Bool
    ) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.surfaceSubtle).frame(width: 48, height: 48)
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
            }
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)

            if showReset {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedCategory = .all
                        searchQuery = ""
                        showHidden = true
                    }
                } label: {
                    Text(l("trackers.empty.filtered.reset"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Actions & Data Loading

    private func reloadTrackers() async {
        isLoading = true
        defer { isLoading = false }

        let candidates = await store.loadTrackerCandidateMessages(limit: 120)
        let cachedBodies = store.cachedTrackerBodies()
        let dismissedIds = dismissalStore.load()

        let extracted = TrackersHubEngine.aggregate(
            messages: candidates,
            cachedBodies: cachedBodies,
            dismissedIds: dismissedIds,
            includeDismissed: true
        )

        if isDemoActive {
            allItems = TrackersHubEngine.mergeDemoShowcase(
                extracted: extracted,
                localeCode: localeCode,
                dismissedIds: dismissedIds,
                includeDismissed: true
            )
        } else {
            allItems = extracted
        }
        initializeAiConciergeIfNeeded()
    }

    private var aiConciergeToggleButton: some View {
        let labelText = TrackersAiConciergeL10n.string("trackers_ai.toggle.concierge", localeCode: localeCode)
        let helpText = TrackersAiConciergeL10n.string("trackers_ai.toggle.concierge_help", localeCode: localeCode)
        let fill = showAiConciergeDrawer ? palette.accentAiSoft : palette.surfaceCard
        let border = showAiConciergeDrawer
            ? palette.accentAi.opacity(palette.isDark ? 0.50 : 0.35)
            : palette.borderSubtle

        return Button {
            toggleAiConciergeDrawer()
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(labelText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(showAiConciergeDrawer ? palette.accentAi : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(trackersHubRoundedPill(fill: fill, border: border))
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(labelText)
    }

    private func copyValue(_ value: String, tokenId: String) {
        store.copyWithToast(value: value, label: lf("trackers.toast.copied", value))
        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedTokenId = tokenId }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if copiedTokenId == tokenId { copiedTokenId = nil }
            }
        }
    }

    private func toggleDismissal(for item: TrackerHubItem) {
        let willDismiss = !item.isDismissed
        if willDismiss {
            dismissalStore.dismiss(item.dedupKey)
            store.showActionToast(l("trackers.toast.hidden"))
        } else {
            dismissalStore.restore(item.dedupKey)
            store.showActionToast(l("trackers.toast.restored"))
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            allItems = allItems.map { $0.dedupKey == item.dedupKey ? $0.withDismissed(willDismiss) : $0 }
        }
    }

    private func formattedTimestamp(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(store.effectiveLocale))
    }

    private func l(_ key: String) -> String { TrackersHubL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: TrackersHubL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
