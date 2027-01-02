import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Native macOS Multi-Turn Thread AI Copilot studio sheet (`820 × 620`).
struct ThreadCopilotSheetView: View {
    @Bindable var store: AppStore
    let currentMessageId: String
    let onJumpToMessage: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var turns: [ThreadCopilotTurn] = []
    @State private var inputText: String = ""
    @State var selectedLanguage: ThreadCopilotLanguageOption = .auto
    @State var isLoading: Bool = false
    @State var streamingDraftText: String = ""
    @State var isStreamingActive: Bool = false
    @State var activeStreamId: String? = nil
    @State var activeStreamToken: UUID? = nil
    @State var activeStreamStartedAt: Date? = nil
    @State var activeStreamIsDraft: Bool = false
    @State var activeStreamLanguage: ThreadCopilotLanguageOption = .auto
    @State var hydratedDetailsById: [String: MessageDetail] = [:]
    @State var isHydratingThreadBodies: Bool = false
    @State var lastError: String? = nil
    @State var lastFailedQuestion: String? = nil
    @State var lastFailedQuickAction: ThreadCopilotQuickAction? = nil
    @State var activeTask: Task<Void, Never>? = nil

    @State private var copiedTurnId: String? = nil
    @State private var appliedDraftTurnId: String? = nil
    @State private var translatingTurnId: String? = nil
    @State private var jumpedToastText: String? = nil
    @State private var toastResetTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil
    @FocusState private var isInputFocused: Bool

    var localeCode: String { store.effectiveLocaleCode }
    var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    var canConverse: Bool { isAiEnabled || isDemoActive }

    var vipAddresses: Set<String> {
        Set(store.senderPreferencesByAddress.values.filter { $0.isVip == true }.map(\.senderAddr))
    }

    var effectiveThreadId: String {
        if let tid = store.threadMessages.first?.threadId, !tid.isEmpty { return tid }
        if let tid = store.selectedDetail?.summary.threadId, !tid.isEmpty { return tid }
        return currentMessageId
    }

