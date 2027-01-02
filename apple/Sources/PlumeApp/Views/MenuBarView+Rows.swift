import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

struct MenuBarTriageRow: View {
    let message: MessageSummary
    let isVip: Bool
    let time: String
    let localeCode: String
    let isBusy: Bool
    var translation: MenuBarAiRowTranslation? = nil
    let onOpen: () -> Void
    let onToggleRead: () -> Void
    let onArchive: () -> Void
    let onToggleStar: () -> Void
    var onQuickReply: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    private var subjectText: String {
        message.subject.isEmpty
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : message.subject
    }

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        HStack(spacing: PlumeMetrics.space1 + 2) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(message.isRead ? Color.clear : palette.accentPrimary)
                            .frame(width: 6, height: 6)

                        Text(message.from.displayLabel)
                            .plumeFont(message.isRead ? PlumeTypography.rowSenderRead : PlumeTypography.rowSenderUnread)
                            .foregroundStyle(message.isRead ? palette.inkSecondary : palette.inkPrimary)
                            .lineLimit(1)

                        if isVip {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.accentStar)
                        }

                        if message.needsReply {
                            Image(systemName: "arrowshape.turn.up.left.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                        }

                        Spacer(minLength: 2)
                    }

                    Text(subjectText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(message.isRead ? palette.inkTertiary : palette.inkSecondary)
                        .lineLimit(1)
                        .padding(.leading, 11)

                    if let translation {
                        HStack(spacing: 4) {
                            Text(translation.badgeText)
                                .font(.system(size: 9, weight: .semibold, design: .rounded))
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 4.5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentAiSoft))

                            Text(translation.translatedSubject)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(palette.accentAi)
                                .lineLimit(1)
                        }
                        .padding(.leading, 11)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isHovered {
                HStack(spacing: 2) {
                    if let onQuickReply {
                        MenuBarRowIconButton(
                            systemImage: "sparkles",
                            isActive: true,
                            activeTint: palette.accentAi,
                            helpText: MenuBarAiL10n.string("menubar.ai.row.quick_reply_help", localeCode: localeCode),
                            isDisabled: isBusy,
                            action: onQuickReply
                        )
                    }
                    MenuBarRowIconButton(
                        systemImage: message.isRead ? "envelope.badge" : "envelope.open",
                        helpText: MenuBarNotificationL10n.string(
                            message.isRead ? "menubar.action.mark_unread" : "menubar.action.mark_read",
                            localeCode: localeCode
                        ),
                        isDisabled: isBusy,
                        action: onToggleRead
                    )
                    MenuBarRowIconButton(
                        systemImage: "archivebox",
                        helpText: MenuBarNotificationL10n.string("menubar.action.archive", localeCode: localeCode),
                        isDisabled: isBusy,
                        action: onArchive
                    )
                    MenuBarRowIconButton(
                        systemImage: message.isStarred ? "star.fill" : "star",
                        isActive: message.isStarred,
                        activeTint: palette.accentStar,
                        helpText: MenuBarNotificationL10n.string(
                            message.isStarred ? "menubar.action.unstar" : "menubar.action.star",
                            localeCode: localeCode
                        ),
                        isDisabled: isBusy,
                        action: onToggleStar
                    )
                }
                .transition(.opacity)
            } else {
                HStack(spacing: 4) {
                    if message.isStarred {
                        Image(systemName: "star.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentStar)
                    }
                    Text(time)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space2)
        .padding(.vertical, 6)
        .background(
            rowShape.fill(isHovered ? palette.surfaceHover : Color.clear)
        )
        .contentShape(rowShape)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
    }
}

private struct MenuBarRowIconButton: View {
    let systemImage: String
    var isActive: Bool = false
    var activeTint: Color? = nil
    let helpText: String
    var isDisabled: Bool = false
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
        let tint = activeTint ?? palette.accentPrimary

        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(
                    isActive
                        ? tint
                        : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                )
                .frame(width: 22, height: 22)
                .background(
                    shape.fill(
                        isActive
                            ? tint.opacity(palette.isDark ? 0.20 : 0.13)
                            : (isHovered ? palette.surfaceCardElevated : palette.surfaceSubtle)
                    )
                )
                .overlay(
                    shape.strokeBorder(
                        isHovered ? palette.borderStrong : palette.borderSubtle,
                        lineWidth: 0.75
                    )
                )
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
        .focusEffectDisabled()
        .disabled(isDisabled)
        .onHover { isHovered = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

struct MenuBarActionRow: View {
    let title: String
    let systemImage: String
    var shortcut: String? = nil
    var isSubtle: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false

    var body: some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        Button(action: action) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: systemImage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isSubtle ? palette.inkSecondary : palette.inkPrimary)
                    .frame(width: 16)
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(isSubtle ? palette.inkSecondary : palette.inkPrimary)
                Spacer()
                if let shortcut {
                    PlumeKeycapBadge(text: shortcut)
                }
            }
            .padding(.horizontal, PlumeMetrics.space2)
            .padding(.vertical, 6)
            .background(
                rowShape.fill(isHovered && !isDisabled ? palette.surfaceHover : Color.clear)
            )
            .contentShape(rowShape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1)
        .onHover { isHovered = $0 }
    }
}
