#if canImport(AppKit)
import AppKit
#endif
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI
import UniformTypeIdentifiers

struct TrackerRadarSheetView: View {
    enum ViewMode: String, CaseIterable, Identifiable {
        case hosts, vendors
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    let stats: PrivacyShieldStats
    let policies: [DomainTrustPolicy]
    let busyDomains: Set<String>
    let isDemoSample: Bool
    let isRefreshing: Bool
    let onApplyDomainPolicy: (String, DomainTrustLevel) async -> Void
    let onDeleteDomainPolicy: ((String) async -> Void)?
    let onRefresh: () async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var viewMode: ViewMode = .hosts
    @State private var selectedCategory: TrackerVendorCategory? = nil
    @State private var searchQuery: String = ""
    @State private var copiedHost: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }

    private var report: TrackerRadarReport {
        TrackerRadarEngine.buildReport(stats: stats, policies: policies, isDemoSample: isDemoSample)
    }

    private var filteredHosts: [AttributedTrackerHost] {
        TrackerRadarEngine.filterHosts(report.hosts, category: selectedCategory, query: searchQuery)
    }

    private var filteredVendors: [TrackerVendorRollup] {
        TrackerRadarEngine.filterVendors(report.vendorRollups, category: selectedCategory, query: searchQuery)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(alignment: .leading, spacing: 10) {
                kpiStrip
                if report.totalTrackersBlocked > 0 && !report.categoryCounts.isEmpty {
                    categoryDistributionStrip
                }
                controlsBar
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 12)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentDangerSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("tracker_radar.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if report.isDemoSample {
                        Text(l("tracker_radar.sheet.demo_badge"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentOtp)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentOtpSoft))
                    }
                }
                Text(l("tracker_radar.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isRefreshing,
                size: 28,
                iconSize: 12,
                helpText: l("tracker_radar.sheet.refresh"),
                accessibilityLabelText: l("tracker_radar.sheet.refresh")
            ) {
                Task { await onRefresh() }
            }

            Button {
                dismiss()
            } label: {
                Text(l("tracker_radar.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel(l("tracker_radar.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - KPI Strip & Distribution

    private var kpiStrip: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            kpiCard(
                title: l("tracker_radar.kpi.blocked"),
                value: "\(report.totalTrackersBlocked)",
                subtitle: lf("tracker_radar.kpi.blocked_sub", Int64(report.messagesWithTrackers)),
                icon: "eye.slash.fill",
                tint: palette.accentDanger
            )
            kpiCard(
                title: l("tracker_radar.kpi.exposure"),
                value: report.exposurePercentText,
                subtitle: lf("tracker_radar.kpi.exposure_sub", Int64(report.messagesScanned)),
                icon: "envelope.open.fill",
                tint: report.exposureRate >= 0.35 ? palette.accentWarning : palette.accentPrimary
            )
            gradeCard
            kpiCard(
                title: l("tracker_radar.kpi.networks"),
                value: "\(report.uniqueNetworks)",
                subtitle: lf("tracker_radar.kpi.networks_sub", Int64(report.hosts.count)),
                icon: "network",
                tint: palette.accentAi
            )
        }
    }

    private func kpiCard(title: String, value: String, subtitle: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 19, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private var gradeCard: some View {
        let grade = report.grade
        let (fg, bg) = gradeTone(grade)
        return HStack(spacing: 10) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(bg)
                    .frame(width: 38, height: 38)
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(fg.opacity(0.32), lineWidth: 1))
                Text(grade.rawValue)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(fg)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(l("tracker_radar.kpi.grade"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Text(grade.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(fg)
                    .lineLimit(1)
                Text(grade.localizedDescription(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private var categoryDistributionStrip: some View {
        let total = max(1, report.categoryCounts.values.reduce(0, +))
        let ordered = TrackerVendorCategory.allCases.filter { report.count(for: $0) > 0 }

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(l("tracker_radar.distribution.title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                HStack(spacing: 8) {
                    ForEach(ordered) { cat in
                        let isSelected = selectedCategory == cat
                        let (fg, bg) = categoryTone(cat)
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                selectedCategory = (selectedCategory == cat) ? nil : cat
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Circle().fill(fg).frame(width: 6.5, height: 6.5)
                                Text(cat.localizedShortTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(isSelected ? .semibold : .regular)
                                Text("\(report.count(for: cat))")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkTertiary)
                            }
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(isSelected ? bg : Color.clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(ordered) { cat in
                        let fraction = CGFloat(report.count(for: cat)) / CGFloat(total)
                        let width = max(6, (geo.size.width - CGFloat(max(0, ordered.count - 1)) * 2) * fraction)
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(categoryTone(cat).fg)
                            .frame(width: width)
                            .opacity(selectedCategory == nil || selectedCategory == cat ? 1.0 : 0.35)
                    }
                }
            }
            .frame(height: 6)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle.opacity(0.65), border: palette.borderSubtle))
    }

    // MARK: - Controls

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            viewModeTabs

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("tracker_radar.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .help(l("tracker_radar.search.clear"))
                    .accessibilityLabel(l("tracker_radar.search.clear"))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .frame(maxWidth: .infinity)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))

            if let selectedCategory {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        self.selectedCategory = nil
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(selectedCategory.localizedShortTitle(localeCode: localeCode))
                        Image(systemName: "xmark").font(.system(size: 9.5, weight: .bold))
                    }
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var viewModeTabs: some View {
        HStack(spacing: 2) {
            ForEach(ViewMode.allCases) { mode in
                let isSelected = viewMode == mode
                let title = mode == .hosts ? l("tracker_radar.view_mode.hosts") : l("tracker_radar.view_mode.vendors")
                let count = mode == .hosts ? filteredHosts.count : filteredVendors.count
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { viewMode = mode }
                } label: {
                    HStack(spacing: 4.5) {
                        Text(title)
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
        .accessibilityLabel(l("tracker_radar.a11y.view_mode"))
    }

    // MARK: - Content

    @ViewBuilder
    private var contentBody: some View {
        if report.hosts.isEmpty {
            emptyState(
                icon: "checkmark.shield",
                title: l("tracker_radar.empty.title"),
                subtitle: l("tracker_radar.empty.subtitle"),
                showReset: false
            )
        } else if (viewMode == .hosts && filteredHosts.isEmpty) || (viewMode == .vendors && filteredVendors.isEmpty) {
            emptyState(
                icon: "magnifyingglass",
                title: l("tracker_radar.empty.filtered_title"),
                subtitle: l("tracker_radar.empty.filtered_subtitle"),
                showReset: true
            )
        } else {
            ScrollView {
                LazyVStack(spacing: 8) {
                    if viewMode == .hosts {
                        let maxHits = filteredHosts.map(\.blockedCount).max() ?? 1
                        ForEach(filteredHosts) { item in hostRow(item, maxCount: maxHits) }
                    } else {
                        let maxHits = filteredVendors.map(\.blockedCount).max() ?? 1
                        ForEach(filteredVendors) { vendor in vendorRow(vendor, maxCount: maxHits) }
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3)
            }
        }
    }

    private func hostRow(_ item: AttributedTrackerHost, maxCount: Int) -> some View {
        let fraction = DomainTrustPolicyHelper.barWidthFraction(count: item.blockedCount, maxCount: maxCount)
        let isBusy = busyDomains.contains(item.host)
        let catTone = categoryTone(item.category)
        let riskT = riskTone(item.risk)
        let isCopied = copiedHost == item.host

        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(item.host)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        badgePill(text: item.displayVendorName(localeCode: localeCode), fg: catTone.fg, bg: catTone.bg)
                        badgePill(text: item.risk.localizedTitle(localeCode: localeCode), fg: riskT.fg, bg: riskT.bg)

                        if let policyLevel = item.currentPolicyLevel {
                            let polT = policyTone(policyLevel)
                            let suffix = (item.matchedPolicyDomain != nil && item.matchedPolicyDomain != item.host)
                                ? " (\(lf("tracker_radar.row.policy_inherited", item.matchedPolicyDomain!)))"
                                : ""
                            badgePill(
                                text: policyLevel.localizedTitle(localeCode: localeCode) + suffix,
                                fg: polT.fg,
                                bg: polT.bg,
                                icon: policyLevel.symbolName
                            )
                        }
                    }

                    Text(lf("tracker_radar.row.hits_summary", Int64(item.blockedCount), Int64(item.messageCount), item.sharePercentText))
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                }

                Spacer(minLength: 8)

                HStack(spacing: 4) {
                    policyActionButton(title: l("tracker_radar.action.block"), level: .blocked, item: item, isBusy: isBusy)
                    policyActionButton(title: l("tracker_radar.action.suspicious"), level: .suspicious, item: item, isBusy: isBusy)
                    policyActionButton(title: l("tracker_radar.action.trust"), level: .trusted, item: item, isBusy: isBusy)

                    if let onDeleteDomainPolicy, item.matchedPolicyDomain == item.host, item.currentPolicyLevel != nil {
                        Button {
                            Task {
                                await onDeleteDomainPolicy(item.host)
                                showFeedback(lf("tracker_radar.feedback.policy_removed", item.host), isError: false)
                            }
                        } label: {
                            Image(systemName: "trash")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                                .frame(width: 24, height: 22)
                                .background(roundedPill(radius: PlumeMetrics.radiusXs, fill: palette.surfaceSubtle, border: palette.borderSubtle))
                        }
                        .buttonStyle(.plain)
                        .disabled(isBusy)
                        .help(l("tracker_radar.action.remove_policy"))
                    }

                    Button { copyHost(item.host) } label: {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                            .frame(width: 24, height: 22)
                            .background(roundedPill(radius: PlumeMetrics.radiusXs, fill: palette.surfaceSubtle, border: palette.borderSubtle))
                    }
                    .buttonStyle(.plain)
                    .help(isCopied ? l("tracker_radar.action.copied") : l("tracker_radar.action.copy_host"))
                }
            }

            hitShareBar(fraction: fraction, color: catTone.fg)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(roundedPill(radius: PlumeMetrics.radiusMd, fill: palette.surfaceCard, border: palette.borderSubtle))
    }

    private func vendorRow(_ vendor: TrackerVendorRollup, maxCount: Int) -> some View {
        let fraction = DomainTrustPolicyHelper.barWidthFraction(count: vendor.blockedCount, maxCount: maxCount)
        let catTone = categoryTone(vendor.category)
        let riskT = riskTone(vendor.risk)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedCategory = vendor.category
                searchQuery = vendor.category == .unknown ? "" : vendor.vendorName
                viewMode = .hosts
            }
        } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 8) {
                    Image(systemName: vendor.category.systemImage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(catTone.fg)
                        .frame(width: 22)
                    Text(vendor.displayVendorName(localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    badgePill(text: vendor.category.localizedTitle(localeCode: localeCode), fg: catTone.fg, bg: catTone.bg)
                    badgePill(text: vendor.risk.localizedTitle(localeCode: localeCode), fg: riskT.fg, bg: riskT.bg)
                    Spacer(minLength: 8)
                    Text(lf("tracker_radar.row.vendor_summary", Int64(vendor.hostCount), Int64(vendor.blockedCount), Int64(vendor.messageCount), vendor.sharePercentText))
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }

                hitShareBar(fraction: fraction, color: catTone.fg)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(roundedPill(radius: PlumeMetrics.radiusMd, fill: palette.surfaceCard, border: palette.borderSubtle))
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99))
    }

    private func policyActionButton(title: String, level: DomainTrustLevel, item: AttributedTrackerHost, isBusy: Bool) -> some View {
        let isActiveExact = item.currentPolicyLevel == level && item.matchedPolicyDomain == item.host
        let tone = policyTone(level)
        let bg = isActiveExact ? tone.bg : palette.surfaceSubtle
        let border = isActiveExact ? tone.fg.opacity(0.45) : palette.borderSubtle

        return Button {
            Task {
                await onApplyDomainPolicy(item.host, level)
                showFeedback(lf("tracker_radar.feedback.policy_updated", level.localizedTitle(localeCode: localeCode), item.host), isError: false)
            }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(isActiveExact ? .semibold : .medium)
                .foregroundStyle(isActiveExact ? tone.fg : palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(roundedPill(radius: PlumeMetrics.radiusXs, fill: bg, border: border))
        }
        .buttonStyle(.plain)
        .disabled(isBusy || isActiveExact)
    }

    private func hitShareBar(fraction: Double, color: Color) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.borderSubtle.opacity(palette.isDark ? 0.85 : 0.65)).frame(height: 3.5)
                Capsule().fill(color.opacity(palette.isDark ? 0.80 : 0.72)).frame(width: max(6, geo.size.width * fraction), height: 3.5)
            }
        }
        .frame(height: 3.5)
    }

    private func emptyState(icon: String, title: String, subtitle: String, showReset: Bool) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle).frame(width: 40, height: 40)
                Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(palette.inkSecondary)
            }
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            if showReset {
                Button(l("tracker_radar.empty.reset_filters")) {
                    selectedCategory = nil
                    searchQuery = ""
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    // MARK: - Footer Export Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 5) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11))
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.timestamp)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
            }

            Spacer(minLength: 8)

            Button { copyMarkdown() } label: {
                Label(l("tracker_radar.action.copy_markdown"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button { exportCSV() } label: {
                Label(l("tracker_radar.action.export_csv"), systemImage: "tablecells")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Actions & Helpers

    private func copyHost(_ host: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(host, forType: .string)
        #endif
        copiedHost = host
        showFeedback(lf("tracker_radar.feedback.copied_host", host), isError: false)
    }

    private func copyMarkdown() {
        let filteredReport = filteredExportReport()
        guard !filteredReport.hosts.isEmpty else {
            showFeedback(l("tracker_radar.feedback.empty_export"), isError: true)
            return
        }
        let md = TrackerRadarEngine.exportMarkdown(report: filteredReport, localeCode: localeCode)
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        showFeedback(lf("tracker_radar.feedback.copied_markdown", Int64(filteredReport.hosts.count)), isError: false)
    }

    private func exportCSV() {
        let filteredReport = filteredExportReport()
        guard !filteredReport.hosts.isEmpty else {
            showFeedback(l("tracker_radar.feedback.empty_export"), isError: true)
            return
        }
        #if canImport(AppKit)
        let panel = NSSavePanel()
        panel.title = l("tracker_radar.export.csv_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = l("tracker_radar.export.csv_filename")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            let csv = TrackerRadarEngine.exportCSV(report: filteredReport, includeUTF8BOM: true)
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            showFeedback(lf("tracker_radar.feedback.exported_csv", Int64(filteredReport.hosts.count), destURL.lastPathComponent), isError: false)
        } catch {
            showFeedback(lf("tracker_radar.feedback.export_failed", error.localizedDescription), isError: true)
        }
        #endif
    }

    private func filteredExportReport() -> TrackerRadarReport {
        if selectedCategory == nil && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return report
        }
        let matchingStats = PrivacyShieldStats(
            totalTrackersBlocked: filteredHosts.reduce(0) { $0 + $1.blockedCount },
            messagesScanned: report.messagesScanned,
            messagesWithTrackers: report.messagesWithTrackers,
            topTrackerHosts: filteredHosts.map { TrackerHostStat(host: $0.host, blockedCount: $0.blockedCount, messageCount: $0.messageCount) },
            trustedPolicyCount: stats.trustedPolicyCount,
            suspiciousPolicyCount: stats.suspiciousPolicyCount,
            blockedPolicyCount: stats.blockedPolicyCount
        )
        return TrackerRadarEngine.buildReport(stats: matchingStats, policies: policies, isDemoSample: report.isDemoSample)
    }

    private func showFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask?.cancel()
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
            copiedHost = nil
        }
    }

    private func badgePill(text: String, fg: Color, bg: Color, icon: String? = nil) -> some View {
        HStack(spacing: 3) {
            if let icon { Image(systemName: icon).font(.system(size: 9, weight: .semibold)) }
            Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
    }

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        PlumeMetrics.roundedShape(radius)
            .fill(fill)
            .overlay(PlumeMetrics.roundedShape(radius).strokeBorder(border, lineWidth: 1))
    }

    private func categoryTone(_ category: TrackerVendorCategory) -> (fg: Color, bg: Color) {
        switch category {
        case .espDelivery: (palette.accentPrimary, palette.accentPrimarySoft)
        case .marketingAutomation: (palette.accentWarning, palette.accentWarningSoft)
        case .salesSpyPixel: (palette.accentDanger, palette.accentDangerSoft)
        case .analyticsAd: (palette.accentAi, palette.accentAiSoft)
        case .unknown: (palette.inkSecondary, palette.surfaceSubtle)
        }
    }

    private func riskTone(_ risk: TrackerVendorRisk) -> (fg: Color, bg: Color) {
        switch risk {
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func gradeTone(_ grade: TrackerExposureGrade) -> (fg: Color, bg: Color) {
        switch grade {
        case .a, .b: (palette.accentSuccess, palette.accentSuccessSoft)
        case .c: (palette.accentWarning, palette.accentWarningSoft)
        case .d, .f: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func policyTone(_ level: DomainTrustLevel) -> (fg: Color, bg: Color) {
        switch level {
        case .trusted: (palette.accentSuccess, palette.accentSuccessSoft)
        case .suspicious: (palette.accentWarning, palette.accentWarningSoft)
        case .blocked: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { TrackerRadarL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: TrackerRadarL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