    private var threadSubject: String {
        (nodes.first?.subject ?? store.selectedDetail?.summary.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var anchorMessageId: String {
        nodes.contains(where: { $0.messageId == currentMessageId }) ? currentMessageId : (nodes.last?.messageId ?? currentMessageId)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            if !nodes.isEmpty {
                threadIndexStrip
                Rectangle().fill(palette.borderSubtle.opacity(0.65)).frame(height: 1)
            }
            conversationStage.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            composerBar
        }
        .frame(width: 820, height: 620).background(palette.canvasDetail)
        .overlay(alignment: .top) {
            if let toast = jumpedToastText {
                toastBanner(toast).padding(.top, 56).transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .task(id: effectiveThreadId) {
            await loadCachedConversation()
            await hydrateThreadBodiesIfNeeded()
        }
        .onDisappear {
            cancelActiveStreaming(notifyServer: true)
            activeTask?.cancel(); activeTask = nil
            toastResetTask?.cancel(); toastResetTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                let iconShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                iconShape.fill(palette.accentAiSoft)
                iconShape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.40 : 0.25), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("thread.copilot.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    headerBadge(
                        text: lf("thread.copilot.badge.messages", Int64(max(1, nodes.count))),
                        foreground: palette.inkSecondary, background: palette.surfaceCard, border: palette.borderSubtle
                    )
                    if isAiEnabled {
                        headerBadge(
                            text: l("thread.copilot.badge.live_ai"), foreground: palette.accentAi,
                            background: palette.accentAiSoft, border: palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22)
                        )
                    } else if isDemoActive {
                        headerBadge(
                            text: l("thread.copilot.badge.demo"), foreground: palette.accentPrimary,
                            background: palette.accentPrimarySoft, border: palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22)
                        )
                    }
                }
                Text(threadSubject.isEmpty ? l("thread.copilot.sheet.subtitle") : threadSubject)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            languageMenu

            if !turns.isEmpty {
                Button { clearConversation() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "trash").font(.system(size: 10.5, weight: .medium))
                        Text(l("thread.copilot.sheet.clear")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary).padding(.horizontal, 9).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
                .help(l("thread.copilot.sheet.clear_help"))
            }

            Button { dismiss() } label: {
                Text(l("thread.copilot.sheet.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    func headerBadge(text: String, foreground: Color, background: Color, border: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold)).monospacedDigit().foregroundStyle(foreground)
            .padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule().fill(background)).overlay(Capsule().strokeBorder(border, lineWidth: 0.75))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var languageMenu: some View {
        Menu {
            ForEach(ThreadCopilotLanguageOption.allCases) { option in
                Button { selectedLanguage = option; persistConversation() } label: {
                    HStack {
                        Text(option.localizedTitle(localeCode: localeCode))
                        if option == selectedLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.accentPrimary)
                Text(selectedLanguage.shortLabel(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)
        .help(l("thread.copilot.lang.menu_help"))
    }

    // MARK: - Conversation Stage

    @ViewBuilder
    private var conversationStage: some View {
        if !canConverse {
            aiSetupGuidanceView
        } else if turns.isEmpty && !isLoading {
            emptyQuickActionsStage
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(turns) { turn in
                            if turn.role == .user {
                                userTurnBubble(turn).id(turn.id)
                            } else {
                                assistantTurnCard(turn).id(turn.id)
                            }
                        }
                        if isStreamingActive {
                            streamingAssistantCard.id("copilot-streaming")
                        } else if isLoading {
                            thinkingCard.id("copilot-thinking")
                        }
                        if let err = lastError { errorBanner(err).id("copilot-error") }
                    }
                    .padding(PlumeMetrics.space4)
                }
                .onChange(of: turns.count) { _, _ in scrollToBottom(proxy: proxy) }
                .onChange(of: isLoading) { _, _ in scrollToBottom(proxy: proxy) }
                .onChange(of: isStreamingActive) { _, _ in scrollToBottom(proxy: proxy) }
                .onChange(of: streamingDraftText) { _, _ in scrollToBottom(proxy: proxy) }
            }
        }
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        let targetId = isStreamingActive
            ? "copilot-streaming"
            : (isLoading ? "copilot-thinking" : (lastError != nil ? "copilot-error" : turns.last?.id))
        guard let targetId else { return }
        PlumeMotion.perform(reduceMotion ? PlumeMotion.keyboard : PlumeMotion.snappy, reduceMotion: reduceMotion) {
            proxy.scrollTo(targetId, anchor: .bottom)
        }
    }

    private var aiSetupGuidanceView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.accentAiSoft).frame(width: 48, height: 48)
                Image(systemName: "sparkles").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            Text(l("thread.copilot.setup.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("thread.copilot.setup.subtitle"))
                .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 440)
            Button {
                store.selectedSettingsTab = .ai
                openSettings()
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 11.5, weight: .semibold))
                    Text(l("thread.copilot.setup.open_settings")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent).padding(.horizontal, 14).padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space6)
    }

    private var emptyQuickActionsStage: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("thread.copilot.hero.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l("thread.copilot.hero.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(ThreadCopilotQuickAction.allCases) { quickActionCard($0) }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func quickActionCard(_ action: ThreadCopilotQuickAction) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return Button { runQuickAction(action) } label: {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(action.isReplyDraftAction ? palette.accentPrimarySoft : palette.accentAiSoft)
                    Image(systemName: action.systemImage)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(action.isReplyDraftAction ? palette.accentPrimary : palette.accentAi)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(action.title(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Text(action.subtitle(localeCode: localeCode))
                        .font(.system(size: 11)).foregroundStyle(palette.inkSecondary).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98)).focusEffectDisabled()
    }

    // MARK: - Turn Views

    private func userTurnBubble(_ turn: ThreadCopilotTurn) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack {
            Spacer(minLength: 90)
            Text(turn.text)
                .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                .padding(.horizontal, 13).padding(.vertical, 9)
                .background(shape.fill(palette.accentPrimarySoft))
                .overlay(shape.strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1))
        }
    }

