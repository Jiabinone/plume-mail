import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension EmailActionTasksCardView {
    // MARK: - Copilot State Helpers

    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    var isAiLive: Bool {
        store.settings.ai.enabled
    }

    var nativeAiLanguage: EmailTaskAiLanguage {
        EmailTaskAiLanguage.from(code: localeCode)
    }

    // MARK: - Header Trigger & Slots

    var aiHeaderButton: some View {
        let title = EmailActionTasksAiL10n.string("action_tasks_ai.button.trigger", localeCode: localeCode)
        let shortTitle = EmailActionTasksAiL10n.string("action_tasks_ai.button.trigger_short", localeCode: localeCode)
        return ViewThatFits(in: .horizontal) {
            PlumeSubtlePillButton(
                title: title,
                systemImage: "sparkles",
                prominentTint: showAiDrawer ? palette.accentAi : nil,
                horizontalPadding: 8,
                isLoading: isAnalyzingAi
            ) {
                toggleAiDrawer()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: shortTitle,
                systemImage: "sparkles",
                prominentTint: showAiDrawer ? palette.accentAi : nil,
                horizontalPadding: 7,
                isLoading: isAnalyzingAi
            ) {
                toggleAiDrawer()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "sparkles",
                isActive: showAiDrawer,
                activeTint: palette.accentAi,
                size: 22,
                iconSize: 10.5,
                helpText: title,
                accessibilityLabelText: title
            ) {
                toggleAiDrawer()
            }
        }
    }

    @ViewBuilder
    var aiActionTasksDrawerSection: some View {
        if showAiDrawer {
            EmailActionTasksAiDrawerView(
                analysis: aiAnalysis,
                isLoading: isAnalyzingAi,
                errorMessage: aiErrorMessage,
                statusMessage: aiStatusMessage,
                isAiEnabled: isAiLive,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                titleFormat: $aiTitleFormat,
                onRefresh: {
                    Task { await runActionTasksAiAnalysis(forceRefresh: true) }
                },
                onAdoptItem: { item in
                    adoptAiTask(item)
                },
                onAdoptAllNew: {
                    adoptAllNewAiTasks()
                },
                onOpenStudio: {
                    showActionTasksAiStudio = true
                    if aiAnalysis == nil && !isAnalyzingAi {
                        Task { await runActionTasksAiAnalysis(forceRefresh: false) }
                    }
                },
                onOpenSettings: {
                    store.selectedSettingsTab = .ai
                    openSettings()
                },
                onClose: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAiDrawer = false
                    }
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    var aiStudioSheetContent: some View {
        let ctx = resolveEmailContext()
        return EmailActionTasksAiStudioSheetView(
            messageSubject: ctx.subject,
            senderName: ctx.senderName,
            analysis: aiAnalysis,
            replyDraft: aiReplyDraft,
            isAnalyzing: isAnalyzingAi,
            isGeneratingReply: isGeneratingAiReply,
            errorMessage: aiErrorMessage,
            statusMessage: aiStatusMessage,
            isAiEnabled: isAiLive,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            titleFormat: $aiTitleFormat,
            onRefreshAnalysis: {
                Task { await runActionTasksAiAnalysis(forceRefresh: true) }
            },
            onAdoptItem: { item in
                adoptAiTask(item)
            },
            onAdoptAllNew: {
                adoptAllNewAiTasks()
            },
            onCopyBilingualMarkdown: {
                copyBilingualMarkdownBrief()
            },
            onGenerateReply: { mode, language, tone, delegateName, customNote, forceRefresh in
                Task {
                    await generateBilingualReply(
                        mode: mode,
                        language: language,
                        tone: tone,
                        delegateName: delegateName,
                        customNote: customNote,
                        forceRefresh: forceRefresh
                    )
                }
            },
            onCopyReplyDraft: { draft in
                let fullText = "\(draft.subject)\n\n\(draft.body)"
                store.copyWithToast(
                    value: fullText,
                    label: EmailActionTasksAiL10n.string("action_tasks_ai.reply.toast_copied", localeCode: localeCode)
                )
                setTransientAiStatus(EmailActionTasksAiL10n.string("action_tasks_ai.reply.toast_copied", localeCode: localeCode))
            },
            onOpenReplyInCompose: { draft in
                openReplyDraftInCompose(draft)
            },
            onOpenAiSettings: {
                showActionTasksAiStudio = false
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onClose: {
                showActionTasksAiStudio = false
            }
        )
    }

    // MARK: - Lifecycle & Sync

    func toggleAiDrawer() {
        let opening = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiDrawer = opening
        }
        if opening && aiAnalysis == nil && !isAnalyzingAi {
            Task { await runActionTasksAiAnalysis(forceRefresh: false) }
        }
    }

    func resetAiStateForMessageChange() {
        aiAnalysis = nil
        aiReplyDraft = nil
        aiErrorMessage = nil
        aiStatusMessage = nil
        isAnalyzingAi = false
        isGeneratingAiReply = false
        showAiDrawer = false
    }

    func syncAiChecklistMembership(with currentTasks: [EmailActionTask]) {
        guard let current = aiAnalysis else { return }
        aiAnalysis = EmailActionTasksAiEngine.refreshChecklistMembership(
            analysis: current,
            existingTasks: currentTasks
        )
    }

    func resolveEmailContext() -> (subject: String, senderName: String, bodyText: String) {
        if let detail = store.selectedDetail, detail.summary.id == messageId {
            let body = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? detail.summary.snippet
                : detail.textBody
            return (detail.summary.subject, detail.summary.from.displayLabel, body)
        }
        if let summary = store.messages.first(where: { $0.id == messageId }) {
            return (summary.subject, summary.from.displayLabel, summary.snippet)
        }
        return ("", "", tasks.map(\.title).joined(separator: "\n"))
    }

    // MARK: - AI Deep Mining Execution

    @MainActor
    func runActionTasksAiAnalysis(forceRefresh: Bool) async {
        let targetMessageId = messageId
        aiErrorMessage = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint
        let ctx = resolveEmailContext()

        let cacheKey = EmailActionTasksAiEngine.cacheKey(
            messageId: targetMessageId,
            existingTasks: tasks,
            localeCode: localeCode,
            glossaryFingerprint: glossaryFingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = EmailActionTasksAiEngine.decodeAnalysisCache(cachedJson) {
            guard messageId == targetMessageId else { return }
            aiAnalysis = EmailActionTasksAiEngine.refreshChecklistMembership(
                analysis: cached,
                existingTasks: tasks
            )
            return
        }

        isAnalyzingAi = true
        defer { isAnalyzingAi = false }

        if isAiLive && !isDemoActive {
            do {
                let todos = (try? await store.client.aiExtractTodos(
                    messageId: targetMessageId,
                    outputLanguage: nativeAiLanguage.aiLanguageCode
                )) ?? []
                let prompt = EmailActionTasksAiEngine.buildMiningPrompt(
                    subject: ctx.subject,
                    senderName: ctx.senderName,
                    bodyText: ctx.bodyText,
                    existingTasks: tasks,
                    aiTodos: todos,
                    targetLanguage: nativeAiLanguage,
                    glossaryEntries: glossaryEntries
                )
                let completed = try await store.client.aiCompleteText(
                    system: "Email Action Task Mining",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: nativeAiLanguage.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard messageId == targetMessageId else { return }
                let parsed = EmailActionTasksAiEngine.parseMiningResponse(
                    completed.text,
                    messageId: targetMessageId,
                    subject: ctx.subject,
                    senderName: ctx.senderName,
                    bodyText: ctx.bodyText,
                    existingTasks: tasks,
                    aiTodos: todos,
                    targetLanguage: nativeAiLanguage,
                    localeCode: localeCode,
                    glossaryEntries: glossaryEntries
                )
                aiAnalysis = parsed
                if let encoded = EmailActionTasksAiEngine.encodeAnalysisCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard messageId == targetMessageId else { return }
                aiErrorMessage = EmailActionTasksAiL10n.format(
                    "action_tasks_ai.drawer.error_fallback",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }

        guard messageId == targetMessageId else { return }
        if isDemoActive {
            aiAnalysis = EmailActionTasksAiEngine.demoAnalysis(
                messageId: targetMessageId,
                subject: ctx.subject,
                senderName: ctx.senderName,
                bodyText: ctx.bodyText,
                existingTasks: tasks,
                localeCode: localeCode,
                glossaryEntries: glossaryEntries
            )
        } else {
            aiAnalysis = EmailActionTasksAiEngine.analyzeLocally(
                messageId: targetMessageId,
                subject: ctx.subject,
                senderName: ctx.senderName,
                bodyText: ctx.bodyText,
                existingTasks: tasks,
                localeCode: localeCode,
                glossaryEntries: glossaryEntries
            )
        }
    }

    // MARK: - Task Adoption & Markdown Export

    func adoptAiTask(_ item: EmailTaskAiExtractedItem) {
        let formatted = EmailActionTasksAiEngine.formatTitle(for: item, format: aiTitleFormat)
        guard !formatted.isEmpty else { return }
        if !EmailActionTasksAiEngine.isDuplicateTask(formatted, existingTasks: tasks) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                onAddTask(formatted)
            }
        }
        if var current = aiAnalysis {
            for idx in current.items.indices where current.items[idx].id == item.id {
                current.items[idx].isAlreadyInChecklist = true
            }
            aiAnalysis = current
        }
        setTransientAiStatus(EmailActionTasksAiL10n.string("action_tasks_ai.mining.toast_adopted_one", localeCode: localeCode))
    }

    func adoptAllNewAiTasks() {
        guard var current = aiAnalysis else { return }
        var simulatedTasks = tasks
        var addedCount = 0

        for idx in current.items.indices where !current.items[idx].isAlreadyInChecklist {
            let formatted = EmailActionTasksAiEngine.formatTitle(for: current.items[idx], format: aiTitleFormat)
            guard !formatted.isEmpty else { continue }
            if !EmailActionTasksAiEngine.isDuplicateTask(formatted, existingTasks: simulatedTasks) {
                onAddTask(formatted)
                simulatedTasks.append(EmailActionTask(
                    id: "adopted-\(idx)-\(UUID().uuidString.lowercased())",
                    title: formatted,
                    isUserCreated: true
                ))
                addedCount += 1
            }
            current.items[idx].isAlreadyInChecklist = true
        }

        aiAnalysis = current
        if addedCount > 0 {
            setTransientAiStatus(EmailActionTasksAiL10n.format(
                "action_tasks_ai.mining.toast_adopted_many",
                localeCode: localeCode,
                Int64(addedCount)
            ))
        }
    }

    func copyBilingualMarkdownBrief() {
        guard let aiAnalysis else { return }
        let ctx = resolveEmailContext()
        let markdown = EmailActionTasksAiEngine.exportBilingualMarkdown(
            analysis: aiAnalysis,
            subject: ctx.subject,
            localeCode: localeCode
        )
        let label = EmailActionTasksAiL10n.string("action_tasks_ai.mining.toast_copied", localeCode: localeCode)
        store.copyWithToast(value: markdown, label: label)
        setTransientAiStatus(label)
    }

    // MARK: - Cross-Language Reply Generation & Compose Handoff

    @MainActor
    func generateBilingualReply(
        mode: EmailTaskAiReplyMode,
        language: EmailTaskAiLanguage,
        tone: EmailTaskAiTone,
        delegateName: String,
        customNote: String,
        forceRefresh: Bool
    ) async {
        let targetMessageId = messageId
        aiErrorMessage = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint
        let ctx = resolveEmailContext()
        let items = aiAnalysis?.items ?? []

        let cacheKey = EmailActionTasksAiEngine.replyCacheKey(
            messageId: targetMessageId,
            mode: mode,
            language: language,
            tone: tone,
            delegateName: delegateName,
            customNote: customNote,
            glossaryFingerprint: glossaryFingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = EmailActionTasksAiEngine.decodeReplyCache(cachedJson) {
            guard messageId == targetMessageId else { return }
            aiReplyDraft = cached
            return
        }

        let fallback: EmailTaskAiReplyDraft = isDemoActive
            ? EmailActionTasksAiEngine.demoReplyDraft(
                subject: ctx.subject,
                senderName: ctx.senderName,
                sourceText: "\(ctx.subject)\n\(ctx.bodyText)",
                items: items,
                mode: mode,
                language: language,
                nativeLanguage: nativeAiLanguage,
                tone: tone,
                delegateName: delegateName,
                customNote: customNote,
                glossaryAppliedCount: glossaryEntries.count,
                localeCode: localeCode
            )
            : EmailActionTasksAiEngine.localFallbackReplyDraft(
                subject: ctx.subject,
                senderName: ctx.senderName,
                sourceText: "\(ctx.subject)\n\(ctx.bodyText)",
                items: items,
                mode: mode,
                language: language,
                nativeLanguage: nativeAiLanguage,
                tone: tone,
                delegateName: delegateName,
                customNote: customNote,
                glossaryAppliedCount: glossaryEntries.count,
                localeCode: localeCode
            )

        guard isAiLive && !isDemoActive else {
            aiReplyDraft = fallback
            return
        }

        isGeneratingAiReply = true
        defer { isGeneratingAiReply = false }

        do {
            let prompt = EmailActionTasksAiEngine.buildReplyPrompt(
                subject: ctx.subject,
                senderName: ctx.senderName,
                bodyText: ctx.bodyText,
                items: items,
                mode: mode,
                targetLanguage: language,
                nativeLanguage: nativeAiLanguage,
                tone: tone,
                delegateName: delegateName,
                customNote: customNote,
                glossaryEntries: glossaryEntries
            )
            let res = try await store.client.aiCompleteText(
                system: "Cross-Language Action Reply Draft",
                prompt: prompt,
                scenario: "compose",
                outputLanguage: language.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams
            )
            guard messageId == targetMessageId else { return }

            var draft = EmailActionTasksAiEngine.parseReplyResponse(
                res.text,
                sourceText: "\(ctx.subject)\n\(ctx.bodyText)",
                nativeLanguage: nativeAiLanguage,
                glossaryAppliedCount: glossaryEntries.count,
                localeCode: localeCode,
                fallbackDraft: fallback
            )

            if language != nativeAiLanguage,
               draft.backTranslationBody == fallback.backTranslationBody,
               let back = try? await store.client.aiTranslateText(
                   subject: draft.subject,
                   body: draft.body,
                   targetLanguage: nativeAiLanguage.aiLanguageCode,
                   tone: "literal",
                   glossary: glossaryParams
               ),
               !back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                draft.backTranslationBody = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            }

            aiReplyDraft = draft
            if let encoded = EmailActionTasksAiEngine.encodeReplyCache(draft) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard messageId == targetMessageId else { return }
            aiErrorMessage = EmailActionTasksAiL10n.format(
                "action_tasks_ai.drawer.error_fallback",
                localeCode: localeCode,
                error.localizedDescription
            )
            aiReplyDraft = fallback
        }
    }

    func openReplyDraftInCompose(_ draft: EmailTaskAiReplyDraft) {
        if let detail = store.selectedDetail, detail.summary.id == messageId {
            showActionTasksAiStudio = false
            store.expandQuickReplyToCompose(detail: detail, replyAll: false, body: draft.body)
            openWindow(id: "compose")
        } else {
            let notice = EmailActionTasksAiL10n.string("action_tasks_ai.reply.copy_fallback_notice", localeCode: localeCode)
            store.copyWithToast(value: draft.body, label: notice)
            setTransientAiStatus(notice)
        }
    }

    private func setTransientAiStatus(_ message: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiStatusMessage = message
        }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            if aiStatusMessage == message {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    aiStatusMessage = nil
                }
            }
        }
    }
}
