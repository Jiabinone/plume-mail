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
                let presentation = ParticipantStripPresentation(
                    total: summary.totalCount, externalCount: summary.externalCount, localeCode: localeCode
                )

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showParticipantsPopover.toggle()
                    }
                } label: {
                    ThreadParticipantStripLabel(
                        avatars: overlappingParticipantAvatars(summary.participants),
                        presentation: presentation,
                        isExpanded: showParticipantsPopover
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .help(ThreadParticipantsL10n.string("participants.strip.help", localeCode: localeCode))
                .accessibilityLabel(presentation.accessibility)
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
                .frame(minHeight: 26)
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
