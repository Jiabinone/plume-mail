import Foundation
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

@Observable
@MainActor
package final class TempMailAiViewState {
    package var expandedMessageIds: Set<String> = []
    package var decodingMessageIds: Set<String> = []
    package var decodeResults: [String: TempMailAiDecodeResult] = [:]
    package var decodeErrors: [String: String] = [:]
    package var targetLanguages: [String: TranslationTargetLanguage] = [:]
    package var displayModes: [String: TempMailDisplayMode] = [:]

    package var aliasAudits: [String: TempMailAliasAuditResult] = [:]
    package var showShieldSheet: Bool = false
    package var activeShieldAlias: TempAlias? = nil
    package var activeShieldMessages: [TempMessage] = []

    package init() {}

    package func targetLanguage(for messageId: String, localeCode: String) -> TranslationTargetLanguage {
        targetLanguages[messageId] ?? TempMailAiDecoderEngine.defaultTargetLanguage(for: localeCode)
    }

    package func setTargetLanguage(_ lang: TranslationTargetLanguage, for messageId: String) {
        targetLanguages[messageId] = lang
    }

    package func displayMode(for messageId: String) -> TempMailDisplayMode {
        displayModes[messageId] ?? .bilingual
    }

    package func setDisplayMode(_ mode: TempMailDisplayMode, for messageId: String) {
        displayModes[messageId] = mode
    }

    package func toggleExpanded(messageId: String) {
        if expandedMessageIds.contains(messageId) {
            expandedMessageIds.remove(messageId)
        } else {
            expandedMessageIds.insert(messageId)
        }
    }

    package func decodeMessage(
        _ message: TempMessage,
        alias: TempAlias?,
        store: AppStore,
        isDemo: Bool,
        forceRefresh: Bool
    ) async {
        guard !decodingMessageIds.contains(message.id) else { return }
        let localeCode = store.effectiveLocaleCode
        let targetLang = targetLanguage(for: message.id, localeCode: localeCode)

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let rpcGlossary = TranslationGlossaryStore.shared.rpcGlossaryParams
        let cacheKey = TempMailAiDecoderEngine.decodeCacheKey(
            message: message,
            targetLanguage: targetLang,
            glossaryFingerprint: glossaryFp
        )

        decodeErrors[message.id] = nil

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = TempMailAiDecoderEngine.decodeEnvelope(from: cachedJson, as: TempMailAiDecodeResult.self) {
            if !(store.settings.ai.enabled && cached.usedFallback) {
                decodeResults[message.id] = cached.withCacheFlag(true)
                return
            }
        }

        if !store.settings.ai.enabled {
            let local = TempMailAiDecoderEngine.analyzeHeuristically(
                message: message,
                alias: alias,
                targetLanguage: targetLang,
                glossaryEntries: glossaryEntries
            )
            decodeResults[message.id] = local
            if isDemo, let encoded = TempMailAiDecoderEngine.encodeEnvelope(local) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        decodingMessageIds.insert(message.id)
        defer { decodingMessageIds.remove(message.id) }

        let startNs = DispatchTime.now().uptimeNanoseconds
        let originalParagraphs = TempMailAiDecoderEngine.extractParagraphs(from: message)
        let segBody = TempMailAiDecoderEngine.encodeSegments(originalParagraphs)
        let analysisPrompt = TempMailAiDecoderEngine.buildStructuredDecodePrompt(
            message: message,
            alias: alias,
            targetLanguage: targetLang,
            glossaryEntries: glossaryEntries
        )
        let matchedGlossary = TempMailAiDecoderEngine.matchedGlossaryTerms(in: message, entries: glossaryEntries)

        do {
            async let segCall = store.client.aiTranslateText(
                subject: message.subject,
                body: segBody,
                targetLanguage: targetLang.aiLanguageCode,
                tone: nil,
                glossary: rpcGlossary.isEmpty ? nil : rpcGlossary
            )
            async let auditCall = store.client.aiCompleteText(
                system: "TempMail Forensic Decode",
                prompt: analysisPrompt,
                scenario: "analysis",
                outputLanguage: targetLang.aiLanguageCode,
                responseFormat: "json",
                glossary: rpcGlossary.isEmpty ? nil : rpcGlossary
            )

            let segResult = try await segCall
            let auditResult = try? await auditCall
            guard !Task.isCancelled else { return }

            let elapsedMs = Int((DispatchTime.now().uptimeNanoseconds - startNs) / 1_000_000)
            let paragraphs = TempMailAiDecoderEngine.decodeSegments(
                segResult.translatedBody,
                originals: originalParagraphs
            )
            let decoded = TempMailAiDecoderEngine.parseStructuredDecodeResponse(
                rawText: auditResult?.text ?? "",
                message: message,
                alias: alias,
                targetLanguage: targetLang,
                translatedSubjectOverride: segResult.translatedSubject,
                translatedParagraphs: paragraphs,
                matchedGlossaryTerms: matchedGlossary,
                latencyMs: elapsedMs
            )
            decodeResults[message.id] = decoded
            if let encoded = TempMailAiDecoderEngine.encodeEnvelope(decoded) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemo {
                let fallback = TempMailAiDecoderEngine.analyzeHeuristically(
                    message: message,
                    alias: alias,
                    targetLanguage: targetLang,
                    glossaryEntries: glossaryEntries
                )
                decodeResults[message.id] = fallback
            } else {
                decodeErrors[message.id] = error.localizedDescription
                decodeResults[message.id] = TempMailAiDecoderEngine.analyzeHeuristically(
                    message: message,
                    alias: alias,
                    targetLanguage: targetLang,
                    glossaryEntries: glossaryEntries
                )
            }
        }
    }

    package func auditAlias(
        _ alias: TempAlias,
        messages: [TempMessage],
        store: AppStore,
        isDemo: Bool,
        forceRefresh: Bool
    ) async {
        let localeCode = store.effectiveLocaleCode
        let targetLang = TempMailAiDecoderEngine.defaultTargetLanguage(for: localeCode)
        let cacheKey = TempMailAiDecoderEngine.shieldCacheKey(
            alias: alias,
            messages: messages,
            targetLanguage: targetLang
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = TempMailAiDecoderEngine.decodeEnvelope(from: cachedJson, as: TempMailAliasAuditResult.self) {
            if !(store.settings.ai.enabled && cached.usedFallback) {
                aliasAudits[alias.id] = cached.withCacheFlag(true)
                return
            }
        }

        if !store.settings.ai.enabled {
            let local = TempMailAiDecoderEngine.auditAliasHeuristically(
                alias: alias,
                messages: messages,
                targetLanguage: targetLang
            )
            aliasAudits[alias.id] = local
            if isDemo, let encoded = TempMailAiDecoderEngine.encodeEnvelope(local) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let prompt = TempMailAiDecoderEngine.buildAliasAuditPrompt(
            alias: alias,
            messages: messages,
            targetLanguage: targetLang,
            glossaryEntries: glossaryEntries
        )
        do {
            let res = try await store.client.aiCompleteText(
                system: "TempMail Alias Shield Audit",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: targetLang.aiLanguageCode,
                responseFormat: "json",
                glossary: nil
            )
            guard !Task.isCancelled else { return }
            let parsed = TempMailAiDecoderEngine.parseAliasAuditResponse(
                rawText: res.text,
                alias: alias,
                messages: messages,
                targetLanguage: targetLang
            )
            aliasAudits[alias.id] = parsed
            if let encoded = TempMailAiDecoderEngine.encodeEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            aliasAudits[alias.id] = TempMailAiDecoderEngine.auditAliasHeuristically(
                alias: alias,
                messages: messages,
                targetLanguage: targetLang
            )
        }
    }

    package func generateOutreachDraft(
        alias: TempAlias,
        messages: [TempMessage],
        goal: TempMailOutreachGoal,
        targetLanguage: TranslationTargetLanguage,
        customNote: String,
        store: AppStore,
        isDemo: Bool,
        forceRefresh: Bool
    ) async -> TempMailOutreachDraft {
        let localeCode = store.effectiveLocaleCode
        let uiLanguage = TempMailAiDecoderEngine.defaultTargetLanguage(for: localeCode)
        let cacheKey = TempMailAiDecoderEngine.outreachCacheKey(
            alias: alias,
            goal: goal,
            targetLanguage: targetLanguage,
            uiLanguage: uiLanguage,
            customNote: customNote
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = TempMailAiDecoderEngine.decodeEnvelope(from: cachedJson, as: TempMailOutreachDraft.self) {
            if !(store.settings.ai.enabled && cached.usedFallback) {
                return cached.withCacheFlag(true)
            }
        }

        if !store.settings.ai.enabled {
            let demoDraft = TempMailAiDecoderEngine.demoOutreachDraft(
                alias: alias,
                messages: messages,
                goal: goal,
                targetLanguage: targetLanguage,
                uiLanguage: uiLanguage,
                customNote: customNote
            )
            if isDemo, let encoded = TempMailAiDecoderEngine.encodeEnvelope(demoDraft) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return demoDraft
        }

        let seed = TempMailAiDecoderEngine.buildOutreachSeedDraft(
            alias: alias,
            messages: messages,
            goal: goal,
            customNote: customNote
        )
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        do {
            let forward = try await store.client.aiTranslateText(
                subject: seed.subject,
                body: seed.body,
                targetLanguage: targetLanguage.aiLanguageCode,
                tone: "formal",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            let draftSubject = forward.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? seed.subject : forward.translatedSubject
            let draftBody = forward.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? seed.body : forward.translatedBody

            var backText = draftBody
            if targetLanguage != uiLanguage {
                if let back = try? await store.client.aiTranslateText(
                    subject: draftSubject,
                    body: draftBody,
                    targetLanguage: uiLanguage.aiLanguageCode,
                    tone: nil,
                    glossary: nil
                ) {
                    let trimmed = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        backText = trimmed
                    }
                }
            }

            let warnings = TempMailAiDecoderEngine.verifyOutreachFactGuard(
                alias: alias,
                body: draftBody,
                messages: messages
            )
            let finalDraft = TempMailOutreachDraft(
                goal: goal,
                targetLanguage: targetLanguage,
                recipientAddress: seed.recipient,
                subject: draftSubject,
                body: draftBody,
                backTranslation: backText,
                factGuardWarnings: warnings,
                fromCache: false,
                usedFallback: false
            )
            if let encoded = TempMailAiDecoderEngine.encodeEnvelope(finalDraft) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return finalDraft
        } catch {
            return TempMailAiDecoderEngine.demoOutreachDraft(
                alias: alias,
                messages: messages,
                goal: goal,
                targetLanguage: targetLanguage,
                uiLanguage: uiLanguage,
                customNote: customNote
            )
        }
    }

    package func deleteAliasRespectingDemo(_ aliasId: String, store: AppStore, isDemo: Bool) async {
        if TempMailDemoShowcaseState.shared.isSyntheticDemoAlias(aliasId) {
            TempMailDemoShowcaseState.shared.dismissedDemoAliasIds.insert(aliasId)
            let nowTs = Int64(Date().timeIntervalSince1970)
            let remaining = TempMailDemoShowcaseState.shared.mergedAliases(
                realAliases: store.tempAliases,
                isDemo: isDemo,
                nowTs: nowTs
            )
            store.selectedTempAliasId = remaining.first?.id
            store.tempMessages = []
            if let next = store.selectedTempAliasId {
                await store.selectTempAlias(next)
            }
            return
        }
        await store.deleteTempAlias(aliasId)
    }

    package func burnAndReplaceAlias(
        _ alias: TempAlias,
        replacementNote: String,
        store: AppStore,
        isDemo: Bool
    ) async {
        await deleteAliasRespectingDemo(alias.id, store: store, isDemo: isDemo)
        await store.createTempAlias(note: replacementNote, ttlMinutes: 60)
    }
}

extension TempMailMessagesDetailView {
    @ViewBuilder
    func aiShieldHeaderStrip(
        alias: TempAlias,
        messages: [TempMessage],
        aiState: TempMailAiViewState
    ) -> some View {
        TempMailAiShieldTriggerStripView(
            alias: alias,
            messages: messages,
            localeCode: store.effectiveLocaleCode,
            onOpenShield: {
                aiState.activeShieldAlias = alias
                aiState.activeShieldMessages = messages
                aiState.showShieldSheet = true
            },
            onDecodeLatest: {
                guard let latest = messages.sorted(by: { $0.receivedAtTs > $1.receivedAtTs }).first else { return }
                aiState.expandedMessageIds.insert(latest.id)
                let isDemo = store.isDemoMode || store.launchDemoMode
                Task {
                    await aiState.decodeMessage(
                        latest,
                        alias: alias,
                        store: store,
                        isDemo: isDemo,
                        forceRefresh: false
                    )
                }
            }
        )
    }
}

private struct TempMailAiShieldTriggerStripView: View {
    let alias: TempAlias
    let messages: [TempMessage]
    let localeCode: String
    let onOpenShield: () -> Void
    let onDecodeLatest: () -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        TempMailAiDecoderL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let audit = TempMailAiDecoderEngine.auditAliasHeuristically(
            alias: alias,
            messages: messages,
            targetLanguage: TempMailAiDecoderEngine.defaultTargetLanguage(for: localeCode)
        )

        HStack(spacing: PlumeMetrics.space2) {
            Button(action: onOpenShield) {
                HStack(spacing: 5) {
                    Image(systemName: audit.leakSuspected ? "exclamationmark.shield.fill" : "shield.lefthalf.filled")
                        .font(.system(size: 11, weight: .semibold))
                    Text(l("tempmail_ai.strip.shield_button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(audit.leakSuspected ? palette.accentDanger : palette.accentAi)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(
                    Capsule().fill(audit.leakSuspected ? palette.accentDangerSoft : palette.accentAiSoft)
                )
                .overlay(
                    Capsule().strokeBorder(
                        (audit.leakSuspected ? palette.accentDanger : palette.accentAi)
                            .opacity(palette.isDark ? 0.34 : 0.22),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            Text(
                audit.leakSuspected
                    ? TempMailAiDecoderL10n.format(
                        "tempmail_ai.strip.subtitle_leak",
                        localeCode: localeCode,
                        audit.leakedDomains.joined(separator: ", ")
                    )
                    : l("tempmail_ai.strip.subtitle_clean")
            )
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(audit.leakSuspected ? palette.accentDanger : palette.inkSecondary)
            .lineLimit(1)
            .truncationMode(.tail)

            Spacer(minLength: 6)

            if !messages.isEmpty {
                PlumeSubtlePillButton(
                    title: l("tempmail_ai.strip.decode_latest"),
                    systemImage: "sparkles"
                ) {
                    onDecodeLatest()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasDetail)
    }
}
