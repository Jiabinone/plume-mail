import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeDraftHistoryPopoverView {
    var aiEvolutionHeaderButton: some View {
        let isDisabled = selectedSnapshot == nil
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            guard selectedSnapshot != nil else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiEvolutionSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(DraftEvolutionAiL10n.string("evo.trigger.button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(isDisabled ? palette.inkTertiary : palette.accentAi)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 3.5)
            .background(shape.fill(isDisabled ? palette.surfaceSubtle : palette.accentAiSoft))
            .overlay(
                shape.strokeBorder(
                    isDisabled ? palette.borderSubtle : palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isDisabled)
        .help(DraftEvolutionAiL10n.string("evo.trigger.help", localeCode: localeCode))
    }

    func applyEvolutionSynthesis(subject: String, body: String) {
        let preRestore = DraftEvolutionAiService.applySynthesisToDraft(
            store: store,
            historyStore: historyStore,
            draftKey: draftKey,
            synthesizedSubject: subject,
            synthesizedBody: body,
            onRestored: onRestored
        )
        if let preRestore {
            selectedSnapshotId = preRestore.id
        }
        triggerTemporaryFeedback(saved: false)
    }
}

// MARK: - AI Evolution Service (Responses API + SQLite 24h Cache + Demo & Local Fallback)

@MainActor
enum DraftEvolutionAiService {
    static func resolveAnchorMessageId(store: AppStore) -> String? {
        if let inReplyTo = store.composeState.inReplyTo?.trimmingCharacters(in: .whitespacesAndNewlines),
           !inReplyTo.isEmpty {
            if let matched = store.messages.first(where: { $0.messageIdHeader == inReplyTo || $0.id == inReplyTo }) {
                return matched.id
            }
            if let detailSummary = store.selectedDetail?.summary,
               detailSummary.messageIdHeader == inReplyTo || detailSummary.id == inReplyTo {
                return detailSummary.id
            }
        }
        if let selectedId = store.selectedMessageId,
           store.messages.contains(where: { $0.id == selectedId }) || store.selectedDetail?.summary.id == selectedId {
            return selectedId
        }
        return store.messages.first?.id
    }

    static func runSemanticAudit(
        store: AppStore,
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        uiLocaleCode: String,
        isDemoActive: Bool,
        forceRefresh: Bool
    ) async throws -> (report: DraftEvolutionAuditReport, fromCache: Bool) {
        let isAiLive = store.settings.ai.enabled
        if !isAiLive && !isDemoActive {
            let local = DraftEvolutionAiEngine.heuristicAudit(
                snapshot: snapshot,
                currentSubject: currentSubject,
                currentBody: currentBody,
                uiLocaleCode: uiLocaleCode
            )
            return (local, false)
        }

        if !isAiLive && isDemoActive {
            let demo = DraftEvolutionAiEngine.demoAuditReport(
                snapshot: snapshot,
                currentSubject: currentSubject,
                currentBody: currentBody,
                uiLocaleCode: uiLocaleCode
            )
            return (demo, false)
        }

        let cacheKey = DraftEvolutionAiEngine.auditCacheKey(
            snapshotSubject: snapshot.subject,
            snapshotBody: snapshot.body,
            currentSubject: currentSubject,
            currentBody: currentBody,
            uiLocaleCode: uiLocaleCode
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = DraftEvolutionAiEngine.decodeEnvelope(DraftEvolutionAuditReport.self, from: cachedJson),
           !cached.isDemo {
            return (cached, true)
        }

        let drift = DraftEvolutionAiEngine.auditFactDrift(
            oldSubject: snapshot.subject,
            oldBody: snapshot.body,
            newSubject: currentSubject,
            newBody: currentBody
        )

        do {
            let report: DraftEvolutionAuditReport
            if let anchorId = resolveAnchorMessageId(store: store) {
                let prompt = DraftEvolutionAiEngine.buildSemanticAuditPrompt(
                    snapshot: snapshot,
                    currentSubject: currentSubject,
                    currentBody: currentBody,
                    factDriftItems: drift.items,
                    uiLocaleCode: uiLocaleCode
                )
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: nil
                )
                report = DraftEvolutionAiEngine.parseSemanticAuditResponse(
                    rawText: res.body,
                    snapshot: snapshot,
                    currentSubject: currentSubject,
                    currentBody: currentBody,
                    uiLocaleCode: uiLocaleCode
                )
            } else {
                let uiLang = TranslationTargetLanguage.from(code: uiLocaleCode)
                let tr = try await store.client.aiTranslateText(
                    subject: snapshot.subject,
                    body: snapshot.body,
                    targetLanguage: uiLang.aiLanguageCode
                )
                let base = DraftEvolutionAiEngine.heuristicAudit(
                    snapshot: snapshot,
                    currentSubject: currentSubject,
                    currentBody: currentBody,
                    uiLocaleCode: uiLocaleCode
                )
                let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
                let snippet = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140)
                let summaryNote = isZh
                    ? "\(base.semanticSummary)（快照参考译文：\(snippet)）"
                    : "\(base.semanticSummary) (Snapshot reference: \(snippet))"
                report = DraftEvolutionAuditReport(
                    semanticSummary: summaryNote,
                    improvements: base.improvements,
                    risks: base.risks,
                    culturalCoaching: base.culturalCoaching,
                    toneShifts: base.toneShifts,
                    factDriftItems: base.factDriftItems,
                    preservedFactCount: base.preservedFactCount,
                    detectedSnapshotLanguageCode: base.detectedSnapshotLanguageCode,
                    detectedCurrentLanguageCode: base.detectedCurrentLanguageCode,
                    isHeuristicOnly: false,
                    isDemo: false
                )
            }

            if !isDemoActive,
               let encoded = DraftEvolutionAiEngine.encodeEnvelope(report) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return (report, false)
        } catch {
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                let demo = DraftEvolutionAiEngine.demoAuditReport(
                    snapshot: snapshot,
                    currentSubject: currentSubject,
                    currentBody: currentBody,
                    uiLocaleCode: uiLocaleCode
                )
                return (demo, false)
            }
            throw error
        }
    }

    static func runBilingualSynthesis(
        store: AppStore,
        snapshot: DraftSnapshot,
        currentSubject: String,
        currentBody: String,
        goal: DraftSynthesisGoal,
        targetLanguage: TranslationTargetLanguage,
        pinnedFacts: [DraftFactDriftItem],
        customInstruction: String,
        uiLocaleCode: String,
        isDemoActive: Bool,
        forceRefresh: Bool
    ) async throws -> (result: DraftEvolutionSynthesisResult, fromCache: Bool) {
        let isAiLive = store.settings.ai.enabled
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: uiLocaleCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let pinnedTokens = pinnedFacts.map(\.token)

        if !isAiLive && isDemoActive {
            let demo = DraftEvolutionAiEngine.demoSynthesize(
                snapshot: snapshot,
                currentSubject: currentSubject,
                currentBody: currentBody,
                goal: goal,
                targetLanguage: targetLanguage,
                pinnedFacts: pinnedFacts,
                glossaryEntries: glossaryEntries,
                uiLocaleCode: uiLocaleCode
            )
            return (demo, false)
        }

        let cacheKey = DraftEvolutionAiEngine.synthesisCacheKey(
            snapshotSubject: snapshot.subject,
            snapshotBody: snapshot.body,
            currentSubject: currentSubject,
            currentBody: currentBody,
            goal: goal,
            targetLanguage: targetLanguage,
            pinnedFactTokens: pinnedTokens,
            customInstruction: customInstruction,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = DraftEvolutionAiEngine.decodeEnvelope(DraftEvolutionSynthesisResult.self, from: cachedJson),
           !cached.isDemo {
            return (cached, true)
        }

        let fallbackSubject = currentSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? snapshot.subject
            : currentSubject
        let fallbackBody = currentBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? snapshot.body
            : currentBody

        do {
            let parsed: (subject: String, body: String, rationale: String)
            if let anchorId = resolveAnchorMessageId(store: store) {
                let prompt = DraftEvolutionAiEngine.buildSynthesisPrompt(
                    snapshot: snapshot,
                    currentSubject: currentSubject,
                    currentBody: currentBody,
                    goal: goal,
                    targetLanguage: targetLanguage,
                    pinnedFacts: pinnedFacts,
                    customInstruction: customInstruction,
                    glossaryEntries: glossaryEntries,
                    uiLocaleCode: uiLocaleCode
                )
                let drafted = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLanguage.aiLanguageCode
                )
                parsed = DraftEvolutionAiEngine.parseSynthesisResponse(
                    rawText: drafted.body,
                    fallbackSubject: fallbackSubject,
                    fallbackBody: fallbackBody,
                    uiLocaleCode: uiLocaleCode
                )
            } else {
                let restoredBody: String
                if pinnedFacts.isEmpty {
                    restoredBody = fallbackBody
                } else {
                    restoredBody = fallbackBody + "\n\n" + pinnedFacts.map(\.token).joined(separator: " · ")
                }
                let tr = try await store.client.aiTranslateText(
                    subject: fallbackSubject,
                    body: restoredBody,
                    targetLanguage: targetLanguage.aiLanguageCode
                )
                let isZh = AppLanguage.from(code: uiLocaleCode) == .zhHans
                parsed = (
                    subject: tr.translatedSubject.isEmpty ? fallbackSubject : tr.translatedSubject,
                    body: tr.translatedBody.isEmpty ? restoredBody : tr.translatedBody,
                    rationale: isZh
                        ? "已将当前草稿与固定关键事实转换至\(targetLanguage.nativeName)。"
                        : "Localized the consolidated draft into \(targetLanguage.nativeName)."
                )
            }

            let back = try await runBackTranslation(
                store: store,
                synthesizedSubject: parsed.subject,
                synthesizedBody: parsed.body,
                targetLanguage: targetLanguage,
                uiLocaleCode: uiLocaleCode,
                isDemoActive: isDemoActive
            )

            let guardResult = DraftEvolutionAiEngine.verifyFactPreservation(
                expectedTokens: pinnedTokens,
                synthesizedSubject: parsed.subject,
                synthesizedBody: parsed.body
            )

            let result = DraftEvolutionSynthesisResult(
                goal: goal,
                targetLanguage: targetLanguage,
                synthesizedSubject: parsed.subject,
                synthesizedBody: parsed.body,
                backTranslatedSubject: back.subject,
                backTranslatedBody: back.body,
                rationale: parsed.rationale,
                preservedFacts: guardResult.preserved,
                missingFacts: guardResult.missing,
                glossaryAppliedCount: glossaryEntries.count,
                isDemo: false
            )

            if !isDemoActive,
               let encoded = DraftEvolutionAiEngine.encodeEnvelope(result) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return (result, false)
        } catch {
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                let demo = DraftEvolutionAiEngine.demoSynthesize(
                    snapshot: snapshot,
                    currentSubject: currentSubject,
                    currentBody: currentBody,
                    goal: goal,
                    targetLanguage: targetLanguage,
                    pinnedFacts: pinnedFacts,
                    glossaryEntries: glossaryEntries,
                    uiLocaleCode: uiLocaleCode
                )
                return (demo, false)
            }
            throw error
        }
    }

    static func runBackTranslation(
        store: AppStore,
        synthesizedSubject: String,
        synthesizedBody: String,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        isDemoActive: Bool
    ) async throws -> (subject: String, body: String) {
        let isAiLive = store.settings.ai.enabled
        if !isAiLive && isDemoActive {
            return DraftEvolutionAiEngine.demoBackTranslate(
                synthesizedSubject: synthesizedSubject,
                synthesizedBody: synthesizedBody,
                targetLanguage: targetLanguage,
                uiLocaleCode: uiLocaleCode
            )
        }
        let uiLang = TranslationTargetLanguage.from(code: uiLocaleCode)
        if uiLang == targetLanguage {
            return (synthesizedSubject, synthesizedBody)
        }
        do {
            let tr = try await store.client.aiTranslateText(
                subject: synthesizedSubject,
                body: synthesizedBody,
                targetLanguage: uiLang.aiLanguageCode
            )
            return (
                subject: tr.translatedSubject.isEmpty ? synthesizedSubject : tr.translatedSubject,
                body: tr.translatedBody.isEmpty ? synthesizedBody : tr.translatedBody
            )
        } catch {
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                return DraftEvolutionAiEngine.demoBackTranslate(
                    synthesizedSubject: synthesizedSubject,
                    synthesizedBody: synthesizedBody,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: uiLocaleCode
                )
            }
            throw error
        }
    }

    @discardableResult
    static func applySynthesisToDraft(
        store: AppStore,
        historyStore: DraftVersionHistoryStore,
        draftKey: String,
        synthesizedSubject: String,
        synthesizedBody: String,
        onRestored: () -> Void
    ) -> DraftSnapshot? {
        let liveSubject = store.composeState.subject
        let liveBody = store.composeState.body
        let hasLiveContent = !liveSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !liveBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        let preRestore: DraftSnapshot? = hasLiveContent
            ? historyStore.saveSnapshot(
                draftKey: draftKey,
                subject: liveSubject,
                body: liveBody,
                source: .beforeRestore
            )
            : nil

        store.composeState.subject = synthesizedSubject
        store.composeState.body = synthesizedBody
        onRestored()
        return preRestore
    }
}
