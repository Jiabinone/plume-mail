import PlumeModels
import PlumeAppCore
import PlumeReaderUI
import PlumeReaderKit
import SwiftUI

extension MessageDetailView {
    // MARK: - Thread Participants Radar & External-Domain Strip

    func threadParticipantsSummary(for detail: MessageDetail) -> ThreadParticipantsSummary {
        let accountEmail = store.accounts
            .first(where: { $0.id == detail.summary.accountId })?
            .email
            .address

        let vipAddresses = Set(
            store.senderPreferences
                .filter { $0.isVip == true }
                .map { SenderPreference.normalizedAddress($0.senderAddr) }
        )

        return ThreadParticipantsAnalyzer.analyze(
            detail: detail,
            threadMessages: store.threadMessages,
            accountEmail: accountEmail,
            vipAddresses: vipAddresses
        )
    }

    @ViewBuilder
    func threadParticipantsStrip(_ detail: MessageDetail) -> some View {
        if !isDraftDetail(detail) {
            let summary = threadParticipantsSummary(for: detail)
            if summary.shouldDisplay {
                let localeCode = store.effectiveLocaleCode
                let countText = ThreadParticipantsL10n.stripCountLabel(
                    count: summary.totalCount,
                    localeCode: localeCode
                )
                let helpText = ThreadParticipantsL10n.string(
                    "participants.strip.help",
                    localeCode: localeCode
                )
                let a11yBase = ThreadParticipantsL10n.string(
                    "participants.strip.accessibility",
                    localeCode: localeCode
                )
                let hasExternal = summary.hasExternalParticipants
                let externalText = hasExternal
                    ? ThreadParticipantsL10n.externalBadgeLabel(
                        count: summary.externalCount,
                        localeCode: localeCode
                    )
                    : nil

                HStack(spacing: 0) {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showParticipantsPopover.toggle()
                        }
                    } label: {
                        HStack(spacing: 7) {
                            overlappingParticipantAvatars(summary.participants)

                            Text(countText)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .monospacedDigit()
                                .foregroundStyle(
                                    showParticipantsPopover ? palette.accentPrimary : palette.inkSecondary
                                )
                                .lineLimit(1)

                            if let externalText {
                                HStack(spacing: 3.5) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .font(.system(size: 9.5, weight: .semibold))
                                    Text(externalText)
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .monospacedDigit()
                                        .lineLimit(1)
                                }
                                .foregroundStyle(palette.accentWarning)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentWarningSoft))
                                .overlay(
                                    Capsule().strokeBorder(
                                        palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.26),
                                        lineWidth: 0.75
                                    )
                                )
                            }

                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(
                                    showParticipantsPopover ? palette.accentPrimary : palette.inkTertiary
                                )
                        }
                        .padding(.leading, 6)
                        .padding(.trailing, 10)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(
                                showParticipantsPopover
                                    ? palette.accentPrimarySoft
                                    : (hasExternal ? palette.accentWarningSoft.opacity(0.32) : palette.surfaceSubtle)
                            )
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                showParticipantsPopover
                                    ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
                                    : (hasExternal
                                        ? palette.accentWarning.opacity(palette.isDark ? 0.34 : 0.24)
                                        : palette.borderSubtle),
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                    .help(helpText)
                    .accessibilityLabel(
                        externalText.map { "\(a11yBase): \(countText), \($0)" }
                            ?? "\(a11yBase): \(countText)"
                    )
                    .popover(isPresented: $showParticipantsPopover, arrowEdge: .bottom) {
                        ThreadParticipantsPopoverView(
                            summary: summary,
                            localeCode: localeCode,
                            onComposeTo: { participant in
                                composeToParticipant(participant, detail: detail)
                            },
                            onFilterFrom: { participant in
                                showParticipantsPopover = false
                                store.filterMessagesBySender(participant.displayAddress)
                            }
                        )
                    }

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space6)
                .padding(.bottom, PlumeMetrics.space2 + 2)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
    }

    private func overlappingParticipantAvatars(_ participants: [ThreadParticipant]) -> some View {
        let preview = Array(participants.prefix(4))
        return HStack(spacing: -5) {
            ForEach(Array(preview.enumerated()), id: \.element.id) { idx, participant in
                PlumeAvatarBadge(
                    name: participant.resolvedDisplayName,
                    color: deterministicAvatarColor(for: participant.normalizedAddress),
                    size: 18,
                    shape: .circle
                )
                .overlay(
                    Circle().strokeBorder(
                        participant.isExternal ? palette.accentWarning : palette.canvasDetail,
                        lineWidth: 1.5
                    )
                )
                .zIndex(Double(preview.count - idx))
            }
        }
    }

    private func composeToParticipant(_ participant: ThreadParticipant, detail: MessageDetail) {
        showParticipantsPopover = false
        store.prepareNewCompose()
        if !detail.summary.accountId.isEmpty,
           store.accounts.contains(where: { $0.id == detail.summary.accountId }) {
            store.composeState.accountId = detail.summary.accountId
        }
        let recipient = ContactSuggestion(
            email: participant.displayAddress,
            displayName: participant.displayName ?? ""
        ).formattedRecipient
        store.composeState.to = recipient
        openWindow(id: "compose")
    }
}
