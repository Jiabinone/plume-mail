import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

/// Compact Atelier conflict radar, mini day-timeline bar, and one-click reschedule strip
/// rendered inside `CalendarInviteCardView`.
struct CalendarConflictStripView: View {
    let invite: CalendarInvite
    let assessment: CalendarConflictAssessment?
    let scheduleResult: CalendarScheduleLoadResult
    let localeCode: String
    let displayCalendar: Calendar
    let isDemo: Bool
    let onRequestPermission: () -> Void
    let onConflictReply: (String) -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        switch scheduleResult {
        case .loaded:
            if let assessment {
                loadedStrip(assessment)
            }
        case .needsPermission:
            permissionPromptStrip
        case .denied:
            mutedHintStrip(
                systemImage: "lock.shield",
                text: CalendarConflictL10n.string("calendar.conflict.permission_denied", localeCode: localeCode)
            )
        case .unavailable:
            mutedHintStrip(
                systemImage: "calendar.badge.exclamationmark",
                text: CalendarConflictL10n.string("calendar.conflict.unavailable", localeCode: localeCode)
            )
        }
    }

    // MARK: - Loaded Conflict Radar

    private func loadedStrip(_ assessment: CalendarConflictAssessment) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let presentation = statusPresentation(for: assessment.status)

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: presentation.icon)
                        .font(.system(size: 10, weight: .semibold))
                    Text(presentation.badge)
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(presentation.tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(presentation.softFill))

                Text(presentation.summary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: 4)

                if isDemo {
                    Text(CalendarConflictL10n.string("calendar.conflict.demo_badge", localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            Capsule().fill(palette.surfaceCardElevated)
                        )
                        .overlay(
                            Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                }
            }

            if assessment.status != .cancelled {
                miniTimelineBar(assessment, statusTint: presentation.tint)
            }

            if shouldShowSuggestionsRow(for: assessment.status) {
                suggestionsAndReplyRow(assessment)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(presentation.containerFill))
        .overlay(shape.strokeBorder(presentation.containerBorder, lineWidth: 1))
    }

    private func miniTimelineBar(
        _ assessment: CalendarConflictAssessment,
        statusTint: Color
    ) -> some View {
        let trackShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
        let midDate = assessment.timelineWindowStart.addingTimeInterval(
            assessment.timelineWindowEnd.timeIntervalSince(assessment.timelineWindowStart) / 2.0
        )

        return VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                let width = max(1, geo.size.width)
                ZStack(alignment: .leading) {
                    trackShape
                        .fill(palette.surfaceCardElevated)

                    ForEach(assessment.busyBlocks) { block in
                        let x = CGFloat(block.startFraction) * width
                        let w = max(4, CGFloat(block.endFraction - block.startFraction) * width)
                        let blockFill = block.isOverlapping
                            ? palette.accentDanger.opacity(palette.isDark ? 0.56 : 0.42)
                            : palette.inkTertiary.opacity(palette.isDark ? 0.34 : 0.22)
                        let blockBorder = block.isOverlapping
                            ? palette.accentDanger.opacity(0.82)
                            : palette.inkTertiary.opacity(0.45)

                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(blockFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .strokeBorder(blockBorder, lineWidth: 0.8)
                            )
                            .frame(width: w, height: 12)
                            .offset(x: min(max(0, x), max(0, width - w)))
                            .help(blockTooltip(title: block.title, start: block.startDate, end: block.endDate))
                    }

                    if let inviteBlock = assessment.inviteBlock {
                        let x = CGFloat(inviteBlock.startFraction) * width
                        let w = max(6, CGFloat(inviteBlock.endFraction - inviteBlock.startFraction) * width)

                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(statusTint.opacity(palette.isDark ? 0.30 : 0.22))
                            .overlay(
                                RoundedRectangle(cornerRadius: 3, style: .continuous)
                                    .strokeBorder(statusTint, lineWidth: 1.5)
                            )
                            .frame(width: w, height: 14)
                            .offset(x: min(max(0, x), max(0, width - w)))
                            .help(
                                blockTooltip(
                                    title: CalendarConflictL10n.string("calendar.conflict.invite_label", localeCode: localeCode),
                                    start: inviteBlock.startDate,
                                    end: inviteBlock.endDate
                                )
                            )
                    }
                }
            }
            .frame(height: 16)
            .clipShape(trackShape)
            .overlay(trackShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack {
                Text(CalendarConflictEngine.formattedTimelineTick(
                    assessment.timelineWindowStart,
                    localeCode: localeCode,
                    calendar: displayCalendar
                ))
                Spacer()
                Text(CalendarConflictEngine.formattedTimelineTick(
                    midDate,
                    localeCode: localeCode,
                    calendar: displayCalendar
                ))
                Spacer()
                Text(CalendarConflictEngine.formattedTimelineTick(
                    assessment.timelineWindowEnd,
                    localeCode: localeCode,
                    calendar: displayCalendar
                ))
            }
            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
            .foregroundStyle(palette.inkTertiary)
        }
    }

    private func suggestionsAndReplyRow(_ assessment: CalendarConflictAssessment) -> some View {
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)

        return HStack(spacing: 6) {
            if !assessment.suggestions.isEmpty {
                Text(CalendarConflictL10n.string("calendar.conflict.free_slots_label", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)

                ForEach(assessment.suggestions) { slot in
                    let label = CalendarConflictEngine.formattedShortTimeRange(
                        start: slot.startDate,
                        end: slot.endDate,
                        localeCode: localeCode,
                        calendar: displayCalendar
                    )
                    Button {
                        let draft = CalendarConflictEngine.rescheduleReplyBody(
                            invite: invite,
                            assessment: assessment,
                            chosenSlot: slot,
                            localeCode: localeCode,
                            calendar: displayCalendar
                        )
                        onConflictReply(draft)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "calendar.badge.clock")
                                .font(.system(size: 10, weight: .medium))
                            Text(label)
                                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(chipShape.fill(palette.accentPrimarySoft))
                        .overlay(chipShape.strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                    .help(CalendarConflictL10n.format("calendar.conflict.propose_slot_hint", localeCode: localeCode, label))
                }
            }

            Spacer(minLength: 4)

            Button {
                let draft = CalendarConflictEngine.rescheduleReplyBody(
                    invite: invite,
                    assessment: assessment,
                    chosenSlot: nil,
                    localeCode: localeCode,
                    calendar: displayCalendar
                )
                onConflictReply(draft)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrowshape.turn.up.left")
                        .font(.system(size: 10, weight: .semibold))
                    Text(CalendarConflictL10n.string("calendar.conflict.suggest_alt_time", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(chipShape.fill(palette.surfaceCardElevated))
                .overlay(chipShape.strokeBorder(palette.borderStrong, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
        }
    }

    // MARK: - Permission & Muted Strips

    private var permissionPromptStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 8) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.accentPrimary)

            Text(CalendarConflictL10n.string("calendar.conflict.permission_prompt", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 6)

            Button(action: onRequestPermission) {
                Text(CalendarConflictL10n.string("calendar.conflict.check_button", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.accentPrimarySoft)
                    )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func mutedHintStrip(systemImage: String, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
    }

    // MARK: - Helpers

    private struct StatusPresentation {
        let icon: String
        let badge: String
        let summary: String
        let tint: Color
        let softFill: Color
        let containerFill: Color
        let containerBorder: Color
    }

    private func statusPresentation(for status: CalendarConflictStatus) -> StatusPresentation {
        switch status {
        case .conflict(let overlapping):
            let firstTitle = overlapping.first?.title ?? ""
            let summary: String
            if overlapping.count <= 1 {
                summary = CalendarConflictL10n.format("calendar.conflict.status.conflict_single", localeCode: localeCode, firstTitle)
            } else {
                summary = CalendarConflictL10n.format(
                    "calendar.conflict.status.conflict_multi",
                    localeCode: localeCode,
                    firstTitle,
                    Int64(overlapping.count - 1)
                )
            }
            return StatusPresentation(
                icon: "exclamationmark.triangle.fill",
                badge: CalendarConflictL10n.string("calendar.conflict.status.conflict", localeCode: localeCode),
                summary: summary,
                tint: palette.accentDanger,
                softFill: palette.accentDangerSoft,
                containerFill: palette.accentDangerSoft.opacity(palette.isDark ? 0.36 : 0.42),
                containerBorder: palette.accentDanger.opacity(0.28)
            )

        case .tightBuffer(let adjacent, let minGap):
            let firstTitle = adjacent.first?.title ?? ""
            let summary: String
            if minGap == 0 {
                summary = CalendarConflictL10n.format("calendar.conflict.status.tight_buffer_zero", localeCode: localeCode, firstTitle)
            } else {
                summary = CalendarConflictL10n.format(
                    "calendar.conflict.status.tight_buffer_detail",
                    localeCode: localeCode,
                    Int64(minGap),
                    firstTitle
                )
            }
            return StatusPresentation(
                icon: "clock.badge.exclamationmark",
                badge: CalendarConflictL10n.string("calendar.conflict.status.tight_buffer", localeCode: localeCode),
                summary: summary,
                tint: palette.accentWarning,
                softFill: palette.accentWarningSoft,
                containerFill: palette.accentWarningSoft.opacity(palette.isDark ? 0.34 : 0.38),
                containerBorder: palette.accentWarning.opacity(0.28)
            )

        case .free:
            return StatusPresentation(
                icon: "checkmark.circle.fill",
                badge: CalendarConflictL10n.string("calendar.conflict.status.free", localeCode: localeCode),
                summary: CalendarConflictL10n.string("calendar.conflict.status.free_detail", localeCode: localeCode),
                tint: palette.accentSuccess,
                softFill: palette.accentSuccessSoft,
                containerFill: palette.surfaceSubtle,
                containerBorder: palette.accentSuccess.opacity(0.24)
            )

        case .allDay(let timedCount):
            let summary = timedCount == 0
                ? CalendarConflictL10n.string("calendar.conflict.status.all_day_clear", localeCode: localeCode)
                : CalendarConflictL10n.format("calendar.conflict.status.all_day_detail", localeCode: localeCode, Int64(timedCount))
            return StatusPresentation(
                icon: "calendar",
                badge: CalendarConflictL10n.string("calendar.conflict.status.all_day", localeCode: localeCode),
                summary: summary,
                tint: palette.accentPrimary,
                softFill: palette.accentPrimarySoft,
                containerFill: palette.surfaceSubtle,
                containerBorder: palette.borderSubtle
            )

        case .cancelled:
            return StatusPresentation(
                icon: "xmark.circle.fill",
                badge: CalendarConflictL10n.string("calendar.conflict.status.cancelled", localeCode: localeCode),
                summary: CalendarConflictL10n.string("calendar.conflict.status.cancelled_detail", localeCode: localeCode),
                tint: palette.accentDanger,
                softFill: palette.accentDangerSoft,
                containerFill: palette.surfaceSubtle,
                containerBorder: palette.borderSubtle
            )
        }
    }

    private func shouldShowSuggestionsRow(for status: CalendarConflictStatus) -> Bool {
        switch status {
        case .conflict, .tightBuffer:
            return true
        case .free, .allDay, .cancelled:
            return false
        }
    }

    private func blockTooltip(title: String, start: Date, end: Date) -> String {
        let range = CalendarConflictEngine.formattedShortTimeRange(
            start: start,
            end: end,
            localeCode: localeCode,
            calendar: displayCalendar
        )
        return "\(title) (\(range))"
    }
}
