import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import PlumeProductivityUI
import SwiftUI

extension InboxBriefingSheet {
    var isBilingualAiEnabled: Bool {
        store.settings.ai.enabled
    }

    var isBilingualDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var handledMessageIds: Set<String> {
        Set(handledOutcomes.keys)
    }

    // MARK: - Header Pill & Inline Companion

    @ViewBuilder
    var bilingualStudioHeaderButton: some View {
        if store.briefingMode == .briefing && store.dailyBriefing != nil {
            let isExpanded = bilingualStudioState.isDrawerExpanded
            Button {
                toggleBilingualStudioDrawer()
            } label: {
                HStack(spacing: 4) {
                    if bilingualStudioState.isTranslating {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.65)
                            .frame(width: 11, height: 11)
                    } else {
                        Image(systemName: "globe")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        DailyBriefingAiBilingualL10n.string(
                            "briefing.bilingual.header.pill",
                            localeCode: store.effectiveLocaleCode
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                }
                .foregroundStyle(isExpanded ? palette.inkPrimary : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isExpanded ? palette.accentAiSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            isExpanded ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(
                DailyBriefingAiBilingualL10n.string(
                    "briefing.bilingual.header.pill.help",
                    localeCode: store.effectiveLocaleCode
                )
            )
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    @ViewBuilder
    func bilingualStudioInlineCard(for briefing: AiDailyBriefingResult) -> some View {
        if bilingualStudioState.isDrawerExpanded {
            DailyBriefingAiBilingualDrawerView(
                briefing: briefing,
                handledIds: handledMessageIds,
                translation: bilingualStudioState.translation,
                targetLanguage: $bilingualStudioState.targetLanguage,
                displayMode: $bilingualStudioState.displayMode,
                isTranslating: bilingualStudioState.isTranslating,
                errorMessage: bilingualStudioState.translationError,
                isAiEnabled: isBilingualAiEnabled,
                isDemoActive: isBilingualDemoActive,
                copiedMarkdown: bilingualStudioState.copiedBilingualMarkdown,
                localeCode: store.effectiveLocaleCode,
                onSelectTargetLanguage: { lang in
                    bilingualStudioState.hasUserChosenLanguage = true
                    bilingualStudioState.targetLanguage = lang
                    bilingualStudioState.handoverLanguage = lang
                    Task { await loadBilingualTranslation(forceRefresh: false) }
                },
                onRegenerate: {
                    Task { await loadBilingualTranslation(forceRefresh: true) }
                },
                onCopyBilingualMarkdown: {
                    copyBilingualMarkdown(briefing: briefing)
                },
                onOpenHandoverStudio: {
                    openHandoverStudioSheet()
                },
                onOpenAiSettings: {
                    openBilingualAiSettings()
                },
                onClose: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: store.shouldReduceMotion) {
                        bilingualStudioState.isDrawerExpanded = false
                    }
                }
            )
        }
    }

    @ViewBuilder
    var bilingualHandoverSheetView: some View {
        if let briefing = store.dailyBriefing {
            DailyBriefingAiHandoverSheetView(
                briefing: briefing,
                handledIds: handledMessageIds,
                format: $bilingualStudioState.handoverFormat,
                tone: $bilingualStudioState.handoverTone,
                scope: $bilingualStudioState.handoverScope,
                targetLanguage: $bilingualStudioState.handoverLanguage,
                guidance: $bilingualStudioState.handoverGuidance,
                draft: $bilingualStudioState.handoverDraft,
                isGenerating: bilingualStudioState.isGeneratingHandover,
                errorMessage: bilingualStudioState.handoverError,
                isAiEnabled: isBilingualAiEnabled,
                isDemoActive: isBilingualDemoActive,
                copiedHandover: bilingualStudioState.copiedHandover,
                localeCode: store.effectiveLocaleCode,
                onGenerate: { forceRefresh in
                    Task { await generateBilingualHandover(forceRefresh: forceRefresh) }
                },
                onCopyUpdateMarkdown: { draft in
                    copyHandoverMarkdown(draft)
                },
                onCopyEmail: { draft in
                    copyHandoverEmail(draft)
                },
                onReinsertMissingFacts: { missing in
                    reinsertMissingHandoverFacts(missing)
                },
                onOpenInCompose: { draft in
                    openHandoverInCompose(draft)
                },
                onOpenAiSettings: {
                    openBilingualAiSettings()
                },
                onClose: {
                    bilingualStudioState.showHandoverSheet = false
                }
            )
        }
    }

    // MARK: - State Lifecycle

    func resetBilingualStudioForNewBriefing(_ newBriefing: AiDailyBriefingResult?) {
        bilingualStudioState.translation = nil
        bilingualStudioState.translationError = nil
        bilingualStudioState.handoverDraft = nil
        bilingualStudioState.handoverError = nil
        guard let newBriefing else { return }
        if !bilingualStudioState.hasUserChosenLanguage {
            let suggested = DailyBriefingAiBilingualEngine.suggestedTargetLanguage(
                for: newBriefing,
                uiLocaleCode: store.effectiveLocaleCode
            )
            bilingualStudioState.targetLanguage = suggested
            bilingualStudioState.handoverLanguage = suggested
        }
        if bilingualStudioState.isDrawerExpanded {
            Task { await loadBilingualTranslation(forceRefresh: false) }
        }
    }

    private func toggleBilingualStudioDrawer() {
        let willExpand = !bilingualStudioState.isDrawerExpanded
        if willExpand, !bilingualStudioState.hasUserChosenLanguage, let briefing = store.dailyBriefing {
            let suggested = DailyBriefingAiBilingualEngine.suggestedTargetLanguage(
                for: briefing,
                uiLocaleCode: store.effectiveLocaleCode
            )
            bilingualStudioState.targetLanguage = suggested
            bilingualStudioState.handoverLanguage = suggested
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: store.shouldReduceMotion) {
            bilingualStudioState.isDrawerExpanded = willExpand
        }
        if willExpand && bilingualStudioState.translation == nil {
            Task { await loadBilingualTranslation(forceRefresh: false) }
        }
    }

    private func openHandoverStudioSheet() {
        if !bilingualStudioState.hasUserChosenLanguage, let briefing = store.dailyBriefing {
            let suggested = DailyBriefingAiBilingualEngine.suggestedTargetLanguage(
                for: briefing,
                uiLocaleCode: store.effectiveLocaleCode
            )
            bilingualStudioState.handoverLanguage = suggested
        } else {
            bilingualStudioState.handoverLanguage = bilingualStudioState.targetLanguage
        }
        bilingualStudioState.handoverError = nil
        bilingualStudioState.showHandoverSheet = true
    }

    // MARK: - Live AI & Demo Translation

    func loadBilingualTranslation(forceRefresh: Bool) async {
        guard let briefing = store.dailyBriefing else { return }
        let target = bilingualStudioState.targetLanguage
        let localeCode = store.effectiveLocaleCode
        bilingualStudioState.translationError = nil

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isBilingualDemoActive,
            localeCode: localeCode
        )

        if isBilingualDemoActive {
            let demo = DailyBriefingAiBilingualEngine.demoBilingualTranslation(
                for: briefing,
                targetLanguage: target,
                localeCode: localeCode
            )
            bilingualStudioState.translation = demo
            return
        }

        guard isBilingualAiEnabled else { return }

        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = DailyBriefingAiBilingualEngine.translationCacheKey(
            briefing: briefing,
            targetLanguage: target,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = DailyBriefingAiBilingualEngine.decodeCache(
               cachedJson,
               as: BriefingBilingualTranslation.self
           ) {
            cached.fromCache = true
            bilingualStudioState.translation = cached
            return
        }

        bilingualStudioState.isTranslating = true
        defer { bilingualStudioState.isTranslating = false }

        do {
            let encoded = DailyBriefingAiBilingualEngine.encodeBriefingSegments(
                briefing: briefing,
                targetLanguage: target
            )
            let result = try await store.client.aiTranslateText(
                subject: encoded.instructionSubject,
                body: encoded.bodyPayload,
                targetLanguage: target.aiLanguageCode,
                glossary: glossaryParams
            )
            let missingIndices = DailyBriefingAiBilingualEngine.missingSegmentIndices(
                in: result.translatedBody,
                expectedCount: encoded.expectedCount
            )
            let parsed: BriefingBilingualTranslation
            if !missingIndices.isEmpty,
               let retryPayload = DailyBriefingAiBilingualEngine.buildRetryPayload(
                   briefing: briefing,
                   encoded: encoded,
                   missingIndices: missingIndices,
                   targetLanguage: target
               ),
               let retryResult = try? await store.client.aiTranslateText(
                   subject: retryPayload.instructionSubject,
                   body: retryPayload.bodyPayload,
                   targetLanguage: target.aiLanguageCode,
                   glossary: glossaryParams
               ) {
                parsed = DailyBriefingAiBilingualEngine.mergeRecoveredSegments(
                    initialRawBody: result.translatedBody,
                    recoveredRawBody: retryResult.translatedBody,
                    briefing: briefing,
                    encoded: encoded,
                    targetLanguage: target
                )
            } else {
                parsed = DailyBriefingAiBilingualEngine.parseBriefingTranslation(
                    rawBody: result.translatedBody,
                    briefing: briefing,
                    encoded: encoded,
                    targetLanguage: target
                )
            }
            bilingualStudioState.translation = parsed

            if let encodedJson = DailyBriefingAiBilingualEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encodedJson)
            }
        } catch {
            bilingualStudioState.translationError = DailyBriefingAiBilingualL10n.format(
                "briefing.bilingual.error.translate_failed",
                localeCode: localeCode,
                error.localizedDescription
            )
        }
    }

    // MARK: - Live AI & Demo Handover Synthesis

    func generateBilingualHandover(forceRefresh: Bool) async {
        guard let briefing = store.dailyBriefing else { return }
        let localeCode = store.effectiveLocaleCode
        let format = bilingualStudioState.handoverFormat
        let tone = bilingualStudioState.handoverTone
        let scope = bilingualStudioState.handoverScope
        let targetLang = bilingualStudioState.handoverLanguage
        let guidance = bilingualStudioState.handoverGuidance
        let handled = handledMessageIds

        bilingualStudioState.handoverError = nil

        if scope == .remainingOnly,
           DailyBriefingAiBilingualEngine.scopedItems(
               for: briefing,
               handledIds: handled,
               scope: .remainingOnly
           ).isEmpty {
            bilingualStudioState.handoverError = DailyBriefingAiBilingualL10n.string(
                "briefing.bilingual.error.no_remaining",
                localeCode: localeCode
            )
            return
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isBilingualDemoActive,
            localeCode: localeCode
        )

        if isBilingualDemoActive {
            let demo = DailyBriefingAiBilingualEngine.demoHandoverDraft(
                for: briefing,
                handledIds: handled,
                format: format,
                tone: tone,
                scope: scope,
                targetLanguage: targetLang,
                userGuidance: guidance,
                localeCode: localeCode
            )
            bilingualStudioState.handoverDraft = demo
            return
        }

        guard isBilingualAiEnabled else { return }

        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = DailyBriefingAiBilingualEngine.handoverCacheKey(
            briefing: briefing,
            handledIds: handled,
            format: format,
            tone: tone,
            scope: scope,
            targetLanguage: targetLang,
            uiLocale: localeCode,
            userGuidance: guidance,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = DailyBriefingAiBilingualEngine.decodeCache(
               cachedJson,
               as: BriefingHandoverDraft.self
           ) {
            cached.fromCache = true
            bilingualStudioState.handoverDraft = cached
            return
        }

        bilingualStudioState.isGeneratingHandover = true
        defer { bilingualStudioState.isGeneratingHandover = false }

        do {
            let prompt = DailyBriefingAiBilingualEngine.buildHandoverPrompt(
                briefing: briefing,
                handledIds: handled,
                format: format,
                tone: tone,
                scope: scope,
                targetLanguage: targetLang,
                uiLocale: localeCode,
                userGuidance: guidance,
                glossaryEntries: glossaryEntries
            )

            let anchorMessageId = briefing.sections
                .flatMap(\.items)
                .map(\.messageId)
                .first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
                ?? store.messages.first?.id

            let rawResponseBody: String
            let fallbackSubject: String
            if let anchorMessageId {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorMessageId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                rawResponseBody = res.body
                fallbackSubject = res.subject
            } else {
                let res = try await store.client.aiCompleteText(
                    system: "Daily Briefing Bilingual Handover",
                    prompt: prompt,
                    scenario: "compose",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                rawResponseBody = res.text
                fallbackSubject = ""
            }

            if let parsed = DailyBriefingAiBilingualEngine.parseHandoverResponse(
                rawResponseBody,
                fallbackSubject: fallbackSubject,
                briefing: briefing,
                handledIds: handled,
                format: format,
                tone: tone,
                scope: scope,
                targetLanguage: targetLang
            ) {
                bilingualStudioState.handoverDraft = parsed
                if let encodedJson = DailyBriefingAiBilingualEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encodedJson)
                }
            }
        } catch {
            bilingualStudioState.handoverError = DailyBriefingAiBilingualL10n.format(
                "briefing.bilingual.error.handover_failed",
                localeCode: localeCode,
                error.localizedDescription
            )
        }
    }

    // MARK: - Copy, Fact Re-insert, Settings & Compose Handoff

    private func copyBilingualMarkdown(briefing: AiDailyBriefingResult) {
        guard let translation = bilingualStudioState.translation else { return }
        let markdown = DailyBriefingAiBilingualEngine.exportBilingualMarkdown(
            briefing: briefing,
            translation: translation,
            handledIds: handledMessageIds,
            localeCode: store.effectiveLocaleCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        bilingualStudioState.copiedBilingualMarkdown = true
        store.showActionToast(
            DailyBriefingAiBilingualL10n.string(
                "briefing.bilingual.toast.copied_md",
                localeCode: store.effectiveLocaleCode
            )
        )
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            bilingualStudioState.copiedBilingualMarkdown = false
        }
    }

    private func copyHandoverMarkdown(_ draft: BriefingHandoverDraft) {
        let md = DailyBriefingAiBilingualEngine.exportHandoverMarkdown(
            draft: draft,
            localeCode: store.effectiveLocaleCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        bilingualStudioState.copiedHandover = true
        store.showActionToast(
            DailyBriefingAiBilingualL10n.string(
                "briefing.bilingual.toast.copied_handover",
                localeCode: store.effectiveLocaleCode
            )
        )
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            bilingualStudioState.copiedHandover = false
        }
    }

    private func copyHandoverEmail(_ draft: BriefingHandoverDraft) {
        let text = "\(draft.subject)\n\n\(draft.body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        store.showActionToast(
            DailyBriefingAiBilingualL10n.string(
                "briefing.bilingual.toast.copied_email",
                localeCode: store.effectiveLocaleCode
            )
        )
    }

