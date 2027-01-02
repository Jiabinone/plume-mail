import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

struct MeetingsAgendaCardView: View {
    let item: MeetingAgendaItem
    let accountLabel: String
    let timeRangeText: String
    let localeCode: String
    let copiedTokenId: String?

    let onJoin: (URL) -> Void
    let onCopyCredentials: (_ value: String, _ tokenId: String) -> Void
    let onRsvp: (MeetingRsvpState) -> Void
    let onExportIcs: () -> Void
    let onOpenEmail: () -> Void
    let onToggleDismissal: () -> Void
    var onAiPrep: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var presentation: MeetingsAgendaCardPresentation {
        MeetingsAgendaCardPresentation(item: item, localeCode: localeCode)
    }

    var body: some View {
        let accent = cardAccentColor
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: accent,
            tint: item.isDismissed ? nil : accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                mainDetailsSection
                actionBar
            }
            .opacity(item.isDismissed ? 0.68 : 1.0)
        }
    }

    // MARK: - Header Row (Wrapping Badges + Top-Right Account Label)

    private var headerRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                ForEach(presentation.badges) { badge in
                    badgeView(for: badge)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Text(accountLabel)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(maxWidth: CGFloat(MeetingsAgendaCardPresentation.accountLabelMaxWidth), alignment: .trailing)
                .layoutPriority(1)
                .padding(.top, 2)
                .help(accountLabel)
        }
    }

    @ViewBuilder
    private func badgeView(for badge: MeetingAgendaBadgeDescriptor) -> some View {
        let colors = badgeColors(for: badge.kind)
        let pill = HStack(spacing: 4) {
            if let icon = badge.systemImage {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(badge.text)
                .font(.system(size: 10.5, weight: .semibold, design: badge.isMonospaced ? .monospaced : .default))
                .lineLimit(1)
        }
        .foregroundStyle(colors.fg)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .fixedSize(horizontal: true, vertical: false)
        .background(Capsule().fill(colors.bg))

        if let tooltip = badge.tooltip, !tooltip.isEmpty {
            pill.help(tooltip)
        } else {
            pill
        }
    }

    // MARK: - Details Section (Title + Timestamp + Wrapping Metadata)

    private var mainDetailsSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                Text(item.title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(presentation.isCancelled ? palette.inkSecondary : palette.inkPrimary)
                    .strikethrough(presentation.isCancelled, color: palette.inkTertiary)
                    .lineLimit(1)
                    .help(item.title)

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(timeRangeText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            if !presentation.metadataItems.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 10, verticalSpacing: 4) {
                    ForEach(presentation.metadataItems) { meta in
                        metadataItemView(meta)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func metadataItemView(_ meta: MeetingAgendaMetadataDescriptor) -> some View {
        if meta.isMonospaced {
            Text(meta.text)
                .font(.system(size: 11, weight: meta.kind == .meetingCode ? .semibold : .medium, design: .monospaced))
                .foregroundStyle(meta.kind == .meetingCode ? palette.inkPrimary : palette.inkSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .textSelection(.enabled)
        } else {
            let chip = HStack(spacing: 4) {
                if let icon = meta.systemImage {
                    Image(systemName: icon)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }
                Text(meta.text)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(meta.kind == .organizer ? palette.inkSecondary : palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .help(meta.text)
            if meta.kind == .organizer {
                chip.fixedSize(horizontal: true, vertical: false)
            } else {
                chip
            }
        }
    }

    // MARK: - Responsive Action Bar

    private var actionBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                primaryActionButtons
                Spacer(minLength: PlumeMetrics.space1)
                secondaryActionButtons
            }

            VStack(alignment: .leading, spacing: 6) {
                if !presentation.primaryActions.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: 6) {
                        primaryActionButtons
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: 6) {
                    secondaryActionButtons
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private var primaryActionButtons: some View {
        ForEach(Array(presentation.primaryActions.enumerated()), id: \.offset) { _, action in
            switch action {
            case .join(let url):
                joinButton(url: url)
            case .copyCredentials(let value, let label):
                copyButton(tokenId: "\(item.id):creds", value: value, label: label)
            case .rsvp(let label):
                rsvpMenu(label: label)
            }
        }
    }

    @ViewBuilder
    private var secondaryActionButtons: some View {
        if let onAiPrep {
            aiPrepButton(action: onAiPrep)
        }
        ForEach(Array(presentation.secondaryActions.enumerated()), id: \.offset) { _, action in
            switch action {
            case .exportIcs(let label):
                secondaryPillButton(label, "square.and.arrow.up", action: onExportIcs)
            case .openEmail(let label):
                secondaryPillButton(label, "arrow.up.right.square", action: onOpenEmail)
            case .toggleHidden(_, let label, let systemImage):
                PlumeIconButton(
                    systemImage: systemImage,
                    size: 24,
                    iconSize: 10.5,
                    helpText: label,
                    accessibilityLabelText: label,
                    action: onToggleDismissal
                )
            }
        }
    }

    private func joinButton(url: URL) -> some View {
        Button {
            onJoin(url)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "video.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(l("meetings.action.join"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkOnAccent)
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .help(url.host ?? url.absoluteString)
    }

    private func rsvpMenu(label: String) -> some View {
        Menu {
            Button { onRsvp(.accepted) } label: {
                Label(l("meetings.action.rsvp.accept"), systemImage: "checkmark.circle")
            }
            Button { onRsvp(.tentative) } label: {
                Label(l("meetings.action.rsvp.tentative"), systemImage: "questionmark.circle")
            }
            Button(role: .destructive) { onRsvp(.declined) } label: {
                Label(l("meetings.action.rsvp.decline"), systemImage: "xmark.circle")
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "envelope.badge")
                    .font(.system(size: 10.5, weight: .medium))
                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 4.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle, border: palette.borderSubtle))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private func copyButton(tokenId: String, value: String, label: String) -> some View {
        let isCopied = copiedTokenId == tokenId
        let displayLabel = isCopied ? l("meetings.action.copied") : label
        return Button {
            onCopyCredentials(value, tokenId)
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
            .padding(.vertical, 4.5)
            .fixedSize(horizontal: true, vertical: false)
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

    private func aiPrepButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(AiMeetingPrepL10n.string("meeting_prep.entry.button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(
                roundedPill(
                    radius: PlumeMetrics.radiusSm,
                    fill: palette.accentAiSoft,
                    border: palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24)
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .help(AiMeetingPrepL10n.string("meeting_prep.entry.help", localeCode: localeCode))
    }

    private func secondaryPillButton(_ title: String, _ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .medium))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(roundedPill(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle, border: palette.borderSubtle))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
    }

    // MARK: - Styling Helpers

    private func roundedPill(radius: CGFloat, fill: Color, border: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(radius)
        return shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1))
    }

    private var cardAccentColor: Color {
        if item.hasConflict { return palette.accentDanger }
        switch item.rsvpState {
        case .pending: return palette.accentWarning
        case .accepted, .tentative: return palette.accentPrimary
        case .declined, .cancelled: return palette.inkTertiary
        }
    }

    private func badgeColors(for kind: MeetingAgendaBadgeKind) -> (fg: Color, bg: Color) {
        switch kind {
        case .platform:
            return (palette.accentPrimary, palette.accentPrimarySoft)
        case .rsvp:
            switch item.rsvpState {
            case .pending: return (palette.accentWarning, palette.accentWarningSoft)
            case .accepted: return (palette.accentSuccess, palette.accentSuccessSoft)
            case .tentative: return (palette.accentPrimary, palette.accentPrimarySoft)
            case .declined, .cancelled: return (palette.accentDanger, palette.accentDangerSoft)
            }
        case .conflict:
            return (palette.accentDanger, palette.accentDangerSoft)
        case .ics, .hidden:
            return (palette.inkSecondary, palette.surfaceSubtle)
        case .sample:
            return (palette.inkTertiary, palette.surfaceSubtle)
        }
    }

    private func l(_ key: String) -> String {
        MeetingsAgendaL10n.string(key, localeCode: localeCode)
    }
}
