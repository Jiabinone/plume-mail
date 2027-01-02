import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Semantic Redline toolbar controls, SQLite cache + RPC orchestration,
/// hunk-jump coordination, and counter-proposal sheet presentation for `EmailRevisionDiffSheetView`.
extension EmailRevisionDiffSheetView {
    var aiRedlineReloadSignature: String {
        "\(baseMessageId ?? "")|\(targetMessageId ?? "")|\(isViewingDemoPair)|\(stripQuotes)|\(aiRedlineTargetLang.rawValue)|\(detailCache.count)"
    }

    var aiRedlineToolbarButton: some View {
        Button {
            toggleAiRedlineDrawer()
        } label: {
            HStack(spacing: 5) {
                if aiRedlineLoading {
                    ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isAiRedlineExpanded ? palette.inkOnAccent : palette.accentAi)
                }
                Text(EmailRevisionAiL10n.string("rev_ai.trigger.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isAiRedlineExpanded ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isAiRedlineExpanded ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(isAiRedlineExpanded ? 0 : 0.32), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(resolvedBaseInput == nil || resolvedTargetInput == nil)
        .fixedSize(horizontal: true, vertical: false)
        .help(EmailRevisionAiL10n.string("rev_ai.trigger.help", localeCode: localeCode))
    }

    var aiRedlineDrawerSlot: some View {
        EmailRevisionAiRedlineDrawerView(
            report: aiRedlineReport,
            isLoading: aiRedlineLoading,
            errorMessage: aiRedlineError,
            hasDiffChanges: (diffResult?.stats.totalChangedLines ?? 0) > 0,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            isViewingDemoPair: isViewingDemoPair,
            localeCode: localeCode,
            targetLanguage: $aiRedlineTargetLang,
            selectedSeverityFilter: $aiRedlineFilterSeverity,
            didCopyMemo: didCopyAiMemo,
            onAnalyze: { force in
                aiRedlineTask?.cancel()
                aiRedlineTask = Task { @MainActor in
                    await loadOrAnalyzeAiRedline(forceRefresh: force)
                }
            },
            onJumpToChange: { change in
                jumpToSemanticChange(change)
            },
            onCopyMemo: {
                copyAiRedlineMemo()
            },
            onOpenCounterProposal: {
                showCounterDraftSheet = true
            },
            onOpenAiSettings: {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            }
        )
    }

    @ViewBuilder
    var aiCounterDraftSheetContent: some View {
        if let report = aiRedlineReport,
           let base = resolvedBaseInput,
           let target = resolvedTargetInput {
            let targetDetail = isViewingDemoPair ? nil : targetMessageId.flatMap { resolvedDetail(for: $0) }
            EmailRevisionAiCounterDraftSheetView(
                store: store,
                report: report,
                baseInput: base,
                targetInput: target,
                targetDetail: targetDetail,
                isViewingDemoPair: isViewingDemoPair
            )
            .environment(\.plumePalette, palette)
        }
    }

    func toggleAiRedlineDrawer() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            isAiRedlineExpanded.toggle()
        }
        if isAiRedlineExpanded && aiRedlineReport == nil && !aiRedlineLoading {
            aiRedlineTask?.cancel()
            aiRedlineTask = Task { @MainActor in
                await loadOrAnalyzeAiRedline(forceRefresh: false)
            }
        }
    }

    func handleAiRedlineContextChange() async {
        aiRedlineTask?.cancel()
        aiRedlineReport = nil
        aiRedlineError = nil
        aiRedlineFilterSeverity = nil
        if isAiRedlineExpanded {
            await loadOrAnalyzeAiRedline(forceRefresh: false)
        }
    }

    func loadOrAnalyzeAiRedline(forceRefresh: Bool) async {
        guard let result = diffResult,
              let base = resolvedBaseInput,
              let target = resolvedTargetInput,
              result.stats.totalChangedLines > 0 else {
            return
        }

        aiRedlineError = nil

        if isViewingDemoPair {
            aiRedlineReport = EmailRevisionAiEngine.demoRedlineReport(
                for: result,
                base: base,
                target: target,
                targetLanguage: aiRedlineTargetLang,
                localeCode: localeCode
            )
            return
        }

        let glossary = EmailRevisionAiEngine.activeGlossaryEntries(
            matching: base,
            target: target,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let cacheKey = EmailRevisionAiEngine.cacheKey(
            baseId: base.id,
            targetId: target.id,
            targetLanguage: aiRedlineTargetLang,
            glossaryFingerprint: glossary.fingerprint
        )

        if !store.settings.ai.enabled {
            if isDemoActive {
                aiRedlineReport = EmailRevisionAiEngine.demoRedlineReport(
                    for: result,
                    base: base,
                    target: target,
                    targetLanguage: aiRedlineTargetLang,
                    localeCode: localeCode
                )
            } else {
                aiRedlineReport = EmailRevisionAiEngine.heuristicFallbackReport(
                    diffResult: result,
                    base: base,
                    target: target,
                    targetLanguage: aiRedlineTargetLang,
                    localeCode: localeCode
                )
            }
            return
        }

        if !forceRefresh,
           let json = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = EmailRevisionAiEngine.decodeCache(json) {
            aiRedlineReport = cached
            return
        }

        aiRedlineLoading = true
        defer { aiRedlineLoading = false }

        let digest = EmailRevisionAiEngine.buildCompactDiffDigest(result: result, base: base, target: target)
        let prompt = EmailRevisionAiEngine.buildRedlinePrompt(
            diffDigest: digest,
            base: base,
            target: target,
            targetLanguage: aiRedlineTargetLang,
            glossaryEntries: glossary.entries
        )
        let anchorId = targetMessageId ?? baseMessageId ?? currentMessageId

        do {
            let reply = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: aiRedlineTargetLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }
            let parsed = EmailRevisionAiEngine.parseRedlineResponse(
                rawText: reply.body,
                diffResult: result,
                base: base,
                target: target,
                targetLanguage: aiRedlineTargetLang,
                localeCode: localeCode
            )
            aiRedlineReport = parsed
            if let encoded = EmailRevisionAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiRedlineError = error.localizedDescription
        }
    }

    func jumpToSemanticChange(_ change: EmailRevisionSemanticChange) {
        guard let result = diffResult else { return }
        let hunkIds = result.stats.hunkLineIds
        guard !hunkIds.isEmpty else { return }

        let resolvedIdx = change.hunkIndex ?? EmailRevisionAiEngine.resolveHunkIndex(
            rawHunkIndex: change.hunkIndex,
            matchedLineHint: change.matchedLineHint,
            beforeExcerpt: change.beforeExcerpt,
            afterExcerpt: change.afterExcerpt,
            in: result
        ) ?? 0
        let clamped = min(max(0, resolvedIdx), hunkIds.count - 1)
        activeHunkCursor = clamped
        pendingScrollToHunkLineId = hunkIds[clamped]
    }

    func copyAiRedlineMemo() {
        guard let report = aiRedlineReport,
              let base = resolvedBaseInput,
              let target = resolvedTargetInput else { return }
        let markdown = EmailRevisionAiEngine.renderMarkdownRedlineMemo(
            report: report,
            base: base,
            target: target,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyAiMemo = true }
        aiMemoCopyTask?.cancel()
        aiMemoCopyTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyAiMemo = false }
        }
    }
}
