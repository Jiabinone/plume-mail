import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import PlumeProductivityUI
import SwiftUI

extension InboxBriefingSheet {
    // MARK: - Ask My Inbox Tab

    var askInboxTabContent: some View {
        let scopeController = AskInboxScopeController.shared
        let conversation = AskInboxConversationController.shared
        let isBusy = conversation.isSubmitting || store.isAskingInbox

        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                askInputBar(conversation: conversation, isBusy: isBusy)

                HStack(spacing: PlumeMetrics.space2) {
                    AskInboxScopeBarView(
                        controller: scopeController,
                        localeCode: store.effectiveLocaleCode,
                        isDisabled: isBusy || !store.isConnected,
                        isDemoMode: store.isDemoMode || store.launchDemoMode,
                        messages: store.messages
                    )

                    CrossInboxMatrixTriggerButtonView(
                        store: store,
                        onOpenCompose: { openWindow(id: "compose") },
                        onOpenEmail: { id in store.openCitedMessage(id: id) }
                    )
                }

                if conversation.turns.isEmpty {
                    BriefingFlowLayout(spacing: PlumeMetrics.space2, lineSpacing: PlumeMetrics.space2) {
                        ForEach(starterPrompts, id: \.self) { prompt in
                            Button {
                                Task {
                                    await conversation.submitQuestion(
                                        prompt,
                                        store: store,
                                        scopeController: scopeController
                                    )
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundStyle(palette.accentAi)
                                    Text(prompt)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    Capsule().fill(palette.surfaceSubtle)
                                )
                                .overlay(
                                    Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                            .disabled(isBusy || !store.isConnected)
                        }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.top, PlumeMetrics.space4)
            .padding(.bottom, PlumeMetrics.space3 + 2)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if conversation.needsAiConfig || store.askInboxNeedsAiConfig {
                aiSetupCard
            } else if !conversation.turns.isEmpty {
                AskInboxChatThreadView(
                    turns: conversation.turns,
                    isSubmitting: isBusy,
                    isConnected: store.isConnected,
                    localeCode: store.effectiveLocaleCode,
                    effectiveLocale: store.effectiveLocale,
                    answerTitle: store.l("briefing.ask.answer_title"),
                    noSubjectLabel: store.l("common.no_subject"),
                    openEmailLabel: store.l("briefing.open_email"),
                    retrievedCountText: { count in
                        store.lf("briefing.ask.retrieved_count", Int64(count))
                    },
                    translationStateForCitation: { turnId, messageId in
                        conversation.translationState(turnId: turnId, messageId: messageId)
                    },
                    onToggleCitationTranslation: { turnId, citation in
                        Task {
                            await conversation.toggleCitationTranslation(
                                turnId: turnId,
                                citation: citation,
                                store: store
                            )
                        }
                    },
                    onOpenEmail: { messageId in
                        store.openCitedMessage(id: messageId)
                    },
                    onSelectFollowUp: { followUp in
                        Task {
                            await conversation.submitQuestion(
                                followUp,
                                store: store,
                                scopeController: scopeController
                            )
                        }
                    },
                    onCopySummary: { turn in
                        conversation.copySummaryToPasteboard(
                            turn: turn,
                            localeCode: store.effectiveLocaleCode
                        )
                    },
                    onTurnIntoDraft: { turn in
                        conversation.handoffToComposeDraft(turn: turn, store: store)
                    },
                    onNewChat: {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: store.shouldReduceMotion) {
                            conversation.resetConversation(store: store)
                        }
                        askFieldFocused = true
                    },
                    onRetryTurn: { turnId in
                        Task {
                            await conversation.retryTurn(
                                id: turnId,
                                store: store,
                                scopeController: scopeController
                            )
                        }
                    },
                    onStopStream: {
                        conversation.stopActiveStream(store: store)
                    },
                    onRemoveAppliedScopeFacet: { currentScope, facet in
                        let nextScope = currentScope.removing(facet)
                        Task {
                            await conversation.rerunLatestTurn(
                                with: nextScope,
                                store: store,
                                scopeController: scopeController
                            )
                        }
                    },
                    onClearAppliedScope: {
                        Task {
                            await conversation.rerunLatestTurn(
                                with: AskInboxScopeFilter(),
                                store: store,
                                scopeController: scopeController
                            )
                        }
                    }
                )
            } else {
                emptyAskInboxContent(
                    conversation: conversation,
                    scopeController: scopeController,
                    isBusy: isBusy
                )
            }
        }
        .onAppear {
            scopeController.configureDemoModeIfNeeded(
                isDemo: store.isDemoMode || store.launchDemoMode,
                localeCode: store.effectiveLocaleCode
            )
            conversation.syncExternalStoreResultIfNeeded(
                from: store,
                scopeController: scopeController
            )
        }
        .onChange(of: store.effectiveLocaleCode) { _, newLocale in
            scopeController.configureDemoModeIfNeeded(
                isDemo: store.isDemoMode || store.launchDemoMode,
                localeCode: newLocale
            )
        }
        .onChange(of: store.askInboxResult) { _, _ in
            conversation.syncExternalStoreResultIfNeeded(
                from: store,
                scopeController: scopeController
            )
        }
    }

    // MARK: - Input Bar

    private func askInputBar(
        conversation: AskInboxConversationController,
        isBusy: Bool
    ) -> some View {
        let trimmed = store.askInboxQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        let isSubmitDisabled = trimmed.isEmpty || isBusy || !store.isConnected
        let hasConversation = !conversation.turns.isEmpty
        let placeholderText = hasConversation
            ? AskInboxConversationL10n.string(
                "ask_chat.placeholder.follow_up",
                localeCode: store.effectiveLocaleCode
            )
            : store.l("briefing.ask.placeholder")

        return HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: hasConversation ? "bubble.left.and.text.bubble.right" : "magnifyingglass")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(trimmed.isEmpty ? palette.inkTertiary : palette.accentAi)

                TextField(
                    "",
                    text: $store.askInboxQuestion,
                    prompt: Text(placeholderText)
                        .foregroundStyle(palette.inkTertiary)
                )
                .textFieldStyle(.plain)
                .focusEffectDisabled()
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .focused($askFieldFocused)
                .onSubmit {
                    guard !isSubmitDisabled else { return }
                    Task {
                        await conversation.submitQuestion(store: store)
                    }
                }

                if !store.askInboxQuestion.isEmpty {
                    Button {
                        store.askInboxQuestion = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .accessibilityLabel(store.l("list.search.clear"))
                }

                if isBusy && conversation.activeStreamId != nil {
                    Button {
                        conversation.stopActiveStream(store: store)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(palette.accentDanger)
                            Text(
                                AskInboxStreamingL10n.string(
                                    "ask_stream.action.stop",
                                    localeCode: store.effectiveLocaleCode
                                )
                            )
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                                .strokeBorder(
                                    palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.30),
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .help(
                        AskInboxStreamingL10n.string(
                            "ask_stream.action.stop_help",
                            localeCode: store.effectiveLocaleCode
                        )
                    )
                } else {
                    Button {
                        Task {
                            await conversation.submitQuestion(store: store)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            if isBusy {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.7)
                                    .frame(width: 12, height: 12)
                            } else {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 10.5, weight: .bold))
                            }
                            Text(store.l("briefing.ask.submit"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(isSubmitDisabled ? palette.inkSecondary : palette.inkOnAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                                .fill(isSubmitDisabled ? palette.surfaceSubtle : palette.accentPrimary)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                                .strokeBorder(isSubmitDisabled ? palette.borderStrong : Color.clear, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .disabled(isSubmitDisabled)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, PlumeMetrics.space3 + 2)
            .padding(.vertical, PlumeMetrics.space2 + 1)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(palette.borderStrong, lineWidth: 1)
            )

            if hasConversation {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: store.shouldReduceMotion) {
                        conversation.resetConversation(store: store)
                    }
                    askFieldFocused = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus.bubble")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(
                            AskInboxConversationL10n.string(
                                "ask_chat.action.new_chat",
                                localeCode: store.effectiveLocaleCode
                            )
                        )
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .strokeBorder(palette.borderStrong, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isBusy)
                .fixedSize(horizontal: true, vertical: false)
                .help(
                    AskInboxConversationL10n.string(
                        "ask_chat.action.new_chat_help",
                        localeCode: store.effectiveLocaleCode
                    )
                )
            }
        }
    }

    // MARK: - Empty State & Recent Questions

    private func emptyAskInboxContent(
        conversation: AskInboxConversationController,
        scopeController: AskInboxScopeController,
        isBusy: Bool
    ) -> some View {
        ScrollView {
            VStack(spacing: PlumeMetrics.space4) {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(palette.accentAiSoft)
                        Image(systemName: "text.magnifyingglass")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    .frame(width: 42, height: 42)

                    Text(store.l("briefing.ask.empty.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Text(store.l("briefing.ask.empty.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, scopeController.recentQuestions.isEmpty ? PlumeMetrics.space8 : PlumeMetrics.space2)

                if !scopeController.recentQuestions.isEmpty {
                    recentQuestionsSection(
                        scopeController.recentQuestions,
                        conversation: conversation,
                        scopeController: scopeController,
                        isBusy: isBusy
                    )
                }
            }
            .padding(PlumeMetrics.space5)
        }
    }

    private func recentQuestionsSection(
        _ entries: [AskInboxHistoryEntry],
        conversation: AskInboxConversationController,
        scopeController: AskInboxScopeController,
        isBusy: Bool
    ) -> some View {
        let localeCode = store.effectiveLocaleCode

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(AskInboxScopeL10n.string("ask_scope.history.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Text("\(entries.count)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 0)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: store.shouldReduceMotion) {
                        scopeController.clearHistory()
                    }
                } label: {
                    Text(AskInboxScopeL10n.string("ask_scope.history.clear", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(AskInboxScopeL10n.string("ask_scope.history.clear_help", localeCode: localeCode))
            }

            VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
                ForEach(entries) { entry in
                    recentQuestionRow(
                        entry,
                        localeCode: localeCode,
                        conversation: conversation,
                        scopeController: scopeController,
                        isBusy: isBusy
                    )
                }
            }
        }
    }

    private func recentQuestionRow(
        _ entry: AskInboxHistoryEntry,
        localeCode: String,
        conversation: AskInboxConversationController,
        scopeController: AskInboxScopeController,
        isBusy: Bool
    ) -> some View {
        let scopeSummary = entry.scope.summaryText(localeCode: localeCode)
        let scopeLabel = scopeSummary ?? AskInboxScopeL10n.string("ask_scope.history.all_inbox", localeCode: localeCode)
        let hasScope = scopeSummary != nil

        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: store.shouldReduceMotion) {
                    scopeController.applyHistoryEntry(entry)
                }
                Task {
                    await conversation.submitQuestion(
                        entry.question,
                        store: store,
                        scopeController: scopeController
                    )
                }
            } label: {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    Text(entry.question)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(scopeLabel)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(hasScope ? palette.inkPrimary : palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(hasScope ? palette.accentAiSoft : palette.surfaceSubtle))
                        .overlay(
                            Capsule().strokeBorder(
                                hasScope
                                    ? palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22)
                                    : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                        .frame(maxWidth: 240, alignment: .trailing)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.92))
            .focusEffectDisabled()
            .disabled(isBusy || !store.isConnected)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: store.shouldReduceMotion) {
                    scopeController.removeHistoryEntry(id: entry.id)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(AskInboxScopeL10n.string("ask_scope.history.remove_help", localeCode: localeCode))
            .accessibilityLabel(AskInboxScopeL10n.string("ask_scope.history.remove_help", localeCode: localeCode))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }
}

// MARK: - Wrapping Flow Layout for Starter Prompt Pills

private struct BriefingFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var totalWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
            totalWidth = max(totalWidth, currentX - spacing)
        }

        return CGSize(
            width: maxWidth.isFinite ? maxWidth : totalWidth,
            height: currentY + lineHeight
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + lineSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            currentX += size.width + spacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
