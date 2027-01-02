import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension TriageSprintSheetView {
    // MARK: - AI Sprint Copilot Control Bar & Actions

    var copilotControlBar: some View {
        TriageSprintCopilotControlBar(
            aiCopilotEnabled: aiCopilotEnabled,
            sortMode: sortMode,
            localeCode: localeCode,
            onToggleCopilot: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    aiCopilotEnabled.toggle()
                }
            },
            onSelectSortMode: { switchSortMode(to: $0) }
        )
    }

    func aiL(_ key: String) -> String {
        TriageSprintAiL10n.string(key, localeCode: localeCode)
    }

    func switchSortMode(to mode: TriageSprintSortMode) {
        guard sortMode != mode else { return }
        sortMode = mode
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            applySortOrderIfNeeded(pinCurrent: false)
        }
        showFeedback(aiL(mode == .aiPriority ? "sprint.ai.feedback.sorted_ai" : "sprint.ai.feedback.sorted_chrono"))
    }

    func applySortOrderIfNeeded(pinCurrent: Bool) {
        guard !session.isComplete, session.currentIndex < session.queue.count else { return }
        let pinnedId = pinCurrent ? session.currentMessage?.id : nil
        let scores = sortMode == .aiPriority
            ? TriageSprintAiEngine.priorityScores(
                for: session.queue[session.currentIndex...],
                states: aiStatesByMessageId,
                vipAddresses: vipAddresses,
                pinnedCurrentId: pinnedId
            )
            : TriageSprintAiEngine.chronologicalRanks(
                candidatePool: candidatePool,
                scope: session.scope,
                vipAddresses: vipAddresses,
                pinnedCurrentId: pinnedId
            )
        session.reorderRemaining(by: scores)
    }

    func scheduleNextCardPrefetch() {
        guard aiCopilotEnabled, let next = session.nextMessage else { return }
        for (id, task) in aiPrefetchTasks where id != next.id {
            task.cancel()
            aiPrefetchTasks.removeValue(forKey: id)
        }
        if case .ready = aiStatesByMessageId[next.id] { return }
        if aiPrefetchTasks[next.id] != nil { return }
        aiPrefetchTasks[next.id] = Task {
            await ensureAiAdvice(for: next, forceRefresh: false)
            aiPrefetchTasks.removeValue(forKey: next.id)
        }
    }

    func publishAdvice(_ advice: TriageSprintAiAdvice, cacheKey: String?) async {
        if let cacheKey, let json = TriageSprintAiEngine.encodeAdvice(advice) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: json)
        }
        aiStatesByMessageId[advice.messageId] = .ready(advice)
        if sortMode == .aiPriority { applySortOrderIfNeeded(pinCurrent: true) }
    }

    func ensureAiAdvice(for message: MessageSummary, forceRefresh: Bool) async {
        let outputLang = TriageSprintAiEngine.normalizedOutputLanguage(store.settings.ai.outputLanguage, localeCode: localeCode)
        let cacheKey = TriageSprintAiEngine.cacheKey(messageId: message.id, outputLanguage: outputLang)
        let isDemo = store.isDemoMode || store.launchDemoMode

        if !forceRefresh {
            if let ready = aiStatesByMessageId[message.id]?.advice, (!ready.isDemoFallback || !store.settings.ai.enabled) { return }
            if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = TriageSprintAiEngine.decodeAdvice(from: cachedJson),
               (!cached.isDemoFallback || !store.settings.ai.enabled) {
                await publishAdvice(cached, cacheKey: nil)
                return
            }
        }

        aiStatesByMessageId[message.id] = .loading
        await loadPreviewDetailIfNeeded(for: message)
        guard !Task.isCancelled else { return }

        let bodyText = TriageSprintEngine.sanitizedPreviewBody(textBody: previewBodyById[message.id], snippet: message.snippet)
        let isVip = isMessageVip(message)
        let labelNames = store.labels.map(\.name)
        let makeDemo = {
            TriageSprintAiEngine.demoAdvice(
                for: message,
                bodyText: bodyText,
                existingLabelNames: labelNames,
                isVip: isVip,
                outputLanguage: outputLang,
                localeCode: localeCode
            )
        }

        if store.settings.ai.enabled {
            let prompt = TriageSprintAiEngine.buildTriagePrompt(
                message: message,
                bodyText: bodyText,
                existingLabelNames: labelNames,
                isVip: isVip,
                outputLanguage: outputLang,
                localeCode: localeCode
            )
            do {
                let res = try await store.client.aiDraftReply(messageId: message.id, instruction: prompt, outputLanguage: outputLang)
                guard !Task.isCancelled else { return }
                let advice = TriageSprintAiEngine.parseAdvice(raw: res.body, message: message, outputLanguage: outputLang, localeCode: localeCode)
                await publishAdvice(advice, cacheKey: cacheKey)
            } catch {
                guard !Task.isCancelled else { return }
                if isDemo { await publishAdvice(makeDemo(), cacheKey: nil) }
                else { aiStatesByMessageId[message.id] = .failed(error.localizedDescription) }
            }
        } else if isDemo {
            await publishAdvice(makeDemo(), cacheKey: cacheKey)
        } else {
            aiStatesByMessageId[message.id] = .failed(aiL("sprint.ai.not_configured"))
        }
    }

    func handleAcceptAiRecommendation(_ advice: TriageSprintAiAdvice) async {
        guard !isApplyingAction, let current = session.currentMessage, current.id == advice.messageId else { return }
        switch advice.recommendedAction {
        case .archive: await performDeckAction(.archive)
        case .markRead: await performDeckAction(.markRead)
        case .snooze: await performSnooze(preset: advice.suggestedSnoozePreset ?? .tomorrowNineAm)
        case .star: await handleToggleStar()
        case .markNeedsReply:
            isApplyingAction = true
            defer { isApplyingAction = false }
            let target = !current.needsReply
            await store.setMessagesNeedsReply([current], needsReply: target)
            session.updateCurrentMessage { $0.needsReply = target }
            showFeedback(aiL(target ? "sprint.ai.feedback.needs_reply_marked" : "sprint.ai.feedback.needs_reply_cleared"))
        case .reply:
            await openReplyCompose(for: current, aiInstruction: advice.suggestedReplyIntent, useAiStream: true)
        }
    }

    func seedReplyIntentStarterIfNeeded(instruction: String?) {
        guard let raw = instruction?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return
        }
        let existingBody = store.composeState.body
        guard !existingBody.localizedCaseInsensitiveContains(raw) else {
            store.showActionToast(aiL("sprint.ai.feedback.reply_intent_seeded"))
            return
        }
        let starterPrefix = aiL("sprint.ai.reply_intent_starter_prefix")
        let starterBlock = "\(starterPrefix)\n\(raw)"
        let trimmedLeading = existingBody.drop(while: { $0 == "\n" || $0 == "\r" })
        if trimmedLeading.isEmpty {
            store.composeState.body = starterBlock + "\n\n"
        } else {
            store.composeState.body = starterBlock + "\n\n" + String(trimmedLeading)
        }
        store.showActionToast(aiL("sprint.ai.feedback.reply_intent_seeded"))
    }

    func handleApplySuggestedLabel(_ rawName: String) async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MailLabel.isValidName(trimmed) else { return }
        let normalized = trimmed.lowercased()

        var target = store.labels.first { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized }
        if target == nil {
            let color = MailLabel.presetColors[abs(trimmed.hashValue) % MailLabel.presetColors.count]
            target = await store.upsertLabel(MailLabel(name: trimmed, color: color))
        }
        guard let label = target else {
            showFeedback(TriageSprintAiL10n.format("sprint.ai.feedback.label_unavailable", localeCode: localeCode, trimmed))
            return
        }

        var nextIds = current.labels.map(\.id)
        let removing = nextIds.firstIndex(of: label.id).map { nextIds.remove(at: $0); return true } ?? { nextIds.append(label.id); return false }()
        do {
            let updatedLabels = try await store.client.setMessageLabels(messageId: current.id, labelIds: nextIds)
            session.updateCurrentMessage { $0.labels = updatedLabels }
            if let idx = candidatePool.firstIndex(where: { $0.id == current.id }) { candidatePool[idx].labels = updatedLabels }
            await store.loadLabels()
            let key = removing ? "sprint.ai.feedback.label_removed" : "sprint.ai.feedback.label_applied"
            showFeedback(TriageSprintAiL10n.format(key, localeCode: localeCode, label.name))
        } catch {
            showFeedback(TriageSprintAiL10n.format("sprint.ai.feedback.label_unavailable", localeCode: localeCode, label.name))
        }
    }
}
