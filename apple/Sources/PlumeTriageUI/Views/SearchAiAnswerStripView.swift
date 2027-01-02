import AppKit
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact inline Atelier glass strip placed below `CrossLanguageSearchBarView`
/// that streams grounded bilingual AI answers across visible search hits with collapsible
/// Responses API reasoning traces, clickable `[N]` citations, and zero-hit recovery.
package struct SearchAiAnswerStripView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var controller: SearchAiAnswerController { SearchAiAnswerController.shared }

    package init(store: AppStore) {
        self.store = store
    }

    private var trimmedQuery: String {
        store.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private func t(_ key: String) -> String {
        SearchAiAnswerL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let pattern = t(key)
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return String(format: pattern, locale: Locale(identifier: isZh ? "zh_Hans" : "en"), arguments: args)
    }

    package var body: some View {
        if !trimmedQuery.isEmpty {
            let sources = SearchAiAnswerEngine.topSourceMessages(from: store.messages)
            let detectedLanguages = SearchAiAnswerEngine.detectLanguageSummary(for: sources)
            let cacheKey = SearchAiAnswerCacheKey(
                query: trimmedQuery,
                messages: sources,
                outputLanguage: controller.selectedOutputLanguage,
                appLocaleCode: localeCode
            )
            let liveSnapshot = controller.liveSnapshot(for: cacheKey)
            let synthesis = controller.synthesis(for: cacheKey)
            let isStreamingThis = liveSnapshot != nil
            let hasActiveError = controller.activeKey == cacheKey
                && controller.errorMessage?.isEmpty == false
            let hasContent = isStreamingThis
                || synthesis != nil
                || controller.needsAiSetup
                || hasActiveError

            VStack(alignment: .leading, spacing: 6) {
                headerRow(
                    sources: sources,
                    isStreamingThis: isStreamingThis,
                    hasCompleted: synthesis != nil,
                    hasContent: hasContent
                )

                scopeChipsRow(
                    hitCount: store.messages.count,
                    detectedLanguages: detectedLanguages,
                    hasContent: hasContent
                )

                if hasContent && controller.isExpanded {
                    expandedBody(
                        sources: sources,
                        liveSnapshot: liveSnapshot,
                        synthesis: synthesis,
                        hasActiveError: hasActiveError
                    )
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                }
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 6.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(
                        isStreamingThis
                            ? palette.accentAiSoft.opacity(palette.isDark ? 0.42 : 0.60)
                            : palette.surfaceSubtle
                    )
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(
                        isStreamingThis
                            ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.30)
                            : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                        lineWidth: 1
                    )
            )
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: isStreamingThis
            )
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: controller.isExpanded
            )
            .onChange(of: cacheKey.normalizedQuery) { _, newNormalized in
                controller.handleQueryContextChanged(to: newNormalized, client: store.client)
            }
            .onDisappear {
                if store.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    controller.handleQueryContextChanged(to: "", client: store.client)
                }
            }
        }
    }

    // MARK: - Header & Scope

    private func headerRow(
        sources: [MessageSummary],
        isStreamingThis: Bool,
        hasCompleted: Bool,
        hasContent: Bool
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(t("search_ai.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            outputLanguageMenu(sources: sources)

            Spacer(minLength: 4)

            if isStreamingThis {
                Button {
                    controller.stop(query: trimmedQuery, messages: sources, store: store)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "stop.fill")
                            .font(.system(size: 8.5, weight: .bold))
                        Text(t("search_ai.action.stop"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentDangerSoft))
                    .overlay(
                        Capsule().strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 0.75)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            } else {
                Button {
                    controller.startSynthesis(
                        query: trimmedQuery,
                        messages: sources,
                        store: store,
                        forceRefresh: hasCompleted
                    )
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: hasCompleted ? "arrow.clockwise" : "sparkles")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(t(hasCompleted ? "search_ai.action.regenerate" : "search_ai.action.stream"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(hasCompleted ? palette.inkSecondary : palette.accentAi)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule().fill(hasCompleted ? palette.surfaceCard : palette.accentAiSoft)
                    )
                    .overlay(
                        Capsule().strokeBorder(
                            hasCompleted
                                ? palette.borderSubtle
                                : palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                            lineWidth: 0.75
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }

            if hasContent {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        controller.isExpanded.toggle()
                    }
                } label: {
                    Image(systemName: controller.isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 20, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(t(controller.isExpanded ? "search_ai.action.collapse_help" : "search_ai.action.expand_help"))
            }
        }
    }

    private func outputLanguageMenu(sources: [MessageSummary]) -> some View {
        Menu {
            ForEach(SearchAiAnswerOutputLanguage.allCases) { option in
                Button {
                    let previous = controller.selectedOutputLanguage
                    controller.selectedOutputLanguage = option
                    if previous != option {
                        let newKey = SearchAiAnswerCacheKey(
                            query: trimmedQuery,
                            messages: sources,
                            outputLanguage: option,
                            appLocaleCode: localeCode
                        )
                        if controller.synthesis(for: newKey) == nil,
                           (store.settings.ai.enabled || store.isDemoMode || store.launchDemoMode),
                           controller.activeKey?.normalizedQuery == newKey.normalizedQuery {
                            controller.startSynthesis(
                                query: trimmedQuery,
                                messages: sources,
                                store: store,
                                forceRefresh: false
                            )
                        }
                    }
                } label: {
                    HStack {
                        Text(option.localizedTitle(localeCode: localeCode))
                        if controller.selectedOutputLanguage == option {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Text(controller.selectedOutputLanguage.shortTag)
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                Image(systemName: "chevron.down")
                    .font(.system(size: 7.5, weight: .bold))
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(palette.surfaceCard))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
        .help(t("search_ai.lang.menu_help"))
    }

    private func scopeChipsRow(
        hitCount: Int,
        detectedLanguages: [String],
        hasContent: Bool
    ) -> some View {
        let hitLabel: String = switch hitCount {
        case 0: t("search_ai.zero_hits")
        case 1: t("search_ai.one_hit")
        default: tf("search_ai.hits_count", Int64(hitCount))
        }

        return VStack(alignment: .leading, spacing: 4) {
            PlumeFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 4) {
                badgePill(
                    hitLabel,
                    tint: hitCount == 0 ? palette.accentWarning : palette.inkSecondary,
                    soft: hitCount == 0 ? palette.accentWarningSoft : palette.surfaceCard
                )

                ForEach(detectedLanguages.prefix(4), id: \.self) { lang in
                    badgePill(lang, tint: palette.accentPrimary, soft: palette.accentPrimarySoft)
                }
            }

            if !hasContent {
                Text(t(hitCount == 0 ? "search_ai.idle_zero_hint" : "search_ai.idle_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Expanded Body

    @ViewBuilder
    private func expandedBody(
        sources: [MessageSummary],
        liveSnapshot: SearchAiAnswerStreamSnapshot?,
        synthesis: SearchAiAnswerSynthesis?,
        hasActiveError: Bool
    ) -> some View {
        if controller.needsAiSetup {
            aiDisabledBanner
        }

        if hasActiveError, let err = controller.errorMessage {
            HStack(spacing: 5) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(err)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentDanger)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }

        if let snap = liveSnapshot {
            telemetryRow(
                isStreaming: true,
                isReasoningActive: snap.isReasoningActive,
                wasCanceled: false,
                isDemo: snap.isDemo,
                ttftMs: snap.ttftMs,
                elapsedMs: snap.elapsedMs,
                charsPerSecond: snap.charsPerSecond,
                glossaryCount: snap.glossaryInjectedCount
            )

            if snap.isReasoningActive || !snap.reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                reasoningDisclosureBox(
                    reasoningText: snap.reasoningText,
                    isReasoningActive: snap.isReasoningActive
                )
            }

            liveAnswerBox(displayText: snap.displayText, sources: sources)
        } else if let syn = synthesis {
            telemetryRow(
                isStreaming: false,
                isReasoningActive: false,
                wasCanceled: syn.wasCanceled,
                isDemo: syn.isDemo,
                ttftMs: syn.ttftMs,
                elapsedMs: syn.elapsedMs,
                charsPerSecond: syn.charsPerSecond,
                glossaryCount: syn.glossaryInjectedCount
            )

            if !syn.reasoningTrace.isEmpty {
                reasoningDisclosureBox(
                    reasoningText: syn.reasoningTrace,
                    isReasoningActive: false
                )
            }

            completedAnswerBox(synthesis: syn, sources: sources)

            if syn.isZeroHitRecovery && !syn.suggestedQueries.isEmpty {
                zeroHitRecoveryBox(suggestions: syn.suggestedQueries)
            }

            SearchAiAnswerEvidenceView(
                synthesis: syn,
                localeCode: localeCode,
                onJumpToMessage: { messageId in
                    jumpToEmail(messageId: messageId)
                },
                onCopyMarkdown: {
                    copyMarkdown(for: syn)
                },
                onContinueInAskInbox: {
                    store.askInboxQuestion = syn.query
                    store.openBriefingSheet(mode: .ask)
                }
            )
        }
    }

    private func statusBadgeStyle(
        isStreaming: Bool,
        isReasoningActive: Bool,
        wasCanceled: Bool,
        isDemo: Bool
    ) -> (key: String, tint: Color, soft: Color) {
        if isStreaming {
            return (
                isReasoningActive ? "search_ai.badge.thinking" : "search_ai.badge.streaming",
                palette.accentAi,
                palette.accentAiSoft
            )
        }
        if wasCanceled {
            return ("search_ai.badge.stopped", palette.accentWarning, palette.accentWarningSoft)
        }
        if isDemo {
            return ("search_ai.badge.demo", palette.accentWarning, palette.accentWarningSoft)
        }
        return ("search_ai.badge.live", palette.accentSuccess, palette.accentSuccessSoft)
    }

    private func telemetryRow(
        isStreaming: Bool,
        isReasoningActive: Bool,
        wasCanceled: Bool,
        isDemo: Bool,
        ttftMs: Int?,
        elapsedMs: Int,
        charsPerSecond: Double,
        glossaryCount: Int
    ) -> some View {
        let statusStyle = statusBadgeStyle(
            isStreaming: isStreaming,
            isReasoningActive: isReasoningActive,
            wasCanceled: wasCanceled,
            isDemo: isDemo
        )

        return PlumeFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 4) {
            HStack(spacing: 3.5) {
                if isStreaming {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.55)
                        .frame(width: 9, height: 9)
                }
                Text(t(statusStyle.key))
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .lineLimit(1)
            }
            .foregroundStyle(statusStyle.tint)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(statusStyle.soft))

            if let ttftMs {
                badgePill(
                    tf("search_ai.badge.ttft", Int64(ttftMs)),
                    tint: palette.accentSuccess,
                    soft: palette.accentSuccessSoft
                )
            }

            if elapsedMs > 0 {
                badgePill(
                    tf("search_ai.badge.elapsed", Double(elapsedMs) / 1000.0),
                    tint: palette.inkSecondary,
                    soft: palette.surfaceCard
                )
            }

            if charsPerSecond > 1 {
                badgePill(
                    tf("search_ai.badge.cps", Int64(charsPerSecond.rounded())),
                    tint: palette.inkSecondary,
                    soft: palette.surfaceCard
                )
            }

            if glossaryCount > 0 {
                badgePill(
                    tf("search_ai.badge.glossary", Int64(glossaryCount)),
                    tint: palette.accentPrimary,
                    soft: palette.accentPrimarySoft
                )
            }
        }
    }

    private func reasoningDisclosureBox(
        reasoningText: String,
        isReasoningActive: Bool
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let trimmed = reasoningText.trimmingCharacters(in: .whitespacesAndNewlines)

        return VStack(alignment: .leading, spacing: 0) {
            Button {
                controller.userToggledReasoning = true
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    controller.isReasoningExpanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "brain.head.profile")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)

                    Text(t("search_ai.reasoning.title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Text(
                        isReasoningActive
                            ? t("search_ai.reasoning.active")
                            : tf("search_ai.reasoning.done", Int64(trimmed.count))
                    )
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(isReasoningActive ? palette.accentAi : palette.inkTertiary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(isReasoningActive ? palette.accentAiSoft : palette.surfaceSubtle))

                    Spacer(minLength: 4)

                    Image(systemName: controller.isReasoningExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if controller.isReasoningExpanded {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                ScrollView(.vertical) {
                    Text(trimmed.isEmpty ? t("search_ai.reasoning.waiting") : trimmed)
                        .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                }
                .frame(minHeight: 54, maxHeight: 92)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.9))
        .clipShape(shape)
    }

    private func liveAnswerBox(displayText: String, sources: [MessageSummary]) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let cited = SearchAiAnswerEngine.extractCitedIndices(from: displayText, maxIndex: sources.count)

        return VStack(alignment: .leading, spacing: 6) {
            if displayText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(t("search_ai.stream.waiting"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                ScrollView(.vertical) {
                    Text(displayText)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: 72, maxHeight: 150)

                if !cited.isEmpty {
                    citationPillsRow(indices: cited, sources: sources)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 0.9))
    }

    private func completedAnswerBox(
        synthesis: SearchAiAnswerSynthesis,
        sources: [MessageSummary]
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            ScrollView(.vertical) {
                Text(synthesis.answerText)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(minHeight: 84, maxHeight: 160)

            if !synthesis.citedIndices.isEmpty && !sources.isEmpty {
                citationPillsRow(indices: synthesis.citedIndices, sources: sources)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.9))
    }

    private func citationPillsRow(indices: [Int], sources: [MessageSummary]) -> some View {
        PlumeFlowLayout(horizontalSpacing: 4.5, verticalSpacing: 4) {
            Text(t("search_ai.citations.label"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            ForEach(indices, id: \.self) { idx in
                if idx >= 1 && idx <= sources.count {
                    let msg = sources[idx - 1]
                    Button {
                        jumpToEmail(messageId: msg.id)
                    } label: {
                        HStack(spacing: 3) {
                            Text("[\(idx)]")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            Text(msg.from.displayLabel)
                                .plumeFont(PlumeTypography.timestamp)
                                .lineLimit(1)
                                .frame(maxWidth: 96, alignment: .leading)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .help(tf("search_ai.action.jump_email_help", Int64(idx), msg.subject))
                }
            }
        }
    }

    private func zeroHitRecoveryBox(suggestions: [SearchAiSuggestedQuery]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(t("search_ai.zero_hit.banner"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)

            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(suggestions) { item in
                    Button {
                        store.searchText = item.query
                        Task { await store.loadMessages() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 9, weight: .semibold))
                            Text(item.query)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.surfaceCard))
                        .overlay(
                            Capsule().strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 0.85)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96, pressedOpacity: 0.9))
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .help(
                        item.rationale.isEmpty
                            ? tf("search_ai.zero_hit.apply_help", item.query)
                            : "\(item.rationale) — \(item.query)"
                    )
                }
            }
        }
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.accentWarning)

            Text(t("search_ai.ai_disabled"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button {
                store.selectedSettingsTab = .ai
                openSettings()
            } label: {
                Text(t("search_ai.action.open_ai_settings"))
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

    // MARK: - Helpers

    private func badgePill(_ text: String, tint: Color, soft: Color) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .semibold, design: .rounded))
            .foregroundStyle(tint)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(soft))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func jumpToEmail(messageId: String) {
        store.selectSingleMessage(messageId)
        Task { await store.loadMessageDetail(id: messageId, allowRemote: false) }
    }

    private func copyMarkdown(for synthesis: SearchAiAnswerSynthesis) {
        let markdown = SearchAiAnswerEngine.markdownExport(for: synthesis, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        store.showActionToast(t("search_ai.toast.copied_markdown"))
    }
}
