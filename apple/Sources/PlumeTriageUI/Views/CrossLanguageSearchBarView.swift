import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact inline cross-language search expansion strip displayed below the message-list
/// search bar whenever the query contains a free-text keyword.
///
/// Users can toggle individual bilingual/trilingual equivalent pills (e.g. `发票` → `+ invoice`,
/// `+ receipt`, `+ 請求書`), combine all equivalents at once, or invoke real AI expansion
/// backed by `ai.translate_text` (Rust Responses API) with SQLite persistence.
package struct CrossLanguageSearchBarView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var expansionsByKey: [String: CrossLanguageSearchExpansion] = [:]
    @State private var isExpandingAI: Bool = false
    @State private var needsAiSetup: Bool = false
    @State private var statusFeedback: String? = nil
    @State private var statusIsError: Bool = false

    package init(store: AppStore) {
        self.store = store
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var primaryKeyword: String? {
        CrossLanguageSearchEngine.extractPrimaryKeyword(from: store.searchText)
    }

    private var activeOrTerms: [String] {
        CrossLanguageSearchEngine.activeOrTerms(in: store.searchText)
    }

    private var activeExpandedCount: Int {
        CrossLanguageSearchEngine.activeExpandedTerms(in: store.searchText).count
    }

    package var body: some View {
        if let keyword = primaryKeyword {
            let normKey = CrossLanguageSearchEngine.normalizedKeyword(keyword)
            let expansion = resolvedExpansion(for: keyword, normalizedKey: normKey)
            let suggestions = CrossLanguageSearchEngine.mergedSuggestions(
                expansion: expansion,
                activeTerms: activeOrTerms,
                sourceTerm: keyword
            )
            let isZeroResultNudge = !store.isLoadingMessages
                && store.messages.isEmpty
                && activeExpandedCount == 0
            let hasUnselected = suggestions.contains(where: { !$0.isSelected })

            VStack(alignment: .leading, spacing: 6) {
                headerRow(
                    keyword: keyword,
                    expansion: expansion,
                    suggestions: suggestions,
                    hasUnselected: hasUnselected
                )

                if isZeroResultNudge {
                    zeroResultHintRow(keyword: keyword, hasSuggestions: !suggestions.isEmpty)
                }

                if !suggestions.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(suggestions) { suggestion in
                            suggestionChip(suggestion)
                        }
                    }
                }

                if needsAiSetup {
                    aiSetupRow
                } else if let feedback = statusFeedback, !feedback.isEmpty {
                    feedbackRow(feedback, isError: statusIsError)
                }
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 6.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(isZeroResultNudge ? palette.accentAiSoft.opacity(palette.isDark ? 0.65 : 0.72) : palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(
                        borderColor(isZeroResultNudge: isZeroResultNudge),
                        lineWidth: 1
                    )
            )
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: activeExpandedCount
            )
            .task(id: normKey) {
                await hydrateCachedExpansion(for: keyword, normalizedKey: normKey)
            }
        }
    }

    // MARK: - Subviews

    private func headerRow(
        keyword: String,
        expansion: CrossLanguageSearchExpansion?,
        suggestions: [CrossLanguageSearchSuggestion],
        hasUnselected: Bool
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "globe")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(activeExpandedCount > 0 ? palette.accentPrimary : palette.accentAi)

            Text(CrossLanguageSearchL10n.string("xlang_search.label", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let badge = sourceBadgeLabel(for: expansion) {
                Text(badge)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(palette.accentAiSoft))
                    .fixedSize(horizontal: true, vertical: false)
            }

            if activeExpandedCount > 0 {
                Text(
                    CrossLanguageSearchL10n.format(
                        "xlang_search.active_count",
                        localeCode: localeCode,
                        Int64(activeExpandedCount)
                    )
                )
                .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1)
                .background(Capsule().fill(palette.accentPrimarySoft))
                .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 4)

            if hasUnselected {
                Button {
                    applyAllSuggestions(suggestions, sourceTerm: keyword)
                } label: {
                    Text(CrossLanguageSearchL10n.string("xlang_search.apply_all", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(CrossLanguageSearchL10n.string("xlang_search.apply_all_help", localeCode: localeCode))
            } else if activeExpandedCount > 0 {
                Button {
                    resetExpandedTerms()
                } label: {
                    Text(CrossLanguageSearchL10n.string("xlang_search.clear_expanded", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceCard))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(CrossLanguageSearchL10n.string("xlang_search.clear_expanded_help", localeCode: localeCode))
            }

            aiExpandButton(keyword: keyword)
        }
    }

    private func aiExpandButton(keyword: String) -> some View {
        Button {
            Task { await runAiExpansion(for: keyword) }
        } label: {
            HStack(spacing: 3.5) {
                if isExpandingAI {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.58)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(
                    CrossLanguageSearchL10n.string(
                        isExpandingAI ? "xlang_search.ai_expanding" : "xlang_search.ai_expand",
                        localeCode: localeCode
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
        .focusEffectDisabled()
        .disabled(isExpandingAI)
        .fixedSize(horizontal: true, vertical: false)
        .help(CrossLanguageSearchL10n.string("xlang_search.ai_expand_help", localeCode: localeCode))
    }

    private func zeroResultHintRow(keyword: String, hasSuggestions: Bool) -> some View {
        HStack(spacing: 4.5) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.accentAi)
            Text(
                CrossLanguageSearchL10n.format(
                    hasSuggestions ? "xlang_search.empty_hint" : "xlang_search.empty_hint_ai",
                    localeCode: localeCode,
                    keyword
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)
            .lineLimit(2)
        }
    }

    private func suggestionChip(_ suggestion: CrossLanguageSearchSuggestion) -> some View {
        let isSelected = suggestion.isSelected
        let helpKey = isSelected ? "xlang_search.chip_remove_help" : "xlang_search.chip_add_help"
        let helpText = CrossLanguageSearchL10n.format(
            helpKey,
            localeCode: localeCode,
            suggestion.term,
            suggestion.languageTag
        )

        return Button {
            toggleSuggestion(suggestion.term)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isSelected ? "checkmark" : "plus")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)

                Text(suggestion.term)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                    .lineLimit(1)

                Text(suggestion.languageTag)
                    .font(.system(size: 8.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(isSelected ? palette.accentPrimary.opacity(0.88) : palette.inkTertiary)
                    .padding(.horizontal, 3.5)
                    .padding(.vertical, 0.5)
                    .background(
                        Capsule().fill(
                            isSelected
                                ? palette.accentPrimary.opacity(palette.isDark ? 0.20 : 0.12)
                                : palette.surfaceSubtle
                        )
                    )
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard)
            )
            .overlay(
                Capsule().strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.44 : 0.30)
                        : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                    lineWidth: 0.9
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.92))
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
        .accessibilityLabel(helpText)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var aiSetupRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.accentWarning)

            Text(CrossLanguageSearchL10n.string("xlang_search.ai_not_enabled", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button {
                store.selectedSettingsTab = .ai
                openSettings()
            } label: {
                Text(CrossLanguageSearchL10n.string("xlang_search.open_ai_settings", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func feedbackRow(_ text: String, isError: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(isError ? palette.accentDanger : palette.inkTertiary)
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkSecondary)
                .lineLimit(2)
        }
    }

    // MARK: - State & Actions

    private func borderColor(isZeroResultNudge: Bool) -> Color {
        if isZeroResultNudge {
            return palette.accentAi.opacity(palette.isDark ? 0.42 : 0.30)
        }
        if activeExpandedCount > 0 {
            return palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22)
        }
        return palette.increasedContrast ? palette.borderStrong : palette.borderSubtle
    }

    private func sourceBadgeLabel(for expansion: CrossLanguageSearchExpansion?) -> String? {
        guard let expansion else { return nil }
        if expansion.fromCache {
            return CrossLanguageSearchL10n.string("xlang_search.badge.cached", localeCode: localeCode)
        }
        if expansion.isDemoFallback || expansion.source == .demoFallback {
            return CrossLanguageSearchL10n.string("xlang_search.badge.demo", localeCode: localeCode)
        }
        if expansion.source == .aiLive {
            return CrossLanguageSearchL10n.string("xlang_search.badge.ai", localeCode: localeCode)
        }
        return nil
    }

    private func resolvedExpansion(
        for keyword: String,
        normalizedKey: String
    ) -> CrossLanguageSearchExpansion? {
        if let cached = expansionsByKey[normalizedKey] {
            return cached
        }
        return CrossLanguageSearchEngine.localExpansion(for: keyword, activeTerms: activeOrTerms)
    }

    private func toggleSuggestion(_ term: String) {
        let updated = CrossLanguageSearchEngine.togglingExpandedTerm(term, in: store.searchText)
        guard updated != store.searchText else { return }
        store.searchText = updated
        Task { await store.loadMessages() }
    }

    private func applyAllSuggestions(_ suggestions: [CrossLanguageSearchSuggestion], sourceTerm: String) {
        let terms = suggestions.map(\.term)
        let updated = CrossLanguageSearchEngine.applyingAllExpandedTerms(
            terms,
            sourceTerm: sourceTerm,
            in: store.searchText
        )
        guard updated != store.searchText else { return }
        store.searchText = updated
        Task { await store.loadMessages() }
    }

    private func resetExpandedTerms() {
        let updated = CrossLanguageSearchEngine.clearingExpandedTerms(in: store.searchText)
        guard updated != store.searchText else { return }
        store.searchText = updated
        Task { await store.loadMessages() }
    }

    private func hydrateCachedExpansion(for keyword: String, normalizedKey: String) async {
        needsAiSetup = false
        statusFeedback = nil
        statusIsError = false
        guard expansionsByKey[normalizedKey] == nil else { return }

        let key = CrossLanguageSearchEngine.cacheKey(for: keyword)
        guard let rawJson = try? await store.client.getTranslationCache(key: key),
              let data = rawJson.data(using: .utf8),
              var decoded = try? JSONDecoder().decode(CrossLanguageSearchExpansion.self, from: data),
              !decoded.suggestions.isEmpty else {
            return
        }
        guard !Task.isCancelled else { return }
        decoded.fromCache = true
        expansionsByKey[normalizedKey] = decoded
    }

    private func runAiExpansion(for keyword: String) async {
        let normKey = CrossLanguageSearchEngine.normalizedKeyword(keyword)
        guard !normKey.isEmpty, !isExpandingAI else { return }

        needsAiSetup = false
        statusFeedback = nil
        statusIsError = false

        let isDemo = store.isDemoMode || store.launchDemoMode
        let aiEnabled = store.settings.ai.enabled

        if !aiEnabled && !isDemo {
            needsAiSetup = true
            return
        }

        isExpandingAI = true
        defer { isExpandingAI = false }

        if !aiEnabled && isDemo {
            let demoResult = CrossLanguageSearchEngine.demoExpansion(
                for: keyword,
                activeTerms: activeOrTerms
            )
            expansionsByKey[normKey] = demoResult
            return
        }

        let startedAt = Date()
        let prompt = CrossLanguageSearchEngine.buildAiExpansionPrompt(for: keyword)
        let targetLanguage = CrossLanguageSearchEngine.preferredAiTargetLanguage(for: keyword)

        do {
            let result = try await store.client.aiCompleteText(
                system: "Cross-Language Search Expansion",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: targetLanguage,
                responseFormat: nil,
                glossary: nil
            )
            let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
            let expansion = CrossLanguageSearchEngine.parseAiExpansion(
                translatedSubject: "",
                translatedBody: result.text,
                sourceTerm: keyword,
                latencyMs: elapsedMs,
                activeTerms: activeOrTerms
            )

            if expansion.suggestions.isEmpty {
                statusFeedback = CrossLanguageSearchL10n.string("xlang_search.no_new_terms", localeCode: localeCode)
                statusIsError = false
                return
            }

            expansionsByKey[normKey] = expansion
            persistExpansionCache(expansion, for: keyword)
        } catch {
            let message = error.localizedDescription
            if isDemo {
                expansionsByKey[normKey] = CrossLanguageSearchEngine.demoExpansion(
                    for: keyword,
                    activeTerms: activeOrTerms
                )
            } else {
                statusFeedback = message
                statusIsError = true
            }
        }
    }

    private func persistExpansionCache(_ expansion: CrossLanguageSearchExpansion, for keyword: String) {
        let key = CrossLanguageSearchEngine.cacheKey(for: keyword)
        guard let data = try? JSONEncoder().encode(expansion),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        let client = store.client
        Task {
            try? await client.setTranslationCache(key: key, contentJson: json)
        }
    }
}
