import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension SavedViewEditorSheet {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var isLiveAiAvailable: Bool {
        store.settings.ai.enabled && !isDemoActive
    }

    // MARK: - Header Controls

    @ViewBuilder
    var aiArchitectHeaderControls: some View {
        HStack(spacing: 6) {
            if undoDraftSnapshot != nil {
                Button {
                    undoAiApply()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 10, weight: .semibold))
                        Text(SavedViewAiArchitectL10n.string("saved_view_ai.header.undo", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(SavedViewAiArchitectL10n.string("saved_view_ai.header.undo_help", localeCode: localeCode))
            }

            Button {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiArchitect.toggle()
                }
            } label: {
                HStack(spacing: 4.5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(showAiArchitect ? palette.inkOnAccent : palette.accentAi)
                    Text(SavedViewAiArchitectL10n.string("saved_view_ai.header.toggle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(showAiArchitect ? palette.inkOnAccent : palette.inkPrimary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(showAiArchitect ? palette.accentAi : palette.accentAiSoft)
                )
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.45 : 0.30),
                        lineWidth: 0.75
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(SavedViewAiArchitectL10n.string("saved_view_ai.header.toggle_help", localeCode: localeCode))
        }
    }

    // MARK: - Scroll Sections

    var aiArchitectSection: some View {
        SavedViewAiArchitectCardView(
            promptText: $aiPromptText,
            includeCrossLanguage: Binding(
                get: { aiIncludeCrossLanguage },
                set: { updateIncludeCrossLanguage($0) }
            ),
            proposal: aiProposal,
            currentDraftQuery: draft.trimmedQuery,
            localeCode: localeCode,
            isRunning: isRunningAiArchitect,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            errorMessage: aiErrorMessage,
            onRun: { scheduleAiArchitect() },
            onSelectStarter: { applyStarterIdea($0) },
            onToggleSynonym: { toggleProposalSynonym($0) },
            onReextractSynonymsFromQuery: { scheduleReextractSynonymsFromQuery() },
            onApplyProposal: { applyAiProposal($0) },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiArchitect = false
                }
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    @ViewBuilder
    var queryExplainerSection: some View {
        if !draft.trimmedQuery.isEmpty {
            let explanation = SavedViewAiArchitectEngine.explainQuery(
                draft.query,
                matchCount: matchPreview.totalCount,
                localeCode: localeCode
            )
            if !explanation.bullets.isEmpty {
                SavedViewQueryExplainerStripView(
                    explanation: explanation,
                    localeCode: localeCode,
                    selectedTint: selectedTint,
                    onBroadenQuery: { broadened in
                        applyBroadenedQuery(broadened)
                    }
                )
            }
        }
    }

    // MARK: - Actions & Async Orchestration

    func scheduleAiArchitect() {
        let trimmed = aiPromptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            aiErrorMessage = SavedViewAiArchitectL10n.string("saved_view_ai.error.empty_prompt", localeCode: localeCode)
            return
        }
        aiErrorMessage = nil
        aiArchitectTask?.cancel()
        aiArchitectTask = Task {
            await runAiArchitect(prompt: trimmed)
        }
    }

    func applyStarterIdea(_ idea: SavedViewAiStarterIdea) {
        aiPromptText = idea.localizedPrompt(localeCode: localeCode)
        scheduleAiArchitect()
    }

    func runAiArchitect(prompt: String) async {
        let includeXLang = aiIncludeCrossLanguage
        let currentLocale = localeCode
        let cacheKey = SavedViewAiArchitectEngine.cacheKey(
            prompt: prompt,
            localeCode: currentLocale,
            includeCrossLanguage: includeXLang
        )

        if !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SavedViewAiArchitectEngine.decodeProposal(cachedJson),
           (cached.usedLiveAi || !store.settings.ai.enabled) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                aiProposal = cached
            }
            return
        }

        guard !Task.isCancelled else { return }

        if isLiveAiAvailable {
            isRunningAiArchitect = true
            defer { isRunningAiArchitect = false }

            do {
                let todayUtc = SavedViewQueryBuilderEngine.utcDateString(daysAgo: 0)
                let parseResult = try await store.client.aiParseSearch(
                    query: prompt,
                    locale: currentLocale,
                    todayDate: todayUtc
                )
                guard !Task.isCancelled else { return }

                var extraAiTerms: [SavedViewAiSynonymCandidate] = []
                if includeXLang,
                   let keyword = CrossLanguageSearchEngine.extractPrimaryKeyword(from: parseResult.structuredQuery) {
                    let localCount = CrossLanguageSearchEngine.localExpansion(for: keyword)?.suggestions.count ?? 0
                    if localCount < 2 {
                        let expansionPrompt = CrossLanguageSearchEngine.buildAiExpansionPrompt(for: keyword)
                        let targetLang = CrossLanguageSearchEngine.preferredAiTargetLanguage(for: keyword)
                        if let completed = try? await store.client.aiCompleteText(
                            system: "Cross-Language Search Expansion",
                            prompt: expansionPrompt,
                            scenario: "analysis",
                            outputLanguage: targetLang,
                            responseFormat: nil,
                            glossary: nil
                        ) {
                            extraAiTerms = SavedViewAiArchitectEngine.extractAiSynonymCandidates(
                                from: "",
                                translatedBody: completed.text,
                                sourceTerm: keyword
                            )
                        }
                    }
                }

                guard !Task.isCancelled else { return }

                let built = SavedViewAiArchitectEngine.buildProposal(
                    from: parseResult,
                    originalPrompt: prompt,
                    localeCode: currentLocale,
                    includeCrossLanguage: includeXLang,
                    extraAiTerms: extraAiTerms
                )
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    aiProposal = built
                }

                if let encoded = SavedViewAiArchitectEngine.encodeProposal(built) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = SavedViewAiArchitectL10n.string(
                    "saved_view_ai.error.fallback_notice",
                    localeCode: currentLocale
                )
            }
        }

        let heuristic = SavedViewAiArchitectEngine.parsePromptHeuristically(
            prompt: prompt,
            localeCode: currentLocale,
            includeCrossLanguage: includeXLang
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiProposal = heuristic
        }
    }

    func scheduleReextractSynonymsFromQuery() {
        guard let keyword = CrossLanguageSearchEngine.extractPrimaryKeyword(from: draft.trimmedQuery) else {
            return
        }
        aiErrorMessage = nil
        aiArchitectTask?.cancel()
        aiArchitectTask = Task {
            await reextractSynonymsFromDraftQuery(keyword: keyword)
        }
    }

    func reextractSynonymsFromDraftQuery(keyword: String) async {
        let currentLocale = localeCode
        let currentQuery = draft.trimmedQuery
        let cleanBase = CrossLanguageSearchEngine.clearingExpandedTerms(in: currentQuery)
        let activeExpanded = CrossLanguageSearchEngine.activeExpandedTerms(in: currentQuery)

        var mergedCandidates: [SavedViewAiSynonymCandidate] = []
        var seenLower: Set<String> = [keyword.lowercased()]

        func appendCandidate(term: String, languageTag: String, isSelected: Bool) {
            let clean = CrossLanguageSearchEngine.sanitizeTerm(term)
            let lower = clean.lowercased()
            guard !clean.isEmpty, seenLower.insert(lower).inserted else { return }
            mergedCandidates.append(
                SavedViewAiSynonymCandidate(
                    term: clean,
                    languageTag: languageTag,
                    isSelected: isSelected
                )
            )
        }

        if let local = CrossLanguageSearchEngine.localExpansion(for: keyword, activeTerms: activeExpanded) {
            for item in local.suggestions {
                appendCandidate(term: item.term, languageTag: item.languageTag, isSelected: true)
            }
        } else if isDemoActive {
            let demo = CrossLanguageSearchEngine.demoExpansion(for: keyword, activeTerms: activeExpanded)
            for item in demo.suggestions {
                appendCandidate(term: item.term, languageTag: item.languageTag, isSelected: true)
            }
        }

        var usedLiveAi = false
        if isLiveAiAvailable {
            isRunningAiArchitect = true
            defer { isRunningAiArchitect = false }

            let expansionPrompt = CrossLanguageSearchEngine.buildAiExpansionPrompt(for: keyword)
            let targetLang = CrossLanguageSearchEngine.preferredAiTargetLanguage(for: keyword)
            do {
                let completed = try await store.client.aiCompleteText(
                    system: "Cross-Language Search Expansion",
                    prompt: expansionPrompt,
                    scenario: "analysis",
                    outputLanguage: targetLang,
                    responseFormat: nil,
                    glossary: nil
                )
                guard !Task.isCancelled else { return }
                let aiTerms = SavedViewAiArchitectEngine.extractAiSynonymCandidates(
                    from: "",
                    translatedBody: completed.text,
                    sourceTerm: keyword
                )
                for item in aiTerms {
                    appendCandidate(term: item.term, languageTag: item.languageTag, isSelected: true)
                }
                usedLiveAi = true
            } catch {
                guard !Task.isCancelled else { return }
                aiErrorMessage = SavedViewAiArchitectL10n.string(
                    "saved_view_ai.error.fallback_notice",
                    localeCode: currentLocale
                )
            }
        }

        for active in activeExpanded {
            appendCandidate(
                term: active,
                languageTag: CrossLanguageSearchEngine.detectLanguageTag(for: active),
                isSelected: true
            )
        }

        guard !Task.isCancelled else { return }

        let cappedCandidates = Array(
            mergedCandidates.prefix(max(0, CrossLanguageSearchEngine.maxOrGroupTerms - 1))
        )
        if cappedCandidates.isEmpty {
            aiErrorMessage = SavedViewAiArchitectL10n.format(
                "saved_view_ai.reextract.no_synonyms",
                localeCode: currentLocale,
                keyword
            )
            return
        }

        var nextProposal: SavedViewAiProposal
        if var existing = aiProposal {
            existing.baseQuery = cleanBase
            existing.primaryKeyword = keyword
            existing.synonymCandidates = cappedCandidates
            existing.usedLiveAi = usedLiveAi || existing.usedLiveAi
            existing.fromCache = false
            nextProposal = existing
        } else {
            let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            nextProposal = SavedViewAiProposal(
                suggestedName: trimmedName.isEmpty ? keyword.capitalized : trimmedName,
                structuredQuery: cleanBase,
                baseQuery: cleanBase,
                primaryKeyword: keyword,
                suggestedIcon: draft.icon.isEmpty ? "bookmark.fill" : draft.icon,
                suggestedColor: draft.color.isEmpty ? "indigo" : draft.color,
                aiExplanation: SavedViewAiArchitectL10n.format(
                    "saved_view_ai.reextract.summary",
                    localeCode: currentLocale,
                    keyword
                ),
                synonymCandidates: cappedCandidates,
                usedLiveAi: usedLiveAi,
                fromCache: false
            )
        }
        nextProposal.structuredQuery = SavedViewAiArchitectEngine.rebuildQuery(for: nextProposal)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if undoDraftSnapshot == nil {
                undoDraftSnapshot = draft
            }
            aiIncludeCrossLanguage = true
            aiProposal = nextProposal
            draft.query = nextProposal.structuredQuery
        }
    }

    func updateIncludeCrossLanguage(_ enabled: Bool) {
        aiIncludeCrossLanguage = enabled
        guard var proposal = aiProposal else { return }
        let prevQuery = proposal.structuredQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        for idx in proposal.synonymCandidates.indices {
            proposal.synonymCandidates[idx].isSelected = enabled
        }
        let nextQuery = SavedViewAiArchitectEngine.rebuildQuery(for: proposal)
        proposal.structuredQuery = nextQuery
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiProposal = proposal
            if draft.trimmedQuery == prevQuery {
                draft.query = nextQuery
            }
        }
    }

    func toggleProposalSynonym(_ candidateId: String) {
        guard var proposal = aiProposal,
              let idx = proposal.synonymCandidates.firstIndex(where: { $0.id == candidateId }) else {
            return
        }
        let prevQuery = proposal.structuredQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        proposal.synonymCandidates[idx].isSelected.toggle()
        let nextQuery = SavedViewAiArchitectEngine.rebuildQuery(for: proposal)
        proposal.structuredQuery = nextQuery
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiProposal = proposal
            if draft.trimmedQuery == prevQuery {
                draft.query = nextQuery
            }
        }
    }

    func applyAiProposal(_ proposal: SavedViewAiProposal) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoDraftSnapshot = draft
            draft.name = proposal.suggestedName
            draft.query = proposal.structuredQuery
            draft.icon = proposal.suggestedIcon
            draft.color = proposal.suggestedColor
        }
    }

    func applyBroadenedQuery(_ broadenedQuery: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if undoDraftSnapshot == nil {
                undoDraftSnapshot = draft
            }
            draft.query = broadenedQuery
        }
    }

    func undoAiApply() {
        guard let snapshot = undoDraftSnapshot else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft = snapshot
            undoDraftSnapshot = nil
        }
    }
}
