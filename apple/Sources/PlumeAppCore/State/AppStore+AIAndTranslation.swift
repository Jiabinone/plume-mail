import AppKit
import Foundation
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package extension AppStore {
    // MARK: - Translation (System Offline + AI)

    var defaultTranslationTarget: TranslationTargetLanguage {
        effectiveLocaleCode == "zh-Hans" ? .zhHans : .en
    }

    func setPreferredTranslationEngine(_ engine: TranslationEngine) {
        preferredTranslationEngine = engine
        UserDefaults.standard.set(engine.rawValue, forKey: "plume.translationEngine")
    }

    func setAutoTranslateForeignEmails(_ enabled: Bool) {
        autoTranslateForeignEmails = enabled
        UserDefaults.standard.set(enabled, forKey: "plume.autoTranslateForeignEmails")
    }

    func setComposeTranslateLocalOnly(_ enabled: Bool) {
        composeTranslateLocalOnly = enabled
        UserDefaults.standard.set(enabled, forKey: "plume.composeTranslateLocalOnly")
    }

    func setComposeCloudTranslateConfirmed(_ confirmed: Bool) {
        composeCloudTranslateConfirmed = confirmed
        UserDefaults.standard.set(confirmed, forKey: "plume.composeCloudTranslateConfirmed")
    }

    func requestTranslation(
        for detail: MessageDetail,
        target: TranslationTargetLanguage? = nil,
        engine: TranslationEngine? = nil,
        toneOverride: TranslationTone? = nil,
        forceRefresh: Bool = false
    ) async {
        let paragraphs = EmailTranslationHelper.extractParagraphs(
            textBody: detail.textBody,
            fallbackHTML: detail.sanitizedHtml ?? detail.htmlBody
        )
        let resolvedEngine = engine ?? preferredTranslationEngine
        let htmlDocument: PreparedHtmlTranslation?
        if let sanitized = detail.sanitizedHtml,
           !sanitized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let prepared = EmailHtmlTranslator.prepare(html: sanitized)
            htmlDocument = prepared.hasTranslatableContent ? prepared : nil
        } else {
            htmlDocument = nil
        }

        let detectionSample: String
        if let htmlDocument, !htmlDocument.uniqueTexts.isEmpty {
            detectionSample = detail.summary.subject + "\n" + htmlDocument.uniqueTexts.prefix(12).joined(separator: "\n")
        } else if !paragraphs.isEmpty {
            detectionSample = detail.summary.subject + "\n" + paragraphs.prefix(8).joined(separator: "\n")
        } else {
            detectionSample = detail.summary.subject + "\n" + detail.textBody
        }

        let detectedSourceId = EmailTranslationHelper.detectSourceLanguageIdentifier(for: detectionSample)
        SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(
            isDemo: isDemoMode || launchDemoMode,
            localeCode: effectiveLocaleCode
        )
        let senderProfile = SenderLanguageProfileStore.shared.profile(for: detail.summary.from.address)
        let resolvedTarget: TranslationTargetLanguage = {
            if let target {
                return target
            }
            if let profileTarget = senderProfile.resolvedTargetLanguage {
                let matchesSource: Bool = {
                    guard let src = detectedSourceId else { return false }
                    if src == profileTarget.rawValue { return true }
                    return src.hasPrefix("zh-") && profileTarget.rawValue.hasPrefix("zh-")
                }()
                if !matchesSource {
                    return profileTarget
                }
            }
            return EmailTranslationHelper.smartTargetLanguage(
                for: detectionSample,
                preferredDefault: defaultTranslationTarget
            )
        }()
        let effectiveTone = toneOverride
            ?? senderProfile.translationTone.mappedTranslationTone
            ?? activeTranslationTone
        let explicitSourceId: String? = {
            guard let src = detectedSourceId else { return nil }
            // Avoid passing source == target into Apple's TranslationSession
            if src == resolvedTarget.rawValue { return nil }
            if src.hasPrefix("zh-") && resolvedTarget.rawValue.hasPrefix("zh-") { return nil }
            return src
        }()

        if manuallyDismissedTranslationMessageId == detail.summary.id {
            manuallyDismissedTranslationMessageId = nil
        }
        showTranslationBar = true
        if translationDisplayMode == .original {
            translationDisplayMode = .translated
        }
        activeTranslationTarget = resolvedTarget
        activeTranslationEngine = resolvedEngine
        activeTranslationTone = effectiveTone
        translationError = nil

        let cacheKey = translationCacheKey(
            messageId: detail.summary.id,
            engine: resolvedEngine,
            target: resolvedTarget,
            tone: effectiveTone
        )
        if !forceRefresh {
            if let cached = translationCache.value(forKey: cacheKey) {
                cancelActiveTranslateStream()
                activeTranslation = cached
                translationLoading = false
                return
            }

            // Check persistent SQLite translation cache before invoking Apple Translation or AI API
            if let persistedJson = try? await client.getTranslationCache(key: cacheKey),
               let data = persistedJson.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(EmailTranslationResult.self, from: data) {
                guard selectedMessageId == detail.summary.id else { return }
                cancelActiveTranslateStream()
                translationCache[cacheKey] = decoded
                activeTranslation = decoded
                translationLoading = false
                return
            }
        }

        let subjectTrimmed = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if paragraphs.isEmpty && htmlDocument == nil && subjectTrimmed.isEmpty {
            translationLoading = false
            translationError = l("translation.empty_content")
            return
        }

        if resolvedEngine == .system {
            cancelActiveTranslateStream()
            translationLoading = true
            pendingSystemTranslation = PendingSystemTranslation(
                messageId: detail.summary.id,
                subject: detail.summary.subject,
                paragraphs: paragraphs,
                htmlDocument: htmlDocument,
                sourceLanguageIdentifier: explicitSourceId,
                target: resolvedTarget
            )
            systemTranslationRequestNonce += 1
        } else {
            await startStreamingAiTranslation(
                for: detail,
                paragraphs: paragraphs,
                htmlDocument: htmlDocument,
                detectedSourceId: detectedSourceId,
                target: resolvedTarget,
                cacheKey: cacheKey,
                forceRefresh: forceRefresh,
                tone: effectiveTone
            )
        }
    }

    func completeSystemTranslation(_ result: EmailTranslationResult) {
        let cacheKey = "\(result.messageId)|\(result.engine.rawValue)|\(result.targetLanguage.rawValue)"
        translationCache[cacheKey] = result
        persistTranslationCache(key: cacheKey, result: result)
        guard selectedMessageId == result.messageId else { return }
        activeTranslation = result
        translationLoading = false
        translationError = nil
        pendingSystemTranslation = nil
    }

    func persistTranslationCache(key: String, result: EmailTranslationResult) {
        guard let data = try? JSONEncoder().encode(result),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        Task { [client] in
            try? await client.setTranslationCache(key: key, contentJson: json)
        }
    }

    func failSystemTranslation(messageId: String, message: String) {
        guard selectedMessageId == messageId else { return }
        translationLoading = false
        translationError = message
        pendingSystemTranslation = nil
    }

    func dismissTranslation() {
        cancelActiveTranslateStream()
        manuallyDismissedTranslationMessageId = selectedMessageId
        showTranslationGlossarySheet = false
        showTranslationBar = false
        translationDisplayMode = .original
        translationLoading = false
        translationError = nil
        pendingSystemTranslation = nil
    }

    // MARK: - AI Actions

    func setAiOutputLanguage(_ lang: AiOutputLanguage) async {
        settings.ai.outputLanguage = lang.rawValue
        do {
            settings = try await client.updateSettings(settings)
        } catch {
            showError(error.localizedDescription)
        }
    }

    func cancelActiveSummaryStream() {
        guard let streamId = activeSummaryStreamId else { return }
        activeSummaryStreamId = nil
        aiLoading = false
        ReaderAiStreamReasoningHub.shared.cancelSummaryStream(streamId: streamId)
        Task { [client] in
            _ = try? await client.aiCancelStream(streamId: streamId)
        }
    }

    func cancelActiveDraftStream() {
        guard let streamId = activeDraftStreamId else { return }
        activeDraftStreamId = nil
        ReaderAiStreamReasoningHub.shared.cancelDraftStream(streamId: streamId)
        Task { [client] in
            _ = try? await client.aiCancelStream(streamId: streamId)
        }
    }

    func cancelComposePolishStream() {
        guard let streamId = activePolishStreamId else { return }
        activePolishStreamId = nil
        Task { [client] in
            _ = try? await client.aiCancelStream(streamId: streamId)
        }
    }

    func clearComposePolishState() {
        cancelComposePolishStream()
        polishStreamRawText = ""
        polishPreviewSubject = nil
        polishPreviewBody = ""
        polishPreservedSignatureBlock = ""
        polishPreviewVisible = false
        polishStreamError = nil
    }

    func startComposePolish(style: ComposePolishStyle, includeSubject: Bool) async {
        cancelComposePolishStream()
        let subject = composeState.subject
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            composeState.body,
            signature: activeComposeSignature
        )
        let editableBody = split.editableBody
        let shouldPolishSubject = includeSubject && !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasBody = !editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasBody || shouldPolishSubject else {
            polishPreviewVisible = true
            polishPreviewSubject = nil
            polishPreviewBody = ""
            polishPreservedSignatureBlock = ""
            polishStreamError = l("compose.polish.error.empty")
            return
        }

        let streamId = UUID().uuidString
        activePolishStreamId = streamId
        polishStreamRawText = ""
        polishStreamStyle = style
        polishStreamIncludeSubject = shouldPolishSubject
        polishStreamIsLocalAI = settings.ai.isLocalEndpoint
        polishStreamEndpointHost = settings.ai.endpointDisplayHost
        polishPreviewSubject = nil
        polishPreviewBody = ""
        polishPreservedSignatureBlock = split.trailingSignatureBlock
        polishPreviewVisible = true
        polishStreamError = nil

        do {
            let res = try await client.aiPolishTextStream(
                subject: shouldPolishSubject ? subject : "",
                body: editableBody,
                style: style,
                includeSubject: shouldPolishSubject,
                streamId: streamId
            )
            guard activePolishStreamId == streamId else { return }
            if res.streamId != streamId {
                activePolishStreamId = res.streamId
            }
        } catch {
            guard activePolishStreamId == streamId else { return }
            activePolishStreamId = nil
            polishStreamError = error.localizedDescription
        }
    }

    func applyComposePolishPreview() {
        if let polishedSubj = polishPreviewSubject,
           !polishedSubj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            composeState.subject = polishedSubj
        }
        if !polishPreviewBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            composeState.body = ComposeSignatureHelper.applyPolishedBody(
                polishPreviewBody,
                toCurrentBody: composeState.body,
                activeSignature: activeComposeSignature
            )
        }
        clearComposePolishState()
    }

    func notifyUserEditedDraftBody() {
        guard activeDraftStreamId != nil else { return }
        draftStreamYieldedToUser = true
        cancelActiveDraftStream()
    }

    func runAiSummarize(expectedMessageId: String? = nil) async {
        guard let mid = expectedMessageId ?? selectedMessageId else { return }
        cancelActiveSummaryStream()
        let streamId = UUID().uuidString
        activeSummaryStreamId = streamId
        ReaderAiStreamReasoningHub.shared.beginSummaryStream(streamId: streamId, messageId: mid)
        streamingSummaryRawText = ""
        aiSummary = nil
        aiError = nil
        aiLoading = true
        do {
            let res = try await client.aiSummarizeStream(
                messageId: mid,
                outputLanguage: settings.ai.outputLanguage,
                streamId: streamId
            )
            guard activeSummaryStreamId == streamId, selectedMessageId == mid else { return }
            if let cached = res.cached {
                ReaderAiStreamReasoningHub.shared.finishSummaryStream(streamId: streamId, messageId: mid)
                activeSummaryStreamId = nil
                aiSummary = cached
                aiLoading = false
            } else if res.streamId != streamId {
                ReaderAiStreamReasoningHub.shared.rebindSummaryStream(
                    oldStreamId: streamId,
                    newStreamId: res.streamId,
                    messageId: mid
                )
                activeSummaryStreamId = res.streamId
            }
        } catch {
            guard activeSummaryStreamId == streamId, selectedMessageId == mid else { return }
            ReaderAiStreamReasoningHub.shared.finishSummaryStream(streamId: streamId, messageId: mid)
            activeSummaryStreamId = nil
            aiError = error.localizedDescription
            aiLoading = false
        }
    }

    func startAiDraftReplyStream(detail: MessageDetail, instruction: String? = nil) async {
        cancelActiveDraftStream()
        let trimmed = instruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedInstruction = (trimmed?.isEmpty == false) ? trimmed : nil
        let replySubject = detail.summary.subject.lowercased().hasPrefix("re:")
            ? detail.summary.subject
            : "Re: \(detail.summary.subject)"
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let streamId = UUID().uuidString
        activeDraftStreamId = streamId
        ReaderAiStreamReasoningHub.shared.beginDraftStream(streamId: streamId, messageId: detail.summary.id)
        draftStreamYieldedToUser = false
        lastStreamedDraftBody = ""
        draftStreamError = nil
        lastDraftStreamRequest = (detail: detail, instruction: normalizedInstruction)
        aiError = nil
        lastComposeError = nil

        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: detail.summary.from.address,
            subject: replySubject,
            body: "",
            inReplyTo: detail.summary.messageIdHeader,
            suggestedTranslateLanguage: detectedLanguage
        )
        onRestoreComposeWindow?()

        do {
            let res = try await client.aiDraftReplyStream(
                messageId: detail.summary.id,
                instruction: normalizedInstruction,
                outputLanguage: settings.ai.outputLanguage,
                streamId: streamId
            )
            guard activeDraftStreamId == streamId else { return }
            if res.streamId != streamId {
                ReaderAiStreamReasoningHub.shared.rebindDraftStream(
                    oldStreamId: streamId,
                    newStreamId: res.streamId,
                    messageId: detail.summary.id
                )
                activeDraftStreamId = res.streamId
            }
            if !res.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               composeState.subject == replySubject {
                composeState.subject = res.subject
            }
        } catch {
            guard activeDraftStreamId == streamId else { return }
            ReaderAiStreamReasoningHub.shared.finishDraftStream(
                streamId: streamId,
                messageId: detail.summary.id
            )
            activeDraftStreamId = nil
            draftStreamError = error.localizedDescription
            aiError = error.localizedDescription
            showError(error.localizedDescription)
        }
    }

    func retryLastDraftReplyStream() async {
        guard let req = lastDraftStreamRequest else { return }
        await startAiDraftReplyStream(detail: req.detail, instruction: req.instruction)
    }

    func runAiTodos() async {
        guard let mid = selectedMessageId else { return }
        aiLoading = true
        aiError = nil
        do {
            let res = try await client.aiExtractTodos(
                messageId: mid,
                outputLanguage: settings.ai.outputLanguage
            )
            guard selectedMessageId == mid else { return }
            aiTodos = res
            aiLoading = false
        } catch {
            guard selectedMessageId == mid else { return }
            aiError = error.localizedDescription
            aiLoading = false
        }
    }

    func runAiDraftReply(instruction: String? = nil) async -> AiDraftReplyResult? {
        guard let mid = selectedMessageId else { return nil }
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        let trimmed = instruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedInstruction = (trimmed?.isEmpty == false) ? trimmed : nil
        do {
            return try await client.aiDraftReply(
                messageId: mid,
                instruction: normalizedInstruction,
                outputLanguage: settings.ai.outputLanguage
            )
        } catch {
            aiError = error.localizedDescription
            return nil
        }
    }

    // MARK: - Reading Shortcuts (Translation & AI)

    func handleTranslateCycleShortcut() {
        guard let detail = selectedDetail else { return }
        if !showTranslationBar {
            Task { await requestTranslation(for: detail) }
            return
        }
        if activeTranslation?.messageId == detail.summary.id {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                translationDisplayMode = translationDisplayMode.nextCycledMode
            }
        } else if !translationLoading {
            Task { await requestTranslation(for: detail) }
        }
    }

    func triggerAiSummarizeShortcut() {
        guard selectedDetail != nil, !aiLoading else { return }
        PlumeMotion.perform(PlumeMotion.keyboard) {
            showAiPanel = true
        }
        Task { await runAiSummarize() }
    }

    func triggerAiTodosShortcut() {
        guard selectedDetail != nil, !aiLoading else { return }
        PlumeMotion.perform(PlumeMotion.keyboard) {
            showAiPanel = true
        }
        Task { await runAiTodos() }
    }

    func triggerAiDraftReplyShortcut(instruction: String? = nil) {
        guard let detail = selectedDetail else { return }
        Task {
            await startAiDraftReplyStream(detail: detail, instruction: instruction)
        }
    }

    @discardableResult
    func handleEscapeShortcut() -> Bool {
        if showShortcutsSheet {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                showShortcutsSheet = false
            }
            return true
        }
        if isStreamingSummary {
            cancelActiveSummaryStream()
            return true
        }
        if isStreamingTranslation {
            cancelActiveTranslateStream()
            return true
        }
        if showAiPanel {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                showAiPanel = false
            }
            return true
        }
        if showTranslationBar {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                dismissTranslation()
            }
            return true
        }
        return false
    }

    // MARK: - Daily Briefing & Ask My Inbox

    func openBriefingSheet(mode: BriefingDrawerMode = .briefing) {
        AskInboxScopeController.shared.configureDemoModeIfNeeded(
            isDemo: isDemoMode || launchDemoMode,
            localeCode: effectiveLocaleCode
        )
        briefingMode = mode
        briefingNeedsAiConfig = false
        askInboxNeedsAiConfig = false
        showBriefingSheet = true
    }

    func loadDailyBriefing(forceRefresh: Bool = false) async {
        guard isConnected else { return }
        briefingGeneration &+= 1
        let generation = briefingGeneration
        isLoadingBriefing = true
        briefingError = nil
        briefingNeedsAiConfig = false
        defer {
            if generation == briefingGeneration {
                isLoadingBriefing = false
            }
        }

        do {
            let result = try await client.aiDailyBriefing(
                locale: effectiveLocaleCode,
                windowHours: briefingWindowHours,
                forceRefresh: forceRefresh
            )
            guard generation == briefingGeneration else { return }
            dailyBriefing = result
            briefingError = nil
            briefingNeedsAiConfig = false
        } catch {
            guard generation == briefingGeneration else { return }
            let message = error.localizedDescription
            if AiBriefingHelper.isNotConfiguredError(message) {
                briefingNeedsAiConfig = true
                briefingError = nil
            } else {
                briefingError = message
            }
        }
    }

    func submitAskInbox(question: String? = nil) async {
        guard isConnected else { return }
        guard let trimmed = AiBriefingHelper.resolveAskQuestion(
            explicit: question,
            currentInput: askInboxQuestion,
            lastQuestion: askInboxLastQuestion
        ) else {
            return
        }

        let scopeController = AskInboxScopeController.shared
        scopeController.configureDemoModeIfNeeded(
            isDemo: isDemoMode || launchDemoMode,
            localeCode: effectiveLocaleCode
        )
        let activeScope = scopeController.scope.canonicalized

        askInboxQuestion = trimmed
        askInboxLastQuestion = trimmed
        askInboxGeneration &+= 1
        let generation = askInboxGeneration
        isAskingInbox = true
        askInboxError = nil
        askInboxNeedsAiConfig = false
        defer {
            if generation == askInboxGeneration {
                isAskingInbox = false
            }
        }

        do {
            let result = try await client.aiAskInbox(
                question: trimmed,
                accountId: nil,
                locale: effectiveLocaleCode,
                windowHours: activeScope.rpcWindowHours,
                sender: activeScope.rpcSender,
                vipOnly: activeScope.rpcVipOnly,
                hasAttachment: activeScope.rpcHasAttachment
            )
            guard generation == askInboxGeneration else { return }
            askInboxResult = result
            askInboxError = nil
            askInboxNeedsAiConfig = false
            scopeController.lastAppliedScope = activeScope
            scopeController.recordQuery(question: trimmed, scope: activeScope)
        } catch {
            guard generation == askInboxGeneration else { return }
            let message = error.localizedDescription
            if AiBriefingHelper.isNotConfiguredError(message) {
                askInboxNeedsAiConfig = true
                askInboxError = nil
            } else {
                askInboxError = message
            }
        }
    }

    func openCitedMessage(id: String) {
        showBriefingSheet = false
        Task {
            await openMessageById(id)
        }
    }
}
