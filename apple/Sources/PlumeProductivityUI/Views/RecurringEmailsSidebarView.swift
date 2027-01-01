import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct RecurringEmailsSidebarView: View {
    let schedules: [RecurringSchedule]
    let selectedId: String?
    let accounts: [AccountInfo]
    let isLoading: Bool
    let localeCode: String
    let nowTs: Int64
    let onSelect: (RecurringSchedule) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var summary: RecurringSidebarSummary {
        RecurringSidebarSummary(schedules: schedules, localeCode: localeCode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            sidebarHeader
            Divider().overlay(palette.borderSubtle)
            if isLoading {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if schedules.isEmpty {
                emptyListState
            } else {
                ScrollView {
                    LazyVStack(spacing: 5) {
                        ForEach(schedules) { schedule in
                            scheduleRow(schedule)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space2)
                    .padding(.top, PlumeMetrics.space2)
                    .padding(.bottom, PlumeMetrics.space3)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var sidebarHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(RecurringEmailL10n.string("rec.sheet.list_header", localeCode: localeCode))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            Spacer(minLength: PlumeMetrics.space1)
            if !isLoading && summary.totalCount > 0 {
                Text(summary.countBadgeText)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .help(summary.activeBadgeText)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var emptyListState: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 22))
                .foregroundStyle(palette.inkTertiary)
            Text(RecurringEmailL10n.string("rec.sheet.empty_list", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func scheduleRow(_ schedule: RecurringSchedule) -> some View {
        let isSelected = selectedId == schedule.id
        let account = accounts.first(where: { $0.id == schedule.accountId })
        let statusKind = RecurringScheduleStatusKind(schedule: schedule)
        let tint = statusTint(for: statusKind)

        return Button {
            onSelect(schedule)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(account?.color.swiftUIColor ?? palette.accentPrimary)
                        .frame(width: 7, height: 7)
                    Text(schedule.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(schedule.title)
                    Spacer(minLength: 4)
                    Text(statusKind.badgeText(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(tint)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.11)))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(schedule.cadenceSummary(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Text(schedule.countdownLabel(nowTs: nowTs, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(schedule.enabled ? palette.accentPrimary : palette.inkTertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, PlumeMetrics.space2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isSelected ? palette.accentPrimarySoft : Color.clear)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24) : Color.clear,
                        lineWidth: 1
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isSelected)
    }

    private func statusTint(for status: RecurringScheduleStatusKind) -> Color {
        switch status {
        case .completed: return palette.inkTertiary
        case .active: return palette.accentSuccess
        case .paused: return palette.accentWarning
        }
    }
}
