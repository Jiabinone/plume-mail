import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Active message card and deck footer status strip inside `TriageSprintSheetView`.
package struct TriageSprintDeckCardView: View {
    package let message: MessageSummary
    package let nextMessage: MessageSummary?
    package let accountName: String?
    package let isVip: Bool
    package let bodyText: String
    package let inlineFeedback: String?
    package let remainingCount: Int
    package let localeCode: String
    package let aiCopilotEnabled: Bool
    package let aiState: TriageSprintAiLoadState
    package let availableLabels: [MailLabel]
    package let onToggleStar: () -> Void
    package let onAcceptAiAction: (TriageSprintAiAdvice) -> Void
    package let onApplySuggestedLabel: (String) -> Void
    package let onRefreshAi: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        message: MessageSummary,
        nextMessage: MessageSummary?,
        accountName: String?,
        isVip: Bool,
        bodyText: String,
        inlineFeedback: String?,
        remainingCount: Int,
        localeCode: String,
        aiCopilotEnabled: Bool = false,
        aiState: TriageSprintAiLoadState = .idle,
        availableLabels: [MailLabel] = [],
        onToggleStar: @escaping () -> Void,
        onAcceptAiAction: @escaping (TriageSprintAiAdvice) -> Void = { _ in },
        onApplySuggestedLabel: @escaping (String) -> Void = { _ in },
        onRefreshAi: @escaping () -> Void = {}
    ) {
        self.message = message
        self.nextMessage = nextMessage
        self.accountName = accountName
        self.isVip = isVip
        self.bodyText = bodyText
        self.inlineFeedback = inlineFeedback
        self.remainingCount = remainingCount
        self.localeCode = localeCode
        self.aiCopilotEnabled = aiCopilotEnabled
        self.aiState = aiState
        self.availableLabels = availableLabels
        self.onToggleStar = onToggleStar
        self.onAcceptAiAction = onAcceptAiAction
        self.onApplySuggestedLabel = onApplySuggestedLabel
        self.onRefreshAi = onRefreshAi
    }

    package var body: some View {
        let senderName = message.from.displayLabel.isEmpty ? message.from.address : message.from.displayLabel

        VStack(spacing: PlumeMetrics.space3) {
            ZStack(alignment: .top) {
                if nextMessage != nil {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                        .fill(palette.surfaceSubtle)
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                        .padding(.horizontal, PlumeMetrics.space4)
                        .offset(y: 10)
                }

                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusLg,
                    padding: EdgeInsets(
                        top: PlumeMetrics.space5,
                        leading: PlumeMetrics.space5,
                        bottom: PlumeMetrics.space4,
                        trailing: PlumeMetrics.space5
                    ),
                    elevation: .floating
                ) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        cardSenderRow(senderName: senderName)
                        cardBadgesRow

                        VStack(alignment: .leading, spacing: 4) {
                            Text(message.subject.isEmpty ? l("sprint.no_subject") : message.subject)
                                .font(.system(size: 17.5, weight: .semibold))
                                .tracking(-0.22)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            if aiCopilotEnabled,
                               let translated = aiState.advice?.translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines),
                               !translated.isEmpty,
                               translated.caseInsensitiveCompare(message.subject.trimmingCharacters(in: .whitespacesAndNewlines)) != .orderedSame {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(TriageSprintAiL10n.string("sprint.ai.translated_subject_prefix", localeCode: localeCode))
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundStyle(palette.accentAi)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(palette.accentAiSoft))
                                    Text(translated)
                                        .plumeFont(PlumeTypography.callout)
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }

                            if !message.to.isEmpty {
                                let recipients = message.to.map(\.displayLabel).joined(separator: ", ")
                                Text(TriageSprintL10n.format("sprint.to_prefix", localeCode: localeCode, recipients))
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                            }
                        }

                        Rectangle().fill(palette.borderSubtle).frame(height: 1)

                        if aiCopilotEnabled {
                            let appliedSet = Set(
                                message.labels.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                            )
                            TriageSprintAiCopilotStripView(
                                state: aiState,
                                appliedLabelNames: appliedSet,
                                availableLabels: availableLabels,
                                localeCode: localeCode,
                                onAcceptAction: onAcceptAiAction,
                                onApplyLabel: onApplySuggestedLabel,
                                onRefresh: onRefreshAi
                            )
                        }

                        scrollableBody
                    }
                }
                .id(message.id)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.985)), removal: .opacity)
                )
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            deckFooterStatusRow
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.top, PlumeMetrics.space4)
        .padding(.bottom, PlumeMetrics.space3)
    }

    private var scrollableBody: some View {
        ScrollView(.vertical) {
            Text(bodyText.isEmpty ? l("sprint.no_preview") : bodyText)
                .plumeFont(PlumeTypography.body)
                .foregroundStyle(bodyText.isEmpty ? palette.inkTertiary : palette.inkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
                .padding(.bottom, PlumeMetrics.space5)
        }
        .scrollIndicators(.automatic)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .mask {
            VStack(spacing: 0) {
                Color.black
                LinearGradient(
                    colors: [.black, .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 20)
            }
        }
    }

    private func cardSenderRow(senderName: String) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            PlumeAvatarBadge(
                name: senderName,
                color: deterministicAvatarColor(for: message.from.address),
                size: 38,
                shape: .squircle
            )

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(senderName)
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let accountName, !accountName.isEmpty {
                        Text(accountName)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Text(message.from.address)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            VStack(alignment: .trailing, spacing: 4) {
                Text(relativeTimeString(for: message.date, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                PlumeIconButton(
                    systemImage: message.isStarred ? "star.fill" : "star",
                    isActive: message.isStarred,
                    activeTint: palette.accentStar,
                    size: 24,
                    iconSize: 12,
                    helpText: l(message.isStarred ? "sprint.action.unstar" : "sprint.action.star"),
                    accessibilityLabelText: l(message.isStarred ? "sprint.action.unstar" : "sprint.action.star"),
                    action: onToggleStar
                )
            }
        }
    }

    @ViewBuilder
    private var cardBadgesRow: some View {
        let hasAnyBadge = isVip
            || message.needsReply
            || !message.isRead
            || message.hasAttachments
            || (message.otpCode != nil)
            || message.isStarred
        if hasAnyBadge {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                if isVip {
                    badgePill(icon: "crown.fill", text: l("sprint.badge.vip"), tint: palette.accentStar, soft: palette.accentStarSoft)
                }
                if !message.isRead {
                    badgePill(icon: "circle.fill", text: l("sprint.badge.unread"), tint: palette.accentPrimary, soft: palette.accentPrimarySoft)
                }
                if message.needsReply {
                    badgePill(icon: "arrowshape.turn.up.left.fill", text: l("sprint.badge.needs_reply"), tint: palette.accentAi, soft: palette.accentAiSoft)
                }
                if message.isStarred {
                    badgePill(icon: "star.fill", text: l("sprint.badge.starred"), tint: palette.accentStar, soft: palette.accentStarSoft)
                }
                if message.hasAttachments {
                    badgePill(icon: "paperclip", text: l("sprint.badge.attachment"), tint: palette.inkSecondary, soft: palette.surfaceSubtle)
                }
                if let code = message.otpCode, !code.isEmpty {
                    badgePill(
                        icon: "key.fill",
                        text: TriageSprintL10n.format("sprint.badge.otp", localeCode: localeCode, code),
                        tint: palette.accentOtp,
                        soft: palette.accentOtpSoft
                    )
                }
            }
        }
    }

    private func badgePill(icon: String, text: String, tint: Color, soft: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(soft))
    }

    private var deckFooterStatusRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let inlineFeedback {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(inlineFeedback)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .transition(.opacity)
            } else if let nextMessage {
                let nextTitle = nextMessage.subject.isEmpty ? nextMessage.from.displayLabel : nextMessage.subject
                Text(TriageSprintL10n.format("sprint.up_next", localeCode: localeCode, nextTitle))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Text(
                remainingCount == 1
                    ? l("sprint.remaining_one")
                    : TriageSprintL10n.format("sprint.remaining_many", localeCode: localeCode, Int64(remainingCount))
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
        }
        .frame(height: 20)
    }

    private func l(_ key: String) -> String {
        TriageSprintL10n.string(key, localeCode: localeCode)
    }
}
