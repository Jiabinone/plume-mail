import PlumeAppCore
import PlumeModels
import SwiftUI

struct DetailActionRemindersView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let isDraft: Bool
    @Binding var showSnoozePopover: Bool
    @Binding var showCustomSnoozePicker: Bool
    @Binding var customSnoozeDate: Date
    @Binding var showFollowUpPopover: Bool
    @Binding var showCustomFollowUpPicker: Bool
    @Binding var customFollowUpDate: Date

    @Environment(\.plumePalette) private var palette

    var body: some View {
        if !isDraft {
            PlumeIconButton(
                systemImage: detail.summary.snoozeUntilTs != nil ? "clock.fill" : "clock",
                isActive: detail.summary.snoozeUntilTs != nil,
                activeTint: palette.accentAi,
                helpText: store.l("action.snooze_help"),
                accessibilityLabelText: store.l("action.snooze")
            ) {
                showFollowUpPopover = false
                showCustomSnoozePicker = false
                showSnoozePopover = false
                PlumeMotion.perform(PlumeMotion.keyboard) {
                    SmartSnoozeController.shared.open(for: [detail.summary])
                }
            }
            .popover(isPresented: $showSnoozePopover, arrowEdge: .bottom) {
                SnoozePickerPopoverView(
                    store: store,
                    detail: detail,
                    showSnoozePopover: $showSnoozePopover,
                    showCustomSnoozePicker: $showCustomSnoozePicker,
                    customSnoozeDate: $customSnoozeDate
                )
            }

            PlumeIconButton(
                systemImage: detail.summary.followUpAtTs != nil ? "bell.badge.fill" : "bell",
                isActive: detail.summary.followUpAtTs != nil,
                activeTint: palette.accentWarning,
                helpText: store.l("action.follow_up"),
                accessibilityLabelText: store.l("action.follow_up")
            ) {
                showSnoozePopover = false
                showCustomFollowUpPicker = false
                customFollowUpDate = detail.summary.followUpAtTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date().addingTimeInterval(3600 * 24 * 3)
                showFollowUpPopover.toggle()
            }
            .popover(isPresented: $showFollowUpPopover, arrowEdge: .bottom) {
                FollowUpPickerPopoverView(
                    store: store,
                    detail: detail,
                    showFollowUpPopover: $showFollowUpPopover,
                    showCustomFollowUpPicker: $showCustomFollowUpPicker,
                    customFollowUpDate: $customFollowUpDate
                )
            }
        }
    }
}

struct SnoozePickerPopoverView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    @Binding var showSnoozePopover: Bool
    @Binding var showCustomSnoozePicker: Bool
    @Binding var customSnoozeDate: Date

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(store.l("action.snooze"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                PlumeKeycapBadge(text: "H")
            }

            VStack(spacing: 4) {
                ReminderPresetRowView(icon: "hourglass", title: store.l("snooze.1h"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 1) }
                }
                ReminderPresetRowView(icon: "sun.max", title: store.l("snooze.4h"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 4) }
                }
                ReminderPresetRowView(icon: "sunrise", title: store.l("snooze.tomorrow_9am"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, until: Self.tomorrowNineAm()) }
                }
                ReminderPresetRowView(icon: "calendar", title: store.l("snooze.next_week_short"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 168) }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Button {
                showCustomSnoozePicker.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.accentAi)
                    Text(store.l("snooze.custom_time"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Image(systemName: showCustomSnoozePicker ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCustomSnoozePicker {
                VStack(alignment: .trailing, spacing: PlumeMetrics.space2) {
                    DatePicker(
                        "",
                        selection: $customSnoozeDate,
                        in: Date().addingTimeInterval(300)...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    PlumeSubtlePillButton(
                        title: store.l("snooze.confirm_custom"),
                        prominentTint: palette.accentAi
                    ) {
                        showSnoozePopover = false
                        Task { await store.snoozeMessage(detail.summary, until: customSnoozeDate) }
                    }
                }
                .padding(.horizontal, 6)
            }

            if detail.summary.snoozeUntilTs != nil {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                ReminderPresetRowView(
                    icon: "bell.slash",
                    title: store.l("action.unsnooze"),
                    accent: palette.accentDanger
                ) {
                    showSnoozePopover = false
                    Task { await store.unsnoozeMessage(detail.summary) }
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 268)
        .presentationBackground(palette.surfaceCard)
    }

    private static func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }
}

struct FollowUpPickerPopoverView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    @Binding var showFollowUpPopover: Bool
    @Binding var showCustomFollowUpPicker: Bool
    @Binding var customFollowUpDate: Date

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(store.l("action.follow_up"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
            }

            VStack(spacing: 4) {
                ReminderPresetRowView(icon: "1.circle", title: store.l("followup.1d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 1) }
                }
                ReminderPresetRowView(icon: "3.circle", title: store.l("followup.3d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 3) }
                }
                ReminderPresetRowView(icon: "7.circle", title: store.l("followup.7d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 7) }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Button {
                showCustomFollowUpPicker.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.accentWarning)
                    Text(store.l("followup.custom_time"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Image(systemName: showCustomFollowUpPicker ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCustomFollowUpPicker {
                VStack(alignment: .trailing, spacing: PlumeMetrics.space2) {
                    DatePicker(
                        "",
                        selection: $customFollowUpDate,
                        in: Date().addingTimeInterval(300)...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    PlumeSubtlePillButton(
                        title: store.l("followup.confirm_custom"),
                        prominentTint: palette.accentWarning
                    ) {
                        showFollowUpPopover = false
                        Task { await store.setFollowUp(detail.summary, until: customFollowUpDate) }
                    }
                }
                .padding(.horizontal, 6)
            }

            if detail.summary.followUpAtTs != nil {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                ReminderPresetRowView(
                    icon: "bell.slash",
                    title: store.l("action.cancel_follow_up"),
                    accent: palette.accentDanger
                ) {
                    showFollowUpPopover = false
                    Task { await store.dismissFollowUp(detail.summary) }
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 268)
        .presentationBackground(palette.surfaceCard)
    }
}

struct ReminderPresetRowView: View {
    @Environment(\.plumePalette) private var palette
    let icon: String
    let title: String
    let accent: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 14)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
    }
}
