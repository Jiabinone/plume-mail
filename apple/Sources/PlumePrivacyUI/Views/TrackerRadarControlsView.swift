import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

enum TrackerRadarViewMode: String, CaseIterable, Identifiable {
    case hosts
    case vendors

    var id: String { rawValue }
}

/// Top KPI summary strip displaying blocked count, tracked share, exposure grade, and unique networks.
struct TrackerRadarKPIStripView: View {
    let report: TrackerRadarReport
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            kpiCard(
                title: TrackerRadarL10n.string("tracker_radar.kpi.blocked", localeCode: localeCode),
                value: "\(report.totalTrackersBlocked)",
                subtitle: TrackerRadarL10n.format("tracker_radar.kpi.blocked_sub", localeCode: localeCode, Int64(report.messagesWithTrackers)),
                icon: "eye.slash.fill",
                tint: palette.accentDanger
            )
            kpiCard(
                title: TrackerRadarL10n.string("tracker_radar.kpi.exposure", localeCode: localeCode),
                value: report.exposurePercentText,
                subtitle: TrackerRadarL10n.format("tracker_radar.kpi.exposure_sub", localeCode: localeCode, Int64(report.messagesScanned)),
                icon: "envelope.open.fill",
                tint: report.exposureRate >= 0.35 ? palette.accentWarning : palette.accentPrimary
            )
            gradeCard
            kpiCard(
                title: TrackerRadarL10n.string("tracker_radar.kpi.networks", localeCode: localeCode),
                value: "\(report.uniqueNetworks)",
                subtitle: TrackerRadarL10n.format("tracker_radar.kpi.networks_sub", localeCode: localeCode, Int64(report.hosts.count)),
                icon: "network",
                tint: palette.accentAi
            )
        }
        .fixedSize(horizontal: false, vertical: true)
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
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Text(subtitle)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(minWidth: 136, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            TrackerRadarStyle.roundedPill(
                radius: PlumeMetrics.radiusSm,
                fill: palette.surfaceCard,
                border: palette.borderSubtle
            )
        )
    }

    private var gradeCard: some View {
        let grade = report.grade
        let (fg, bg) = TrackerRadarStyle.gradeTone(grade, palette: palette)
        return HStack(alignment: .center, spacing: 10) {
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
                Text(TrackerRadarL10n.string("tracker_radar.kpi.grade", localeCode: localeCode))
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
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(minWidth: 256, maxWidth: 268, maxHeight: .infinity, alignment: .leading)
        .background(
            TrackerRadarStyle.roundedPill(
                radius: PlumeMetrics.radiusSm,
                fill: palette.surfaceCard,
                border: palette.borderSubtle
            )
        )
        .layoutPriority(1)
    }
}

/// Interactive wrapping category legend and proportional distribution bar.
struct TrackerRadarDistributionStripView: View {
    let report: TrackerRadarReport
    @Binding var selectedCategory: TrackerVendorCategory?
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var legendItems: [TrackerRadarCategoryLegendItem] {
        TrackerRadarRowPresentation.categoryLegendItems(from: report)
    }

    var body: some View {
        let items = legendItems
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                headerRow
                legendFlow(items)
                distributionBar(items)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(
                TrackerRadarStyle.roundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: palette.surfaceSubtle.opacity(0.65),
                    border: palette.borderSubtle
                )
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(TrackerRadarL10n.string("tracker_radar.a11y.category_filter", localeCode: localeCode))
        }
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(TrackerRadarL10n.string("tracker_radar.distribution.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: PlumeMetrics.space2)

            if selectedCategory != nil {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedCategory = nil
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(TrackerRadarL10n.string("tracker_radar.distribution.reset_filter", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func legendFlow(_ items: [TrackerRadarCategoryLegendItem]) -> some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            ForEach(items) { item in
                let isSelected = selectedCategory == item.category
                let isDimmed = selectedCategory != nil && !isSelected
                let tone = TrackerRadarStyle.categoryTone(item.category, palette: palette)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedCategory = (selectedCategory == item.category) ? nil : item.category
                    }
                } label: {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(tone.fg)
                            .frame(width: 6.5, height: 6.5)
                        Text(item.localizedShortTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            .lineLimit(1)
                        Text("\(item.count)")
                            .plumeFont(PlumeTypography.timestamp)
                            .monospacedDigit()
                            .foregroundStyle(isSelected ? tone.fg : palette.inkTertiary)
                            .lineLimit(1)
                        Text(item.sharePercentText)
                            .plumeFont(PlumeTypography.timestamp)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(isSelected ? tone.bg : palette.surfaceCard.opacity(0.75))
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            isSelected ? tone.fg.opacity(0.45) : palette.borderSubtle.opacity(0.75),
                            lineWidth: 0.75
                        )
                    )
                    .opacity(isDimmed ? 0.55 : 1.0)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(item.localizedTitle(localeCode: localeCode)) \(item.count) (\(item.sharePercentText))")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }

    private func distributionBar(_ items: [TrackerRadarCategoryLegendItem]) -> some View {
        GeometryReader { geo in
            let available = max(0, geo.size.width - CGFloat(max(0, items.count - 1)) * 2)
            HStack(spacing: 2) {
                ForEach(items) { item in
                    let width = max(6, available * CGFloat(item.shareRatio))
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(TrackerRadarStyle.categoryTone(item.category, palette: palette).fg)
                        .frame(width: width)
                        .opacity(selectedCategory == nil || selectedCategory == item.category ? 1.0 : 0.30)
                }
            }
        }
        .frame(height: 6)
    }
}

/// View mode tabs, search input, and active category filter chip.
struct TrackerRadarControlsView: View {
    @Binding var viewMode: TrackerRadarViewMode
    @Binding var selectedCategory: TrackerVendorCategory?
    @Binding var searchQuery: String
    let hostsCount: Int
    let vendorsCount: Int
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            viewModeTabs

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(TrackerRadarL10n.string("tracker_radar.search.placeholder", localeCode: localeCode), text: $searchQuery)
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
                    .help(TrackerRadarL10n.string("tracker_radar.search.clear", localeCode: localeCode))
                    .accessibilityLabel(TrackerRadarL10n.string("tracker_radar.search.clear", localeCode: localeCode))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .frame(minWidth: 180, maxWidth: .infinity)
            .background(
                TrackerRadarStyle.roundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: palette.surfaceCard,
                    border: palette.borderSubtle
                )
            )

            if let selectedCategory {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        self.selectedCategory = nil
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(selectedCategory.localizedShortTitle(localeCode: localeCode))
                            .lineLimit(1)
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                    .fixedSize(horizontal: true, vertical: false)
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
            ForEach(TrackerRadarViewMode.allCases) { mode in
                let isSelected = viewMode == mode
                let titleKey = mode == .hosts ? "tracker_radar.view_mode.hosts" : "tracker_radar.view_mode.vendors"
                let title = TrackerRadarL10n.string(titleKey, localeCode: localeCode)
                let count = mode == .hosts ? hostsCount : vendorsCount

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        viewMode = mode
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Text(title)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                        Text("\(count)")
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                            .lineLimit(1)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    }
                    .fixedSize(horizontal: true, vertical: false)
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
        .fixedSize(horizontal: true, vertical: false)
        .padding(2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        .accessibilityLabel(TrackerRadarL10n.string("tracker_radar.a11y.view_mode", localeCode: localeCode))
    }
}
