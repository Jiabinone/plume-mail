import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Bilingual Executive Brief drawer wiring, SQLite KV cache + Responses API orchestration,
/// `[SEG N]` batch inline turn translation, and augmented HTML/Markdown export helpers for
/// `ThreadCaseFileSheetView`.
extension ThreadCaseFileSheetView {
    var effectiveExportHTML: String {
        ThreadCaseFileEngine.injectAiIntoHTML(
            baseHTML: document.html,
            entries: document.entries,
            brief: aiBrief,
            secondaryBrief: includeBilingualCover ? aiSecondaryBrief : nil,
            translatedTurnsByMessageId: aiTranslatedTurns,
            includeBrief: includeAiBriefInExport,
            includeTranslations: includeAiTurnsInExport,
            localeCode: localeCode
        )
    }

    var effectiveExportMarkdown: String {
        ThreadCaseFileEngine.buildAugmentedMarkdown(
            document: document,
            brief: aiBrief,
            secondaryBrief: includeBilingualCover ? aiSecondaryBrief : nil,
            translatedTurnsByMessageId: aiTranslatedTurns,
            includeBrief: includeAiBriefInExport,
            includeTranslations: includeAiTurnsInExport,
            localeCode: localeCode
        )
    }

    var aiBriefContextSignature: String {
        "\(aiAudience.rawValue)|\(aiTargetLanguage.rawValue)|\(includeBilingualCover)|\(options.redactPII)|\(selectedMessages.count)|\(isViewingDemoSample)"
    }

