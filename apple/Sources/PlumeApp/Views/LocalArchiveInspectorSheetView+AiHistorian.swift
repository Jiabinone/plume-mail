import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeAttachmentsUI
import PlumeClient
import PlumeModels
import SwiftUI
import UniformTypeIdentifiers

extension LocalArchiveInspectorSheetView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var isAiLive: Bool {
        store.settings.ai.enabled
    }

    var currentArchiveName: String {
        archiveResult?.sourceName ?? "archive.mbox"
    }

    func aiL(_ key: String) -> String {
        LocalArchiveAiL10n.string(key, localeCode: localeCode)
    }

    func aiLf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: LocalArchiveAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    // MARK: - Toolbar & Toggle Controls

    var aiHistorianToolbarButton: some View {
        Button { openAiHistorianSheet() } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("local_archive_ai.toolbar.historian"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(filteredMessages.isEmpty)
        .opacity(filteredMessages.isEmpty ? 0.5 : 1)
        .help(aiL("local_archive_ai.toolbar.historian_help"))
    }

    func aiTranslateToggleButton(for message: LocalArchiveMessage) -> some View {
        Button {
            toggleAiDrawer(for: message)
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(aiL("local_archive_ai.detail.translate_toggle"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(showAiDrawer ? palette.inkOnAccent : palette.accentAi)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(showAiDrawer ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(aiL("local_archive_ai.detail.translate_toggle_help"))
    }

    // MARK: - Embedded Drawer & Historian Sheet Content

    func aiDrawerCard(for message: LocalArchiveMessage) -> some View {
        let key = translationCacheMapKey(for: message, lang: aiTargetLanguage)
        return LocalArchiveAiDrawerView(
            store: store,
            message: message,
            targetLanguage: $aiTargetLanguage,
            layout: $aiTranslationLayout,
            translation: aiMessageTranslations[key],
            isFromCache: aiMessageFromCache[key] ?? false,
            isLoading: isRunningMessageTranslation,
            errorMessage: aiDrawerErrorMessage,
            onRunTranslation: { runMessageTranslation(for: message, forceRefresh: false) },
            onRegenerate: { runMessageTranslation(for: message, forceRefresh: true) },
            onCopyTranslation: { copyBilingualTranslation(for: message) },
            onOpenHistorian: { openAiHistorianSheet() },
            onOpenAiSettings: { openAiSettingsPane() },
            onClose: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            },
            onExportTranslation: { format in
                exportSingleMessageTranslation(for: message, format: format)
            }
        )
    }

    var aiHistorianSheetContent: some View {
        LocalArchiveAiHistorianSheetView(
            store: store,
            archiveName: currentArchiveName,
            scopedMessages: filteredMessages,
            activeTab: $aiHistorianTab,
            targetLanguage: $aiTargetLanguage,
            dossier: aiDossier,
            dossierFromCache: aiDossierFromCache,
            isRunningDossier: isRunningHistorianDossier,
            dossierError: aiDossierErrorMessage,
            qaTurns: aiQaTurns,
            isRunningQa: isRunningQa,
            onRefreshDossier: { runHistorianDossier(forceRefresh: true) },
            onSendQuestion: { question in sendQaQuestion(question) },
            onStopQa: {
                aiQaTask?.cancel()
                aiQaTask = nil
                isRunningQa = false
            },
            onClearQa: { aiQaTurns.removeAll() },
            onJumpToMessage: { index in jumpToCitedMessage(index: index) },
            onCopyDossierMarkdown: { copyHistorianDossierMarkdown() },
            onSaveDossierMarkdown: { saveHistorianDossierMarkdown() },
            onOpenAiSettings: {
                showAiHistorianSheet = false
                openAiSettingsPane()
            }
        )
    }

    // MARK: - Lifecycle & State Handlers

    func toggleAiDrawer(for message: LocalArchiveMessage) {
        let next = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiDrawer = next
        }
        guard next else { return }
        let key = translationCacheMapKey(for: message, lang: aiTargetLanguage)
        if aiMessageTranslations[key] == nil {
            runMessageTranslation(for: message, forceRefresh: false)
        }
    }

    func openAiHistorianSheet() {
        guard !filteredMessages.isEmpty else { return }
        showAiHistorianSheet = true
        if aiDossier == nil && !isRunningHistorianDossier {
            runHistorianDossier(forceRefresh: false)
        }
    }

    func handleSelectedMessageChangeForAi() {
        aiDrawerErrorMessage = nil
        guard showAiDrawer, let msg = selectedMessage else { return }
        let key = translationCacheMapKey(for: msg, lang: aiTargetLanguage)
        if aiMessageTranslations[key] == nil {
            runMessageTranslation(for: msg, forceRefresh: false)
        }
    }

    func handleAiTargetLanguageChange() {
        aiDrawerErrorMessage = nil
        aiDossierErrorMessage = nil
        if showAiDrawer, let msg = selectedMessage {
            let key = translationCacheMapKey(for: msg, lang: aiTargetLanguage)
            if aiMessageTranslations[key] == nil {
                runMessageTranslation(for: msg, forceRefresh: false)
            }
        }
        if showAiHistorianSheet {
            aiDossier = nil
            aiDossierFromCache = false
            runHistorianDossier(forceRefresh: false)
        }
    }

    func resetHistorianForArchiveChange() {
        cancelAllAiTasks()
        aiMessageTranslations.removeAll()
        aiMessageFromCache.removeAll()
        aiDossier = nil
        aiDossierFromCache = false
        aiDossierErrorMessage = nil
        aiDrawerErrorMessage = nil
        aiQaTurns.removeAll()
    }

    func cancelAllAiTasks() {
        aiTranslationTask?.cancel()
        aiTranslationTask = nil
        aiHistorianTask?.cancel()
        aiHistorianTask = nil
        aiQaTask?.cancel()
        aiQaTask = nil
        isRunningMessageTranslation = false
        isRunningHistorianDossier = false
        isRunningQa = false
    }

    // MARK: - Single Message Instant Bilingual Translation

    func runMessageTranslation(for message: LocalArchiveMessage, forceRefresh: Bool) {
        aiTranslationTask?.cancel()
        aiDrawerErrorMessage = nil

        let lang = aiTargetLanguage
        let demo = isDemoActive
        let live = isAiLive
        let mapKey = translationCacheMapKey(for: message, lang: lang)

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: demo, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let kvKey = LocalArchiveAiEngine.translationCacheKey(
            for: message,
            targetLanguage: lang,
            glossaryFingerprint: glossaryFp
        )

        let split = LocalArchiveAiEngine.splitParagraphs(from: message)
        guard !split.paragraphs.isEmpty else {
            aiDrawerErrorMessage = aiL("local_archive_ai.error.empty_message")
            return
        }

        isRunningMessageTranslation = true
        aiTranslationTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isRunningMessageTranslation = false }
            }

            if !demo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: kvKey),
               let cached = LocalArchiveAiEngine.decodeEnvelope(cachedJson, as: LocalArchiveMessageAiTranslation.self),
               !(cached.isHeuristicFallback && live) {
                guard !Task.isCancelled else { return }
                aiMessageTranslations[mapKey] = cached
                aiMessageFromCache[mapKey] = true
                return
            }

            if demo {
                let demoResult = LocalArchiveAiEngine.demoMessageTranslation(
                    message: message,
                    targetLanguage: lang,
                    glossaryEntries: glossaryEntries
                )
                guard !Task.isCancelled else { return }
                aiMessageTranslations[mapKey] = demoResult
                aiMessageFromCache[mapKey] = false
                return
            }

            if !live {
                let local = LocalArchiveAiEngine.buildHeuristicMessageTranslation(
                    message: message,
                    targetLanguage: lang,
                    glossaryEntries: glossaryEntries
                )
                guard !Task.isCancelled else { return }
                aiMessageTranslations[mapKey] = local
                aiMessageFromCache[mapKey] = false
                return
            }

            do {
                let segmented = LocalArchiveAiEngine.encodeSegmentedBody(
                    paragraphs: split.paragraphs,
                    glossaryEntries: glossaryEntries
                )
                let subjectSrc = message.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                let rpcResult = try await store.client.aiTranslateText(
                    subject: subjectSrc,
                    body: segmented,
                    targetLanguage: lang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }

                let pairs = LocalArchiveAiEngine.parseSegmentedTranslation(
                    rpcResult.translatedBody,
                    originalParagraphs: split.paragraphs
                )
                let translatedSubj = rpcResult.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let built = LocalArchiveAiEngine.buildMessageTranslationResult(
                    message: message,
                    targetLanguage: lang,
                    translatedSubject: translatedSubj.isEmpty ? subjectSrc : translatedSubj,
                    paragraphs: pairs,
                    glossaryTermCount: glossaryEntries.count,
                    wasTruncated: split.wasTruncated,
                    isHeuristicFallback: false
                )
                aiMessageTranslations[mapKey] = built
                aiMessageFromCache[mapKey] = false

                if let encoded = LocalArchiveAiEngine.encodeEnvelope(built) {
                    try? await store.client.setTranslationCache(key: kvKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiDrawerErrorMessage = aiLf("local_archive_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Cross-Archive Historian Dossier

    func runHistorianDossier(forceRefresh: Bool) {
        let scope = filteredMessages
        guard !scope.isEmpty else { return }

        aiHistorianTask?.cancel()
        aiDossierErrorMessage = nil

        let lang = aiTargetLanguage
        let demo = isDemoActive
        let live = isAiLive
        let name = currentArchiveName
        let kvKey = LocalArchiveAiEngine.historianCacheKey(
            archiveName: name,
            messages: scope,
            targetLanguage: lang
        )

        isRunningHistorianDossier = true
        aiHistorianTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isRunningHistorianDossier = false }
            }

            if !demo && !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: kvKey),
               let cached = LocalArchiveAiEngine.decodeEnvelope(cachedJson, as: LocalArchiveHistorianDossier.self),
               !(cached.isHeuristicFallback && live) {
                guard !Task.isCancelled else { return }
                aiDossier = cached
                aiDossierFromCache = true
                return
            }

            if demo {
                let demoDossier = LocalArchiveAiEngine.demoHistorianDossier(
                    archiveName: name,
                    messages: scope,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiDossier = demoDossier
                aiDossierFromCache = false
                return
            }

            if !live {
                let local = LocalArchiveAiEngine.buildHeuristicDossier(
                    archiveName: name,
                    messages: scope,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiDossier = local
                aiDossierFromCache = false
                return
            }

            do {
                let prompt = LocalArchiveAiEngine.buildHistorianDossierPrompt(
                    archiveName: name,
                    messages: scope,
                    targetLanguage: lang
                )
                let rawResponse = try await executeArchivePrompt(
                    subject: name,
                    prompt: prompt,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }

                let parsed = LocalArchiveAiEngine.parseHistorianDossier(
                    raw: rawResponse,
                    archiveName: name,
                    messages: scope,
                    targetLanguage: lang
                )
                aiDossier = parsed
                aiDossierFromCache = false

                if !parsed.isHeuristicFallback,
                   let encoded = LocalArchiveAiEngine.encodeEnvelope(parsed) {
                    try? await store.client.setTranslationCache(key: kvKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiDossierErrorMessage = aiLf("local_archive_ai.error.generic", error.localizedDescription)
            }
        }
    }

    // MARK: - Cross-Archive Cited Q&A

    func sendQaQuestion(_ rawQuestion: String) {
        let question = rawQuestion.trimmingCharacters(in: .whitespacesAndNewlines)
        let scope = filteredMessages
        guard !question.isEmpty, !scope.isEmpty else { return }

        aiQaTask?.cancel()
        aiQaTurns.append(LocalArchiveQaTurn(role: .user, text: question))

        let lang = aiTargetLanguage
        let demo = isDemoActive
        let live = isAiLive
        let name = currentArchiveName
        let historySnapshot = aiQaTurns

        isRunningQa = true
        aiQaTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isRunningQa = false }
            }

            if demo {
                let turn = LocalArchiveAiEngine.demoQaAnswer(
                    question: question,
                    messages: scope,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiQaTurns.append(turn)
                return
            }

            if !live {
                let local = LocalArchiveAiEngine.buildHeuristicQaAnswer(
                    question: question,
                    messages: scope,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }
                aiQaTurns.append(LocalArchiveQaTurn(
                    role: .assistant,
                    text: local.answer,
                    citedMessageIndices: local.citedIndices,
                    factGuard: local.factGuard
                ))
                return
            }

            do {
                let prompt = LocalArchiveAiEngine.buildArchiveQaPrompt(
                    question: question,
                    archiveName: name,
                    messages: scope,
                    history: historySnapshot,
                    targetLanguage: lang
                )
                let raw = try await executeArchivePrompt(
                    subject: name,
                    prompt: prompt,
                    targetLanguage: lang
                )
                guard !Task.isCancelled else { return }

                let parsed = LocalArchiveAiEngine.parseArchiveQaAnswer(
                    raw: raw,
                    question: question,
                    messages: scope,
                    targetLanguage: lang
                )
                aiQaTurns.append(LocalArchiveQaTurn(
                    role: .assistant,
                    text: parsed.answer,
                    citedMessageIndices: parsed.citedIndices,
                    factGuard: parsed.factGuard
                ))
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiQaTurns.append(LocalArchiveQaTurn(
                    role: .assistant,
                    text: aiLf("local_archive_ai.error.generic", error.localizedDescription)
                ))
            }
        }
    }

    // MARK: - RPC Anchor, Citation Jump & Export Helpers

    private func executeArchivePrompt(
        subject: String,
        prompt: String,
        targetLanguage: TranslationTargetLanguage
    ) async throws -> String {
        if let anchorId = store.selectedMessageId ?? store.messages.first?.id,
           !anchorId.isEmpty {
            let reply = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLanguage.aiLanguageCode
            )
            return reply.body
        }
        let res = try await store.client.aiCompleteText(
            system: "Local Archive Intelligence Historian",
            prompt: prompt,
            scenario: "analysis",
            outputLanguage: targetLanguage.aiLanguageCode,
            responseFormat: "json"
        )
        return res.text
    }

    func jumpToCitedMessage(index: Int) {
        let scope = filteredMessages
        guard index >= 1, index <= scope.count else { return }
        let target = scope[index - 1]
        selectedMessageId = target.id
        showAiHistorianSheet = false
        setFeedback(
            aiLf("local_archive_ai.feedback.jumped_citation", Int64(index), target.displaySubject(localeCode: localeCode)),
            isError: false
        )
    }

    func copyBilingualTranslation(for message: LocalArchiveMessage) {
        let key = translationCacheMapKey(for: message, lang: aiTargetLanguage)
        guard let tr = aiMessageTranslations[key] else { return }
        var lines: [String] = ["# \(tr.translatedSubject)", ""]
        for pair in tr.paragraphs {
            lines.append("> \(pair.sourceText)")
            lines.append("")
            lines.append(pair.translatedText)
            lines.append("")
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
        setFeedback(aiL("local_archive_ai.feedback.copied_translation"), isError: false)
    }

    func exportSingleMessageTranslation(
        for message: LocalArchiveMessage,
        format: LocalArchiveSingleExportFormat
    ) {
        let key = translationCacheMapKey(for: message, lang: aiTargetLanguage)
        guard let tr = aiMessageTranslations[key] else { return }
        let content = LocalArchiveAiEngine.formatSingleMessageExport(
            message: message,
            translation: tr,
            layout: aiTranslationLayout,
            format: format,
            localeCode: localeCode
        )
        let suggestedName = LocalArchiveAiEngine.suggestedSingleMessageExportFilename(
            message: message,
            targetLanguage: tr.targetLanguage,
            format: format
        )
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = suggestedName
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    try Data(content.utf8).write(to: url, options: .atomic)
                    setFeedback(aiLf("local_archive_ai.drawer.export_saved", url.lastPathComponent), isError: false)
                } catch {
                    setFeedback(aiLf("local_archive_ai.drawer.export_failed", error.localizedDescription), isError: true)
                }
            }
        }
    }

    func copyHistorianDossierMarkdown() {
        let md = LocalArchiveAiEngine.compileMarkdownDossier(
            archiveName: currentArchiveName,
            dossier: aiDossier,
            qaTurns: aiQaTurns,
            messages: filteredMessages,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        setFeedback(aiL("local_archive_ai.feedback.copied_dossier"), isError: false)
    }

    func saveHistorianDossierMarkdown() {
        let md = LocalArchiveAiEngine.compileMarkdownDossier(
            archiveName: currentArchiveName,
            dossier: aiDossier,
            qaTurns: aiQaTurns,
            messages: filteredMessages,
            localeCode: localeCode
        )
        let stem = (currentArchiveName as NSString).deletingPathExtension
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "\(LocalArchiveParser.sanitizeFilename(stem))-historian-dossier.md"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            Task { @MainActor in
                do {
                    try Data(md.utf8).write(to: url, options: .atomic)
                    setFeedback(aiLf("local_archive_ai.feedback.saved_dossier", url.lastPathComponent), isError: false)
                } catch {
                    setFeedback(aiLf("local_archive_ai.error.generic", error.localizedDescription), isError: true)
                }
            }
        }
    }

    private func openAiSettingsPane() {
        store.selectedSettingsTab = .ai
        dismiss()
        openSettings()
    }

    private func translationCacheMapKey(
        for message: LocalArchiveMessage,
        lang: TranslationTargetLanguage
    ) -> String {
        "\(message.id)::\(lang.rawValue)"
    }
}
