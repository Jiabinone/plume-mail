import AppKit
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

package struct TrackersHubSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var allItems: [TrackerHubItem] = []
    @State private var selectedCategory: TrackersHubCategory = .all
    @State private var searchQuery: String = ""
    @State private var showHidden: Bool = false
    @State private var isLoading: Bool = false
    @State private var dismissalStore: TrackersHubDismissalStore
    @State private var copiedTokenId: String? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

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

            kpiStrip
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.top, PlumeMetrics.space3)
                .padding(.bottom, PlumeMetrics.space2)

            controlsBar
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.bottom, PlumeMetrics.space3)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            contentBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 740, height: 580)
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

                    if isDemoActive {
                        Text(l("trackers.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentOtp)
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
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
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
            ForEach(cards, id: \.5) { title, value, subtitle, icon, accent, targetCategory in
                kpiCard(title: title, value: value, subtitle: subtitle, icon: icon, accent: accent, targetCategory: targetCategory)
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
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(accent)
                    Text(title)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }

                Text(value)
                    .font(.system(size: 19, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary)

                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(roundedPill(radius: PlumeMetrics.radiusMd, fill: fill, border: border))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .focusEffectDisabled()
    }

    // MARK: - Controls

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            categoryTabs

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)

                TextField(l("trackers.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .help(l("trackers.search.clear"))
                    .accessibilityLabel(l("trackers.search.clear"))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .frame(maxWidth: .infinity)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))

            showHiddenToggle
        }
    }

    private var categoryTabs: some View {
        HStack(spacing: 2) {
            ForEach(TrackersHubCategory.allCases) { category in
                let isSelected = selectedCategory == category
                let count = summary.count(for: category)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedCategory = category
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Text(category.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                        Text("\(count)")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                    .overlay(Capsule().strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }
        }
        .padding(2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        .accessibilityLabel(l("trackers.a11y.category_picker"))
    }

    private var showHiddenToggle: some View {
        let labelText = summary.dismissedCount > 0
            ? lf("trackers.toggle.show_hidden", Int64(summary.dismissedCount))
            : l("trackers.toggle.show_hidden_none")
        let fill = showHidden ? palette.accentPrimarySoft : palette.surfaceCard
        let border = showHidden ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showHidden.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: showHidden ? "eye.fill" : "eye.slash")
                    .font(.system(size: 11, weight: .medium))
                Text(labelText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(showHidden ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(showHidden ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: fill, border: border))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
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
            emptyStateView(
                icon: "shippingbox",
                title: l("trackers.empty.title"),
                subtitle: l("trackers.empty.subtitle"),
                showReset: false
            )
        } else if visibleItems.isEmpty {
            emptyStateView(
                icon: "line.3.horizontal.decrease.circle",
                title: l("trackers.empty.filtered.title"),
                subtitle: l("trackers.empty.filtered.subtitle"),
                showReset: true
            )
        } else {
            ScrollView(.vertical) {
                LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                    ForEach(visibleItems) { item in
                        trackerCard(item)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3)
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

    // MARK: - Entity Cards

    private func trackerCard(_ item: TrackerHubItem) -> some View {
        let accent = accentColor(for: item.entity)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: accent,
            tint: item.isDismissed ? nil : accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                cardHeaderRow(item: item, accent: accent)
                cardMainDetails(item: item)
                cardFooterRow(item: item)
            }
            .opacity(item.isDismissed ? 0.68 : 1.0)
        }
    }

    private func cardHeaderRow(item: TrackerHubItem, accent: Color) -> some View {
        HStack(spacing: 7) {
            HStack(spacing: 4.5) {
                Image(systemName: iconName(for: item.entity)).font(.system(size: 10, weight: .semibold))
                Text(badgeTitle(for: item.entity)).font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(accent)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(accent.opacity(palette.isDark ? 0.20 : 0.12)))

            if let pill = statusPill(for: item.entity) {
                Text(pill.label)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(pill.tint)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(pill.fill))
            }

            if item.isDismissed || item.isDemoSample {
                Text(l(item.isDismissed ? "trackers.badge.hidden" : "trackers.badge.sample"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(item.isDismissed ? palette.inkSecondary : palette.inkTertiary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.surfaceSubtle))
            }

            Spacer(minLength: PlumeMetrics.space2)

            Text(formattedTimestamp(item.receivedDate))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
    }

    @ViewBuilder
    private func cardMainDetails(item: TrackerHubItem) -> some View {
        switch item.entity {
        case .parcel(let parcel):
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(StructuredEntityL10n.carrierName(parcel.carrier, localeCode: localeCode))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    HStack(spacing: 6) {
                        Text(StructuredEntityL10n.string(.parcelTrackingNumber, localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                        Text(parcel.trackingNumber)
                            .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                }
                Spacer(minLength: PlumeMetrics.space2)
                if let eta = parcel.etaText {
                    Text("\(StructuredEntityL10n.string(.parcelEta, localeCode: localeCode)): \(eta)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }

        case .travel(let travel):
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(travel.code)
                            .font(.system(size: 15, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                        if let route = travel.route {
                            Text(route)
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                        }
                    }
                    if let pnr = travel.pnr {
                        HStack(spacing: 6) {
                            Text(StructuredEntityL10n.string(.travelPnr, localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                            Text(pnr)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }
                    }
                }
                Spacer(minLength: PlumeMetrics.space2)
                if let departure = travel.departureText {
                    HStack(spacing: 4) {
                        Image(systemName: "clock")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkTertiary)
                        Text(departure)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }

        case .bill(let bill):
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(bill.merchant)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        if let invoice = bill.invoiceNumber {
                            Text("\(StructuredEntityL10n.string(.billInvoiceNumber, localeCode: localeCode)) \(invoice)")
                                .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                        }
                        if let dateText = bill.dateText {
                            Text(dateText)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                        }
                    }
                }
                Spacer(minLength: PlumeMetrics.space2)
                Text(bill.formattedAmount)
                    .font(.system(size: 16, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
        }
    }

    private func cardFooterRow(item: TrackerHubItem) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: "envelope")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(item.senderName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Text("·").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                Text(item.subject)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: PlumeMetrics.space2)

            copyButton(tokenId: "\(item.id):primary", value: item.primaryCopyValue, label: l("trackers.action.copy"))

            if let secondary = item.secondaryCopyField {
                copyButton(
                    tokenId: "\(item.id):secondary",
                    value: secondary.value,
                    label: StructuredEntityL10n.string(secondary.labelKey, localeCode: localeCode)
                )
            }

            Button {
                Task {
                    await store.openTrackerSourceMessage(id: item.messageId)
                    dismiss()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.right.square").font(.system(size: 10.5, weight: .medium))
                    Text(l("trackers.action.open_email"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle, border: palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()

            PlumeIconButton(
                systemImage: item.isDismissed ? "arrow.uturn.backward" : "eye.slash",
                size: 24,
                iconSize: 10.5,
                helpText: l(item.isDismissed ? "trackers.action.restore" : "trackers.action.hide"),
                accessibilityLabelText: l(item.isDismissed ? "trackers.action.restore" : "trackers.action.hide")
            ) {
                toggleDismissal(for: item)
            }
        }
        .padding(.top, 2)
    }

    private func copyButton(tokenId: String, value: String, label: String) -> some View {
        let isCopied = copiedTokenId == tokenId
        let displayLabel = isCopied ? l("trackers.action.copied") : label

        return Button {
            copyValue(value, tokenId: tokenId)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                Text(displayLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isCopied ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                roundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: isCopied ? palette.accentSuccess : palette.surfaceSubtle,
                    border: isCopied ? palette.accentSuccess : palette.borderSubtle
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .help("\(displayLabel): \(value)")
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

    // MARK: - Formatting & Styling Helpers

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(radius)
        return shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1))
    }

    private func formattedTimestamp(_ date: Date) -> String {
        date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(store.effectiveLocale))
    }

    private func accentColor(for entity: StructuredEntity) -> Color {
        switch entity {
        case .bill(let b): b.status == .paid ? palette.accentSuccess : (b.status == .due ? palette.accentWarning : palette.accentPrimary)
        case .parcel(let p): p.status == .delivered ? palette.accentSuccess : palette.accentOtp
        case .travel: palette.accentPrimary
        }
    }

    private func iconName(for entity: StructuredEntity) -> String {
        switch entity {
        case .bill: "doc.text.fill"
        case .parcel: "shippingbox.fill"
        case .travel(let t): t.mode == .flight ? "airplane" : "tram.fill"
        }
    }

    private func badgeTitle(for entity: StructuredEntity) -> String {
        switch entity {
        case .bill: StructuredEntityL10n.string(.billBadge, localeCode: localeCode)
        case .parcel: StructuredEntityL10n.string(.parcelBadge, localeCode: localeCode)
        case .travel(let t): StructuredEntityL10n.travelModeLabel(t.mode, localeCode: localeCode)
        }
    }

    private func statusPill(for entity: StructuredEntity) -> (label: String, tint: Color, fill: Color)? {
        switch entity {
        case .bill(let bill):
            guard let label = StructuredEntityL10n.billStatusLabel(bill.status, localeCode: localeCode) else { return nil }
            return bill.status == .paid
                ? (label, palette.accentSuccess, palette.accentSuccessSoft)
                : (label, palette.accentWarning, palette.accentWarningSoft)
        case .parcel(let parcel):
            let label = StructuredEntityL10n.parcelStatusLabel(parcel.status, localeCode: localeCode)
            switch parcel.status {
            case .delivered: return (label, palette.accentSuccess, palette.accentSuccessSoft)
            case .outForDelivery: return (label, palette.accentWarning, palette.accentWarningSoft)
            case .shipped, .inTransit: return (label, palette.accentOtp, palette.accentOtpSoft)
            }
        case .travel: return nil
        }
    }

    private func l(_ key: String) -> String { TrackersHubL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: TrackersHubL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
