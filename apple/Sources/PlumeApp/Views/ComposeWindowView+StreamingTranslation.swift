import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

extension ComposeWindowView {
    // MARK: - Live Streaming Translation Snapshot & Actions

    var activeTranslationStreamSnapshot: ComposeStreamingSessionSnapshot {
        ComposeStreamingTranslationController.shared.snapshot(for: store.composeState.sessionId)
    }

    func runStreamingAiTranslation(
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister? = nil,
        enforceGlossary: Bool = false
    ) {
        if isCloudBlockedByPrivacy {
            cancelInFlightTranslation()
            pendingAutoVerifyAfterTranslation = false
            selectedEngine = .system
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                previewResult = nil
                translationError = store.l("compose.translate.error.local_only_blocked")
            }
            return
        }

        translationRequestId += 1
        let requestId = translationRequestId
        let sessionId = store.composeState.sessionId
        aiTranslationTask?.cancel()
        aiTranslationTask = nil
        cancelBackTranslation()
        pendingSystemRequest = nil
        translationConfiguration = nil

        let originalSubject = store.composeState.subject
        let originalBody = store.composeState.body
        let shouldTranslateSubject = includeSubject && !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let resolvedRegister = register ?? selectedCulturalRegister
        let demoOnly = isDemoOnlyAi
        let localAI = demoOnly ? true : isLocalEndpoint
        let host = demoOnly ? "Demo" : endpointHost
        let shouldAutoVerify = pendingAutoVerifyAfterTranslation
        pendingAutoVerifyAfterTranslation = false

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isTranslating = true
            translationError = nil
            backTranslation = nil
            backTranslationError = nil
            copiedPreview = false
        }

        ComposeStreamingTranslationController.shared.startForwardStream(
            sessionId: sessionId,
            subject: originalSubject,
            body: originalBody,
            includeSubject: shouldTranslateSubject,
            target: target,
            register: resolvedRegister,
            enforceGlossary: enforceGlossary,
            store: store,
            onCompleted: { translatedSubject, translatedBody, telemetry in
                guard requestId == translationRequestId,
                      sessionId == store.composeState.sessionId else { return }

                let cleanSubject = shouldTranslateSubject
                    && !(translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                    ? translatedSubject
                    : nil

                let builtPreview = ComposeCrossLangEngine.buildPreview(
                    engine: .ai,
                    isLocalAI: localAI,
                    endpointHost: host,
                    targetLanguage: target,
                    culturalRegister: resolvedRegister,
                    originalSubject: originalSubject,
                    originalBody: originalBody,
                    translatedSubject: cleanSubject,
                    translatedBody: translatedBody,
                    isDemoTranslation: demoOnly || telemetry.isDemo
                )

                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = nil
                    copiedPreview = false
                    previewResult = builtPreview
                }

                if shouldAutoVerify {
                    runStreamingBackTranslationVerification(for: builtPreview)
                }
            },
            onCanceled: { partialSubject, partialBody in
                guard requestId == translationRequestId,
                      sessionId == store.composeState.sessionId else { return }

                let trimmedPartialBody = partialBody.trimmingCharacters(in: .whitespacesAndNewlines)
                let builtPartial: ComposeCrossLangPreviewData? = trimmedPartialBody.isEmpty
                    ? previewResult
                    : ComposeCrossLangEngine.buildPreview(
                        engine: .ai,
                        isLocalAI: localAI,
                        endpointHost: host,
                        targetLanguage: target,
                        culturalRegister: resolvedRegister,
                        originalSubject: originalSubject,
                        originalBody: originalBody,
                        translatedSubject: shouldTranslateSubject ? partialSubject : nil,
                        translatedBody: partialBody,
                        isDemoTranslation: demoOnly
                    )

                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    if let builtPartial {
                        previewResult = builtPartial
                    }
                }
            },
            onError: { errMessage in
                guard requestId == translationRequestId,
                      sessionId == store.composeState.sessionId else { return }

                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = store.lf("compose.translate.error.failed", errMessage)
                }
            }
        )
    }

    func runStreamingBackTranslationVerification(for preview: ComposeCrossLangPreviewData) {
        let locale = store.effectiveLocaleCode
        if isCloudBlockedByPrivacy {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isBackTranslating = false
                backTranslationError = ComposeCrossLangL10n.string("compose.crosslang.back.error.local_only", localeCode: locale)
            }
            return
        }
        if !isAiConfigured {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isBackTranslating = false
                backTranslationError = ComposeCrossLangL10n.string("compose.crosslang.back.error.ai_disabled", localeCode: locale)
            }
            return
        }
        if isRealCloudAi && !store.composeCloudTranslateConfirmed {
            pendingCloudBackVerify = true
            showCloudConfirmAlert = true
            return
        }

        cancelBackTranslation()
        let currentRequestId = translationRequestId
        let sessionId = store.composeState.sessionId
        let backTarget = ComposeCrossLangEngine.resolveBackTranslationTarget(
            from: preview.originalBody,
            originalSubject: preview.originalSubject,
            excluding: preview.targetLanguage,
            fallbackLocale: locale
        )

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isBackTranslating = true
            backTranslationError = nil
        }

        ComposeStreamingTranslationController.shared.startBackTranslationStream(
            sessionId: sessionId,
            preview: preview,
            backTarget: backTarget,
            store: store,
            onCompleted: { backSubject, backBody, _, isDemo in
                guard currentRequestId == translationRequestId,
                      sessionId == store.composeState.sessionId else { return }

                let hasTranslatedSubject = !(preview.translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                let trimmedBackSubject = backSubject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let resolvedBackSubject = (hasTranslatedSubject && !trimmedBackSubject.isEmpty) ? trimmedBackSubject : nil

                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isBackTranslating = false
                    backTranslationError = nil
                    backTranslation = ComposeBackTranslationVerification(
                        backTargetLanguage: backTarget,
                        backTranslatedSubject: resolvedBackSubject,
                        backTranslatedBody: backBody,
                        factCheckWarnings: preview.factCheckWarnings,
                        isDemo: isDemo
                    )
                }
            },
            onCanceled: {
                guard currentRequestId == translationRequestId,
                      sessionId == store.composeState.sessionId else { return }

                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isBackTranslating = false
                }
            },
            onError: { errMessage in
                guard currentRequestId == translationRequestId,
                      sessionId == store.composeState.sessionId else { return }

                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isBackTranslating = false
                    backTranslationError = ComposeCrossLangL10n.format(
                        "compose.crosslang.back.error.failed",
                        localeCode: locale,
                        errMessage
                    )
                }
            }
        )
    }

    func stopActiveTranslationStream() {
        let sessionId = store.composeState.sessionId
        let activePhase = ComposeStreamingTranslationController.shared.snapshot(for: sessionId).phase
        ComposeStreamingTranslationController.shared.cancel(sessionId: sessionId, using: store.client)

        if activePhase == .streamingForward {
            let snap = ComposeStreamingTranslationController.shared.snapshot(for: sessionId)
            let partialBody = snap.liveTranslatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !partialBody.isEmpty {
                let demoOnly = isDemoOnlyAi
                previewResult = ComposeCrossLangEngine.buildPreview(
                    engine: .ai,
                    isLocalAI: demoOnly ? true : isLocalEndpoint,
                    endpointHost: demoOnly ? "Demo" : endpointHost,
                    targetLanguage: targetLanguage,
                    culturalRegister: selectedCulturalRegister,
                    originalSubject: store.composeState.subject,
                    originalBody: store.composeState.body,
                    translatedSubject: includeSubject ? snap.liveTranslatedSubject : nil,
                    translatedBody: snap.liveTranslatedBody,
                    isDemoTranslation: demoOnly || snap.telemetry.isDemo
                )
            }
        }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isTranslating = false
            isBackTranslating = false
        }
    }

    func resetStreamingTranslationSession() {
        ComposeStreamingTranslationController.shared.resetSession(
            store.composeState.sessionId,
            using: store.client
        )
    }

    func reenforceGlossaryTranslation() {
        let activeTarget = previewResult?.targetLanguage ?? targetLanguage
        runStreamingAiTranslation(
            target: activeTarget,
            register: selectedCulturalRegister,
            enforceGlossary: true
        )
    }

    func saveTranslationGlossaryTerm(source: String, target: String) {
        let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        ComposeStreamingTranslationController.shared.saveTermToGlossary(
            sessionId: store.composeState.sessionId,
            sourceTerm: source,
            targetTerm: trimmedTarget,
            preserveOriginal: trimmedTarget.isEmpty,
            targetLanguage: previewResult?.targetLanguage ?? targetLanguage,
            store: store
        )
    }
}
