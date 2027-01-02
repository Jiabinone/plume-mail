import AppKit
import Foundation
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

extension CommandPaletteView {
    // MARK: - Inline AI Translator Panel

    @ViewBuilder
    func commandPaletteAiTranslatorPanel(term: String, localeCode: String) -> some View {
        let parsedInput = CommandPaletteAiTranslatorEngine.parseTranslatorInput(term)
        let resolvedTarget = activeTranslatorTargetLanguage(for: term)

        CommandPaletteAiTranslatorCardView(
            inputText: parsedInput.text,
            selectedTargetLanguage: resolvedTarget,
            selectedTone: aiTranslatorTone,
            result: aiTranslatorResult,
            selectedEmailSubject: selectedEmailSummarySubject,
            isTranslating: aiTranslatorLoading,
            isBackTranslating: aiBackTranslating,
            isDemoActive: isPaletteDemoMode,
            isAiEnabled: store.settings.ai.enabled,
            errorMessage: aiTranslatorError,
            localeCode: localeCode,
            onSelectTarget: { newTarget in
                aiTranslatorTargetOverride = newTarget
                if parsedInput.explicitTarget != nil {
                    query = "tr:\(parsedInput.text)"
                }
                triggerImmediateAiTranslation(forceRefresh: false)
            },
            onSelectTone: { newTone in
                aiTranslatorTone = newTone
                triggerImmediateAiTranslation(forceRefresh: false)
            },
            onTranslateSelectedEmail: {
                translateSelectedEmailQuickStart()
            },
            onSelectSample: { sample in
                aiTranslatorTargetOverride = sample.suggestedTarget
                query = "tr:\(sample.text)"
                triggerImmediateAiTranslation(forceRefresh: false)
            },
            onRefresh: {
                triggerImmediateAiTranslation(forceRefresh: true)
            },
            onVerifyBackTranslation: {
                runAiBackTranslation()
            },
            onCopyTranslation: { text in
                copyToPasteboard(text)
                store.showActionToast(
                    CommandPaletteAiTranslatorL10n.string("palette_tr.toast.copied", localeCode: localeCode)
                )
            },
            onCopyBilingual: { res in
                let pair = "\(res.sourceText)\n---\n\(res.translatedText)"
                copyToPasteboard(pair)
                store.showActionToast(
                    CommandPaletteAiTranslatorL10n.string("palette_tr.toast.copied_bilingual", localeCode: localeCode)
                )
            },
            onSwapLanguages: { res in
                aiTranslatorTargetOverride = res.detectedSourceLanguage
                query = "tr->\(res.detectedSourceLanguage.rawValue) \(res.translatedText)"
                triggerImmediateAiTranslation(forceRefresh: false)
            },
            onSendToCompose: { res in
                sendTranslationToCompose(res)
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                closePalette()
                openSettings()
            }
        )
    }

    // MARK: - Target Resolution & Selected Email Context

    func activeTranslatorTargetLanguage(for term: String) -> TranslationTargetLanguage {
        let parsed = CommandPaletteAiTranslatorEngine.parseTranslatorInput(term)
        if let explicit = parsed.explicitTarget {
            return explicit
        }
        if let override = aiTranslatorTargetOverride {
            return override
        }
        if !parsed.text.isEmpty {
            let detected = CommandPaletteAiTranslatorEngine.detectSourceLanguage(for: parsed.text)
            return CommandPaletteAiTranslatorEngine.defaultTargetLanguage(
                forSource: detected,
                uiLocale: store.effectiveLocaleCode
            )
        }
        return store.defaultTranslationTarget == .zhHans ? .en : .zhHans
    }

    private var selectedEmailSummarySubject: String? {
        if let detail = store.selectedDetail {
            let subject = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !subject.isEmpty { return subject }
        }
        if let first = store.selectedMessages.first {
            let subject = first.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            return subject.isEmpty ? store.l("common.no_subject") : subject
        }
        return nil
    }

    private var selectedEmailTranslationPayload: String? {
        if let detail = store.selectedDetail {
            let subject = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let rawBody = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
            let fallbackSnippet = detail.summary.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
            let bodySample = String((rawBody.isEmpty ? fallbackSnippet : rawBody).prefix(380))
            if !subject.isEmpty && !bodySample.isEmpty {
                return "\(subject)\n\(bodySample)"
            }
            return subject.isEmpty ? (bodySample.isEmpty ? nil : bodySample) : subject
        }
        if let summary = store.selectedMessages.first {
            let subject = summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let snippet = String(summary.snippet.trimmingCharacters(in: .whitespacesAndNewlines).prefix(380))
            if !subject.isEmpty && !snippet.isEmpty {
                return "\(subject)\n\(snippet)"
            }
            return subject.isEmpty ? (snippet.isEmpty ? nil : snippet) : subject
        }
        return nil
    }

