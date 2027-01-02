import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension ScreenerSheetView {
    var aiTargetLanguage: TranslationTargetLanguage {
        ScreenerAiGatekeeperEngine.targetLanguage(for: localeCode)
    }

    var isAiDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    var aiSummaryCounts: ScreenerAiSummaryCounts {
        ScreenerAiGatekeeperEngine.summarizeCounts(
            candidates: store.screenerCandidates,
            verdicts: aiVerdictsBySender
        )
    }

    var aiBatchTargets: ScreenerAiBatchTargets {
        ScreenerAiGatekeeperEngine.safeBatchTargets(
            from: store.screenerCandidates,
            verdicts: aiVerdictsBySender
        )
    }

    var aiDecodedVisibleCount: Int {
        let keys = Set(store.screenerCandidates.prefix(ScreenerAiGatekeeperEngine.maxBatchCandidates).map {
            $0.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        })
        return keys.filter { aiVerdictsBySender[$0] != nil }.count
    }

    var hasCachedOnlyAiVerdicts: Bool {
        let values = Array(aiVerdictsBySender.values)
        return !values.isEmpty && values.allSatisfy(\.fromCache)
    }

    var hasHeuristicOnlyAiVerdicts: Bool {
        let values = Array(aiVerdictsBySender.values)
        return !values.isEmpty && values.allSatisfy(\.isHeuristicFallback)
    }

    var aiGatekeeperStrip: some View {
        ScreenerAiGatekeeperStripView(
            pendingCount: store.screenerCandidates.count,
            decodedCount: aiDecodedVisibleCount,
            summaryCounts: aiSummaryCounts,
            batchTargets: aiBatchTargets,
            activeFilter: $aiVerdictFilter,
            isDecoding: isAiDecoding,
            isBulkBusy: !store.busyScreenerSenders.isEmpty,
            isAiEnabled: store.settings.ai.enabled,
            isDemoMode: isAiDemoActive,
            showEnableHint: aiShowEnableHint,
            errorMessage: aiDecodeError,
            hasCachedOnlyVerdicts: hasCachedOnlyAiVerdicts,
            hasHeuristicOnlyVerdicts: hasHeuristicOnlyAiVerdicts,
            localeCode: localeCode,
            onDecode: { forceRefresh in
                Task { await runBatchAiDecode(forceRefresh: forceRefresh) }
            },
            onConfirmApplyBatch: {
                let targets = aiBatchTargets
                Task { await applyAiBatchRecommendations(targets) }
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            }
        )
    }

    func hydrateAiVerdictsFromCache() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isAiDemoActive,
            localeCode: localeCode
        )
        let targetLang = aiTargetLanguage
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let candidates = Array(store.screenerCandidates.prefix(30))

        for candidate in candidates {
            let key = candidate.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { continue }
            let cacheKey = ScreenerAiGatekeeperEngine.cacheKey(
                candidate: candidate,
                targetLanguage: targetLang,
                glossaryFingerprint: glossaryFp
            )
            if let json = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = ScreenerAiGatekeeperEngine.decodeVerdict(from: json) {
                if store.settings.ai.enabled && (cached.isHeuristicFallback || cached.isDemo) {
                    continue
                }
                aiVerdictsBySender[key] = cached.withCacheFlag(true)
            }
        }
    }

    func runBatchAiDecode(forceRefresh: Bool) async {
        guard !isAiDecoding else { return }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: isAiDemoActive,
            localeCode: localeCode
        )

        let targetLang = aiTargetLanguage
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries

        let visibleBatch = Array(store.screenerCandidates.prefix(ScreenerAiGatekeeperEngine.maxBatchCandidates))
        let targets: [ScreenerCandidate] = visibleBatch.filter { candidate in
            let key = candidate.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !key.isEmpty else { return false }
            if forceRefresh { return true }
            guard let existing = aiVerdictsBySender[key] else { return true }
            if store.settings.ai.enabled && (existing.isHeuristicFallback || existing.isDemo) {
                return true
            }
            return false
        }

        guard !targets.isEmpty else { return }

        isAiDecoding = true
        aiDecodeError = nil
        aiShowEnableHint = false
        defer { isAiDecoding = false }

        if store.settings.ai.enabled, let anchorId = targets.first?.latestMessageId, !anchorId.isEmpty {
            let prompt = ScreenerAiGatekeeperEngine.buildBatchDecodePrompt(
                candidates: targets,
                targetLanguage: targetLang,
                glossaryEntries: glossaryEntries
            )
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                let decoded = ScreenerAiGatekeeperEngine.parseBatchDecodeResponse(
                    rawText: res.body,
                    candidates: targets,
                    targetLanguage: targetLang,
                    localeCode: localeCode
                )
                await storeAndCacheVerdicts(decoded, targetLang: targetLang, glossaryFp: glossaryFp)
            } catch {
                if isAiDemoActive {
                    let demoVerdicts = targets.map {
                        ScreenerAiGatekeeperEngine.demoVerdict(
                            for: $0,
                            targetLanguage: targetLang,
                            localeCode: localeCode
                        )
                    }
                    await storeAndCacheVerdicts(demoVerdicts, targetLang: targetLang, glossaryFp: glossaryFp)
                } else {
                    aiDecodeError = error.localizedDescription
                }
            }
        } else if isAiDemoActive {
            let demoVerdicts = targets.map {
                ScreenerAiGatekeeperEngine.demoVerdict(
                    for: $0,
                    targetLanguage: targetLang,
                    localeCode: localeCode
                )
            }
            await storeAndCacheVerdicts(demoVerdicts, targetLang: targetLang, glossaryFp: glossaryFp)
        } else {
            aiShowEnableHint = true
            let heuristics = targets.map {
                ScreenerAiGatekeeperEngine.heuristicFallbackVerdict(
                    for: $0,
                    targetLanguage: targetLang,
                    localeCode: localeCode
                )
            }
            await storeAndCacheVerdicts(heuristics, targetLang: targetLang, glossaryFp: glossaryFp)
        }
    }

    func applyAiBatchRecommendations(_ targets: ScreenerAiBatchTargets) async {
        if !targets.feedTargets.isEmpty {
            let feedScope = ScreenerAiGatekeeperL10n.string("screener_ai.batch.scope.feed", localeCode: localeCode)
            await store.applyScreenerBatchDecision(
                candidates: targets.feedTargets,
                decision: .approvedFeed,
                scopeLabel: feedScope
            )
        }
        if !targets.blockTargets.isEmpty {
            let blockScope = ScreenerAiGatekeeperL10n.string("screener_ai.batch.scope.block", localeCode: localeCode)
            await store.applyScreenerBatchDecision(
                candidates: targets.blockTargets,
                decision: .screenedOut,
                scopeLabel: blockScope
            )
        }
    }

    private func storeAndCacheVerdicts(
        _ verdicts: [ScreenerAiSenderVerdict],
        targetLang: TranslationTargetLanguage,
        glossaryFp: String
    ) async {
        let candidatesByAddr = Dictionary(
            uniqueKeysWithValues: store.screenerCandidates.map {
                ($0.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), $0)
            }
        )
        for verdict in verdicts {
            let key = verdict.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            aiVerdictsBySender[key] = verdict
            if let candidate = candidatesByAddr[key],
               let encoded = ScreenerAiGatekeeperEngine.encodeVerdict(verdict) {
                let cacheKey = ScreenerAiGatekeeperEngine.cacheKey(
                    candidate: candidate,
                    targetLanguage: targetLang,
                    glossaryFingerprint: glossaryFp
                )
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        }
    }
}
