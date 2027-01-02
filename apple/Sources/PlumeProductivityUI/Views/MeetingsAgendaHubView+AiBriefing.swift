import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// AI Cross-Meeting Bilingual Briefing orchestration, SQLite cache integration,
/// secondary-language mirror translation, handover drafting, and Compose handoff.
extension MeetingsAgendaHubView {
    var aiHeaderTriggerButton: some View {
        let title = MeetingsAgendaAiL10n.string("meetings_agenda_ai.trigger.title", localeCode: localeCode)
        let shortTitle = MeetingsAgendaAiL10n.string("meetings_agenda_ai.trigger.short", localeCode: localeCode)
        return ViewThatFits(in: .horizontal) {
            PlumeSubtlePillButton(
                title: title,
                systemImage: "sparkles",
                prominentTint: showAiDrawer ? palette.accentAi : nil,
                horizontalPadding: 9,
                isLoading: isRunningAiBriefing
            ) {
                toggleAiBriefingDrawer()
            }
            .fixedSize(horizontal: true, vertical: false)
            .help(MeetingsAgendaAiL10n.string("meetings_agenda_ai.trigger.help", localeCode: localeCode))

            PlumeSubtlePillButton(
                title: shortTitle,
                systemImage: "sparkles",
                prominentTint: showAiDrawer ? palette.accentAi : nil,
                horizontalPadding: 8,
                isLoading: isRunningAiBriefing
            ) {
                toggleAiBriefingDrawer()
            }
            .fixedSize(horizontal: true, vertical: false)
            .help(MeetingsAgendaAiL10n.string("meetings_agenda_ai.trigger.help", localeCode: localeCode))

            PlumeIconButton(
                systemImage: "sparkles",
                isActive: showAiDrawer,
                activeTint: palette.accentAi,
                size: 28,
                iconSize: 12,
                helpText: MeetingsAgendaAiL10n.string("meetings_agenda_ai.trigger.help", localeCode: localeCode),
                accessibilityLabelText: title
            ) {
                toggleAiBriefingDrawer()
            }
        }
    }

    var aiBriefingDrawerSlot: some View {
        let scopedItems = currentAiScopedItems()
        return MeetingsAgendaAiDrawerView(
            briefing: aiBriefing,
            scopedItems: scopedItems,
            isLoading: isRunningAiBriefing,
            errorMessage: aiBriefingError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            glossaryCount: TranslationGlossaryStore.shared.enabledCount,
            didCopyHandover: didCopyAiHandover,
            localeCode: localeCode,
            scope: $aiScope,
            targetLanguage: $aiTargetLanguage,
            onRefresh: {
                triggerAiAgendaBriefing(forceRefresh: true)
            },
            onCopyMarkdown: {
                copyBilingualHandoverPack()
            },
            onOpenStudio: {
                openAiBriefingStudio()
            },
            onOpenMeetingPrep: { meetingId in
                openAiPrepByMeetingId(meetingId)
            },
            onOpenSourceEmail: { meetingId in
                openSourceEmailByMeetingId(meetingId)
            },
            onOpenSettings: {
                openAiSettingsFromMeetingsHub()
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            }
        )
    }

    var aiBriefingStudioSheet: some View {
        let scopedItems = currentAiScopedItems()
        return MeetingsAgendaAiStudioSheetView(
            briefing: aiBriefing,
            scopedItems: scopedItems,
            draft: aiDraft,
            isLoadingBriefing: isRunningAiBriefing,
            isGeneratingDraft: isGeneratingAiDraft,
            isTranslatingSecondary: isTranslatingSecondary,
            errorMessage: aiBriefingError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            glossaryCount: TranslationGlossaryStore.shared.enabledCount,
            didCopyHandover: didCopyAiHandover,
            localeCode: localeCode,
            scope: $aiScope,
            targetLanguage: $aiTargetLanguage,
            draftIntent: $aiDraftIntent,
            draftTargetLanguage: $aiDraftTargetLanguage,
            draftSubject: $aiDraftSubject,
            draftBody: $aiDraftBody,
            customGuidance: $aiCustomGuidance,
            checkedChecklistItems: $aiPrepChecklistChecked,
            onRefreshBriefing: {
                triggerAiAgendaBriefing(forceRefresh: true)
            },
            onRetranslateSecondary: {
                Task { await runSecondaryTranslation() }
            },
            onGenerateDraft: { forceRefresh in
                Task { await runAiAgendaDraft(forceRefresh: forceRefresh) }
            },
            onVerifyEditedDraft: {
                Task { await verifyEditedDraftBackTranslation() }
            },
            onCopyMarkdownHandover: {
                copyBilingualHandoverPack()
            },
            onCopyDraft: {
                copyCurrentDraft()
            },
            onOpenInCompose: {
                openAgendaDraftInCompose()
            },
            onOpenMeetingPrep: { meetingId in
                showAiBriefingStudio = false
                openAiPrepByMeetingId(meetingId)
            },
            onOpenSourceEmail: { meetingId in
                showAiBriefingStudio = false
                openSourceEmailByMeetingId(meetingId)
            },
            onOpenSettings: {
                showAiBriefingStudio = false
                openAiSettingsFromMeetingsHub()
            },
            onClose: {
                showAiBriefingStudio = false
            }
        )
    }