    private func translateSelectedEmailQuickStart() {
        guard let payload = selectedEmailTranslationPayload else { return }
        let detected = CommandPaletteAiTranslatorEngine.detectSourceLanguage(for: payload)
        aiTranslatorTargetOverride = CommandPaletteAiTranslatorEngine.defaultTargetLanguage(
            forSource: detected,
            uiLocale: store.effectiveLocaleCode
        )
        query = "tr:\(payload)"
        triggerImmediateAiTranslation(forceRefresh: false)
    }

    // MARK: - Scheduling & Cancellation

    func handleAiTranslatorQueryChange(_ rawQuery: String) {
        let parsed = CommandPaletteParsedQuery.parse(rawQuery)
        guard parsed.scope == .aiTranslate else {
            cancelAiTranslatorTasks()
            aiTranslatorError = nil
            return
        }

        let input = CommandPaletteAiTranslatorEngine.parseTranslatorInput(parsed.term)
        guard !input.text.isEmpty else {
            aiTranslatorTask?.cancel()
            aiTranslatorTask = nil
            aiBackTranslateTask?.cancel()
            aiBackTranslateTask = nil
            aiTranslatorResult = nil
            aiTranslatorLoading = false
            aiBackTranslating = false
            aiTranslatorError = nil
            return
        }

        let delayMs = isPaletteDemoMode ? 80 : 320
        scheduleAiTranslation(text: input.text, target: activeTranslatorTargetLanguage(for: parsed.term), delayMs: delayMs, forceRefresh: false)
    }

    func triggerImmediateAiTranslation(forceRefresh: Bool = false) {
        let parsed = CommandPaletteParsedQuery.parse(query)
        guard parsed.scope == .aiTranslate else { return }
        let input = CommandPaletteAiTranslatorEngine.parseTranslatorInput(parsed.term)
        guard !input.text.isEmpty else { return }
        let target = activeTranslatorTargetLanguage(for: parsed.term)
        scheduleAiTranslation(text: input.text, target: target, delayMs: 0, forceRefresh: forceRefresh)
    }

    func cancelAiTranslatorTasks() {
        aiTranslatorTask?.cancel()
        aiTranslatorTask = nil
        aiBackTranslateTask?.cancel()
        aiBackTranslateTask = nil
        aiTranslatorLoading = false
        aiBackTranslating = false
    }