    var aiBriefHeaderButton: some View {
        Button {
            toggleAiBriefDrawer()
        } label: {
            HStack(spacing: 5) {
                if isRunningAiBrief || isTranslatingTurns {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(showAiBriefDrawer ? palette.inkOnAccent : palette.accentAi)
                }
                Text(ThreadCaseFileAiL10n.string("cf_ai.trigger.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(showAiBriefDrawer ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiBriefDrawer ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(showAiBriefDrawer ? 0 : 0.32), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(selectedMessages.isEmpty)
        .help(ThreadCaseFileAiL10n.string("cf_ai.trigger.help", localeCode: localeCode))
    }

    var aiBriefDrawerSlot: some View {
        ThreadCaseFileAiBriefDrawerView(
            brief: aiBrief,
            secondaryBrief: aiSecondaryBrief,
            translatedTurnCount: aiTranslatedTurns.count,
            hasSelection: !selectedMessages.isEmpty,
            isPiiRedacted: options.redactPII,
            isLoadingBrief: isRunningAiBrief,
            isTranslatingTurns: isTranslatingTurns,
            errorMessage: aiBriefError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            isViewingDemoSample: isViewingDemoSample,
            localeCode: localeCode,
            audience: $aiAudience,
            targetLanguage: $aiTargetLanguage,
            includeBriefInExport: $includeAiBriefInExport,
            includeBilingualCover: $includeBilingualCover,
            includeTurnsInExport: $includeAiTurnsInExport,
            onGenerateBrief: { force in
                triggerAiCaseBrief(forceRefresh: force)
            },
            onTranslateTurns: {
                triggerAiTranslateTurns(forceRefresh: false)
            },
            onOpenHandoffStudio: {
                showAiHandoffSheet = true
            },
            onOpenAiSettings: {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onClose: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiBriefDrawer = false
                }
            }
        )
        .onChange(of: aiBriefContextSignature) {
            guard showAiBriefDrawer else { return }
            aiBrief = nil
            aiSecondaryBrief = nil
            aiTranslatedTurns = [:]
            includeAiTurnsInExport = false
            triggerAiCaseBrief(forceRefresh: false)
        }
    }

    var aiHandoffSheetSlot: some View {
        ThreadCaseFileAiHandoffSheetView(
            store: store,
            document: document,
            brief: aiBrief,
            isViewingDemoSample: isViewingDemoSample
        )
        .environment(\.plumePalette, palette)
    }

    func toggleAiBriefDrawer() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiBriefDrawer.toggle()
        }
        if showAiBriefDrawer && aiBrief == nil && !isRunningAiBrief {
            triggerAiCaseBrief(forceRefresh: false)
        }
    }

    func invalidateAiArtifacts() {
        aiTask?.cancel()
        aiTask = nil
        aiBrief = nil
        aiSecondaryBrief = nil
        aiTranslatedTurns = [:]
        aiBriefError = nil
        includeAiTurnsInExport = false
        if showAiBriefDrawer && !selectedMessages.isEmpty {
            triggerAiCaseBrief(forceRefresh: false)
        }
    }

    func triggerAiCaseBrief(forceRefresh: Bool) {
        aiTask?.cancel()
        aiTask = Task { @MainActor in
            await runAiCaseBrief(forceRefresh: forceRefresh)
        }
    }

    func triggerAiTranslateTurns(forceRefresh: Bool) {
        aiTask?.cancel()
        aiTask = Task { @MainActor in
            await runAiTranslateTurns(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiCaseBrief(forceRefresh: Bool) async {
        let compiledDoc = document
        guard !compiledDoc.entries.isEmpty else {
            aiBrief = nil
            aiSecondaryBrief = nil
            return
        }

        aiBriefError = nil
        let targetLang = aiTargetLanguage
        let audience = aiAudience
        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        let secondaryLang: TranslationTargetLanguage? = includeBilingualCover
            ? (targetLang == uiLang ? (uiLang == .en ? .zhHans : .en) : uiLang)
            : nil

        if isViewingDemoSample || (!store.settings.ai.enabled && isDemoActive) {
            aiBrief = ThreadCaseFileAiEngine.demoBrief(
                document: compiledDoc,
                audience: audience,
                targetLanguage: targetLang,
                wasPiiRedacted: options.redactPII,
                localeCode: localeCode
            )
            aiSecondaryBrief = secondaryLang.map {
                ThreadCaseFileAiEngine.demoSecondaryBrief(document: compiledDoc, secondaryLanguage: $0)
            }
            return
        }

        let glossary = ThreadCaseFileAiEngine.activeGlossaryEntries(
            matching: compiledDoc.entries,
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        if !store.settings.ai.enabled {
            aiBrief = ThreadCaseFileAiEngine.heuristicFallbackBrief(
                document: compiledDoc,
                audience: audience,
                targetLanguage: targetLang,
                wasPiiRedacted: options.redactPII,
                localeCode: localeCode
            )
            aiSecondaryBrief = nil
            return
        }

        let cacheKey = ThreadCaseFileAiEngine.briefCacheKey(
            entries: compiledDoc.entries,
            audience: audience,
            targetLanguage: targetLang,
            redactPII: options.redactPII,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let env = ThreadCaseFileAiEngine.decodeBriefCache(cachedJson) {
            let needsSecondary = secondaryLang != nil && env.secondaryBrief?.languageCode != secondaryLang?.rawValue
            if !needsSecondary {
                aiBrief = env.brief
                aiSecondaryBrief = includeBilingualCover ? env.secondaryBrief : nil
                return
            }
        }

        isRunningAiBrief = true
        defer { isRunningAiBrief = false }

        let prompt = ThreadCaseFileAiEngine.buildBriefPrompt(
            document: compiledDoc,
            audience: audience,
            targetLanguage: targetLang,
            wasPiiRedacted: options.redactPII,
            glossaryEntries: glossary.entries
        )
        let anchorId = compiledDoc.entries.last?.id ?? currentMessageId

        do {
            let reply = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }

            let parsed = ThreadCaseFileAiEngine.parseBriefResponse(
                rawText: reply.body,
                document: compiledDoc,
                audience: audience,
                targetLanguage: targetLang,
                wasPiiRedacted: options.redactPII,
                localeCode: localeCode
            )

            var secBrief: ThreadCaseFileAiSecondaryBrief? = nil
            if let secLang = secondaryLang {
                if let tr = try? await store.client.aiTranslateText(
                    subject: parsed.headline,
                    body: parsed.executiveSummary,
                    targetLanguage: secLang.aiLanguageCode
                ), !Task.isCancelled {
                    let h = tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                    let b = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                    secBrief = ThreadCaseFileAiSecondaryBrief(
                        languageCode: secLang.rawValue,
                        headline: h.isEmpty ? parsed.headline : h,
                        executiveSummary: b.isEmpty ? parsed.executiveSummary : b
                    )
                }
            }

            guard !Task.isCancelled else { return }
            aiBrief = parsed
            aiSecondaryBrief = secBrief

            let env = ThreadCaseFileAiCacheEnvelope(brief: parsed, secondaryBrief: secBrief)
            if !parsed.isHeuristicFallback, let encoded = ThreadCaseFileAiEngine.encodeBriefCache(env) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                aiBrief = ThreadCaseFileAiEngine.demoBrief(
                    document: compiledDoc, audience: audience, targetLanguage: targetLang,
                    wasPiiRedacted: options.redactPII, localeCode: localeCode
                )
                aiSecondaryBrief = secondaryLang.map {
                    ThreadCaseFileAiEngine.demoSecondaryBrief(document: compiledDoc, secondaryLanguage: $0)
                }
            } else {
                aiBriefError = error.localizedDescription
            }
        }
    }

    @MainActor
    func runAiTranslateTurns(forceRefresh: Bool) async {
        let compiledDoc = document
        guard !compiledDoc.entries.isEmpty else { return }
        aiBriefError = nil

        let targetLang = aiTargetLanguage
        if isViewingDemoSample || (!store.settings.ai.enabled && isDemoActive) {
            aiTranslatedTurns = ThreadCaseFileAiEngine.demoTranslatedTurns(
                entries: compiledDoc.entries,
                targetLanguage: targetLang
            )
            includeAiTurnsInExport = true
            return
        }

        guard store.settings.ai.enabled else {
            showFeedback(ThreadCaseFileAiL10n.string("cf_ai.drawer.ai_disabled_notice", localeCode: localeCode), isError: true)
            return
        }

        let glossary = ThreadCaseFileAiEngine.activeGlossaryEntries(
            matching: compiledDoc.entries,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = ThreadCaseFileAiEngine.turnsCacheKey(
            entries: compiledDoc.entries,
            targetLanguage: targetLang,
            redactPII: options.redactPII,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let env = ThreadCaseFileAiEngine.decodeTurnsCache(cachedJson) {
            aiTranslatedTurns = env.translations
            includeAiTurnsInExport = !env.translations.isEmpty
            return
        }

        isTranslatingTurns = true
        defer { isTranslatingTurns = false }

        let batch = ThreadCaseFileAiEngine.encodeTurnsForTranslation(
            entries: compiledDoc.entries,
            targetLanguage: targetLang
        )
        guard !batch.entriesToTranslate.isEmpty else { return }

        do {
            let tr = try await store.client.aiTranslateText(
                subject: compiledDoc.title,
                body: batch.encodedBody,
                targetLanguage: targetLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }
            let decoded = ThreadCaseFileAiEngine.decodeTranslatedTurns(
                rawBody: tr.translatedBody,
                rawSubject: tr.translatedSubject,
                entries: batch.entriesToTranslate,
                targetLanguage: targetLang
            )
            aiTranslatedTurns = decoded
            includeAiTurnsInExport = !decoded.isEmpty

            if let encoded = ThreadCaseFileAiEngine.encodeTurnsCache(ThreadCaseFileTurnsCacheEnvelope(translations: decoded)) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiBriefError = error.localizedDescription
        }
    }
}
