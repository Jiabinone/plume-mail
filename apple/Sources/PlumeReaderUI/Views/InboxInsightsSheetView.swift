import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

package struct InboxInsightsSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var selectedWindow: InboxInsightsWindow = .days30
    @State private var requestRevision = UUID()
    @State var result: InboxInsightsReportResult?
    @State private var hoveredDayKey: String? = nil
    @State private var hoveredHour: Int? = nil
    @State private var hoveredSenderAddr: String? = nil

    // AI Executive Strategist & Bilingual Digest Studio state
    @State var isAiDrawerExpanded: Bool = false
    @State var aiAuditReport: InboxInsightsAiAuditReport? = nil
    @State var isLoadingAiAudit: Bool = false
    @State var aiAuditError: String? = nil
    @State var showBilingualAudit: Bool = false
    @State var aiOutputLanguage: TranslationTargetLanguage = .en
    @State var showAiDigestSheet: Bool = false
    @State var initialDigestKind: InboxInsightsAiDigestKind = .weeklyOpsDigest
    @State var aiAuditTask: Task<Void, Never>? = nil

    var localeCode: String { store.effectiveLocaleCode }

    private var scopedAccountId: String? {
        if case .folder(let accountId, _, _) = store.selection {
            return accountId
        }
        return nil
    }

    var request: InboxInsightsReportRequest {
        InboxInsightsReportRequest(window: selectedWindow, accountId: scopedAccountId, revision: requestRevision)
    }

    var phase: InboxInsightsReportPhase { result?.phase(for: request) ?? .loading }

    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        let activeRequest = request
        VStack(spacing: 0) {
            headerBar

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            contentBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.canvasDetail)
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            aiOutputLanguage = TranslationTargetLanguage.from(code: localeCode)
        }
        .onDisappear {
            aiAuditTask?.cancel()
            aiAuditTask = nil
        }
        .task(id: activeRequest) {
            await loadInsights(activeRequest)
        }
        .sheet(isPresented: $showAiDigestSheet) {
            aiDigestSheetSlot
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
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(InboxInsightsL10n.string("insights.sheet.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                if case .loaded(let report) = phase {
                    reportContextLine(report)
                }
            }

            Spacer()

            aiStrategistHeaderButton

            windowSwitcher

            Button {
                requestRevision = UUID()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 26, height: 26)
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
            .disabled(phase == .loading)
            .help(InboxInsightsL10n.string("insights.sheet.refresh", localeCode: localeCode))
            .accessibilityLabel(InboxInsightsL10n.string("insights.sheet.refresh", localeCode: localeCode))

            Button {
                dismiss()
            } label: {
                Text(InboxInsightsL10n.string("insights.sheet.close", localeCode: localeCode))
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

    private func reportContextLine(_ report: InboxInsightsReport) -> some View {
        let context = InboxInsightsReportContext(report: report, accounts: store.accounts, localeCode: localeCode)
        let fullContext = "\(context.scope) · \(context.window) · \(context.updated)"

        return HStack(spacing: 4) {
            Text(context.scope)
                .truncationMode(.middle)
            Text("· \(context.window) · \(context.updated)")
                .fixedSize(horizontal: true, vertical: false)
        }
        .lineLimit(1)
        .plumeFont(PlumeTypography.caption)
        .foregroundStyle(palette.inkSecondary)
        .help(fullContext)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(fullContext))
    }

    private var windowSwitcher: some View {
        HStack(spacing: 2) {
            ForEach(InboxInsightsWindow.allCases) { window in
                let isActive = selectedWindow == window
                Button {
                    guard selectedWindow != window else { return }
                    selectedWindow = window
                    requestRevision = UUID()
                } label: {
                    Text(window.shortLabel(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isActive ? .semibold : .medium)
                        .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(isActive ? palette.surfaceCardElevated : Color.clear)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                isActive ? palette.borderSubtle : Color.clear,
                                lineWidth: 0.75
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .accessibilityAddTraits(isActive ? .isSelected : [])
            }
        }
        .padding(2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(
            Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Main Content

    @ViewBuilder
    private var contentBody: some View {
        switch phase {
        case .loading:
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView()
                    .controlSize(.regular)
                Text(InboxInsightsL10n.string("insights.loading", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentWarning)
                Text(InboxInsightsL10n.string("insights.error.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(InboxInsightsL10n.string("insights.error.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 360)
                Button {
                    requestRevision = UUID()
                } label: {
                    Text(InboxInsightsL10n.string("insights.error.retry", localeCode: localeCode))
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
        case .loaded(let report) where report.isEmpty:
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(palette.inkTertiary)
                Text(InboxInsightsL10n.string("insights.empty.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(InboxInsightsL10n.string("insights.empty.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let report):
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    aiStrategistDrawerSection(for: report)

                    InboxInsightsDigestCardView(
                        report: report,
                        localeCode: localeCode,
                        isSenderVip: { store.isSenderVip(address: $0) },
                        onFilterSender: { drillDown(toQuery: $0.searchFilterQuery) },
                        onToggleVip: { candidate in
                            Task {
                                await store.toggleSenderVip(
                                    senderAddr: candidate.senderAddr,
                                    displayName: candidate.displayTitle
                                )
                            }
                        }
                    )

                    kpiGrid(report.overview)

                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        dailyVolumeCard(report)
                            .frame(maxWidth: .infinity)
                        categoryBreakdownCard(report)
                            .frame(width: 245)
                    }

                    hourlyActivityCard(report)

                    topSendersCard(report)
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    // MARK: - KPI Cards

    private func kpiGrid(_ overview: InboxInsightsOverview) -> some View {
        let peakSubtitle: String = {
            if let peak = overview.formattedPeakHourLocal() {
                return InboxInsightsL10n.format("insights.kpi.peak_hour", localeCode: localeCode, peak)
            }
            return InboxInsightsL10n.string("insights.kpi.peak_none", localeCode: localeCode)
        }()

        return HStack(spacing: PlumeMetrics.space2 + 2) {
            kpiCard(
                title: InboxInsightsL10n.string("insights.kpi.received", localeCode: localeCode),
                value: "\(overview.totalReceived)",
                subtitle: InboxInsightsL10n.format("insights.kpi.received_unread", localeCode: localeCode, Int64(overview.unreadCount)),
                icon: "tray.full.fill",
                tint: palette.accentPrimary,
                softTint: palette.accentPrimarySoft
            )
            kpiCard(
                title: InboxInsightsL10n.string("insights.kpi.read_rate", localeCode: localeCode),
                value: overview.formattedReadRate,
                subtitle: InboxInsightsL10n.format("insights.kpi.read_rate_starred", localeCode: localeCode, Int64(overview.starredCount)),
                icon: "envelope.open.fill",
                tint: palette.accentSuccess,
                softTint: palette.accentSuccessSoft
            )
            kpiCard(
                title: InboxInsightsL10n.string("insights.kpi.avg_per_day", localeCode: localeCode),
                value: overview.formattedAvgPerDay,
                subtitle: nil,
                icon: "calendar",
                tint: palette.accentOtp,
                softTint: palette.accentOtpSoft
            )
            kpiCard(
                title: InboxInsightsL10n.string("insights.kpi.needs_reply", localeCode: localeCode),
                value: "\(overview.needsReplyCount)",
                subtitle: peakSubtitle,
                icon: "arrowshape.turn.up.left.fill",
                tint: palette.accentWarning,
                softTint: palette.accentWarningSoft
            )
        }
    }

    private func kpiCard(
        title: String,
        value: String,
        subtitle: String?,
        icon: String,
        tint: Color,
        softTint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 20, height: 20)
                    .background(PlumeMetrics.roundedShape(6).fill(softTint))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)

            if let subtitle {
                Text(subtitle)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            } else {
                Text(verbatim: " ")
                    .plumeFont(PlumeTypography.timestamp)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(cardBackground)
    }

    // MARK: - Daily Volume Chart

    private func dailyVolumeCard(_ report: InboxInsightsReport) -> some View {
        let points = report.dailyVolume
        let maxCount = max(report.maxDailyReceived, 1)
        let hoveredPoint = points.first(where: { $0.dayKey == hoveredDayKey })

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(InboxInsightsL10n.string("insights.section.daily_volume", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if let hoveredPoint {
                    Text(
                        InboxInsightsL10n.format(
                            "insights.section.daily_hover",
                            localeCode: localeCode,
                            hoveredPoint.dayKey,
                            Int64(hoveredPoint.received),
                            Int64(hoveredPoint.unread)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .monospacedDigit()
                    .foregroundStyle(palette.accentPrimary)
                } else {
                    Text(InboxInsightsL10n.string("insights.section.daily_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            GeometryReader { geo in
                let barAreaHeight = max(geo.size.height - 4, 24)
                HStack(alignment: .bottom, spacing: points.count > 35 ? 1.5 : 3) {
                    ForEach(points) { point in
                        let isHovered = hoveredDayKey == point.dayKey
                        let totalHeight = point.received > 0
                            ? max(4, barAreaHeight * CGFloat(point.received) / CGFloat(maxCount))
                            : 2
                        let unreadHeight = point.unread > 0
                            ? max(2, totalHeight * CGFloat(point.unread) / CGFloat(max(point.received, 1)))
                            : 0

                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .fill(
                                        point.received == 0
                                            ? palette.borderSubtle.opacity(0.6)
                                            : (isHovered ? palette.accentPrimary : palette.accentPrimary.opacity(0.75))
                                    )
                                    .frame(height: totalHeight)

                                if unreadHeight > 0 {
                                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                                        .fill(palette.accentWarning.opacity(isHovered ? 0.95 : 0.8))
                                        .frame(height: unreadHeight)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onHover { hovering in
                            hoveredDayKey = hovering ? point.dayKey : (hoveredDayKey == point.dayKey ? nil : hoveredDayKey)
                        }
                    }
                }
            }
            .frame(height: 112)

            if let first = points.first, let last = points.last {
                HStack {
                    Text(first.shortDateLabel)
                    Spacer()
                    if points.count >= 3 {
                        Text(points[points.count / 2].shortDateLabel)
                        Spacer()
                    }
                    Text(last.shortDateLabel)
                }
                .plumeFont(PlumeTypography.timestamp)
                .monospacedDigit()
                .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(12)
        .background(cardBackground)
    }

    // MARK: - Category Breakdown

    private func categoryBreakdownCard(_ report: InboxInsightsReport) -> some View {
        let total = max(report.overview.totalReceived, 1)

        return VStack(alignment: .leading, spacing: 10) {
            Text(InboxInsightsL10n.string("insights.section.categories", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(report.categories) { item in
                        let fraction = CGFloat(item.count) / CGFloat(total)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(categoryColor(item.category))
                            .frame(width: max(4, (geo.size.width - CGFloat(max(report.categories.count - 1, 0)) * 2) * fraction))
                    }
                }
            }
            .frame(height: 10)
            .clipShape(Capsule())

            VStack(spacing: 7) {
                ForEach(report.categories) { item in
                    HStack(spacing: 7) {
                        Circle()
                            .fill(categoryColor(item.category))
                            .frame(width: 7, height: 7)
                        Text(item.localizedName(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Spacer()
                        Text("\(item.count)")
                            .plumeFont(PlumeTypography.timestamp)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkSecondary)
                        Text(item.formattedSharePct)
                            .plumeFont(PlumeTypography.timestamp)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkTertiary)
                            .frame(width: 38, alignment: .trailing)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .frame(minHeight: 158, alignment: .top)
        .padding(12)
        .background(cardBackground)
    }

    // MARK: - 24-Hour Arrival Strip

    private func hourlyActivityCard(_ report: InboxInsightsReport) -> some View {
        let localBuckets = report.localHourlyDistribution()
        let maxHourCount = max(localBuckets.map(\.count).max() ?? 0, 1)
        let hoveredBucket = localBuckets.first(where: { $0.hour == hoveredHour })

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(InboxInsightsL10n.string("insights.section.hourly", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if let hoveredBucket {
                    Text(
                        InboxInsightsL10n.format(
                            "insights.section.hourly_hover",
                            localeCode: localeCode,
                            Int64(hoveredBucket.hour),
                            Int64(hoveredBucket.count)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .monospacedDigit()
                    .foregroundStyle(palette.accentPrimary)
                } else {
                    Text(InboxInsightsL10n.string("insights.section.hourly_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            HStack(spacing: 3) {
                ForEach(localBuckets) { bucket in
                    let intensity = bucket.count > 0
                        ? max(0.18, Double(bucket.count) / Double(maxHourCount))
                        : 0.0
                    let isHovered = hoveredHour == bucket.hour

                    VStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(
                                intensity > 0
                                    ? palette.accentPrimary.opacity(intensity)
                                    : palette.surfaceSubtle
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(
                                        isHovered ? palette.accentPrimary : palette.borderSubtle.opacity(0.6),
                                        lineWidth: isHovered ? 1.25 : 0.5
                                    )
                            )
                            .frame(height: 22)

                        if bucket.hour % 6 == 0 || bucket.hour == 23 {
                            Text(String(format: "%02d", bucket.hour))
                                .font(.system(size: 9, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(palette.inkTertiary)
                        } else {
                            Text(" ")
                                .font(.system(size: 9))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onHover { hovering in
                        hoveredHour = hovering ? bucket.hour : (hoveredHour == bucket.hour ? nil : hoveredHour)
                    }
                }
            }
        }
        .padding(12)
        .background(cardBackground)
    }

    // MARK: - Top Senders Table

    private func topSendersCard(_ report: InboxInsightsReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(InboxInsightsL10n.string("insights.section.top_senders", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(InboxInsightsL10n.string("insights.section.top_senders_hint", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            VStack(spacing: 4) {
                ForEach(report.topSenders) { sender in
                    let isHovered = hoveredSenderAddr == sender.senderAddr
                    Button {
                        drillDown(to: sender)
                    } label: {
                        HStack(spacing: 10) {
                            Text(String(sender.displayTitle.prefix(1)).uppercased())
                                .font(.system(size: 11, weight: .semibold, design: .rounded))
                                .foregroundStyle(palette.accentPrimary)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(palette.accentPrimarySoft))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(sender.displayTitle)
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                if sender.displayTitle.lowercased() != sender.senderAddr.lowercased() {
                                    Text(sender.senderAddr)
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1)
                                }
                            }

                            Spacer(minLength: 8)

                            if sender.unreadCount > 0 {
                                Text(
                                    InboxInsightsL10n.format(
                                        "insights.sender.unread",
                                        localeCode: localeCode,
                                        Int64(sender.unreadCount)
                                    )
                                )
                                .plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(palette.accentWarning)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentWarningSoft))
                            }

                            Text(
                                InboxInsightsL10n.format(
                                    "insights.sender.read_rate",
                                    localeCode: localeCode,
                                    sender.formattedReadRate
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkSecondary)
                            .frame(width: 68, alignment: .trailing)

                            Text(
                                InboxInsightsL10n.format(
                                    "insights.sender.total",
                                    localeCode: localeCode,
                                    Int64(sender.totalCount)
                                )
                            )
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkPrimary)
                            .frame(width: 56, alignment: .trailing)

                            Image(systemName: "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(isHovered ? palette.accentPrimary : palette.inkTertiary)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(isHovered ? palette.surfaceHover : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { hovering in
                        hoveredSenderAddr = hovering ? sender.senderAddr : (hoveredSenderAddr == sender.senderAddr ? nil : hoveredSenderAddr)
                    }
                }
            }
        }
        .padding(12)
        .background(cardBackground)
    }

    // MARK: - Helpers

    private func loadInsights(_ activeRequest: InboxInsightsReportRequest) async {
        guard !Task.isCancelled, activeRequest == request else { return }
        // 每次请求独立显示进度，避免切换范围后沿用旧报表。
        aiAuditTask?.cancel()
        aiAuditTask = nil
        aiAuditReport = nil
        aiAuditError = nil
        result = nil
        do {
            let fetched = try await store.client.getInboxInsights(
                windowDays: activeRequest.window.rawValue,
                accountId: activeRequest.accountId
            )
            guard !Task.isCancelled, activeRequest == request else { return }
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                result = InboxInsightsReportResult(request: activeRequest, phase: .loaded(fetched))
            }
            if isAiDrawerExpanded && !fetched.isEmpty {
                triggerAiStrategistAudit(for: fetched, forceRefresh: false)
            }
        } catch {
            guard !Task.isCancelled, activeRequest == request else { return }
            result = InboxInsightsReportResult(request: activeRequest, phase: .failed)
        }
    }

    private func drillDown(to sender: TopSenderInsight) {
        drillDown(toQuery: sender.searchFilterQuery)
    }

    func drillDown(toQuery query: String) {
        store.searchText = query
        dismiss()
        Task {
            await store.loadMessages()
        }
    }
}
