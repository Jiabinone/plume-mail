import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

extension MenuBarView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    // MARK: - Header AI Trigger Pills

    @ViewBuilder
    var headerAiTriggers: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        Button {
            toggleBilingualSubjects()
        } label: {
            HStack(spacing: 3.5) {
                if isTranslatingSubjects {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.6)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "character.bubble")
                        .font(.system(size: 10.5, weight: isBilingualEnabled ? .semibold : .medium))
                }
                Text(MenuBarAiL10n.string("menubar.ai.translate.toggle", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(
                isBilingualEnabled
                    ? palette.accentAi
                    : (bilingualHovered ? palette.inkPrimary : palette.inkSecondary)
            )
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                pillShape.fill(
                    isBilingualEnabled
                        ? palette.accentAiSoft
                        : (bilingualHovered ? palette.surfaceHover : palette.surfaceSubtle)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    isBilingualEnabled ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: bilingualHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .disabled(isTranslatingSubjects)
        .onHover { bilingualHovered = $0 }
        .help(
            MenuBarAiL10n.string(
                isBilingualEnabled ? "menubar.ai.translate.active_help" : "menubar.ai.translate.help",
                localeCode: localeCode
            )
        )

        Button {
            toggleAiMicroDigest()
        } label: {
            HStack(spacing: 3.5) {
                if isLoadingAiDigest {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.6)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: isAiDigestExpanded ? .semibold : .medium))
                }
                Text(MenuBarAiL10n.string("menubar.ai.digest.trigger", localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(
                isAiDigestExpanded
                    ? palette.inkOnAccent
                    : (aiDigestHovered ? palette.accentAi : palette.inkSecondary)
            )
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(
                pillShape.fill(
                    isAiDigestExpanded
                        ? palette.accentAi
                        : (aiDigestHovered ? palette.accentAiSoft : palette.surfaceSubtle)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    isAiDigestExpanded
                        ? Color.clear
                        : (aiDigestHovered ? palette.accentAi.opacity(0.30) : palette.borderSubtle),
                    lineWidth: 1
                )
            )
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: aiDigestHovered)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .onHover { aiDigestHovered = $0 }
        .help(
            MenuBarAiL10n.string(
                isAiDigestExpanded ? "menubar.ai.digest.active_help" : "menubar.ai.digest.help",
                localeCode: localeCode
            )
        )
    }

    // MARK: - Embedded AI Panels

    var aiDigestStripSlot: some View {
        MenuBarAiDigestStripView(
            digest: aiDigest,
            isLoading: isLoadingAiDigest,
            errorMessage: aiDigestError,
            targetLanguage: digestTargetLanguage,
            isAiEnabled: store.settings.ai.enabled,
            isDemoMode: isDemoActive,
            localeCode: localeCode,
            onSelectTargetLanguage: { lang in
                guard digestTargetLanguage != lang else { return }
                digestTargetLanguage = lang
                if isBilingualEnabled {
                    rowTranslations.removeAll()
                    Task { await translateVisibleSubjectsIfNeeded(showEmptyFeedback: false) }
                }
                Task { await generateAiMicroDigest() }
            },
            onRefresh: {
                Task { await generateAiMicroDigest() }
            },
            onDismiss: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isAiDigestExpanded = false
                }
            },
            onOpenTopPick: { messageId in
                store.openMessageInInbox(id: messageId)
                NSApplication.shared.activate(ignoringOtherApps: true)
                openWindow(id: "main")
                dismiss()
            },
            onQuickReplyTopPick: { messageId in
                openQuickReply(messageId: messageId)
            },
            onOpenAiSettings: {
                openAiSettingsWindow()
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    @ViewBuilder
    var quickReplyPopoverSlot: some View {
        if let message = quickReplyMessage {
            MenuBarAiQuickReplyPopoverView(
                message: message,
                senderLanguageTag: quickReplySenderTag,
                draft: quickReplyDraft,
                isGenerating: isGeneratingQuickReply,
                errorMessage: quickReplyError,
                isAiEnabled: store.settings.ai.enabled,
                isDemoMode: isDemoActive,
                localeCode: localeCode,
                intent: $quickReplyIntent,
                tone: $quickReplyTone,
                editedSubject: $quickReplySubject,
                editedBody: $quickReplyBody,
                onGenerate: {
                    Task { await generateQuickReply() }
                },
                onCopy: {
                    copyQuickReplyDraft()
                },
                onOpenInCompose: {
                    Task { await openQuickReplyInCompose() }
                },
                onClose: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        quickReplyMessage = nil
                        quickReplyDraft = nil
                        quickReplyError = nil
                    }
                },
                onOpenAiSettings: {
                    openAiSettingsWindow()
                }
            )
            .transition(PlumeMotion.scaleRevealTransition(anchor: .center, reduceMotion: reduceMotion))
        }
    }

    // MARK: - Inline Bilingual Subject Translation

    func toggleBilingualSubjects() {
        let next = !isBilingualEnabled
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isBilingualEnabled = next
        }
        if !next {
            showFeedback(MenuBarAiL10n.string("menubar.ai.translate.feedback_off", localeCode: localeCode))
            return
        }
        Task { await translateVisibleSubjectsIfNeeded(showEmptyFeedback: true) }
    }

    @MainActor
    func translateVisibleSubjectsIfNeeded(showEmptyFeedback: Bool) async {
        guard isBilingualEnabled, !isTranslatingSubjects else { return }

        let target = digestTargetLanguage.resolvedTargetLanguage(for: localeCode)
        let targetTag = MenuBarAiEngine.targetTag(for: target)
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        let foreignMessages = filteredMessages.filter {
            MenuBarAiEngine.isForeign(text: $0.subject, relativeTo: target)
        }
        guard !foreignMessages.isEmpty else {
            if showEmptyFeedback {
                showFeedback(MenuBarAiL10n.string("menubar.ai.translate.feedback_none", localeCode: localeCode))
            }
            return
        }

        isTranslatingSubjects = true
        defer { isTranslatingSubjects = false }

        var uncached: [MessageSummary] = []
        for msg in foreignMessages {
            if let existing = rowTranslations[msg.id], existing.targetLanguageTag == targetTag {
                continue
            }
            let cacheKey = MenuBarAiEngine.subjectCacheKey(
                messageId: msg.id,
                targetTag: targetTag,
                subject: msg.subject
            )
            if !isDemoActive,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let decoded = MenuBarAiEngine.decodeCachedRowTranslation(from: cachedJson),
               decoded.targetLanguageTag == targetTag {
                rowTranslations[msg.id] = decoded.markedFromCache(true)
            } else {
                uncached.append(msg)
            }
        }

        guard !uncached.isEmpty else { return }

        if store.settings.ai.enabled {
            let items = uncached.map { msg in
                (
                    messageId: msg.id,
                    subject: msg.subject,
                    sourceTag: MenuBarAiEngine.detectLanguageTag(for: msg.subject)
                )
            }
            let batch = MenuBarAiEngine.buildBatchTranslatePayload(items: items)
            guard !batch.payload.isEmpty else { return }

            do {
                let res = try await store.client.aiTranslateText(
                    subject: "",
                    body: batch.payload,
                    targetLanguage: target.aiLanguageCode,
                    tone: nil,
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                let rawOut = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? res.translatedSubject
                    : res.translatedBody
                let parsed = MenuBarAiEngine.parseBatchTranslateResult(
                    rawOut,
                    indexMap: batch.indexMap,
                    targetTag: targetTag
                )
                let byId = Dictionary(uniqueKeysWithValues: uncached.map { ($0.id, $0) })
                for row in parsed {
                    rowTranslations[row.messageId] = row
                    if !isDemoActive,
                       let original = byId[row.messageId],
                       let json = MenuBarAiEngine.encodeCachedRowTranslation(row) {
                        let cacheKey = MenuBarAiEngine.subjectCacheKey(
                            messageId: row.messageId,
                            targetTag: targetTag,
                            subject: original.subject
                        )
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: json)
                    }
                }
                if !parsed.isEmpty {
                    showFeedback(
                        MenuBarAiL10n.format(
                            "menubar.ai.translate.feedback_ready",
                            localeCode: localeCode,
                            Int64(parsed.count)
                        )
                    )
                }
                return
            } catch {
                if !isDemoActive {
                    showFeedback(error.localizedDescription)
                    return
                }
            }
        }

        if isDemoActive {
            let fallbackRows = MenuBarAiEngine.buildFallbackRowTranslations(
                messages: uncached,
                targetLanguage: target
            )
            for row in fallbackRows {
                rowTranslations[row.messageId] = row
            }
            if !fallbackRows.isEmpty {
                showFeedback(
                    MenuBarAiL10n.format(
                        "menubar.ai.translate.feedback_ready",
                        localeCode: localeCode,
                        Int64(fallbackRows.count)
                    )
                )
            }
        } else {
            showFeedback(MenuBarAiL10n.string("menubar.ai.translate.feedback_ai_needed", localeCode: localeCode))
        }
    }

    // MARK: - AI Micro-Digest

    func toggleAiMicroDigest() {
        let next = !isAiDigestExpanded
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isAiDigestExpanded = next
        }
        if next && aiDigest == nil {
            Task { await generateAiMicroDigest() }
        }
    }

    @MainActor
    func generateAiMicroDigest() async {
        guard !isLoadingAiDigest else { return }
        isLoadingAiDigest = true
        aiDigestError = nil
        defer { isLoadingAiDigest = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        let pool = filteredMessages.isEmpty ? Array(sourceMessages.prefix(8)) : filteredMessages
        let resolvedTarget = digestTargetLanguage.resolvedTargetLanguage(for: localeCode)

        if store.settings.ai.enabled, !pool.isEmpty {
            let built = MenuBarAiEngine.buildMicroDigestPrompt(
                messages: pool,
                targetLanguage: resolvedTarget,
                localeCode: localeCode,
                vipAddresses: vipAddresses
            )
            do {
                let res = try await store.client.aiCompleteText(
                    system: built.system,
                    prompt: built.prompt,
                    scenario: "triage",
                    outputLanguage: resolvedTarget.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                aiDigest = MenuBarAiEngine.parseMicroDigestResponse(
                    res.text,
                    messages: pool,
                    targetLanguage: digestTargetLanguage,
                    resolvedTarget: resolvedTarget,
                    localeCode: localeCode,
                    vipAddresses: vipAddresses
                )
                return
            } catch {
                aiDigestError = error.localizedDescription
            }
        }

        aiDigest = MenuBarAiEngine.buildFallbackMicroDigest(
            messages: pool,
            targetLanguage: digestTargetLanguage,
            resolvedTarget: resolvedTarget,
            localeCode: localeCode,
            vipAddresses: vipAddresses,
            isDemo: isDemoActive
        )
    }

    // MARK: - Quick Cross-Language Reply

    func openQuickReply(messageId: String) {
        let allKnown = filteredMessages + sourceMessages + store.recentUnreadMessages + store.messages
        guard let matched = allKnown.first(where: { $0.id == messageId }) else { return }
        openQuickReply(for: matched)
    }

    func openQuickReply(for message: MessageSummary) {
        let sample = "\(message.subject)\n\(message.snippet)"
        let senderTag = MenuBarAiEngine.detectLanguageTag(for: sample)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            quickReplyMessage = message
            quickReplySenderTag = senderTag
            quickReplyIntent = ""
            quickReplyTone = .warm
            quickReplyDraft = nil
            quickReplySubject = ""
            quickReplyBody = ""
            quickReplyError = nil
        }
        Task { await generateQuickReply() }
    }

    @MainActor
    func generateQuickReply() async {
        guard let message = quickReplyMessage, !isGeneratingQuickReply else { return }
        isGeneratingQuickReply = true
        quickReplyError = nil
        defer { isGeneratingQuickReply = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        let userTarget = digestTargetLanguage.resolvedTargetLanguage(for: localeCode)
        let userTag = MenuBarAiEngine.targetTag(for: userTarget)
        let senderTarget = MenuBarAiEngine.translationTargetLanguage(forTag: quickReplySenderTag)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        if store.settings.ai.enabled {
            let detail = try? await store.client.readMessage(id: message.id, allowRemote: false)
            let built = MenuBarAiEngine.buildQuickReplyPrompt(
                message: message,
                bodyExcerpt: detail?.textBody,
                senderLanguageTag: quickReplySenderTag,
                userLanguage: userTarget,
                tone: quickReplyTone,
                intent: quickReplyIntent,
                glossary: TranslationGlossaryStore.shared.enabledEntries
            )
            do {
                let res = try await store.client.aiCompleteText(
                    system: built.system,
                    prompt: built.prompt,
                    scenario: "compose",
                    outputLanguage: senderTarget.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                if let parsed = MenuBarAiEngine.parseQuickReplyResponse(
                    res.text,
                    message: message,
                    senderLanguageTag: quickReplySenderTag
                ) {
                    var backText: String? = nil
                    if quickReplySenderTag != userTag {
                        if let backRes = try? await store.client.aiTranslateText(
                            subject: parsed.subject,
                            body: parsed.body,
                            targetLanguage: userTarget.aiLanguageCode,
                            tone: TranslationTone.literal.rawValue,
                            glossary: glossaryParams
                        ) {
                            let cleanBack = backRes.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !cleanBack.isEmpty {
                                backText = cleanBack
                            }
                        }
                    }

                    let draft = MenuBarAiQuickReplyDraft(
                        messageId: message.id,
                        senderLanguageTag: quickReplySenderTag,
                        senderLanguageLabel: senderTarget.nativeName,
                        tone: quickReplyTone,
                        replySubject: parsed.subject,
                        replyBody: parsed.body,
                        backTranslation: backText,
                        backTranslationLanguageTag: backText == nil ? nil : userTag,
                        isAiGenerated: true,
                        isDemo: false
                    )
                    quickReplyDraft = draft
                    quickReplySubject = draft.replySubject
                    quickReplyBody = draft.replyBody
                    return
                }
            } catch {
                quickReplyError = error.localizedDescription
            }
        }

        let fallback = MenuBarAiEngine.buildFallbackQuickReply(
            message: message,
            senderLanguageTag: quickReplySenderTag,
            userLanguage: userTarget,
            tone: quickReplyTone,
            intent: quickReplyIntent,
            isDemo: isDemoActive
        )
        quickReplyDraft = fallback
        quickReplySubject = fallback.replySubject
        quickReplyBody = fallback.replyBody
    }

    func copyQuickReplyDraft() {
        let trimmed = quickReplyBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed, forType: .string)
    }

    @MainActor
    func openQuickReplyInCompose() async {
        guard let message = quickReplyMessage else { return }
        let finalSubject = quickReplySubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (message.subject.lowercased().hasPrefix("re:") ? message.subject : "Re: \(message.subject)")
            : quickReplySubject
        let finalBody = quickReplyBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let targetLang = MenuBarAiEngine.translationTargetLanguage(forTag: quickReplySenderTag)

        if let detail = try? await store.client.readMessage(id: message.id, allowRemote: false) {
            store.prepareReply(detail: detail, replyAll: false)
            let sig = store.signatureForAccount(id: detail.summary.accountId, context: .reply)
            store.composeState.subject = finalSubject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: finalBody, signature: sig)
            store.composeState.suggestedTranslateLanguage = targetLang
        } else {
            store.prepareNewCompose()
            let accountId = message.accountId.isEmpty ? store.preferredAccountId : message.accountId
            let sig = store.signatureForAccount(id: accountId, context: .reply)
            store.composeState.accountId = accountId
            store.composeState.to = message.from.address
            store.composeState.subject = finalSubject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: finalBody, signature: sig)
            store.composeState.inReplyTo = message.messageIdHeader
            store.composeState.suggestedTranslateLanguage = targetLang
        }
        store.lastComposeError = nil
        NSApplication.shared.activate(ignoringOtherApps: true)
        openWindow(id: "compose")
        dismiss()
    }

    private func openAiSettingsWindow() {
        store.selectedSettingsTab = .ai
        NSApplication.shared.activate(ignoringOtherApps: true)
        openSettings()
        dismiss()
    }
}
