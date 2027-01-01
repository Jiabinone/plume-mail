import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct MeetingsAgendaControlsBarView: View {
    @Binding var selectedBucket: MeetingAgendaBucket
    @Binding var conflictsOnly: Bool
    @Binding var searchQuery: String
    @Binding var showHidden: Bool

    let summary: MeetingsAgendaSummary
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var filterSummary: MeetingAgendaFilterStateSummary {
        MeetingAgendaFilterStateSummary(
            selectedBucket: selectedBucket,
            conflictsOnly: conflictsOnly,
            searchQuery: searchQuery,
            showHidden: showHidden,
            hiddenCount: summary.hiddenCount,
            localeCode: localeCode
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            searchAndTogglesRow
            bucketTabsRow
        }
    }

    // MARK: - Row 1: Search Input + Conflicts Chip + Show Hidden Toggle

    private var searchAndTogglesRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("meetings.search.placeholder"), text: $searchQuery)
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
                    .help(l("meetings.search.clear"))
                    .accessibilityLabel(l("meetings.search.clear"))
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .frame(minWidth: 260, maxWidth: .infinity)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard, border: palette.borderSubtle))

            if filterSummary.showsConflictsOnlyChip {
                conflictsOnlyActiveChip
            }

            showHiddenToggle
        }
    }

    private var conflictsOnlyActiveChip: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                conflictsOnly = false
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(filterSummary.conflictsOnlyLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .opacity(0.85)
            }
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                roundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: palette.accentDangerSoft,
                    border: palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.30)
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(filterSummary.conflictsOnlyLabel)
    }

    private var showHiddenToggle: some View {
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
                Text(filterSummary.showHiddenLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(showHidden ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(showHidden ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: fill, border: border))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    // MARK: - Row 2: Full-Width Wrapping Bucket Tabs

    private var bucketTabsRow: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(MeetingAgendaBucket.allCases) { bucket in
                bucketTabButton(for: bucket)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(4)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceSubtle)
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(l("meetings.a11y.bucket_picker"))
    }

    private func bucketTabButton(for bucket: MeetingAgendaBucket) -> some View {
        let isSelected = selectedBucket == bucket && !conflictsOnly
        let count = summary.count(for: bucket)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                conflictsOnly = false
                selectedBucket = bucket
            }
        } label: {
            HStack(spacing: 5) {
                Text(bucket.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .lineLimit(1)
                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard))
            }
            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(Capsule().fill(isSelected ? palette.surfaceCardElevated : Color.clear))
            .overlay(Capsule().strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    // MARK: - Helpers

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(radius)
        return shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1))
    }

    private func l(_ key: String) -> String {
        MeetingsAgendaL10n.string(key, localeCode: localeCode)
    }
}
