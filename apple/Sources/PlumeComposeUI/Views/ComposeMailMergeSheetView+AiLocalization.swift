import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeMailMergeSheetView {
    // MARK: - Multilingual Demo Loader

    func loadMultilingualDemo() async {
        applyNewRawCsv(MailMergeAiEngine.demoMultilingualCsv(localeCode: localeCode))
        let tpl = MailMergeAiEngine.demoMultilingualTemplate(localeCode: localeCode)
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        store.composeState.subject = tpl.subject
        store.composeState.body = ComposeSignatureHelper.rejoin(
            editableBody: tpl.body,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        onDraftMutated()

        localizedVariants = [:]
        aiStudioError = nil

        if !isAiLive && isDemoActive {
            await localizeAllTargetLanguages()
        }
    }

    // MARK: - AI Localization Orchestration

    func localizeAllTargetLanguages() async {
        let targets = batchPlan.targetLanguages
        guard !targets.isEmpty else { return }

        for lang in targets {
            await localizeSingleLanguage(lang, forceRefresh: false)
        }

        if targets.contains(where: { localizedVariants[$0] != nil }) {
            isMultilingualMergeEnabled = true
        }
    }

    func localizeSingleLanguage(_ language: MailMergeAiLanguage, forceRefresh: Bool) async {
        guard !generatingAiLanguages.contains(language) else { return }
        let sourceSubject = store.composeState.subject
        let sourceBody = store.composeState.body
        let trimmedSubj = sourceSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = sourceBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSubj.isEmpty || !trimmedBody.isEmpty else {
            aiStudioError = ail("merge_ai.error.empty_draft")
            return
        }

        aiStudioError = nil
        generatingAiLanguages.insert(language)
        defer { generatingAiLanguages.remove(language) }

        do {
            let variant = try await MailMergeAiService.localize(
                store: store,
                sourceSubject: sourceSubject,
                sourceBody: sourceBody,
                sourceLanguage: batchPlan.sourceLanguage,
                targetLanguage: language,
                tone: selectedAiTone,
                uiLocaleCode: localeCode,
                isDemoActive: isDemoActive,
                forceRefresh: forceRefresh
            )
            localizedVariants[language] = variant
            if variant.language != batchPlan.sourceLanguage {
                isMultilingualMergeEnabled = true
            }
        } catch {
            aiStudioError = ailf("merge_ai.error.request_fmt", error.localizedDescription)
        }
    }

    func refreshBackTranslation(for language: MailMergeAiLanguage) async {
        guard var current = localizedVariants[language],
              !generatingAiLanguages.contains(language) else { return }
        aiStudioError = nil
        generatingAiLanguages.insert(language)
        defer { generatingAiLanguages.remove(language) }

        do {
            let back = try await MailMergeAiService.backTranslate(
                store: store,
                localizedSubject: current.localizedSubject,
                localizedBody: current.localizedBody,
                targetLanguage: language,
                tone: current.tone,
                uiLocaleCode: localeCode,
                isDemoActive: isDemoActive
            )
            current.backTranslatedSubject = back.subject
            current.backTranslatedBody = back.body
            current.placeholderAudit = MailMergeAiEngine.auditPlaceholders(
                sourceSubject: store.composeState.subject,
                sourceBody: store.composeState.body,
                localizedSubject: current.localizedSubject,
                localizedBody: current.localizedBody
            )
            current.fromCache = false
            localizedVariants[language] = current

            if isAiLive && !current.isDemo,
               let encoded = MailMergeAiEngine.encodeVariant(current) {
                let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
                let key = MailMergeAiEngine.cacheKey(
                    subject: store.composeState.subject,
                    body: store.composeState.body,
                    language: language,
                    tone: current.tone,
                    glossaryFingerprint: glossaryFp
                )
                try? await store.client.setTranslationCache(key: key, contentJson: encoded)
            }
        } catch {
            aiStudioError = ailf("merge_ai.error.request_fmt", error.localizedDescription)
        }
    }

    func recomputePlaceholderAudit(for language: MailMergeAiLanguage) {
        guard var current = localizedVariants[language] else { return }
        current.placeholderAudit = MailMergeAiEngine.auditPlaceholders(
            sourceSubject: store.composeState.subject,
            sourceBody: store.composeState.body,
            localizedSubject: current.localizedSubject,
            localizedBody: current.localizedBody
        )
        current.fromCache = false
        localizedVariants[language] = current
    }
}

// MARK: - AI Execution Service (Responses API + SQLite Cache + Demo Fallback)

@MainActor
enum MailMergeAiService {
    static func localize(
        store: AppStore,
        sourceSubject: String,
        sourceBody: String,
        sourceLanguage: MailMergeAiLanguage,
        targetLanguage: MailMergeAiLanguage,
        tone: MailMergeAiTone,
        uiLocaleCode: String,
        isDemoActive: Bool,
        forceRefresh: Bool
    ) async throws -> MailMergeLocalizedVariant {
        let isAiLive = store.settings.ai.enabled
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: uiLocaleCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let key = MailMergeAiEngine.cacheKey(
            subject: sourceSubject,
            body: sourceBody,
            language: targetLanguage,
            tone: tone,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: key),
           var cached = MailMergeAiEngine.decodeVariant(from: cachedJson),
           !(isAiLive && cached.isDemo) {
            cached.fromCache = true
            cached.placeholderAudit = MailMergeAiEngine.auditPlaceholders(
                sourceSubject: sourceSubject,
                sourceBody: sourceBody,
                localizedSubject: cached.localizedSubject,
                localizedBody: cached.localizedBody
            )
            return cached
        }

        if !isAiLive && isDemoActive {
            let demo = MailMergeAiEngine.demoLocalize(
                subject: sourceSubject,
                body: sourceBody,
                sourceLanguage: sourceLanguage,
                targetLanguage: targetLanguage,
                tone: tone,
                uiLocaleCode: uiLocaleCode,
                glossaryAppliedCount: glossaryEntries.count
            )
            if let encoded = MailMergeAiEngine.encodeVariant(demo) {
                try? await store.client.setTranslationCache(key: key, contentJson: encoded)
            }
            return demo
        }

        do {
            let expected = MailMergeEngine.extractPlaceholders(from: "\(sourceSubject)\n\(sourceBody)")
            let localizedPair: (subject: String, body: String)

            if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
                let prompt = MailMergeAiEngine.buildLocalizationPrompt(
                    subject: sourceSubject,
                    body: sourceBody,
                    targetLanguage: targetLanguage,
                    tone: tone,
                    glossaryEntries: glossaryEntries,
                    expectedPlaceholders: expected
                )
                let drafted = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLanguage.rpcLanguageCode
                )
                localizedPair = MailMergeAiEngine.parseLocalizationResponse(
                    drafted.body,
                    fallbackSubject: sourceSubject,
                    fallbackBody: sourceBody
                )
            } else {
                let masked = MailMergeAiEngine.buildMaskedTranslationInput(
                    subject: sourceSubject,
                    body: sourceBody
                )
                let translated = try await store.client.aiTranslateText(
                    subject: masked.maskedSubject,
                    body: masked.segmentedBody,
                    targetLanguage: targetLanguage.rpcLanguageCode
                )
                localizedPair = MailMergeAiEngine.restoreMaskedTranslationOutput(
                    translated,
                    mapping: masked.mapping,
                    fallbackSubject: sourceSubject
                )
            }

            let audit = MailMergeAiEngine.auditPlaceholders(
                sourceSubject: sourceSubject,
                sourceBody: sourceBody,
                localizedSubject: localizedPair.subject,
                localizedBody: localizedPair.body
            )

            let back = try await backTranslate(
                store: store,
                localizedSubject: localizedPair.subject,
                localizedBody: localizedPair.body,
                targetLanguage: targetLanguage,
                tone: tone,
                uiLocaleCode: uiLocaleCode,
                isDemoActive: isDemoActive
            )

            let variant = MailMergeLocalizedVariant(
                language: targetLanguage,
                tone: tone,
                localizedSubject: localizedPair.subject,
                localizedBody: localizedPair.body,
                backTranslatedSubject: back.subject,
                backTranslatedBody: back.body,
                placeholderAudit: audit,
                glossaryAppliedCount: glossaryEntries.count,
                fromCache: false,
                isDemo: false
            )

            if let encoded = MailMergeAiEngine.encodeVariant(variant) {
                try? await store.client.setTranslationCache(key: key, contentJson: encoded)
            }
            return variant
        } catch {
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                return MailMergeAiEngine.demoLocalize(
                    subject: sourceSubject,
                    body: sourceBody,
                    sourceLanguage: sourceLanguage,
                    targetLanguage: targetLanguage,
                    tone: tone,
                    uiLocaleCode: uiLocaleCode,
                    glossaryAppliedCount: glossaryEntries.count
                )
            }
            throw error
        }
    }

    static func backTranslate(
        store: AppStore,
        localizedSubject: String,
        localizedBody: String,
        targetLanguage: MailMergeAiLanguage,
        tone: MailMergeAiTone,
        uiLocaleCode: String,
        isDemoActive: Bool
    ) async throws -> (subject: String, body: String) {
        let isAiLive = store.settings.ai.enabled
        if !isAiLive && isDemoActive {
            return MailMergeAiEngine.demoBackTranslate(
                localizedSubject: localizedSubject,
                localizedBody: localizedBody,
                targetLanguage: targetLanguage,
                tone: tone,
                uiLocaleCode: uiLocaleCode
            )
        }

        let uiLang = MailMergeAiLanguage.uiTargetLanguage(localeCode: uiLocaleCode)
        let masked = MailMergeAiEngine.buildMaskedTranslationInput(
            subject: localizedSubject,
            body: localizedBody
        )
        do {
            let translated = try await store.client.aiTranslateText(
                subject: masked.maskedSubject,
                body: masked.segmentedBody,
                targetLanguage: uiLang.rpcLanguageCode
            )
            return MailMergeAiEngine.restoreMaskedTranslationOutput(
                translated,
                mapping: masked.mapping,
                fallbackSubject: localizedSubject
            )
        } catch {
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                return MailMergeAiEngine.demoBackTranslate(
                    localizedSubject: localizedSubject,
                    localizedBody: localizedBody,
                    targetLanguage: targetLanguage,
                    tone: tone,
                    uiLocaleCode: uiLocaleCode
                )
            }
            throw error
        }
    }
}
