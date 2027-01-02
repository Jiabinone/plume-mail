import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// AI Recurring Email Strategist drawer orchestration, SQLite KV caching (`rec_ai_strat:` / `rec_ai_loc:`),
/// Responses API execution, Undo snapshot handling, bilingual body stacking, and localized clone persistence.
extension RecurringEmailsStudioSheetView {
    var aiStrategistDrawerSlot: some View {
        let liveWarnings = RecurringAiStrategistEngine.analyzeCadenceHealth(
            schedule: effectiveDraft,
            localeCode: locale
        )
        return RecurringAiStrategistDrawerView(
            scenario: $aiScenario,
            goalPrompt: $aiGoalPrompt,
            targetLanguage: $aiTargetLanguage,
            tone: $aiTone,
            blueprint: aiBlueprint,
            liveWarnings: liveWarnings,
            isGenerating: aiIsGenerating,
            errorMessage: aiErrorMessage,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemo,
            canUndo: aiUndoSnapshot != nil,
            localeCode: locale,
            onGenerate: { forceRefresh in
                triggerAiBlueprint(forceRefresh: forceRefresh)
            },
            onApplyCopy: { blueprint in
                applyAiBlueprint(blueprint, includeCadence: false)
            },
            onApplyAll: { blueprint in
                applyAiBlueprint(blueprint, includeCadence: true)
            },
            onUndo: {
                undoLastAiApply()
            },
            onOpenMultilingual: {
                openMultilingualStudio()
            },
            onOpenAiSettings: {
                openAiSettingsFromRecurring()
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiDrawer = false
                }
            }
        )
    }

    var aiMultilingualSheetContent: some View {
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        return RecurringAiMultilingualSheetView(
            sourceSchedule: effectiveDraft,
            variant: $aiLocalizedVariant,
            targetLanguage: $aiLocalizeTargetLanguage,
            tone: $aiLocalizeTone,
            isGenerating: aiIsLocalizing,
            isSavingClone: aiIsSavingClone,
            errorMessage: aiLocalizeError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemo,
            glossaryCount: glossaryCount,
            localeCode: locale,
            onOptionChanged: {
                triggerAiLocalization(forceRefresh: false)
            },
            onRegenerate: {
                triggerAiLocalization(forceRefresh: true)
            },
            onCopyLocalized: { variant in
                copyLocalizedVariant(variant)
            },
            onApplyCurrent: { variant in
                applyLocalizedVariant(variant, bilingualStack: false)
            },
            onStackBilingual: { variant in
                applyLocalizedVariant(variant, bilingualStack: true)
            },
            onSaveClone: { variant in
                Task { await saveLocalizedCloneSchedule(variant) }
            },
            onReinsertMissingTokens: {
                reinsertMissingTokensIntoLocalizedVariant()
            },
            onOpenAiSettings: {
                showAiMultilingualSheet = false
                openAiSettingsFromRecurring()
            }
        )
    }

    func resolvedDefaultAiLanguage() -> TranslationTargetLanguage {
        let configured = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return configured.lowercased().hasPrefix("en") ? .en : TranslationTargetLanguage.from(code: configured)
        }
        return locale.lowercased().hasPrefix("en") ? .en : TranslationTargetLanguage.from(code: locale)
    }

    func resolvedDefaultLocalizeLanguage() -> TranslationTargetLanguage {
        let sample = "\(effectiveDraft.subject)\n\(effectiveDraft.textBody)"
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample) {
            let sourceLang = TranslationTargetLanguage.from(code: detected)
            if sourceLang == .zhHans { return .en }
            if sourceLang == .en {
                return AppLanguage.from(code: locale) == .zhHans ? .zhHans : .ja
            }
        }
        return AppLanguage.from(code: locale) == .zhHans ? .en : .ja
    }

    func toggleAiStrategistDrawer() {
        if !aiTargetLanguageInitialized {
            aiTargetLanguage = resolvedDefaultAiLanguage()
            aiTargetLanguageInitialized = true
        }
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer.toggle()
        }
        if showAiDrawer && aiBlueprint == nil && !aiIsGenerating {
            triggerAiBlueprint(forceRefresh: false)
        }
    }

    func openMultilingualStudio() {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: locale)
        aiLocalizeTargetLanguage = resolvedDefaultLocalizeLanguage()
        aiLocalizeTone = aiTone
        aiLocalizedVariant = nil
        aiLocalizeError = nil
        showAiMultilingualSheet = true
        triggerAiLocalization(forceRefresh: false)
    }

    func triggerAiBlueprint(forceRefresh: Bool) {
        aiTask?.cancel()
        aiTask = Task { @MainActor in
            await runAiBlueprint(forceRefresh: forceRefresh)
        }
    }

    func triggerAiLocalization(forceRefresh: Bool) {
        aiLocalizeTask?.cancel()
        aiLocalizeTask = Task { @MainActor in
            await runAiLocalization(
                targetLanguage: aiLocalizeTargetLanguage,
                tone: aiLocalizeTone,
                forceRefresh: forceRefresh
            )
        }
    }

    @MainActor
    func runAiBlueprint(forceRefresh: Bool) async {
        aiErrorMessage = nil
        let scenario = aiScenario
        let goal = aiGoalPrompt
        let targetLang = aiTargetLanguage
        let tone = aiTone
        let recipientHints = [toText, ccText].joined(separator: ", ")

        let glossary = RecurringAiStrategistEngine.activeGlossaryEntries(
            matching: [goal, effectiveDraft.subject, effectiveDraft.textBody],
            isDemo: isDemo,
            localeCode: locale
        )
        let cacheKey = RecurringAiStrategistEngine.cacheKeyBlueprint(
            scenario: scenario,
            goalPrompt: goal,
            targetLanguage: targetLang,
            tone: tone,
            recipientHints: recipientHints,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = RecurringAiStrategistEngine.decodeCache(
               cachedJson,
               as: RecurringAiBlueprint.self,
               skipDemoEntries: true,
               isDemoPredicate: { $0.isDemoFallback }
           ) {
            cached.isFromCache = true
            aiBlueprint = cached
            return
        }

        if !store.settings.ai.enabled {
            aiBlueprint = RecurringAiStrategistEngine.demoBlueprint(
                scenario: scenario,
                goalPrompt: goal,
                targetLanguage: targetLang,
                tone: tone,
                recipientHints: recipientHints,
                localeCode: locale,
                markAsDemo: isDemo
            )
            return
        }

        aiIsGenerating = true
        defer { aiIsGenerating = false }

        let prompt = RecurringAiStrategistEngine.buildBlueprintPrompt(
            scenario: scenario,
            goalPrompt: goal,
            targetLanguage: targetLang,
            tone: tone,
            recipientHints: recipientHints,
            glossaryEntries: glossary.entries
        )

        do {
            let generated: RecurringAiBlueprint
            if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                generated = RecurringAiStrategistEngine.parseBlueprintResponse(
                    rawText: res.body,
                    scenario: scenario,
                    goalPrompt: goal,
                    targetLanguage: targetLang,
                    tone: tone,
                    recipientHints: recipientHints,
                    localeCode: locale
                )
            } else {
                let seed = RecurringAiStrategistEngine.demoBlueprint(
                    scenario: scenario,
                    goalPrompt: goal,
                    targetLanguage: targetLang,
                    tone: tone,
                    recipientHints: recipientHints,
                    localeCode: locale,
                    markAsDemo: false
                )
                let tr = try await store.client.aiTranslateText(
                    subject: seed.subject,
                    body: seed.textBody,
                    targetLanguage: targetLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                generated = RecurringAiBlueprint(
                    title: seed.title,
                    subject: tr.translatedSubject.isEmpty ? seed.subject : tr.translatedSubject,
                    textBody: tr.translatedBody.isEmpty ? seed.textBody : tr.translatedBody,
                    cadenceAdvice: seed.cadenceAdvice,
                    warnings: seed.warnings,
                    detectedPlaceholders: RecurringAiStrategistEngine.extractPlaceholders(
                        from: "\(tr.translatedSubject)\n\(tr.translatedBody)"
                    ),
                    targetLanguage: targetLang,
                    tone: tone,
                    isFromCache: false,
                    isDemoFallback: false
                )
            }

            aiBlueprint = generated
            if !generated.isDemoFallback,
               let encoded = RecurringAiStrategistEngine.encodeCache(generated) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiErrorMessage = RecurringAiStrategistL10n.format(
                "rec_ai.error.ai_failed",
                localeCode: locale,
                error.localizedDescription
            )
        }
    }

    @MainActor
    func runAiLocalization(
        targetLanguage: TranslationTargetLanguage,
        tone: RecurringAiTone,
        forceRefresh: Bool
    ) async {
        aiLocalizeError = nil
        let srcTitle = effectiveDraft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let srcSubject = effectiveDraft.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let srcBody = effectiveDraft.textBody.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !srcSubject.isEmpty || !srcBody.isEmpty else {
            aiLocalizedVariant = nil
            aiLocalizeError = RecurringAiStrategistL10n.string("rec_ai.ml.empty_source", localeCode: locale)
            return
        }

        let glossary = RecurringAiStrategistEngine.activeGlossaryEntries(
            matching: [srcTitle, srcSubject, srcBody],
            isDemo: isDemo,
            localeCode: locale
        )
        let cacheKey = RecurringAiStrategistEngine.cacheKeyVariant(
            title: srcTitle,
            subject: srcSubject,
            textBody: srcBody,
            targetLanguage: targetLanguage,
            tone: tone,
            uiLocaleCode: locale,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = RecurringAiStrategistEngine.decodeCache(
               cachedJson,
               as: RecurringAiLocalizedVariant.self,
               skipDemoEntries: true,
               isDemoPredicate: { $0.isDemoFallback }
           ) {
            cached.isFromCache = true
            aiLocalizedVariant = cached
            return
        }

        if !store.settings.ai.enabled {
            aiLocalizedVariant = RecurringAiStrategistEngine.demoLocalizedVariant(
                sourceTitle: srcTitle,
                sourceSubject: srcSubject,
                sourceBody: srcBody,
                targetLanguage: targetLanguage,
                tone: tone,
                uiLocaleCode: locale,
                markAsDemo: isDemo
            )
            return
        }

        aiIsLocalizing = true
        defer { aiIsLocalizing = false }

        let built = RecurringAiStrategistEngine.buildLocalizationPrompt(
            sourceTitle: srcTitle,
            sourceSubject: srcSubject,
            sourceBody: srcBody,
            targetLanguage: targetLanguage,
            tone: tone,
            uiLocaleCode: locale,
            glossaryEntries: glossary.entries
        )

        do {
            let variant: RecurringAiLocalizedVariant
            if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: built.prompt,
                    outputLanguage: targetLanguage.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                variant = RecurringAiStrategistEngine.parseLocalizationResponse(
                    rawText: res.body,
                    sourceTitle: srcTitle,
                    sourceSubject: srcSubject,
                    sourceBody: srcBody,
                    targetLanguage: targetLanguage,
                    tone: tone,
                    uiLocaleCode: locale,
                    shieldMap: built.shieldMap
                )
            } else {
                variant = try await localizeViaTranslationFallback(
                    srcTitle: srcTitle,
                    srcSubject: srcSubject,
                    srcBody: srcBody,
                    targetLanguage: targetLanguage,
                    tone: tone,
                    shieldMap: built.shieldMap
                )
                guard !Task.isCancelled else { return }
            }

            aiLocalizedVariant = variant
            if !variant.isDemoFallback,
               let encoded = RecurringAiStrategistEngine.encodeCache(variant) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiLocalizeError = RecurringAiStrategistL10n.format(
                "rec_ai.error.ai_failed",
                localeCode: locale,
                error.localizedDescription
            )
        }
    }

    private func localizeViaTranslationFallback(
        srcTitle: String,
        srcSubject: String,
        srcBody: String,
        targetLanguage: TranslationTargetLanguage,
        tone: RecurringAiTone,
        shieldMap: [(token: String, marker: String)]
    ) async throws -> RecurringAiLocalizedVariant {
        let shieldedSubj = RecurringAiStrategistEngine.shieldPlaceholders(srcSubject).shielded
        let shieldedBody = RecurringAiStrategistEngine.shieldPlaceholders(srcBody).shielded
        let tr = try await store.client.aiTranslateText(
            subject: shieldedSubj,
            body: shieldedBody,
            targetLanguage: targetLanguage.aiLanguageCode
        )
        let locSubj = RecurringAiStrategistEngine.restorePlaceholders(
            tr.translatedSubject.isEmpty ? shieldedSubj : tr.translatedSubject,
            map: shieldMap
        )
        let locBody = RecurringAiStrategistEngine.restorePlaceholders(
            tr.translatedBody.isEmpty ? shieldedBody : tr.translatedBody,
            map: shieldMap
        )

        let uiLang = TranslationTargetLanguage.from(code: locale)
        var backSubj = locSubj
        var backBody = locBody
        if targetLanguage != uiLang,
           let backTr = try? await store.client.aiTranslateText(
               subject: locSubj,
               body: locBody,
               targetLanguage: uiLang.aiLanguageCode
           ) {
            if !backTr.translatedSubject.isEmpty { backSubj = backTr.translatedSubject }
            if !backTr.translatedBody.isEmpty { backBody = backTr.translatedBody }
        }

        let seed = RecurringAiStrategistEngine.demoLocalizedVariant(
            sourceTitle: srcTitle,
            sourceSubject: srcSubject,
            sourceBody: srcBody,
            targetLanguage: targetLanguage,
            tone: tone,
            uiLocaleCode: locale,
            markAsDemo: false
        )
        let guardResult = RecurringAiStrategistEngine.verifyTokenAndFactPreservation(
            sourceSubject: srcSubject,
            sourceBody: srcBody,
            localizedSubject: locSubj,
            localizedBody: locBody
        )
        return RecurringAiLocalizedVariant(
            targetLanguage: targetLanguage,
            tone: tone,
            localizedTitle: seed.localizedTitle,
            localizedSubject: locSubj,
            localizedBody: locBody,
            backTranslationSubject: backSubj,
            backTranslationBody: backBody,
            culturalNote: seed.culturalNote,
            guardResult: guardResult,
            isFromCache: false,
            isDemoFallback: false
        )
    }

    // MARK: - Delivery Actions & Undo

    func applyAiBlueprint(_ blueprint: RecurringAiBlueprint, includeCadence: Bool) {
        aiUndoSnapshot = RecurringAiUndoSnapshot(from: draft)
        draft.title = String(blueprint.title.prefix(120))
        draft.subject = String(blueprint.subject.prefix(240))
        draft.textBody = blueprint.textBody
        if includeCadence {
            draft.cadence = blueprint.cadenceAdvice.cadence
            draft.hour = blueprint.cadenceAdvice.hour
            draft.minute = blueprint.cadenceAdvice.minute
            draft.weekday = blueprint.cadenceAdvice.weekday
            draft.dayOfMonth = blueprint.cadenceAdvice.dayOfMonth
        }
        store.showActionToast(
            RecurringAiStrategistL10n.string(
                includeCadence ? "rec_ai.toast.applied_all" : "rec_ai.toast.applied_copy",
                localeCode: locale
            )
        )
    }

    func undoLastAiApply() {
        guard let snapshot = aiUndoSnapshot else { return }
        snapshot.apply(to: &draft)
        aiUndoSnapshot = nil
        store.showActionToast(RecurringAiStrategistL10n.string("rec_ai.toast.undone", localeCode: locale))
    }

    func applyLocalizedVariant(_ variant: RecurringAiLocalizedVariant, bilingualStack: Bool) {
        aiUndoSnapshot = RecurringAiUndoSnapshot(from: draft)
        if bilingualStack {
            draft.textBody = RecurringAiStrategistEngine.buildBilingualStackedBody(
                localizedBody: variant.localizedBody,
                sourceBody: draft.textBody,
                targetLanguage: variant.targetLanguage,
                localeCode: locale
            )
            store.showActionToast(RecurringAiStrategistL10n.string("rec_ai.toast.applied_bilingual", localeCode: locale))
        } else {
            let trimmedTitle = variant.localizedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedTitle.isEmpty { draft.title = String(trimmedTitle.prefix(120)) }
            let trimmedSubj = variant.localizedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSubj.isEmpty { draft.subject = String(trimmedSubj.prefix(240)) }
            draft.textBody = variant.localizedBody
            store.showActionToast(RecurringAiStrategistL10n.string("rec_ai.toast.applied_localized", localeCode: locale))
        }
        showAiMultilingualSheet = false
    }

    @MainActor
    func saveLocalizedCloneSchedule(_ variant: RecurringAiLocalizedVariant) async {
        aiLocalizeError = nil
        aiIsSavingClone = true
        defer { aiIsSavingClone = false }

        var clone = RecurringAiStrategistEngine.buildLocalizedCloneSchedule(from: effectiveDraft, variant: variant)
        if clone.accountId.isEmpty {
            clone.accountId = store.accounts.first?.id ?? ""
        }
        if let validationErr = clone.validationError(localeCode: locale) {
            aiLocalizeError = validationErr
            return
        }

        do {
            let saved = try await store.client.upsertRecurringSchedule(clone)
            if let idx = schedules.firstIndex(where: { $0.id == saved.id }) {
                schedules[idx] = saved
            } else {
                schedules.insert(saved, at: 0)
            }
            selectSchedule(saved)
            showAiMultilingualSheet = false
            store.showActionToast(
                RecurringAiStrategistL10n.format("rec_ai.toast.clone_saved", localeCode: locale, saved.title)
            )
        } catch {
            aiLocalizeError = RecurringAiStrategistL10n.format(
                "rec_ai.error.clone_failed",
                localeCode: locale,
                error.localizedDescription
            )
        }
    }

    func copyLocalizedVariant(_ variant: RecurringAiLocalizedVariant) {
        let combined = "\(variant.localizedSubject)\n\n\(variant.localizedBody)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(combined, forType: .string)
        store.showActionToast(RecurringAiStrategistL10n.string("rec_ai.toast.copied", localeCode: locale))
    }

    func reinsertMissingTokensIntoLocalizedVariant() {
        guard var current = aiLocalizedVariant else { return }
        let check = RecurringAiStrategistEngine.verifyTokenAndFactPreservation(
            sourceSubject: effectiveDraft.subject,
            sourceBody: effectiveDraft.textBody,
            localizedSubject: current.localizedSubject,
            localizedBody: current.localizedBody
        )
        let missing = check.missingTokens + check.missingFacts
        guard !missing.isEmpty else { return }
        let suffix = "\n\n" + missing.joined(separator: " · ")
        current.localizedBody = current.localizedBody.trimmingCharacters(in: .whitespacesAndNewlines) + suffix
        current.guardResult = RecurringAiStrategistEngine.verifyTokenAndFactPreservation(
            sourceSubject: effectiveDraft.subject,
            sourceBody: effectiveDraft.textBody,
            localizedSubject: current.localizedSubject,
            localizedBody: current.localizedBody
        )
        aiLocalizedVariant = current
        store.showActionToast(RecurringAiStrategistL10n.string("rec_ai.toast.tokens_reinserted", localeCode: locale))
    }

    func openAiSettingsFromRecurring() {
        dismiss()
        store.selectedSettingsTab = .ai
        openSettings()
    }
}
