import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

struct ComposeClarityAiUndoSnapshot: Equatable {
    let beforeSubject: String
    let beforeBody: String
    let afterSubject: String
    let afterBody: String
}

extension ComposeWindowView {
    // MARK: - AI Clarity & Bilingual Executive Studio

    func clarityAiRewriterSheetView() -> some View {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let locale = store.effectiveLocaleCode
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: demoActive, localeCode: locale)

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let sourceSample = [store.composeState.subject, split.editableBody]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        let initialTarget: TranslationTargetLanguage = {
            if let suggested = store.composeState.suggestedTranslateLanguage {
                return suggested
            }
            if !sourceSample.isEmpty,
               let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sourceSample) {
                return TranslationTargetLanguage.from(code: detected)
            }
            return TranslationTargetLanguage.from(code: locale)
        }()

        let canUndo = clarityAiUndoSnapshot.map {
            $0.afterSubject == store.composeState.subject && $0.afterBody == store.composeState.body
        } ?? false

        return ComposeClarityAiRewriterSheetView(
            localeCode: locale,
            originalSubject: store.composeState.subject,
            originalEditableBody: split.editableBody,
            signature: store.activeComposeSignature,
            isDemoMode: demoActive,
            isAiEnabled: store.settings.ai.enabled,
            isLocalEndpoint: isLocalEndpoint,
            endpointHost: endpointHost,
            isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
            initialTargetLanguage: initialTarget,
            glossaryCount: TranslationGlossaryStore.shared.enabledCount,
            canUndo: canUndo,
            onRunRewrite: { preset, targetLang, forceRefresh in
                try await runClarityAiRewrite(
                    preset: preset,
                    targetLanguage: targetLang,
                    forceRefresh: forceRefresh
                )
            },
            onRunBackTranslation: { subject, body, targetLang in
                try await runClarityAiBackTranslation(
                    subject: subject,
                    body: body,
                    targetLanguage: targetLang
                )
            },
            onApplyDraft: { newSubject, newBody in
                applyClarityAiDraft(subject: newSubject, editableBody: newBody)
            },
            onInsertBilingual: { newSubject, primaryBody, parallelBody, _ in
                insertClarityAiBilingual(
                    subject: newSubject,
                    primaryBody: primaryBody,
                    parallelBody: parallelBody
                )
            },
            onUndo: {
                undoClarityAiRewrite()
            },
            onLoadDemoSample: demoActive ? {
                let sample = ComposeClarityAiEngine.sampleDemoDraft(localeCode: locale)
                let currentSplit = ComposeSignatureHelper.splitBodyAndSignature(
                    store.composeState.body,
                    signature: store.activeComposeSignature
                )
                store.composeState.subject = sample.subject
                store.composeState.body = ComposeSignatureHelper.rejoin(
                    editableBody: sample.body,
                    trailingSignatureBlock: currentSplit.trailingSignatureBlock
                )
                draftSaved = false
                scheduleDraftAutosave()
                return sample
            } : nil,
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            }
        )
        .plumeThemeScope()
    }

    @MainActor
    func runClarityAiRewrite(
        preset: ComposeClarityAiPreset,
        targetLanguage: TranslationTargetLanguage,
        forceRefresh: Bool
    ) async throws -> (result: ComposeClarityAiRewriteResult, isCached: Bool) {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let locale = store.effectiveLocaleCode
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: demoActive, localeCode: locale)

        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let sourceSubject = store.composeState.subject
        let sourceBody = split.editableBody

        if !store.settings.ai.enabled || isCloudBlockedByPrivacy {
            let demo = ComposeClarityAiEngine.demoRewrite(
                subject: sourceSubject,
                body: sourceBody,
                preset: preset,
                targetLanguage: targetLanguage,
                uiLocale: locale,
                glossaryCount: glossaryEntries.count
            )
            return (demo, false)
        }

        let hasSourceContent = !sourceSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !sourceBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !hasSourceContent && demoActive {
            let demo = ComposeClarityAiEngine.demoRewrite(
                subject: sourceSubject,
                body: sourceBody,
                preset: preset,
                targetLanguage: targetLanguage,
                uiLocale: locale,
                glossaryCount: glossaryEntries.count
            )
            return (demo, false)
        }

        let cacheKey = ComposeClarityAiEngine.cacheKey(
            subject: sourceSubject,
            body: sourceBody,
            preset: preset,
            targetLanguage: targetLanguage,
            glossaryFingerprint: glossaryFingerprint,
            uiLocale: locale
        )

        if !forceRefresh,
           !demoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cachedResult = ComposeClarityAiEngine.decodeCacheEnvelope(from: cachedJson) {
            return (cachedResult, true)
        }

        let prompt = ComposeClarityAiEngine.buildPrompt(
            subject: sourceSubject,
            body: sourceBody,
            preset: preset,
            targetLanguage: targetLanguage,
            report: clarityReport,
            uiLocale: locale,
            glossaryEntries: glossaryEntries
        )

        do {
            let res = try await store.client.aiCompleteText(
                system: "Compose Clarity Bilingual Rewrite",
                prompt: prompt,
                scenario: "compose",
                outputLanguage: targetLanguage.aiLanguageCode,
                responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            let parsed = ComposeClarityAiEngine.parseRewriteResponse(
                rawText: res.text,
                fallbackSubject: sourceSubject,
                fallbackBody: sourceBody,
                preset: preset,
                targetLanguage: targetLanguage,
                glossaryCount: glossaryEntries.count,
                usedLiveAi: true
            )
            if !demoActive, let encoded = ComposeClarityAiEngine.encodeCacheEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return (parsed, false)
        } catch {
            if demoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                let demo = ComposeClarityAiEngine.demoRewrite(
                    subject: sourceSubject,
                    body: sourceBody,
                    preset: preset,
                    targetLanguage: targetLanguage,
                    uiLocale: locale,
                    glossaryCount: glossaryEntries.count
                )
                return (demo, false)
            }
            throw error
        }
    }

    @MainActor
    func runClarityAiBackTranslation(
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage
    ) async throws -> String {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let locale = store.effectiveLocaleCode
        let uiLang = TranslationTargetLanguage.from(code: locale)

        if !store.settings.ai.enabled || isCloudBlockedByPrivacy {
            let demo = ComposeClarityAiEngine.demoRewrite(
                subject: subject,
                body: body,
                preset: .executiveBluf,
                targetLanguage: targetLanguage,
                uiLocale: locale
            )
            return demo.backTranslation ?? body
        }

        do {
            let res = try await store.client.aiTranslateText(
                subject: subject,
                body: body,
                targetLanguage: uiLang.aiLanguageCode,
                tone: "literal",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            let subj = res.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            let trBody = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !subj.isEmpty && !trBody.isEmpty {
                return "\(subj)\n\n\(trBody)"
            }
            return trBody.isEmpty ? body : trBody
        } catch {
            if demoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                return body
            }
            throw error
        }
    }

    func applyClarityAiDraft(subject newSubject: String, editableBody newEditableBody: String) {
        let beforeSubject = store.composeState.subject
        let beforeBody = store.composeState.body
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            beforeBody,
            signature: store.activeComposeSignature
        )
        let rejoinedBody = ComposeSignatureHelper.rejoin(
            editableBody: newEditableBody,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        clarityAiUndoSnapshot = ComposeClarityAiUndoSnapshot(
            beforeSubject: beforeSubject,
            beforeBody: beforeBody,
            afterSubject: newSubject,
            afterBody: rejoinedBody
        )
        clarityAutoBreakSnapshot = nil
        store.composeState.subject = newSubject
        store.composeState.body = rejoinedBody
        draftSaved = false
        scheduleDraftAutosave()
    }

    func insertClarityAiBilingual(
        subject newSubject: String,
        primaryBody: String,
        parallelBody: String
    ) {
        let trimmedPrimary = primaryBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedParallel = parallelBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let combinedBody: String
        if trimmedPrimary.isEmpty {
            combinedBody = trimmedParallel
        } else if trimmedParallel.isEmpty {
            combinedBody = trimmedPrimary
        } else {
            combinedBody = "\(trimmedPrimary)\n\n---\n\n\(trimmedParallel)"
        }
        applyClarityAiDraft(subject: newSubject, editableBody: combinedBody)
    }

    func undoClarityAiRewrite() {
        guard let snapshot = clarityAiUndoSnapshot else { return }
        store.composeState.subject = snapshot.beforeSubject
        store.composeState.body = snapshot.beforeBody
        clarityAiUndoSnapshot = nil
        draftSaved = false
        scheduleDraftAutosave()
    }
}