    // MARK: - Language & Scope Resolution

    func initializeAiDefaultsIfNeeded() {
        guard !aiTargetLanguageInitialized else { return }
        let resolved = resolvedDefaultMeetingAiLanguage()
        aiTargetLanguage = resolved
        aiDraftTargetLanguage = resolved
        aiTargetLanguageInitialized = true
    }

    func resolvedDefaultMeetingAiLanguage() -> TranslationTargetLanguage {
        let configured = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return TranslationTargetLanguage.from(code: configured)
        }
        return AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
    }

    func currentAiScopedItems() -> [MeetingAgendaItem] {
        let base = visibleItems.isEmpty ? allItems : visibleItems
        return MeetingsAgendaAiEngine.filterItemsForScope(base, scope: aiScope)
    }

    func toggleAiBriefingDrawer() {
        initializeAiDefaultsIfNeeded()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiDrawer.toggle()
        }
        if showAiDrawer && (aiBriefing == nil || aiBriefing?.scope != aiScope || aiBriefing?.targetLanguage != aiTargetLanguage) {
            triggerAiAgendaBriefing(forceRefresh: false)
        }
    }

    func openAiBriefingStudio() {
        initializeAiDefaultsIfNeeded()
        showAiBriefingStudio = true
        if aiBriefing == nil && !isRunningAiBriefing {
            triggerAiAgendaBriefing(forceRefresh: false)
        }
        if aiDraft == nil && !isGeneratingAiDraft {
            Task { await runAiAgendaDraft(forceRefresh: false) }
        }
    }

    func triggerAiAgendaBriefing(forceRefresh: Bool) {
        aiBriefingTask?.cancel()
        aiBriefingTask = Task { @MainActor in
            await runAiAgendaBriefing(forceRefresh: forceRefresh)
        }
    }

    // MARK: - Cross-Meeting Briefing Execution

    @MainActor
    func runAiAgendaBriefing(forceRefresh: Bool) async {
        initializeAiDefaultsIfNeeded()
        let scopedItems = currentAiScopedItems()
        guard !scopedItems.isEmpty else {
            aiBriefing = nil
            aiBriefingError = nil
            return
        }

        aiBriefingError = nil
        let targetLang = aiTargetLanguage
        let nativeLang = TranslationTargetLanguage.from(code: localeCode)
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint

        let fallback = MeetingsAgendaAiEngine.buildDeterministicBriefing(
            items: scopedItems,
            summary: summary,
            scope: aiScope,
            targetLanguage: targetLang,
            localeCode: localeCode
        )

        guard store.settings.ai.enabled && !isDemoActive else {
            aiBriefing = fallback
            return
        }

        let cacheKey = MeetingsAgendaAiEngine.briefingCacheKey(
            items: scopedItems,
            scope: aiScope,
            targetLanguage: targetLang,
            glossaryFingerprint: glossaryFingerprint
        )
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = MeetingsAgendaAiEngine.decodeBriefing(cachedJson) {
            cached.fromCache = true
            aiBriefing = cached
            return
        }

        isRunningAiBriefing = true
        defer { isRunningAiBriefing = false }

        do {
            let prompt = MeetingsAgendaAiEngine.buildBriefingPrompt(
                items: scopedItems,
                summary: summary,
                scope: aiScope,
                targetLanguage: targetLang,
                localeCode: localeCode,
                glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
            )
            let result = try await store.client.aiCompleteText(
                system: "Cross-Meeting Bilingual Agenda Strategist",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: targetLang.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams
            )
            guard !Task.isCancelled else { return }

            var parsed = MeetingsAgendaAiEngine.parseBriefingResponse(
                rawText: result.text,
                fallback: fallback
            )

            if targetLang != nativeLang,
               let mirror = try? await store.client.aiTranslateText(
                   subject: parsed.headline,
                   body: parsed.executiveSummary,
                   targetLanguage: nativeLang.aiLanguageCode,
                   tone: "natural",
                   glossary: glossaryParams
               ) {
                let mSubj = mirror.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let mBody = mirror.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                if !mSubj.isEmpty { parsed.secondaryHeadline = mSubj }
                if !mBody.isEmpty { parsed.secondarySummary = mBody }
            }

            guard !Task.isCancelled else { return }
            aiBriefing = parsed
            if let encoded = MeetingsAgendaAiEngine.encodeBriefing(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiBriefingError = MeetingsAgendaAiL10n.format(
                "meetings_agenda_ai.drawer.error_prefix",
                localeCode: localeCode,
                error.localizedDescription
            )
            aiBriefing = fallback
        }
    }

    @MainActor
    func runSecondaryTranslation() async {
        guard var current = aiBriefing else { return }
        let nativeLang = TranslationTargetLanguage.from(code: localeCode)
        let mirrorLang: TranslationTargetLanguage = (current.targetLanguage == nativeLang)
            ? (nativeLang == .en ? .zhHans : .en)
            : nativeLang

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        guard store.settings.ai.enabled && !isDemoActive else {
            let deterministic = MeetingsAgendaAiEngine.buildDeterministicBriefing(
                items: currentAiScopedItems(),
                summary: summary,
                scope: current.scope,
                targetLanguage: mirrorLang,
                localeCode: localeCode
            )
            current.secondaryHeadline = deterministic.headline
            current.secondarySummary = deterministic.executiveSummary
            aiBriefing = current
            return
        }

        isTranslatingSecondary = true
        defer { isTranslatingSecondary = false }

        if let mirror = try? await store.client.aiTranslateText(
            subject: current.headline,
            body: current.executiveSummary,
            targetLanguage: mirrorLang.aiLanguageCode,
            tone: "natural",
            glossary: glossaryParams
        ) {
            let mSubj = mirror.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            let mBody = mirror.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !mSubj.isEmpty { current.secondaryHeadline = mSubj }
            if !mBody.isEmpty { current.secondarySummary = mBody }
            aiBriefing = current
        }
    }

    // MARK: - Handover & Pre-Read Composer

    @MainActor
    func runAiAgendaDraft(forceRefresh: Bool) async {
        let scopedItems = currentAiScopedItems()
        let intent = aiDraftIntent
        let targetLang = aiDraftTargetLanguage
        let nativeLang = TranslationTargetLanguage.from(code: localeCode)

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint

        let fallback = MeetingsAgendaAiEngine.buildDeterministicDraft(
            items: scopedItems,
            briefing: aiBriefing,
            intent: intent,
            targetLanguage: targetLang,
            localeCode: localeCode,
            customGuidance: aiCustomGuidance
        )

        guard store.settings.ai.enabled && !isDemoActive else {
            applyLoadedDraft(fallback)
            return
        }

        let cacheKey = MeetingsAgendaAiEngine.draftCacheKey(
            items: scopedItems,
            intent: intent,
            targetLanguage: targetLang,
            guidance: aiCustomGuidance,
            glossaryFingerprint: glossaryFingerprint
        )
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = MeetingsAgendaAiEngine.decodeDraft(cachedJson) {
            applyLoadedDraft(cached)
            return
        }

        isGeneratingAiDraft = true
        defer { isGeneratingAiDraft = false }

        do {
            let prompt = MeetingsAgendaAiEngine.buildDraftPrompt(
                items: scopedItems,
                briefing: aiBriefing,
                intent: intent,
                targetLanguage: targetLang,
                localeCode: localeCode,
                customGuidance: aiCustomGuidance,
                glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
            )
            let res = try await store.client.aiCompleteText(
                system: "Cross-Meeting Pre-Read & Handover Composer",
                prompt: prompt,
                scenario: "compose",
                outputLanguage: targetLang.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams
            )
            var parsed = MeetingsAgendaAiEngine.parseDraftResponse(
                rawText: res.text,
                fallback: fallback
            )

            if targetLang != nativeLang,
               let back = try? await store.client.aiTranslateText(
                   subject: parsed.subject,
                   body: parsed.body,
                   targetLanguage: nativeLang.aiLanguageCode,
                   tone: "literal",
                   glossary: glossaryParams
               ) {
                let bSubj = back.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let bBody = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                if !bSubj.isEmpty { parsed.backTranslationSubject = bSubj }
                if !bBody.isEmpty { parsed.backTranslationBody = bBody }
            }

            applyLoadedDraft(parsed)
            if let encoded = MeetingsAgendaAiEngine.encodeDraft(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            aiBriefingError = MeetingsAgendaAiL10n.format(
                "meetings_agenda_ai.drawer.error_prefix",
                localeCode: localeCode,
                error.localizedDescription
            )
            applyLoadedDraft(fallback)
        }
    }

    @MainActor
    func verifyEditedDraftBackTranslation() async {
        let nativeLang = TranslationTargetLanguage.from(code: localeCode)
        let subject = aiDraftSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = aiDraftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty || !subject.isEmpty else { return }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        if store.settings.ai.enabled && !isDemoActive {
            isTranslatingSecondary = true
            defer { isTranslatingSecondary = false }
            if let back = try? await store.client.aiTranslateText(
                subject: subject,
                body: body,
                targetLanguage: nativeLang.aiLanguageCode,
                tone: "literal",
                glossary: glossaryParams
            ) {
                let base = aiDraft ?? MeetingsAgendaAiDraft(
                    intent: aiDraftIntent,
                    targetLanguage: aiDraftTargetLanguage,
                    subject: subject,
                    body: body,
                    backTranslationSubject: subject,
                    backTranslationBody: body,
                    source: .ai
                )
                aiDraft = MeetingsAgendaAiDraft(
                    intent: base.intent,
                    targetLanguage: aiDraftTargetLanguage,
                    subject: subject,
                    body: body,
                    backTranslationSubject: back.translatedSubject.isEmpty ? subject : back.translatedSubject,
                    backTranslationBody: back.translatedBody.isEmpty ? body : back.translatedBody,
                    source: .ai
                )
                store.showActionToast(MeetingsAgendaAiL10n.string("meetings_agenda_ai.toast.back_translated", localeCode: localeCode))
                return
            }
        }

        let refreshed = MeetingsAgendaAiEngine.buildDeterministicDraft(
            items: currentAiScopedItems(),
            briefing: aiBriefing,
            intent: aiDraftIntent,
            targetLanguage: aiDraftTargetLanguage,
            localeCode: localeCode,
            customGuidance: aiCustomGuidance
        )
        aiDraft = MeetingsAgendaAiDraft(
            intent: aiDraftIntent,
            targetLanguage: aiDraftTargetLanguage,
            subject: subject,
            body: body,
            backTranslationSubject: refreshed.backTranslationSubject,
            backTranslationBody: refreshed.backTranslationBody,
            source: aiDraft?.source ?? .localFallback
        )
        store.showActionToast(MeetingsAgendaAiL10n.string("meetings_agenda_ai.toast.back_translated", localeCode: localeCode))
    }

    private func applyLoadedDraft(_ draft: MeetingsAgendaAiDraft) {
        aiDraft = draft
        aiDraftSubject = draft.subject
        aiDraftBody = draft.body
    }

    // MARK: - Actions, Compose Handoff & Deep Links

    func copyBilingualHandoverPack() {
        let scopedItems = currentAiScopedItems()
        let activeBriefing = aiBriefing ?? MeetingsAgendaAiEngine.buildDeterministicBriefing(
            items: scopedItems,
            summary: summary,
            scope: aiScope,
            targetLanguage: aiTargetLanguage,
            localeCode: localeCode
        )
        let markdown = MeetingsAgendaAiEngine.buildBilingualMarkdownHandover(
            briefing: activeBriefing,
            items: scopedItems,
            localeCode: localeCode
        )
        store.copyWithToast(
            value: markdown,
            label: MeetingsAgendaAiL10n.string("meetings_agenda_ai.toast.copied_md", localeCode: localeCode)
        )
        aiCopyHandoverResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyAiHandover = true }
        aiCopyHandoverResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyAiHandover = false }
        }
    }

    func copyCurrentDraft() {
        let subject = aiDraftSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = aiDraftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = subject.isEmpty ? body : "\(subject)\n\n\(body)"
        store.copyWithToast(
            value: combined,
            label: MeetingsAgendaAiL10n.string("meetings_agenda_ai.toast.copied_draft", localeCode: localeCode)
        )
    }

    func openAgendaDraftInCompose() {
        let scopedItems = currentAiScopedItems()
        let safeRecipients = Array(Set(
            scopedItems.compactMap { CalendarInviteHelper.singleSafeEmail($0.organizerEmail) }
        )).sorted()

        store.prepareNewCompose()
        if !safeRecipients.isEmpty {
            store.composeState.to = safeRecipients.prefix(4).joined(separator: ", ")
        }
        store.composeState.subject = aiDraftSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let draftBody = aiDraftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !draftBody.isEmpty {
            store.composeState.body = store.composeState.body.isEmpty
                ? draftBody
                : "\(draftBody)\n\n\(store.composeState.body)"
        }
        store.composeState.suggestedTranslateLanguage = aiDraftTargetLanguage
        showAiBriefingStudio = false
        openWindow(id: "compose")
        store.showActionToast(MeetingsAgendaAiL10n.string("meetings_agenda_ai.toast.opened_compose", localeCode: localeCode))
    }

    func openAiPrepByMeetingId(_ meetingId: String) {
        guard let item = allItems.first(where: { $0.id == meetingId }) else { return }
        Task { await openAiPrep(for: item) }
    }

    func openSourceEmailByMeetingId(_ meetingId: String) {
        guard let item = allItems.first(where: { $0.id == meetingId }) else { return }
        Task { await openSourceEmail(for: item) }
    }

    func openAiSettingsFromMeetingsHub() {
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
