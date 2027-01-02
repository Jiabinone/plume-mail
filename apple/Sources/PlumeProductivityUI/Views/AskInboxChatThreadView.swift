import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package struct AskInboxChatThreadView: View {
    package let turns: [AskInboxChatTurn]
    package let isSubmitting: Bool
    package let isConnected: Bool
    package let localeCode: String
    package let effectiveLocale: Locale
    package let answerTitle: String
    package let noSubjectLabel: String
    package let openEmailLabel: String
    package let retrievedCountText: (Int) -> String
    package let translationStateForCitation: (UUID, String) -> AskInboxCitationTranslationState
    package let onToggleCitationTranslation: (UUID, InboxCitation) -> Void
    package let onOpenEmail: (String) -> Void
    package let onSelectFollowUp: (String) -> Void
    package let onCopySummary: (AskInboxChatTurn) -> Void
    package let onTurnIntoDraft: (AskInboxChatTurn) -> Void
    package let onNewChat: () -> Void
    package let onRetryTurn: (UUID) -> Void
    package let onStopStream: () -> Void
    package let onRemoveAppliedScopeFacet: (AskInboxScopeFilter, AskInboxScopeFacet) -> Void
    package let onClearAppliedScope: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expandedCitationsTurnIds: Set<UUID> = []
    @State private var collapsedLatestTurnIds: Set<UUID> = []
    @State private var copiedTurnId: UUID? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    package init(
        turns: [AskInboxChatTurn],
        isSubmitting: Bool,
        isConnected: Bool,
        localeCode: String,
        effectiveLocale: Locale,
        answerTitle: String,
        noSubjectLabel: String,
        openEmailLabel: String,
        retrievedCountText: @escaping (Int) -> String,
        translationStateForCitation: @escaping (UUID, String) -> AskInboxCitationTranslationState,
        onToggleCitationTranslation: @escaping (UUID, InboxCitation) -> Void,
        onOpenEmail: @escaping (String) -> Void,
        onSelectFollowUp: @escaping (String) -> Void,
        onCopySummary: @escaping (AskInboxChatTurn) -> Void,
        onTurnIntoDraft: @escaping (AskInboxChatTurn) -> Void,
        onNewChat: @escaping () -> Void,
        onRetryTurn: @escaping (UUID) -> Void,
        onStopStream: @escaping () -> Void = {},
        onRemoveAppliedScopeFacet: @escaping (AskInboxScopeFilter, AskInboxScopeFacet) -> Void,
        onClearAppliedScope: @escaping () -> Void
    ) {
        self.turns = turns
        self.isSubmitting = isSubmitting
        self.isConnected = isConnected
        self.localeCode = localeCode
        self.effectiveLocale = effectiveLocale
        self.answerTitle = answerTitle
        self.noSubjectLabel = noSubjectLabel
        self.openEmailLabel = openEmailLabel
        self.retrievedCountText = retrievedCountText
        self.translationStateForCitation = translationStateForCitation
        self.onToggleCitationTranslation = onToggleCitationTranslation
        self.onOpenEmail = onOpenEmail
        self.onSelectFollowUp = onSelectFollowUp
        self.onCopySummary = onCopySummary
        self.onTurnIntoDraft = onTurnIntoDraft
        self.onNewChat = onNewChat
        self.onRetryTurn = onRetryTurn
        self.onStopStream = onStopStream
        self.onRemoveAppliedScopeFacet = onRemoveAppliedScopeFacet
        self.onClearAppliedScope = onClearAppliedScope
    }

    package var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PlumeMetrics.space5) {
                    ForEach(Array(turns.enumerated()), id: \.element.id) { index, turn in
                        let isLatest = index == turns.count - 1
                        let priorQuestions = turns.prefix(index).map(\.question)
                        turnBlock(
                            turn: turn,
                            turnNumber: index + 1,
                            isLatest: isLatest,
                            priorQuestions: priorQuestions
                        )
                        .id(turn.id)
                    }
                }
                .padding(PlumeMetrics.space5)
            }
            .onChange(of: turns.count) { _, _ in
                scrollToLatest(proxy: proxy)
            }
            .onChange(of: turns.last?.isPending) { _, _ in
                scrollToLatest(proxy: proxy)
            }
            .onChange(of: turns.last?.isStreaming) { _, _ in
                scrollToLatest(proxy: proxy)
            }
        }
    }

    private func scrollToLatest(proxy: ScrollViewProxy) {
        guard let lastId = turns.last?.id else { return }
        if reduceMotion {
            proxy.scrollTo(lastId, anchor: .bottom)
        } else {
            withAnimation(PlumeMotion.standard) {
                proxy.scrollTo(lastId, anchor: .bottom)
            }
        }
    }

    // MARK: - Turn Block

    @ViewBuilder
    private func turnBlock(
        turn: AskInboxChatTurn,
        turnNumber: Int,
        isLatest: Bool,
        priorQuestions: [String]
    ) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            userQuestionBubble(turn: turn, turnNumber: turnNumber, isLatest: isLatest)

            answerCard(turn: turn, isLatest: isLatest)

            if !turn.citations.isEmpty {
                citationsSection(turn: turn, isLatest: isLatest)
            }

            if isLatest && turn.hasCompletedAnswer {
                let followUps = AskInboxConversationEngine.resolvedFollowUps(
                    for: turn,
                    priorQuestions: priorQuestions,
                    localeCode: localeCode
                )
                if !followUps.isEmpty {
                    followUpChipsSection(followUps)
                }
            }
        }
    }

    private func userQuestionBubble(
        turn: AskInboxChatTurn,
        turnNumber: Int,
        isLatest: Bool
    ) -> some View {
        let scopeChips = turn.appliedScope.activeFacetChips(localeCode: localeCode)

        return HStack {
            Spacer(minLength: 48)
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 6) {
                    Text(AskInboxConversationL10n.format("ask_chat.turn.badge", localeCode: localeCode, turnNumber))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))

                    Text(turn.question)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, PlumeMetrics.space3 + 2)
                .padding(.vertical, PlumeMetrics.space2 + 2)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                        .fill(palette.surfaceCardElevated)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                        .strokeBorder(palette.borderStrong, lineWidth: 1)
                )

                if !scopeChips.isEmpty {
                    appliedScopeRow(scope: turn.appliedScope, chips: scopeChips, interactive: isLatest)
                }
            }
        }
    }

    @ViewBuilder
    private func appliedScopeRow(
        scope: AskInboxScopeFilter,
        chips: [AskInboxScopeChipItem],
        interactive: Bool
    ) -> some View {
        let isDisabled = isSubmitting || !isConnected
        let helpText = AskInboxScopeL10n.string("ask_scope.chip.remove_and_rerun_help", localeCode: localeCode)

        HStack(spacing: 5) {
            ForEach(chips) { chip in
                if interactive {
                    Button {
                        onRemoveAppliedScopeFacet(scope, chip.facet)
                    } label: {
                        scopeChipLabel(chip, removable: true)
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .disabled(isDisabled)
                    .help(helpText)
                } else {
                    scopeChipLabel(chip, removable: false)
                }
            }

            if interactive && chips.count >= 2 {
                Button(action: onClearAppliedScope) {
                    Text(AskInboxScopeL10n.string("ask_scope.chip.clear_all", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isDisabled)
                .help(helpText)
            }
        }
    }

    private func scopeChipLabel(_ chip: AskInboxScopeChipItem, removable: Bool) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: chip.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(chip.label)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            if removable {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func answerCard(turn: AskInboxChatTurn, isLatest: Bool) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3 + 2,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: turn.errorMessage == nil ? palette.accentAi : palette.accentDanger
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: turn.errorMessage == nil ? "sparkles" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(turn.errorMessage == nil ? palette.accentAi : palette.accentDanger)

                    Text(answerTitle)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    if turn.isStreaming {
                        liveStreamingBadge
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    if turn.isStreaming {
                        Button(action: onStopStream) {
                            HStack(spacing: 4) {
                                Image(systemName: "stop.fill")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(palette.accentDanger)
                                Text(AskInboxStreamingL10n.string("ask_stream.action.stop", localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                            }
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.surfaceSubtle))
                            .overlay(
                                Capsule().strokeBorder(
                                    palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.30),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .help(AskInboxStreamingL10n.string("ask_stream.action.stop_help", localeCode: localeCode))
                    }

                    if turn.hasCompletedAnswer || (turn.isStreaming && turn.retrievedCount > 0) {
                        Text(retrievedCountText(turn.retrievedCount))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .overlay(
                                Capsule().strokeBorder(
                                    palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                                    lineWidth: 1
                                )
                            )
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                let hasReasoning = !turn.reasoningSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if hasReasoning || turn.isThinking {
                    AskInboxReasoningDisclosureView(
                        reasoning: turn.reasoningSummary,
                        isThinking: turn.isThinking,
                        isStreaming: turn.isStreaming,
                        localeCode: localeCode
                    )
                }

                if turn.isPending && !turn.isThinking && turn.answer.isEmpty {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        ProgressView()
                            .controlSize(.small)
                        Text(AskInboxConversationL10n.string("ask_chat.turn.thinking", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, PlumeMetrics.space1)
                } else if let errorMessage = turn.errorMessage {
                    HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                        Text(errorMessage)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button {
                            onRetryTurn(turn.id)
                        } label: {
                            Text(AskInboxConversationL10n.string("ask_chat.action.retry", localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkOnAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentPrimary)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .disabled(isSubmitting || !isConnected)
                    }
                } else if turn.isStreaming {
                    if !turn.answer.isEmpty {
                        Text(turn.answer)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .lineSpacing(3)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if !turn.isThinking {
                        HStack(spacing: PlumeMetrics.space2 + 2) {
                            ProgressView()
                                .controlSize(.small)
                            Text(AskInboxConversationL10n.string("ask_chat.turn.thinking", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .padding(.vertical, PlumeMetrics.space1)
                    }
                } else {
                    Text(turn.answer)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .lineSpacing(3)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)

                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)

                    turnActionBar(turn: turn, isLatest: isLatest)
                }
            }
        }
    }

    private var liveStreamingBadge: some View {
        HStack(spacing: 4.5) {
            Circle()
                .fill(palette.accentAi)
                .frame(width: 6, height: 6)
            Text(AskInboxStreamingL10n.string("ask_stream.status.streaming", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentAi)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(palette.accentAiSoft))
        .overlay(
            Capsule().strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                lineWidth: 1
            )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private func turnActionBar(turn: AskInboxChatTurn, isLatest: Bool) -> some View {
        let isCopied = copiedTurnId == turn.id

        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                onCopySummary(turn)
                copyFeedbackTask?.cancel()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    copiedTurnId = turn.id
                }
                copyFeedbackTask = Task {
                    try? await Task.sleep(for: .milliseconds(1600))
                    guard !Task.isCancelled else { return }
                    await MainActor.run {
                        if copiedTurnId == turn.id {
                            copiedTurnId = nil
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                    Text(
                        AskInboxConversationL10n.string(
                            isCopied ? "ask_chat.action.copied" : "ask_chat.action.copy_summary",
                            localeCode: localeCode
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                }
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            Button {
                onTurnIntoDraft(turn)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(AskInboxConversationL10n.string("ask_chat.action.to_draft", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.accentAiSoft))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(AskInboxConversationL10n.string("ask_chat.action.to_draft_help", localeCode: localeCode))

            Spacer(minLength: 0)

            if isLatest {
                Button(action: onNewChat) {
                    HStack(spacing: 4) {
                        Image(systemName: "plus.bubble")
                            .font(.system(size: 10, weight: .semibold))
                        Text(AskInboxConversationL10n.string("ask_chat.action.new_chat", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8.5)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isSubmitting)
                .help(AskInboxConversationL10n.string("ask_chat.action.new_chat_help", localeCode: localeCode))
            }
        }
    }

    // MARK: - Collapsible Citations Section

    private func isCitationsExpanded(turnId: UUID, isLatest: Bool) -> Bool {
        if isLatest {
            return !collapsedLatestTurnIds.contains(turnId)
        }
        return expandedCitationsTurnIds.contains(turnId)
    }

    private func toggleCitationsExpanded(turnId: UUID, isLatest: Bool) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if isLatest {
                if collapsedLatestTurnIds.contains(turnId) {
                    collapsedLatestTurnIds.remove(turnId)
                } else {
                    collapsedLatestTurnIds.insert(turnId)
                }
            } else {
                if expandedCitationsTurnIds.contains(turnId) {
                    expandedCitationsTurnIds.remove(turnId)
                } else {
                    expandedCitationsTurnIds.insert(turnId)
                }
            }
        }
    }

    private func citationsSection(turn: AskInboxChatTurn, isLatest: Bool) -> some View {
        let isExpanded = isCitationsExpanded(turnId: turn.id, isLatest: isLatest)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Button {
                toggleCitationsExpanded(turnId: turn.id, isLatest: isLatest)
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 10)
                    Text(
                        AskInboxConversationL10n.format(
                            "ask_chat.turn.citations_toggle",
                            localeCode: localeCode,
                            turn.citations.count
                        )
                    )
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                    Spacer(minLength: 0)

                    Text(
                        AskInboxConversationL10n.string(
                            isExpanded ? "ask_chat.turn.citations_collapse" : "ask_chat.turn.citations_expand",
                            localeCode: localeCode
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isExpanded {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(turn.citations) { citation in
                        AskInboxCitationCardView(
                            citation: citation,
                            translationState: translationStateForCitation(turn.id, citation.messageId),
                            localeCode: localeCode,
                            effectiveLocale: effectiveLocale,
                            noSubjectLabel: noSubjectLabel,
                            openEmailLabel: openEmailLabel,
                            isTranslationDisabled: !isConnected,
                            onToggleTranslation: {
                                onToggleCitationTranslation(turn.id, citation)
                            },
                            onOpenEmail: {
                                onOpenEmail(citation.messageId)
                            }
                        )
                    }
                }
            }
        }
    }

    // MARK: - Follow-Up Suggestion Chips

    private func followUpChipsSection(_ followUps: [String]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 5) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(AskInboxConversationL10n.string("ask_chat.follow_ups.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
            }

            VStack(alignment: .leading, spacing: 6) {
                ForEach(followUps, id: \.self) { prompt in
                    Button {
                        onSelectFollowUp(prompt)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                            Text(prompt)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 4)
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.surfaceCard)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.92))
                    .focusEffectDisabled()
                    .disabled(isSubmitting || !isConnected)
                }
            }
        }
    }
}
