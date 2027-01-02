import AppKit
import Foundation
import Observation
import PlumeClient
import PlumeModels
import PlumeProductivityKit

@MainActor
@Observable
package final class AskInboxConversationController {
    package static let shared = AskInboxConversationController()

    package var turns: [AskInboxChatTurn] = []
    package var isSubmitting: Bool = false
    package var activeStreamId: String? = nil
    package var needsAiConfig: Bool = false
    package var citationTranslations: [AskInboxCitationKey: AskInboxCitationTranslationState] = [:]

    private var requestGeneration: UInt64 = 0
    private var lastSyncedStoreSignature: String? = nil

    package init() {}

    /// Hydrates Turn 1 when an external entry point (such as `--demo --demo-ask`) populated
    /// `store.askInboxResult` before `InboxBriefingSheet` mounted.
    package func syncExternalStoreResultIfNeeded(
        from store: AppStore,
        scopeController: AskInboxScopeController = .shared
    ) {
        guard turns.isEmpty,
              !isSubmitting,
              let result = store.askInboxResult else {
            return
        }
        let question = store.askInboxLastQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }

        let signature = "\(question)|\(result.retrievedCount)|\(result.answer.prefix(64))"
        guard signature != lastSyncedStoreSignature else { return }
        lastSyncedStoreSignature = signature

        let appliedScope = scopeController.lastAppliedScope ?? scopeController.scope.canonicalized
        let turn = AskInboxChatTurn(
            question: question,
            appliedScope: appliedScope,
            answer: result.answer,
            citations: result.citations,
            retrievedCount: result.retrievedCount,
            suggestedFollowUps: [],
            errorMessage: nil,
            timestamp: Date(),
            isPending: false
        )
        turns = [turn]
        needsAiConfig = false
    }

    package func submitQuestion(
        _ explicitQuestion: String? = nil,
        store: AppStore,
        scopeController: AskInboxScopeController = .shared
    ) async {
        guard store.isConnected else { return }
        let raw = explicitQuestion ?? store.askInboxQuestion
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        scopeController.configureDemoModeIfNeeded(
            isDemo: store.isDemoMode || store.launchDemoMode,
            localeCode: store.effectiveLocaleCode
        )
        let activeScope = scopeController.scope.canonicalized

        let historyPayloads: [AiAskHistoryTurnPayload] = turns
            .filter(\.hasCompletedAnswer)
            .suffix(4)
            .map { turn in
                AiAskHistoryTurnPayload(
                    question: turn.question,
                    answer: turn.answer,
                    citedMessageIds: turn.citations.map(\.messageId)
                )
            }

        if let prevStreamId = activeStreamId {
            AskInboxStreamHub.shared.unregister(streamId: prevStreamId)
            activeStreamId = nil
            Task {
                _ = try? await store.client.aiCancelStream(streamId: prevStreamId)
            }
        }

        store.askInboxQuestion = ""
        store.askInboxLastQuestion = trimmed
        store.askInboxError = nil
        store.askInboxNeedsAiConfig = false
        needsAiConfig = false

        let streamId = UUID().uuidString
        let pendingTurn = AskInboxChatTurn(
            question: trimmed,
            appliedScope: activeScope,
            isPending: true,
            reasoningSummary: "",
            isStreaming: true,
            isThinking: true,
            streamId: streamId
        )
        turns.append(pendingTurn)
        let pendingId = pendingTurn.id

        requestGeneration &+= 1
        let generation = requestGeneration
        activeStreamId = streamId
        isSubmitting = true
        store.isAskingInbox = true

        AskInboxStreamHub.shared.register(
            streamId: streamId,
            onAnswerDelta: { [weak self] delta in
                guard let self, generation == self.requestGeneration else { return }
                guard let idx = self.turns.firstIndex(where: { $0.id == pendingId }) else { return }
                self.turns[idx].isPending = false
                self.turns[idx].isStreaming = true
                self.turns[idx].isThinking = false
                self.turns[idx].answer.append(delta)
            },
            onReasoningDelta: { [weak self] delta in
                guard let self, generation == self.requestGeneration else { return }
                guard let idx = self.turns.firstIndex(where: { $0.id == pendingId }) else { return }
                self.turns[idx].isPending = false
                self.turns[idx].isStreaming = true
                self.turns[idx].isThinking = true
                self.turns[idx].reasoningSummary.append(delta)
            },
            onCompleted: { [weak self] result, suggestedFollowUps, reasoningSummary in
                guard let self, generation == self.requestGeneration else { return }
                if self.activeStreamId == streamId {
                    self.activeStreamId = nil
                }
                self.isSubmitting = false
                store.isAskingInbox = false

                guard let idx = self.turns.firstIndex(where: { $0.id == pendingId }) else { return }
                if let result {
                    let finalAnswer = result.answer.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !finalAnswer.isEmpty {
                        self.turns[idx].answer = finalAnswer
                    }
                    self.turns[idx].citations = result.citations
                    self.turns[idx].retrievedCount = result.retrievedCount
                }
                self.turns[idx].suggestedFollowUps = suggestedFollowUps
                if let reasoningSummary {
                    let trimmedReasoning = reasoningSummary.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedReasoning.isEmpty {
                        self.turns[idx].reasoningSummary = trimmedReasoning
                    }
                }
                self.turns[idx].errorMessage = nil
                self.turns[idx].isPending = false
                self.turns[idx].isStreaming = false
                self.turns[idx].isThinking = false
                self.turns[idx].streamId = nil

                let baseResult = AiAskInboxResult(
                    answer: self.turns[idx].answer,
                    citations: self.turns[idx].citations,
                    retrievedCount: self.turns[idx].retrievedCount
                )
                self.lastSyncedStoreSignature = "\(trimmed)|\(baseResult.retrievedCount)|\(baseResult.answer.prefix(64))"
                store.askInboxResult = baseResult
                store.askInboxError = nil
                store.askInboxNeedsAiConfig = false
                self.needsAiConfig = false

                scopeController.lastAppliedScope = activeScope
                scopeController.recordQuery(question: trimmed, scope: activeScope)
            },
            onError: { [weak self] message, canceled in
                guard let self, generation == self.requestGeneration else { return }
                if self.activeStreamId == streamId {
                    self.activeStreamId = nil
                }
                self.isSubmitting = false
                store.isAskingInbox = false

                if canceled {
                    if let idx = self.turns.firstIndex(where: { $0.id == pendingId }) {
                        self.turns[idx].isPending = false
                        self.turns[idx].isStreaming = false
                        self.turns[idx].isThinking = false
                        self.turns[idx].streamId = nil
                        self.turns[idx].errorMessage = nil
                        if self.turns[idx].answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            self.turns[idx].answer = AskInboxStreamingL10n.string(
                                "ask_stream.status.stopped",
                                localeCode: store.effectiveLocaleCode
                            )
                        }
                    }
                    return
                }

                if AiBriefingHelper.isNotConfiguredError(message) {
                    self.turns.removeAll { $0.id == pendingId }
                    self.needsAiConfig = true
                    store.askInboxNeedsAiConfig = true
                    store.askInboxError = nil
                } else if let idx = self.turns.firstIndex(where: { $0.id == pendingId }) {
                    self.turns[idx].isPending = false
                    self.turns[idx].isStreaming = false
                    self.turns[idx].isThinking = false
                    self.turns[idx].streamId = nil
                    self.turns[idx].errorMessage = message
                }
            }
        )

        do {
            let ack = try await store.client.aiAskInboxStream(
                question: trimmed,
                conversationHistory: historyPayloads,
                accountId: nil,
                locale: store.effectiveLocaleCode,
                windowHours: activeScope.rpcWindowHours,
                sender: activeScope.rpcSender,
                vipOnly: activeScope.rpcVipOnly,
                hasAttachment: activeScope.rpcHasAttachment,
                streamId: streamId
            )
            guard generation == requestGeneration else { return }
            if let idx = turns.firstIndex(where: { $0.id == pendingId }) {
                turns[idx].retrievedCount = ack.retrievedCount
            }
        } catch {
            AskInboxStreamHub.shared.unregister(streamId: streamId)
            guard generation == requestGeneration else { return }

            if Self.isUnsupportedStreamRpcError(error) {
                activeStreamId = nil
                if let idx = turns.firstIndex(where: { $0.id == pendingId }) {
                    turns[idx].isStreaming = false
                    turns[idx].isThinking = false
                    turns[idx].streamId = nil
                }
                await fallbackToSyncAsk(
                    pendingId: pendingId,
                    question: trimmed,
                    historyPayloads: historyPayloads,
                    activeScope: activeScope,
                    generation: generation,
                    store: store,
                    scopeController: scopeController
                )
                return
            }

            if activeStreamId == streamId {
                activeStreamId = nil
            }
            isSubmitting = false
            store.isAskingInbox = false

            let message = error.localizedDescription
            if AiBriefingHelper.isNotConfiguredError(message) {
                turns.removeAll { $0.id == pendingId }
                needsAiConfig = true
                store.askInboxNeedsAiConfig = true
                store.askInboxError = nil
            } else if let idx = turns.firstIndex(where: { $0.id == pendingId }) {
                turns[idx].isPending = false
                turns[idx].isStreaming = false
                turns[idx].isThinking = false
                turns[idx].streamId = nil
                turns[idx].errorMessage = message
            }
        }
    }

    package func stopActiveStream(store: AppStore) {
        guard let streamId = activeStreamId else { return }
        AskInboxStreamHub.shared.unregister(streamId: streamId)
        activeStreamId = nil
        isSubmitting = false
        store.isAskingInbox = false

        if let idx = turns.firstIndex(where: { $0.streamId == streamId }) ?? turns.lastIndex(where: \.isStreaming) {
            turns[idx].isPending = false
            turns[idx].isStreaming = false
            turns[idx].isThinking = false
            turns[idx].streamId = nil
            turns[idx].errorMessage = nil
            if turns[idx].answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                turns[idx].answer = AskInboxStreamingL10n.string(
                    "ask_stream.status.stopped",
                    localeCode: store.effectiveLocaleCode
                )
            }
        }

        Task {
            _ = try? await store.client.aiCancelStream(streamId: streamId)
        }
    }

    private func fallbackToSyncAsk(
        pendingId: UUID,
        question: String,
        historyPayloads: [AiAskHistoryTurnPayload],
        activeScope: AskInboxScopeFilter,
        generation: UInt64,
        store: AppStore,
        scopeController: AskInboxScopeController
    ) async {
        defer {
            if generation == requestGeneration {
                isSubmitting = false
                store.isAskingInbox = false
            }
        }
        do {
            let result = try await store.client.aiAskInboxConversational(
                question: question,
                conversationHistory: historyPayloads,
                accountId: nil,
                locale: store.effectiveLocaleCode,
                windowHours: activeScope.rpcWindowHours,
                sender: activeScope.rpcSender,
                vipOnly: activeScope.rpcVipOnly,
                hasAttachment: activeScope.rpcHasAttachment
            )
            guard generation == requestGeneration else { return }

            if let idx = turns.firstIndex(where: { $0.id == pendingId }) {
                turns[idx].answer = result.answer
                turns[idx].citations = result.citations
                turns[idx].retrievedCount = result.retrievedCount
                turns[idx].suggestedFollowUps = result.suggestedFollowUps
                turns[idx].errorMessage = nil
                turns[idx].isPending = false
                turns[idx].isStreaming = false
                turns[idx].isThinking = false
                turns[idx].streamId = nil
            }

            let baseResult = result.baseResult
            lastSyncedStoreSignature = "\(question)|\(baseResult.retrievedCount)|\(baseResult.answer.prefix(64))"
            store.askInboxResult = baseResult
            store.askInboxError = nil
            store.askInboxNeedsAiConfig = false
            needsAiConfig = false

            scopeController.lastAppliedScope = activeScope
            scopeController.recordQuery(question: question, scope: activeScope)
        } catch {
            guard generation == requestGeneration else { return }
            let message = error.localizedDescription
            if AiBriefingHelper.isNotConfiguredError(message) {
                turns.removeAll { $0.id == pendingId }
                needsAiConfig = true
                store.askInboxNeedsAiConfig = true
                store.askInboxError = nil
            } else if let idx = turns.firstIndex(where: { $0.id == pendingId }) {
                turns[idx].isPending = false
                turns[idx].isStreaming = false
                turns[idx].isThinking = false
                turns[idx].streamId = nil
                turns[idx].errorMessage = message
            }
        }
    }

    private static func isUnsupportedStreamRpcError(_ error: Error) -> Bool {
        if case PlumeClientError.rpc(let rpcErr) = error {
            if rpcErr.code == -32601 { return true }
            let lower = rpcErr.message.lowercased()
            return lower.contains("unknown method") || lower.contains("method not found")
        }
        let lower = error.localizedDescription.lowercased()
        return lower.contains("unknown method") || lower.contains("method not found")
    }

    package func retryTurn(
        id: UUID,
        store: AppStore,
        scopeController: AskInboxScopeController = .shared
    ) async {
        guard let idx = turns.firstIndex(where: { $0.id == id }) else { return }
        let target = turns[idx]
        turns.removeSubrange(idx...)
        scopeController.scope = target.appliedScope
        await submitQuestion(target.question, store: store, scopeController: scopeController)
    }

    package func rerunLatestTurn(
        with updatedScope: AskInboxScopeFilter,
        store: AppStore,
        scopeController: AskInboxScopeController = .shared
    ) async {
        scopeController.scope = updatedScope.canonicalized
        guard let last = turns.last else { return }
        let question = last.question
        turns.removeLast()
        await submitQuestion(question, store: store, scopeController: scopeController)
    }

    package func translationState(turnId: UUID, messageId: String) -> AskInboxCitationTranslationState {
        citationTranslations[AskInboxCitationKey(turnId: turnId, messageId: messageId)] ?? .idle
    }

    package func toggleCitationTranslation(
        turnId: UUID,
        citation: InboxCitation,
        store: AppStore
    ) async {
        let key = AskInboxCitationKey(turnId: turnId, messageId: citation.messageId)
        let current = citationTranslations[key] ?? .idle

        switch current {
        case .loading:
            return
        case .translated(let payload, let showing):
            citationTranslations[key] = .translated(payload, showingTranslated: !showing)
            return
        case .idle, .failed:
            break
        }

        citationTranslations[key] = .loading

        let target = AskInboxConversationEngine.targetLanguage(
            for: citation,
            uiLocaleCode: store.effectiveLocaleCode
        )
        let isDemo = store.isDemoMode || store.launchDemoMode
        let isAiEnabled = store.settings.ai.enabled

        if !isAiEnabled && isDemo {
            let demoPayload = AskInboxConversationEngine.demoOfflineTranslation(
                for: citation,
                targetLanguage: target
            )
            citationTranslations[key] = .translated(demoPayload, showingTranslated: true)
            return
        }

        do {
            let translated = try await store.client.aiTranslateText(
                subject: citation.subject,
                body: citation.snippet,
                targetLanguage: target.aiLanguageCode
            )
            let payload = AskInboxTranslatedCitation(
                targetLanguage: translated.targetLanguage,
                translatedSubject: translated.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines),
                translatedSnippet: translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines),
                isOfflineDemo: false
            )
            citationTranslations[key] = .translated(payload, showingTranslated: true)
        } catch {
            let message = error.localizedDescription
            if isDemo && AiBriefingHelper.isNotConfiguredError(message) {
                let demoPayload = AskInboxConversationEngine.demoOfflineTranslation(
                    for: citation,
                    targetLanguage: target
                )
                citationTranslations[key] = .translated(demoPayload, showingTranslated: true)
            } else {
                citationTranslations[key] = .failed(message)
            }
        }
    }

    package func resetConversation(store: AppStore) {
        if let prevStreamId = activeStreamId {
            AskInboxStreamHub.shared.unregister(streamId: prevStreamId)
            activeStreamId = nil
            Task {
                _ = try? await store.client.aiCancelStream(streamId: prevStreamId)
            }
        }
        requestGeneration &+= 1
        turns = []
        isSubmitting = false
        needsAiConfig = false
        citationTranslations = [:]
        lastSyncedStoreSignature = nil

        store.isAskingInbox = false
        store.askInboxResult = nil
        store.askInboxError = nil
        store.askInboxNeedsAiConfig = false
        store.askInboxQuestion = ""
    }

    package func copySummaryToPasteboard(turn: AskInboxChatTurn, localeCode: String) {
        let markdown = AskInboxConversationEngine.markdownSummary(for: turn, localeCode: localeCode)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdown, forType: .string)
    }

    package func handoffToComposeDraft(turn: AskInboxChatTurn, store: AppStore) {
        let payload = AskInboxConversationEngine.buildFollowUpDraft(
            for: turn,
            messages: store.messages,
            localeCode: store.effectiveLocaleCode
        )
        store.prepareNewCompose()
        if !payload.suggestedRecipient.isEmpty {
            store.composeState.to = payload.suggestedRecipient
        }
        store.composeState.subject = payload.subject
        let existingSignatureBlock = store.composeState.body
        if existingSignatureBlock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.composeState.body = payload.body
        } else {
            store.composeState.body = payload.body + "\n" + existingSignatureBlock
        }
        store.showBriefingSheet = false
        store.onRestoreComposeWindow?()
    }
}