    private func reinsertMissingHandoverFacts(_ missing: [String]) {
        guard var active = bilingualStudioState.handoverDraft,
              let briefing = store.dailyBriefing,
              !missing.isEmpty else { return }
        active.body = active.body.trimmingCharacters(in: .whitespacesAndNewlines)
            + "\n\n"
            + missing.joined(separator: " · ")
        active.factGuard = DailyBriefingAiBilingualEngine.evaluateBriefingFactGuard(
            sourceBriefing: briefing,
            outputText: "\(active.subject)\n\(active.body)",
            handledIds: handledMessageIds,
            scope: active.scope
        )
        bilingualStudioState.handoverDraft = active
        store.showActionToast(
            DailyBriefingAiBilingualL10n.string(
                "briefing.bilingual.toast.facts_reinserted",
                localeCode: store.effectiveLocaleCode
            )
        )
    }

    private func openHandoverInCompose(_ draft: BriefingHandoverDraft) {
        store.prepareNewCompose()
        store.composeState.subject = draft.subject
        store.composeState.body = draft.body
        store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        bilingualStudioState.showHandoverSheet = false
        store.showBriefingSheet = false
        openWindow(id: "compose")
        store.showActionToast(
            DailyBriefingAiBilingualL10n.string(
                "briefing.bilingual.toast.opened_compose",
                localeCode: store.effectiveLocaleCode
            )
        )
        dismiss()
    }

    private func openBilingualAiSettings() {
        bilingualStudioState.showHandoverSheet = false
        store.selectedSettingsTab = .ai
        store.pendingOpenSettingsFromSheet = true
        store.showBriefingSheet = false
        dismiss()
    }
}