    private func scheduleAiTranslation(
        text: String,
        target: TranslationTargetLanguage,
        delayMs: Int,
        forceRefresh: Bool
    ) {
        aiTranslatorTask?.cancel()
        aiBackTranslateTask?.cancel()
        aiBackTranslating = false
        aiTranslatorError = nil

        let tone = aiTranslatorTone
        let localeCode = store.effectiveLocaleCode
        let isDemo = isPaletteDemoMode
        let aiEnabled = store.settings.ai.enabled

        aiTranslatorTask = Task { @MainActor in
            if delayMs > 0 {
                do {
                    try await Task.sleep(for: .milliseconds(delayMs))
                } catch {
                    return
                }
            }
            guard !Task.isCancelled else { return }

            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
            let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
            let glossaryFingerprint = TranslationGlossaryStore.shared.glossaryFingerprint
            let rpcGlossary = TranslationGlossaryStore.shared.rpcGlossaryParams
            let matchedGlossary = CommandPaletteAiTranslatorEngine.matchingGlossaryTerms(
                in: text,
                entries: glossaryEntries
            )

            if isDemo || !aiEnabled {
                let demoResult = CommandPaletteAiTranslatorEngine.demoTranslate(
                    text: text,
                    targetLanguage: target,
                    tone: tone,
                    matchedGlossary: matchedGlossary
                )
                guard !Task.isCancelled else { return }
                aiTranslatorResult = demoResult
                aiTranslatorLoading = false
                return
            }

            aiTranslatorLoading = true
            let key = CommandPaletteAiTranslatorEngine.cacheKey(
                text: text,
                targetLanguage: target,
                tone: tone,
                glossaryFingerprint: glossaryFingerprint
            )

            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: key),
               let data = cachedJson.data(using: .utf8),
               let envelope = try? JSONDecoder().decode(CommandPaletteAiCacheEnvelope.self, from: data),
               !envelope.isExpired() {
                guard !Task.isCancelled else { return }
                var cachedResult = envelope.result
                cachedResult.fromCache = true
                aiTranslatorResult = cachedResult
                aiTranslatorLoading = false
                return
            }

            do {
                let rpc = try await store.client.aiTranslateText(
                    subject: "",
                    body: text,
                    targetLanguage: target.aiLanguageCode,
                    tone: tone.rpcDirective,
                    glossary: rpcGlossary.isEmpty ? nil : rpcGlossary
                )
                guard !Task.isCancelled else { return }

                let bodyText = rpc.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                let subjectText = rpc.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let translatedText = bodyText.isEmpty ? subjectText : bodyText
                let detected = CommandPaletteAiTranslatorEngine.detectSourceLanguage(for: text)
                let missingFacts = CommandPaletteAiTranslatorEngine.verifyFactGuard(
                    source: text,
                    translated: translatedText
                )

                let finalResult = CommandPaletteAiTranslationResult(
                    sourceText: text,
                    detectedSourceLanguage: detected,
                    targetLanguage: target,
                    tone: tone,
                    translatedText: translatedText,
                    backTranslation: nil,
                    matchedGlossaryTerms: matchedGlossary,
                    missingFactTokens: missingFacts,
                    usedLiveAi: true,
                    fromCache: false,
                    generatedAt: Date()
                )
                aiTranslatorResult = finalResult
                aiTranslatorLoading = false

                let envelope = CommandPaletteAiCacheEnvelope(cachedAt: Date(), result: finalResult)
                if let encodedData = try? JSONEncoder().encode(envelope),
                   let encodedJson = String(data: encodedData, encoding: .utf8) {
                    try? await store.client.setTranslationCache(key: key, contentJson: encodedJson)
                }
            } catch {
                guard !Task.isCancelled else { return }
                aiTranslatorLoading = false
                aiTranslatorError = CommandPaletteAiTranslatorL10n.format(
                    "palette_tr.error.failed_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    // MARK: - Back-Translation & Delivery Actions

    private func runAiBackTranslation() {
        guard let current = aiTranslatorResult, !aiBackTranslating else { return }
        aiBackTranslateTask?.cancel()
        aiBackTranslating = true
        aiTranslatorError = nil

        let isDemo = isPaletteDemoMode
        let aiEnabled = store.settings.ai.enabled
        let localeCode = store.effectiveLocaleCode
        let backTarget = current.detectedSourceLanguage

        aiBackTranslateTask = Task { @MainActor in
            if isDemo || !aiEnabled {
                let backText = CommandPaletteAiTranslatorEngine.demoBackTranslate(
                    translatedText: current.translatedText,
                    originalSourceText: current.sourceText,
                    backTargetLanguage: backTarget
                )
                guard !Task.isCancelled else { return }
                if var latest = aiTranslatorResult, latest.sourceText == current.sourceText {
                    latest.backTranslation = backText
                    aiTranslatorResult = latest
                }
                aiBackTranslating = false
                return
            }

            do {
                let rpc = try await store.client.aiTranslateText(
                    subject: "",
                    body: current.translatedText,
                    targetLanguage: backTarget.aiLanguageCode,
                    tone: CommandPaletteAiTone.natural.rpcDirective,
                    glossary: nil
                )
                guard !Task.isCancelled else { return }
                let bodyText = rpc.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                let subjectText = rpc.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let backText = bodyText.isEmpty ? subjectText : bodyText

                if var latest = aiTranslatorResult, latest.sourceText == current.sourceText {
                    latest.backTranslation = backText
                    aiTranslatorResult = latest
                }
                aiBackTranslating = false
            } catch {
                guard !Task.isCancelled else { return }
                aiBackTranslating = false
                aiTranslatorError = CommandPaletteAiTranslatorL10n.format(
                    "palette_tr.error.failed_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    private func copyToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private func sendTranslationToCompose(_ result: CommandPaletteAiTranslationResult) {
        store.prepareNewCompose()
        let existingBody = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if existingBody.isEmpty {
            store.composeState.body = result.translatedText
        } else {
            store.composeState.body = "\(result.translatedText)\n\n\(store.composeState.body)"
        }
        store.composeState.suggestedTranslateLanguage = result.targetLanguage
        closePalette()
        openWindow(id: "compose")
    }
}