    private func assistantTurnCard(_ turn: ThreadCopilotTurn) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let altTarget = ThreadCopilotEngine.alternateTranslationTarget(for: turn.text, localeCode: localeCode)
        let isCopied = copiedTurnId == turn.id
        let isDraftApplied = appliedDraftTurnId == turn.id
        let isTranslating = translatingTurnId == turn.id

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(l("thread.copilot.turn.assistant_label")).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                headerBadge(
                    text: l(turn.isDemoFallback ? "thread.copilot.badge.demo" : "thread.copilot.badge.live_ai"),
                    foreground: turn.isDemoFallback ? palette.accentPrimary : palette.accentAi,
                    background: turn.isDemoFallback ? palette.accentPrimarySoft : palette.accentAiSoft,
                    border: (turn.isDemoFallback ? palette.accentPrimary : palette.accentAi).opacity(0.24)
                )
                if let ms = turn.latencyMs {
                    Text(formatLatency(ms)).font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(palette.inkTertiary)
                }
                Spacer(minLength: 0)
            }

            Text(turn.text)
                .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                .lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)

            if turn.isShowingTranslation, let translated = turn.translatedText, !translated.isEmpty {
                let transShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                VStack(alignment: .leading, spacing: 5) {
                    Text(lf("thread.copilot.turn.translation_badge", turn.translatedLanguage ?? altTarget.badgeLabel))
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text(translated)
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).lineSpacing(2.5).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10).background(transShape.fill(palette.surfaceSubtle))
                .overlay(transShape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }

            if !turn.citations.isEmpty { citationChipsRow(turn.citations) }
            Rectangle().fill(palette.borderSubtle.opacity(0.6)).frame(height: 1)

            HStack(spacing: 8) {
                cardActionButton(
                    icon: isCopied ? "checkmark" : "doc.on.doc",
                    title: l(isCopied ? "thread.copilot.turn.copied" : "thread.copilot.turn.copy"),
                    tint: isCopied ? palette.accentSuccess : palette.inkSecondary
                ) { copyTurnText(turn) }

                cardActionButton(
                    icon: isTranslating ? "hourglass" : "character.book.closed",
                    title: translationButtonLabel(turn: turn, altTarget: altTarget, isTranslating: isTranslating),
                    tint: turn.isShowingTranslation ? palette.accentPrimary : palette.inkSecondary,
                    disabled: isTranslating
                ) { Task { await toggleOrTranslateTurn(turn, target: altTarget) } }

                Spacer(minLength: 0)

                cardActionButton(
                    icon: isDraftApplied ? "checkmark.circle.fill" : "arrowshape.turn.up.left",
                    title: l(isDraftApplied ? "thread.copilot.turn.draft_applied" : "thread.copilot.turn.apply_draft"),
                    tint: isDraftApplied ? palette.accentSuccess : palette.accentPrimary,
                    isEmphasized: turn.isDraftSuggestion
                ) { applyAsReplyDraft(turn) }
            }
        }
        .padding(14).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func citationChipsRow(_ citations: [ThreadCopilotCitation]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("thread.copilot.turn.citations_label")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(citations) { citation in
                        Button { jumpToMessage(citation.messageId, label: "\(citation.tag) \(citation.senderName)") } label: {
                            HStack(spacing: 5) {
                                Text(citation.tag).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(palette.accentPrimary)
                                Text(citation.senderName).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                                if !citation.subject.isEmpty {
                                    Text("· \(citation.subject)").font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
                                        .lineLimit(1).frame(maxWidth: 170, alignment: .leading)
                                }
                                Image(systemName: "arrow.up.forward").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                            .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 0.75))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.95)).focusEffectDisabled()
                    }
                }
            }
        }
    }

    private func cardActionButton(
        icon: String, title: String, tint: Color, disabled: Bool = false, isEmphasized: Bool = false, action: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 11, weight: isEmphasized ? .semibold : .medium)).lineLimit(1)
            }
            .foregroundStyle(tint).padding(.horizontal, 8).padding(.vertical, 4)
            .background(shape.fill(isEmphasized ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.75)))
            .overlay(shape.strokeBorder(isEmphasized ? palette.accentPrimary.opacity(0.28) : palette.borderSubtle.opacity(0.8), lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.95)).focusEffectDisabled().disabled(disabled)
    }

    private var thinkingCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: 9) {
            ProgressView().controlSize(.small)
            Text(lf("thread.copilot.thinking", Int64(max(1, nodes.count)))).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 0)
        }
        .padding(12).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(3)
            Spacer(minLength: 0)
            if lastFailedQuestion != nil {
                Button { retryLastFailed() } label: {
                    Text(l("thread.copilot.error.retry")).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 9).padding(.vertical, 4).background(Capsule().fill(palette.accentDangerSoft))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }
        }
        .padding(11).background(shape.fill(palette.accentDangerSoft.opacity(0.6)))
        .overlay(shape.strokeBorder(palette.accentDanger.opacity(0.35), lineWidth: 1))
    }

    private func toastBanner(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "location.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(text).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(Capsule().fill(palette.surfaceFloating)).overlay(Capsule().strokeBorder(palette.borderStrong, lineWidth: 0.75))
    }

    // MARK: - Composer Bar

    private var composerBar: some View {
        VStack(spacing: 8) {
            if !turns.isEmpty && canConverse {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ThreadCopilotQuickAction.allCases) { action in
                            Button { runQuickAction(action) } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: action.systemImage).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                                    Text(action.title(localeCode: localeCode)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 3.5)
                                .background(Capsule().fill(palette.surfaceCard)).overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled().disabled(isLoading)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                TextField(l("thread.copilot.input.placeholder"), text: $inputText)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                    .focused($isInputFocused).disabled(!canConverse || isLoading).onSubmit { submitInput() }
                    .padding(.horizontal, 12).padding(.vertical, 8).background(fieldShape.fill(palette.surfaceCard))
                    .overlay(fieldShape.strokeBorder(isInputFocused ? palette.accentAi.opacity(0.65) : palette.borderSubtle, lineWidth: 1))

                let canSend = canConverse && !isLoading && !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button { submitInput() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up").font(.system(size: 11, weight: .bold))
                        Text(l("thread.copilot.input.send")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(canSend ? palette.inkOnAccent : palette.inkTertiary)
                    .padding(.horizontal, 13).padding(.vertical, 8)
                    .background(fieldShape.fill(canSend ? palette.accentPrimary : palette.surfaceCard))
                    .overlay(fieldShape.strokeBorder(canSend ? Color.clear : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(!canSend).fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.55 : 0.72))
    }

    // MARK: - Actions & Networking

    private func runQuickAction(_ action: ThreadCopilotQuickAction) {
        sendQuestion(action.promptQuestion(localeCode: localeCode), quickAction: action)
    }

    private func submitInput() {
        let trimmed = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, canConverse, !isLoading else { return }
        inputText = ""
        sendQuestion(trimmed, quickAction: nil)
    }

    private func retryLastFailed() {
        guard let q = lastFailedQuestion, !isLoading else { return }
        let action = lastFailedQuickAction
        lastError = nil
        sendQuestion(q, quickAction: action, appendUserTurn: false)
    }

    private func sendQuestion(_ question: String, quickAction: ThreadCopilotQuickAction?, appendUserTurn: Bool = true) {
        guard canConverse else { return }
        let priorHistory = turns
        if appendUserTurn {
            turns.append(ThreadCopilotTurn(role: .user, text: question, outputLanguage: selectedLanguage.rawValue))
            persistConversation()
        }
        isLoading = true; lastError = nil; lastFailedQuestion = nil; lastFailedQuickAction = nil

        let currentNodes = nodes
        let langOption = selectedLanguage
        let locale = localeCode
        let anchorId = anchorMessageId
        let isDraft = quickAction?.isReplyDraftAction == true

        let prompt = ThreadCopilotEngine.buildMultiTurnPrompt(
            nodes: currentNodes, history: priorHistory, userQuestion: question,
            outputLanguage: langOption, localeCode: locale, isReplyDraft: isDraft
        )
        runLiveStreamingTurn(
            question: question,
            quickAction: quickAction,
            priorHistory: priorHistory,
            prompt: prompt,
            currentNodes: currentNodes,
            langOption: langOption,
            locale: locale,
            anchorId: anchorId,
            isDraft: isDraft
        )
    }

    private func toggleOrTranslateTurn(
        _ turn: ThreadCopilotTurn, target: (code: String, buttonKey: String, badgeLabel: String)
    ) async {
        guard let idx = turns.firstIndex(where: { $0.id == turn.id }) else { return }
        if turns[idx].translatedText != nil {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { turns[idx].isShowingTranslation.toggle() }
            persistConversation(); return
        }
        translatingTurnId = turn.id
        defer { if translatingTurnId == turn.id { translatingTurnId = nil } }

        if !isAiEnabled {
            try? await Task.sleep(for: .milliseconds(180))
            let demoTranslated = ThreadCopilotEngine.demoAlternateTranslation(for: turn.text, targetCode: target.code)
            if let i = turns.firstIndex(where: { $0.id == turn.id }) {
                turns[i].translatedText = demoTranslated; turns[i].translatedLanguage = target.badgeLabel
                turns[i].isShowingTranslation = true; persistConversation()
            }
            return
        }
        do {
            let res = try await store.client.aiTranslateText(subject: threadSubject, body: turn.text, targetLanguage: target.code)
            if let i = turns.firstIndex(where: { $0.id == turn.id }) {
                turns[i].translatedText = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                turns[i].translatedLanguage = target.badgeLabel; turns[i].isShowingTranslation = true; persistConversation()
            }
        } catch {
            lastError = lf("thread.copilot.error.translate_failed", error.localizedDescription)
        }
    }

    private func applyAsReplyDraft(_ turn: ThreadCopilotTurn) {
        let content = (turn.isShowingTranslation ? turn.translatedText : nil) ?? turn.text
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)

        if let detail = store.selectedDetail {
            store.prepareReply(detail: detail, replyAll: false)
            let existing = store.composeState.body
            store.composeState.body = existing.hasPrefix("\n\n") ? content + existing : content + "\n\n" + existing
            openWindow(id: "compose")
        } else if let anchor = nodes.first(where: { $0.messageId == anchorMessageId }) ?? nodes.last {
            store.composeState.to = anchor.senderAddr
            store.composeState.subject = anchor.subject.lowercased().hasPrefix("re:") ? anchor.subject : "Re: \(anchor.subject)"
            store.composeState.body = content
            openWindow(id: "compose")
        }

        appliedDraftTurnId = turn.id
        scheduleReset { if appliedDraftTurnId == turn.id { appliedDraftTurnId = nil } }
    }

    private func copyTurnText(_ turn: ThreadCopilotTurn) {
        let content = (turn.isShowingTranslation ? turn.translatedText : nil) ?? turn.text
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        copiedTurnId = turn.id
        scheduleReset { if copiedTurnId == turn.id { copiedTurnId = nil } }
    }

    private func scheduleReset(_ action: @escaping @MainActor () -> Void) {
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            action()
        }
    }

    func jumpToMessage(_ messageId: String, label: String) {
        onJumpToMessage(messageId)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { jumpedToastText = lf("thread.copilot.jumped_toast", label) }
        toastResetTask?.cancel()
        toastResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { jumpedToastText = nil }
        }
    }

    private func clearConversation() {
        cancelActiveStreaming(notifyServer: true)
        activeTask?.cancel(); activeTask = nil
        isLoading = false; lastError = nil; lastFailedQuestion = nil; lastFailedQuickAction = nil
        turns = []
        persistConversation()
    }

    // MARK: - Helpers

    private func translationButtonLabel(
        turn: ThreadCopilotTurn, altTarget: (code: String, buttonKey: String, badgeLabel: String), isTranslating: Bool
    ) -> String {
        if isTranslating { return l("thread.copilot.turn.translating") }
        if turn.translatedText != nil {
            return l(turn.isShowingTranslation ? "thread.copilot.turn.hide_translation" : "thread.copilot.turn.show_translation")
        }
        return l(altTarget.buttonKey)
    }

    private func formatLatency(_ ms: Int) -> String {
        ms >= 1000
            ? lf("thread.copilot.turn.latency_sec", Double(ms) / 1000.0)
            : lf("thread.copilot.turn.latency_ms", Int64(ms))
    }

    func l(_ key: String) -> String { ThreadCopilotL10n.string(key, localeCode: localeCode) }
    func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ThreadCopilotL10n.string(key, localeCode: localeCode), arguments: args)
    }
}
