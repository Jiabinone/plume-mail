import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct UnifiedScheduleEventCardView: View {
    let event: UnifiedScheduleEvent
    let density: UnifiedScheduleCardDensity
    let formattedTime: String
    let accountLabel: String?
    let localeCode: String
    let onOpenEmail: (String, Bool) -> Void
    let onViewScheduled: (UnifiedScheduleEvent) -> Void
    let onViewRecurring: (UnifiedScheduleEvent) -> Void
    let onUnverifiedJoinLink: () -> Void
    var onOpenAiReschedule: ((UnifiedScheduleEvent) -> Void)? = nil

    @Environment(\.plumePalette) private var palette

    private var showAiReschedulePill: Bool {
        onOpenAiReschedule != nil && event.supportsAiReschedule
    }

    var body: some View {
        let presentation = UnifiedScheduleCardPresentation(
            event: event,
            density: density,
            localeCode: localeCode
        )
        let accentTint = event.isOverdue || event.isConflict ? palette.accentDanger : event.kind.accentColor(in: palette)
        let cardPadding = presentation.isCompactPane
            ? EdgeInsets(top: 10, leading: 11, bottom: 10, trailing: 11)
            : EdgeInsets(top: 10, leading: 13, bottom: 10, trailing: 13)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: cardPadding,
            elevation: .card,
            accentBarColor: accentTint,
            tint: accentTint
        ) {
            VStack(alignment: .leading, spacing: presentation.isCompactPane ? 7 : 6) {
                badgeRow(presentation: presentation)
                titleAndTimeSection(presentation: presentation)
                if !event.subtitle.isEmpty || !presentation.actions.isEmpty || showAiReschedulePill {
                    subtitleAndActionsSection(presentation: presentation)
                }
            }
        }
    }

    @ViewBuilder
    private func badgeRow(presentation: UnifiedScheduleCardPresentation) -> some View {
        if presentation.placesAccountInMetadataRow {
            badgesFlowLayout(presentation.badges)
        } else {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                badgesFlowLayout(presentation.badges)
                if let accountLabel, !accountLabel.isEmpty {
                    Spacer(minLength: PlumeMetrics.space1)
                    Text(accountLabel)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
        }
    }

    private func badgesFlowLayout(_ badges: [UnifiedScheduleBadgeDescriptor]) -> some View {
        PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
            ForEach(badges) { badge in
                let colors = badgeColors(for: badge.tone)
                UnifiedSchedulePillBadge(
                    text: badge.text,
                    icon: badge.systemImage,
                    fg: colors.fg,
                    bg: colors.bg
                )
            }
        }
    }

    @ViewBuilder
    private func titleAndTimeSection(presentation: UnifiedScheduleCardPresentation) -> some View {
        if presentation.stacksTitleAndTime {
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(presentation.titleLineLimit)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 4) {
                    timeLabel
                    if let accountLabel, !accountLabel.isEmpty {
                        Spacer(minLength: PlumeMetrics.space1)
                        Text(accountLabel)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                    Text(event.title)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: PlumeMetrics.space2)
                    timeLabel
                        .fixedSize(horizontal: true, vertical: false)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    timeLabel
                }
            }
        }
    }

    private var timeLabel: some View {
        HStack(spacing: 4) {
            Image(systemName: "clock")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(formattedTime)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(event.isOverdue ? palette.accentDanger : palette.inkSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    private func subtitleAndActionsSection(presentation: UnifiedScheduleCardPresentation) -> some View {
        if presentation.stacksSubtitleAndActions {
            VStack(alignment: .leading, spacing: 6) {
                if !event.subtitle.isEmpty {
                    Text(event.subtitle)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(presentation.subtitleLineLimit)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if !presentation.actions.isEmpty || showAiReschedulePill {
                    actionsFlowCluster(presentation: presentation)
                }
            }
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: PlumeMetrics.space2) {
                    if !event.subtitle.isEmpty {
                        Text(event.subtitle)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    HStack(spacing: 6) {
                        ForEach(presentation.actions) { action in
                            actionButton(for: action, presentation: presentation)
                        }
                        if showAiReschedulePill {
                            aiRescheduleActionButton
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                VStack(alignment: .leading, spacing: 6) {
                    if !event.subtitle.isEmpty {
                        Text(event.subtitle)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if !presentation.actions.isEmpty || showAiReschedulePill {
                        actionsFlowCluster(presentation: presentation)
                    }
                }
            }
        }
    }

    private func actionsFlowCluster(presentation: UnifiedScheduleCardPresentation) -> some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            ForEach(presentation.actions) { action in
                actionButton(for: action, presentation: presentation)
            }
            if showAiReschedulePill {
                aiRescheduleActionButton
            }
        }
    }

    private var aiRescheduleActionButton: some View {
        Button {
            onOpenAiReschedule?(event)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(UnifiedScheduleAiL10n.string("sched_ai.card.reschedule", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                UnifiedScheduleRoundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: palette.accentAiSoft,
                    border: palette.accentAi.opacity(0.30)
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .help(UnifiedScheduleAiL10n.string("sched_ai.card.reschedule.help", localeCode: localeCode))
    }

    @ViewBuilder
    private func actionButton(
        for action: UnifiedScheduleActionDescriptor,
        presentation: UnifiedScheduleCardPresentation
    ) -> some View {
        switch action.kind {
        case .joinMeeting:
            Button {
                if let url = presentation.resolvedJoinURL {
                    NSWorkspace.shared.open(url)
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: action.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                    Text(action.title)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()

        case .unverifiedMeetingLink:
            Button(action: onUnverifiedJoinLink) {
                HStack(spacing: 4) {
                    Image(systemName: action.systemImage)
                        .font(.system(size: 10, weight: .medium))
                    Text(action.title)
                        .plumeFont(PlumeTypography.caption)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundStyle(palette.inkTertiary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    UnifiedScheduleRoundedPill(
                        radius: PlumeMetrics.radiusSm,
                        fill: palette.surfaceSubtle,
                        border: palette.borderSubtle
                    )
                )
            }
            .buttonStyle(.plain)

        case .openEmail:
            secondaryActionPill(action.title, icon: action.systemImage) {
                if let msgId = event.messageId {
                    onOpenEmail(msgId, event.isSample)
                }
            }

        case .viewScheduled:
            secondaryActionPill(action.title, icon: action.systemImage) {
                onViewScheduled(event)
            }

        case .viewRecurring:
            secondaryActionPill(action.title, icon: action.systemImage) {
                onViewRecurring(event)
            }
        }
    }

    private func secondaryActionPill(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .medium))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                UnifiedScheduleRoundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: palette.surfaceSubtle,
                    border: palette.borderSubtle
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
    }

    private func badgeColors(for tone: UnifiedScheduleBadgeTone) -> (fg: Color, bg: Color) {
        switch tone {
        case .kind:
            return (event.kind.accentColor(in: palette), event.kind.softAccentColor(in: palette))
        case .danger:
            return (palette.accentDanger, palette.accentDangerSoft)
        case .warning:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .subtle:
            return (palette.inkSecondary, palette.surfaceSubtle)
        }
    }
}

struct UnifiedSchedulePillBadge: View {
    let text: String
    var icon: String? = nil
    let fg: Color
    let bg: Color

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
    }
}

struct UnifiedScheduleRoundedPill: View {
    let radius: CGFloat
    let fill: Color
    let border: Color

    var body: some View {
        let shape = PlumeMetrics.roundedShape(radius)
        shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1))
    }
}

extension UnifiedScheduleKind {
    func accentColor(in palette: PlumePalette) -> Color {
        switch self {
        case .meeting: return palette.accentPrimary
        case .scheduledSend: return palette.accentAi
        case .recurringSend: return palette.accentOtp
        case .snoozeWake: return palette.accentStar
        case .followUpDue: return palette.accentWarning
        }
    }

    func softAccentColor(in palette: PlumePalette) -> Color {
        switch self {
        case .meeting: return palette.accentPrimarySoft
        case .scheduledSend: return palette.accentAiSoft
        case .recurringSend: return palette.accentOtpSoft
        case .snoozeWake: return palette.accentStarSoft
        case .followUpDue: return palette.accentWarningSoft
        }
    }
}

extension UnifiedScheduleDensityTier {
    func accentColor(in palette: PlumePalette) -> Color {
        switch self {
        case .free: return palette.inkTertiary
        case .light: return palette.accentPrimary
        case .busy: return palette.accentWarning
        case .heavy: return palette.accentDanger
        }
    }
}

struct UnifiedScheduleDayHeaderView: View {
    let dateText: String
    let countText: String
    let densityText: String
    let tierColor: Color

    @Environment(\.plumePalette) private var palette

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(dateText).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                UnifiedSchedulePillBadge(text: countText, fg: tierColor, bg: tierColor.opacity(0.14))
                UnifiedSchedulePillBadge(text: densityText, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(dateText).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                    UnifiedSchedulePillBadge(text: countText, fg: tierColor, bg: tierColor.opacity(0.14))
                    UnifiedSchedulePillBadge(text: densityText, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }
}

struct UnifiedScheduleEmptyStateView: View {
    let icon: String
    let title: String
    let subtitle: String
    let resetTitle: String?
    let onReset: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.surfaceSubtle).frame(width: 48, height: 48)
                Image(systemName: icon).font(.system(size: 20, weight: .medium)).foregroundStyle(palette.inkTertiary)
            }
            Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(subtitle).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 420)
            if let resetTitle, let onReset {
                Button(action: onReset) {
                    Text(resetTitle).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
