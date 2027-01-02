import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeCalendarInviteSheetView {
    // MARK: - Header Controls & Drawer Host

    @ViewBuilder
    var aiArchitectHeaderControls: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if undoDraftSnapshot != nil {
                Button {
                    undoAiPlanApply()
                } label: {
                    Label(
                        CalendarInviteAiL10n.string("cal_invite_ai.header.undo", localeCode: localeCode),
                        systemImage: "arrow.uturn.backward"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .help(CalendarInviteAiL10n.string("cal_invite_ai.header.undo_help", localeCode: localeCode))
            }

            let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiArchitectDrawer.toggle()
                }
                TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(CalendarInviteAiL10n.string("cal_invite_ai.header.toggle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(showAiArchitectDrawer ? palette.accentAi : palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(pillShape.fill(showAiArchitectDrawer ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(
                    pillShape.strokeBorder(
                        showAiArchitectDrawer ? palette.accentAi.opacity(0.45) : palette.borderStrong.opacity(0.7),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .help(CalendarInviteAiL10n.string("cal_invite_ai.header.toggle_help", localeCode: localeCode))
        }
    }

    var aiArchitectDrawerPane: some View {
        CalendarInviteAiArchitectDrawerView(
            store: store,
            draft: draft,
            promptText: $aiPromptText,
            targetLanguage: $aiTargetLanguage,
            secondaryLanguage: $aiSecondaryLanguage,
            layout: $aiLayout,
            tone: $aiTone,
            plan: aiPlan,
            isRunning: isRunningAiArchitect,
            errorMessage: aiErrorMessage,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            onGenerateFromPrompt: { triggerAiArchitect(useComposeContext: false) },
            onExtractFromEmail: { triggerAiArchitect(useComposeContext: true) },
            onLocalizeCurrentDraft: { triggerLocalizeCurrentDraft() },
            onShiftTimeHours: { hours in applySuggestedTimeShift(hours: hours) },
            onInspectVerify: { showBilingualVerifySheet = true },
            onApplyPlan: { plan in applyAiPlanToDraft(plan) },
            onDismissForSettings: {
                store.selectedSettingsTab = .ai
                dismiss()
            }
        )
    }

    @ViewBuilder
    var bilingualVerifySheetContent: some View {
        if let plan = aiPlan {
            CalendarInviteAiBilingualPreviewSheetView(
                draft: draft,
                initialPlan: plan,
                glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
                localeCode: localeCode,
                onApplyEditedPlan: { editedPlan in
                    aiPlan = editedPlan
                    applyAiPlanToDraft(editedPlan)
                }
            )
            .plumeThemeScope()
        }
    }

    // MARK: - Async AI Orchestration

    func triggerAiArchitect(useComposeContext: Bool) {
        aiArchitectTask?.cancel()
        aiArchitectTask = Task {
            await runAiArchitect(useComposeContext: useComposeContext)
        }
    }

    func triggerLocalizeCurrentDraft() {
        aiArchitectTask?.cancel()
        aiArchitectTask = Task {
            await localizeCurrentDraftBilingually()
        }
    }

    func runAiArchitect(useComposeContext: Bool) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let composeSubject = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let composeBody = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let replyContext = store.selectedDetail?.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPrompt = aiPromptText.trimmingCharacters(in: .whitespacesAndNewlines)

        let effectivePrompt: String
        if useComposeContext {
            let parts = [
                composeSubject.isEmpty ? nil : "Subject: \(composeSubject)",
                composeBody.isEmpty ? nil : "Draft Body: \(String(composeBody.prefix(700)))",
                (replyContext?.isEmpty == false) ? "Thread Context: \(String(replyContext!.prefix(700)))" : nil,
            ].compactMap { $0 }
            effectivePrompt = parts.isEmpty ? trimmedPrompt : parts.joined(separator: "\n")
        } else {
            effectivePrompt = trimmedPrompt
        }

        if effectivePrompt.isEmpty && draft.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isDemoActive {
            aiErrorMessage = CalendarInviteAiL10n.string("cal_invite_ai.error.empty_prompt", localeCode: localeCode)
            return
        }

        aiErrorMessage = nil
        isRunningAiArchitect = true
        defer { isRunningAiArchitect = false }

        let isAiLive = store.settings.ai.enabled
        let cacheInput = "\(effectivePrompt)|\(draft.summary)|\(draft.duration.minutes)|\(draft.timeZoneId)"
        let cacheKey = CalendarInviteAiEngine.cacheKey(
            input: cacheInput,
            targetLanguage: aiTargetLanguage,
            secondaryLanguage: aiSecondaryLanguage,
            layout: aiLayout,
            tone: aiTone,
            glossaryFingerprint: glossaryFp
        )

        if !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = CalendarInviteAiEngine.decodePlan(from: cachedJson),
           !(isAiLive && cached.isDemo) {
            cached.fromCache = true
            aiPlan = cached
            return
        }

        if isDemoActive && !isAiLive {
            aiPlan = CalendarInviteAiEngine.demoArchitectPlan(
                promptText: effectivePrompt,
                currentDraft: draft,
                targetLanguage: aiTargetLanguage,
                secondaryLanguage: aiSecondaryLanguage,
                layout: aiLayout,
                tone: aiTone,
                localeCode: localeCode
            )
            return
        }

        if !isAiLive {
            aiPlan = CalendarInviteAiEngine.buildHeuristicPlan(
                promptText: effectivePrompt,
                currentDraft: draft,
                targetLanguage: aiTargetLanguage,
                secondaryLanguage: aiSecondaryLanguage,
                layout: aiLayout,
                tone: aiTone,
                localeCode: localeCode
            )
            return
        }

        do {
            let prompt = CalendarInviteAiEngine.buildArchitectPrompt(
                promptText: effectivePrompt,
                composeSubject: useComposeContext ? composeSubject : "",
                composeBody: useComposeContext ? composeBody : "",
                replyThreadContext: useComposeContext ? replyContext : nil,
                currentDraft: draft,
                targetLanguage: aiTargetLanguage,
                secondaryLanguage: aiSecondaryLanguage,
                layout: aiLayout,
                tone: aiTone,
                glossaryEntries: glossaryEntries,
                uiLocaleCode: localeCode
            )
            let plan = try await executeLiveAiPlanRequest(
                prompt: prompt,
                fallbackInput: effectivePrompt
            )
            guard !Task.isCancelled else { return }
            aiPlan = plan
            if !isDemoActive, let encoded = CalendarInviteAiEngine.encodePlan(plan) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                aiPlan = CalendarInviteAiEngine.demoArchitectPlan(
                    promptText: effectivePrompt,
                    currentDraft: draft,
                    targetLanguage: aiTargetLanguage,
                    secondaryLanguage: aiSecondaryLanguage,
                    layout: aiLayout,
                    tone: aiTone,
                    localeCode: localeCode
                )
            } else {
                aiErrorMessage = CalendarInviteAiL10n.format(
                    "cal_invite_ai.error.request_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    func localizeCurrentDraftBilingually() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let trimmedSummary = draft.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNotes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedSummary.isEmpty && trimmedNotes.isEmpty && !isDemoActive {
            aiErrorMessage = CalendarInviteAiL10n.string("cal_invite_ai.error.empty_prompt", localeCode: localeCode)
            return
        }

        aiErrorMessage = nil
        isRunningAiArchitect = true
        defer { isRunningAiArchitect = false }

        let isAiLive = store.settings.ai.enabled
        let cacheInput = "localize|\(trimmedSummary)|\(trimmedNotes)|\(draft.duration.minutes)|\(draft.timeZoneId)"
        let cacheKey = CalendarInviteAiEngine.cacheKey(
            input: cacheInput,
            targetLanguage: aiTargetLanguage,
            secondaryLanguage: aiSecondaryLanguage,
            layout: aiLayout,
            tone: aiTone,
            glossaryFingerprint: glossaryFp
        )

        if !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = CalendarInviteAiEngine.decodePlan(from: cachedJson),
           !(isAiLive && cached.isDemo) {
            cached.fromCache = true
            aiPlan = cached
            return
        }

        if isDemoActive && !isAiLive {
            aiPlan = CalendarInviteAiEngine.demoArchitectPlan(
                promptText: "\(trimmedSummary)\n\(trimmedNotes)",
                currentDraft: draft,
                targetLanguage: aiTargetLanguage,
                secondaryLanguage: aiSecondaryLanguage,
                layout: aiLayout,
                tone: aiTone,
                localeCode: localeCode
            )
            return
        }

        if !isAiLive {
            aiPlan = CalendarInviteAiEngine.buildHeuristicPlan(
                promptText: "\(trimmedSummary)\n\(trimmedNotes)",
                currentDraft: draft,
                targetLanguage: aiTargetLanguage,
                secondaryLanguage: aiSecondaryLanguage,
                layout: aiLayout,
                tone: aiTone,
                localeCode: localeCode
            )
            return
        }

        do {
            let prompt = CalendarInviteAiEngine.buildLocalizeCurrentDraftPrompt(
                currentDraft: draft,
                targetLanguage: aiTargetLanguage,
                secondaryLanguage: aiSecondaryLanguage,
                layout: aiLayout,
                tone: aiTone,
                glossaryEntries: glossaryEntries,
                uiLocaleCode: localeCode
            )
            let plan = try await executeLiveAiPlanRequest(
                prompt: prompt,
                fallbackInput: "\(trimmedSummary)\n\(trimmedNotes)"
            )
            guard !Task.isCancelled else { return }
            aiPlan = plan
            if !isDemoActive, let encoded = CalendarInviteAiEngine.encodePlan(plan) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                aiPlan = CalendarInviteAiEngine.demoArchitectPlan(
                    promptText: "\(trimmedSummary)\n\(trimmedNotes)",
                    currentDraft: draft,
                    targetLanguage: aiTargetLanguage,
                    secondaryLanguage: aiSecondaryLanguage,
                    layout: aiLayout,
                    tone: aiTone,
                    localeCode: localeCode
                )
            } else {
                aiErrorMessage = CalendarInviteAiL10n.format(
                    "cal_invite_ai.error.request_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    /// Executes live Responses API request via `aiDraftReply` anchored to an active/recent message,
    /// falling back gracefully to `aiTranslateText` on a deterministic scaffold when the mailbox has zero messages.
    private func executeLiveAiPlanRequest(
        prompt: String,
        fallbackInput: String
    ) async throws -> CalendarInviteAiPlan {
        if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
            let drafted = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: aiTargetLanguage.aiLanguageCode
            )
            return CalendarInviteAiEngine.parseAiPlan(
                raw: drafted.body,
                fallbackDraft: draft,
                targetLanguage: aiTargetLanguage,
                secondaryLanguage: aiSecondaryLanguage,
                layout: aiLayout,
                tone: aiTone,
                localeCode: localeCode
            )
        }

        // Zero-message mailbox fallback: translate structured local scaffold via aiTranslateText
        var scaffold = CalendarInviteAiEngine.buildHeuristicPlan(
            promptText: fallbackInput,
            currentDraft: draft,
            targetLanguage: aiTargetLanguage,
            secondaryLanguage: aiSecondaryLanguage,
            layout: aiLayout,
            tone: aiTone,
            localeCode: localeCode
        )
        let translated = try await store.client.aiTranslateText(
            subject: scaffold.titlePrimary,
            body: scaffold.formattedNotes,
            targetLanguage: aiTargetLanguage.aiLanguageCode
        )
        let primaryTitle = translated.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let translatedBody = translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !primaryTitle.isEmpty {
            scaffold.titlePrimary = primaryTitle
            scaffold.formattedTitle = CalendarInviteAiEngine.formatBilingualTitle(
                primary: primaryTitle,
                secondary: scaffold.titleSecondary,
                layout: aiLayout
            )
        }
        if !translatedBody.isEmpty {
            scaffold.formattedNotes = translatedBody
        }
        scaffold.isHeuristicFallback = false
        return scaffold
    }

    // MARK: - Draft Mutation & Undo

    func applyAiPlanToDraft(_ plan: CalendarInviteAiPlan) {
        undoDraftSnapshot = draft
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft = CalendarInviteAiEngine.applyPlan(plan, to: draft)
        }
        showTemporaryFeedback(CalendarInviteAiL10n.string("cal_invite_ai.feedback.applied", localeCode: localeCode))
    }

    func applySuggestedTimeShift(hours: Int) {
        if undoDraftSnapshot == nil {
            undoDraftSnapshot = draft
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft.startDate = draft.startDate.addingTimeInterval(TimeInterval(hours * 3600))
        }
        let deltaLabel = hours > 0 ? "+\(hours)h" : "\(hours)h"
        showTemporaryFeedback(
            CalendarInviteAiL10n.format("cal_invite_ai.feedback.shifted_fmt", localeCode: localeCode, deltaLabel)
        )
    }

    func undoAiPlanApply() {
        guard let snapshot = undoDraftSnapshot else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft = snapshot
            undoDraftSnapshot = nil
        }
        showTemporaryFeedback(CalendarInviteAiL10n.string("cal_invite_ai.feedback.undone", localeCode: localeCode))
    }
}
