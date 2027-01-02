import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

/// Interactive Atelier popover listing all unique thread participants grouped by
/// External Domains vs Internal/Participants, with 1-click Copy, Copy All, Compose, and Filter.
package struct ThreadParticipantsPopoverView: View {
    package let summary: ThreadParticipantsSummary
    package let localeCode: String
    package let onComposeTo: (ThreadParticipant) -> Void
    package let onFilterFrom: (ThreadParticipant) -> Void
    package var onOpenAiStakeholderStudio: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var copiedAddress: String? = nil
    @State private var copiedAll: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil
    @State private var hoveredParticipantId: String? = nil


    package init(
        summary: ThreadParticipantsSummary,
        localeCode: String,
        onComposeTo: @escaping (ThreadParticipant) -> Void,
        onFilterFrom: @escaping (ThreadParticipant) -> Void,
        onOpenAiStakeholderStudio: (() -> Void)? = nil
    ) {
        self.summary = summary
        self.localeCode = localeCode
        self.onComposeTo = onComposeTo
        self.onFilterFrom = onFilterFrom
        self.onOpenAiStakeholderStudio = onOpenAiStakeholderStudio
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if let onOpenAiStakeholderStudio {
                aiStakeholderStudioCta(action: onOpenAiStakeholderStudio)
            }

            participantsListSection

            if summary.hasExternalParticipants {
                footerHintSection
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 376)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
        .onDisappear {
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: summary.hasExternalParticipants ? "person.2.badge.key.fill" : "person.2.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(summary.hasExternalParticipants ? palette.accentWarning : palette.accentPrimary)

            VStack(alignment: .leading, spacing: 2) {
                Text(ThreadParticipantsL10n.string("participants.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(ThreadParticipantsL10n.popoverSubtitle(for: summary, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(summary.hasExternalParticipants ? palette.accentWarning : palette.inkSecondary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            copyAllButton
        }
    }

    private var copyAllButton: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            copyToPasteboard(summary.copyAllString(excludingSelf: false), isAll: true)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copiedAll ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(
                    ThreadParticipantsL10n.string(
                        copiedAll ? "participants.popover.copied_all" : "participants.popover.copy_all",
                        localeCode: localeCode
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .foregroundStyle(copiedAll ? palette.accentSuccess : palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                shape.fill(copiedAll ? palette.accentSuccessSoft : palette.surfaceSubtle)
            )
            .overlay(
                shape.strokeBorder(
                    copiedAll
                        ? palette.accentSuccess.opacity(palette.isDark ? 0.36 : 0.28)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(ThreadParticipantsL10n.string("participants.popover.copy_all_help", localeCode: localeCode))
    }

    // MARK: - Grouped List

    private var participantsListSection: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if summary.hasExternalParticipants {
                    groupSection(
                        title: ThreadParticipantsL10n.string("participants.group.external", localeCode: localeCode),
                        count: summary.externalParticipants.count,
                        isExternalGroup: true,
                        participants: summary.externalParticipants
                    )

                    if !summary.internalParticipants.isEmpty {
                        groupSection(
                            title: ThreadParticipantsL10n.string("participants.group.internal", localeCode: localeCode),
                            count: summary.internalParticipants.count,
                            isExternalGroup: false,
                            participants: summary.internalParticipants
                        )
                    }
                } else {
                    groupSection(
                        title: ThreadParticipantsL10n.string("participants.group.all", localeCode: localeCode),
                        count: summary.participants.count,
                        isExternalGroup: false,
                        participants: summary.participants
                    )
                }
            }
        }
        .frame(maxHeight: 320)
    }

    private func groupSection(
        title: String,
        count: Int,
        isExternalGroup: Bool,
        participants: [ThreadParticipant]
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                if isExternalGroup {
                    Circle()
                        .fill(palette.accentWarning)
                        .frame(width: 6, height: 6)
                }
                Text(title.uppercased())
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(isExternalGroup ? palette.accentWarning : palette.inkTertiary)

                Text("\(count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(isExternalGroup ? palette.accentWarning : palette.inkTertiary)
            }
            .padding(.horizontal, 4)

            VStack(spacing: 3) {
                ForEach(participants) { participant in
                    participantRow(participant)
                }
            }
        }
    }

    private func participantRow(_ participant: ThreadParticipant) -> some View {
        let isHovered = hoveredParticipantId == participant.id
        let isCopied = copiedAddress == participant.normalizedAddress
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
            PlumeAvatarBadge(
                name: participant.resolvedDisplayName,
                color: deterministicAvatarColor(for: participant.normalizedAddress),
                size: 30,
                shape: .circle
            )
            .overlay(
                Circle().strokeBorder(
                    participant.isExternal
                        ? palette.accentWarning.opacity(palette.isDark ? 0.65 : 0.55)
                        : Color.clear,
                    lineWidth: 1.5
                )
            )

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 5) {
                    Text(participant.resolvedDisplayName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if participant.isSelf {
                        compactBadge(
                            ThreadParticipantsL10n.string("participants.badge.self", localeCode: localeCode),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                    }

                    if participant.isVip {
                        compactBadge(
                            ThreadParticipantsL10n.string("participants.badge.vip", localeCode: localeCode),
                            fg: palette.accentStar,
                            bg: palette.accentStarSoft
                        )
                    }
                }

                Text(participant.displayAddress)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 4) {
                    ForEach(participant.orderedRoles, id: \.self) { role in
                        rolePill(ThreadParticipantsL10n.roleLabel(for: role, localeCode: localeCode))
                    }

                    if participant.isExternal && !participant.domain.isEmpty {
                        compactBadge(
                            participant.domain,
                            fg: palette.accentWarning,
                            bg: palette.accentWarningSoft
                        )
                    }

                    if participant.messageCount > 1 {
                        Text(
                            ThreadParticipantsL10n.format(
                                "participants.badge.msg_count",
                                localeCode: localeCode,
                                Int64(participant.messageCount)
                            )
                        )
                        .font(.system(size: 10, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkTertiary)
                    }
                }
            }
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 2) {
                PlumeIconButton(
                    systemImage: isCopied ? "checkmark" : "doc.on.doc",
                    isActive: isCopied,
                    activeTint: palette.accentSuccess,
                    size: 24,
                    iconSize: 11,
                    helpText: ThreadParticipantsL10n.string(
                        isCopied ? "participants.action.copied_email" : "participants.action.copy_email",
                        localeCode: localeCode
                    )
                ) {
                    copyToPasteboard(participant.displayAddress, isAll: false, addressKey: participant.normalizedAddress)
                }

                PlumeIconButton(
                    systemImage: "square.and.pencil",
                    size: 24,
                    iconSize: 11,
                    helpText: ThreadParticipantsL10n.format(
                        "participants.action.compose_to",
                        localeCode: localeCode,
                        participant.resolvedDisplayName
                    )
                ) {
                    onComposeTo(participant)
                }

                PlumeIconButton(
                    systemImage: "line.3.horizontal.decrease.circle",
                    size: 24,
                    iconSize: 11.5,
                    helpText: ThreadParticipantsL10n.format(
                        "participants.action.filter_from",
                        localeCode: localeCode,
                        participant.resolvedDisplayName
                    )
                ) {
                    onFilterFrom(participant)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            rowShape.fill(
                participant.isExternal
                    ? (isHovered ? palette.accentWarningSoft : palette.accentWarningSoft.opacity(0.55))
                    : (isHovered ? palette.surfaceHover : palette.surfaceSubtle.opacity(0.55))
            )
        )
        .overlay(
            rowShape.strokeBorder(
                participant.isExternal
                    ? palette.accentWarning.opacity(palette.isDark ? 0.28 : 0.20)
                    : palette.borderSubtle.opacity(isHovered ? 1.0 : 0.65),
                lineWidth: 0.75
            )
        )
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                hoveredParticipantId = hovering ? participant.id : (hoveredParticipantId == participant.id ? nil : hoveredParticipantId)
            }
        }
    }

    private func rolePill(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .strokeBorder(palette.borderSubtle, lineWidth: 0.5)
            )
    }

    private func compactBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
    }

    // MARK: - Footer

    private var footerHintSection: some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
                .padding(.top, 1.5)

            Text(ThreadParticipantsL10n.string("participants.footer.external_hint", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentWarningSoft.opacity(0.65))
        )
    }

    private func aiStakeholderStudioCta(action: @escaping () -> Void) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(ThreadStakeholdersAiL10n.string("participants.ai_studio.cta", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.85 : 0.75)))
            .overlay(shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.25), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(ThreadStakeholdersAiL10n.string("participants.ai_studio.cta_help", localeCode: localeCode))
    }

    // MARK: - Pasteboard

    private func copyToPasteboard(_ value: String, isAll: Bool, addressKey: String? = nil) {
        guard !value.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)

        copyFeedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if isAll {
                copiedAll = true
                copiedAddress = nil
            } else {
                copiedAll = false
                copiedAddress = addressKey
            }
        }
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedAll = false
                copiedAddress = nil
            }
        }
    }
}
