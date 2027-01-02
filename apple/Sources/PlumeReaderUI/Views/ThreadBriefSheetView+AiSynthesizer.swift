import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// AI Bilingual Decision Synthesis, SQLite KV cache + Responses API orchestration,
/// and Alignment Reply Studio wiring for `ThreadBriefSheetView`.
extension ThreadBriefSheetView {
    var isDemoActive: Bool {
        brief.isDemoSample
            || store.isDemoMode
            || store.launchDemoMode
            || CommandLine.arguments.contains("--demo")
    }

    var aiDeepBriefButton: some View {
        let title = ThreadBriefAiL10n.string("tb_ai.trigger.title", localeCode: localeCode)
        let helpText = ThreadBriefAiL10n.string("tb_ai.trigger.help", localeCode: localeCode)

        return Button {
            toggleAiDrawer()
        } label: {
            HStack(spacing: 5) {
                if isLoadingAiSynthesis {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.72)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isAiDrawerExpanded ? palette.inkOnAccent : palette.accentAi)
                }
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isAiDrawerExpanded ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isAiDrawerExpanded ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(isAiDrawerExpanded ? 0 : 0.34), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
    }

    var alignmentReplyHeaderButton: some View {
        let title = ThreadBriefAiL10n.string("tb_ai.reply_trigger.title", localeCode: localeCode)
        let helpText = ThreadBriefAiL10n.string("tb_ai.reply_trigger.help", localeCode: localeCode)

        return Button {
            openAlignmentStudio()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
    }

    var aiDrawerSlot: some View {
        ThreadBriefAiDrawerView(
            report: aiReport,
            isLoading: isLoadingAiSynthesis,
            errorMessage: aiSynthesisError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            didCopyMarkdown: didCopyAiMarkdown,
            localeCode: localeCode,
            targetLanguage: $aiTargetLanguage,
            onRefresh: { triggerAiThreadSynthesis(forceRefresh: true) },
            onCopyMarkdown: { copyAiMarkdownDigest() },
            onOpenAlignmentStudio: { openAlignmentStudio() },
            onJumpToMessage: { messageId in
                dismiss()
                onJumpToMessage(messageId)
            },
            onOpenAiSettings: {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    isAiDrawerExpanded = false
                }
            }
        )
        .onChange(of: aiTargetLanguage) { _, _ in
            guard isAiDrawerExpanded else { return }
            aiReport = nil
            triggerAiThreadSynthesis(forceRefresh: false)
        }
    }

    var alignmentSheetSlot: some View {
        ThreadBriefAiAlignmentSheetView(
            store: store,
            brief: brief,
            report: aiReport,
            isLoadingReport: isLoadingAiSynthesis,
            initialTargetLanguage: aiTargetLanguage,
            isDemoActive: isDemoActive,
            onEnsureReport: { triggerAiThreadSynthesis(forceRefresh: false) },
            onDraftAppliedToCompose: {
                showAlignmentSheet = false
                dismiss()
            }
        )
        .environment(\.plumePalette, palette)
    }

    func toggleAiDrawer() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            isAiDrawerExpanded.toggle()
        }
        if isAiDrawerExpanded && aiReport == nil && !isLoadingAiSynthesis {
            triggerAiThreadSynthesis(forceRefresh: false)
        }
    }

    func openAlignmentStudio() {
        if aiReport == nil && !isLoadingAiSynthesis {
            triggerAiThreadSynthesis(forceRefresh: false)
        }
        showAlignmentSheet = true
    }

    func triggerAiThreadSynthesis(forceRefresh: Bool) {
        aiSynthesisTask?.cancel()
        aiSynthesisTask = Task { @MainActor in
            await runAiThreadSynthesis(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    func runAiThreadSynthesis(forceRefresh: Bool) async {
        aiSynthesisError = nil
        let targetLang = aiTargetLanguage
        let messages = ThreadTimelineHelper.orderedChronologically(store.threadMessages)

        let digest = ThreadBriefAiEngine.buildThreadContextDigest(
            brief: brief,
            messages: messages,
            selectedDetail: store.selectedDetail
        )
        let glossary = ThreadBriefAiEngine.activeGlossaryEntries(
            matching: digest,
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        if isDemoActive {
            aiReport = ThreadBriefAiEngine.demoSynthesisReport(
                brief: brief,
                messages: messages,
                targetLanguage: targetLang,
                localeCode: localeCode
            )
            return
        }

        if !store.settings.ai.enabled {
            aiReport = ThreadBriefAiEngine.heuristicSynthesis(
                from: brief,
                messages: messages,
                targetLanguage: targetLang,
                glossaryAppliedCount: glossary.entries.count,
                localeCode: localeCode
            )
            return
        }

        let cacheKey = ThreadBriefAiEngine.cacheKey(
            brief: brief,
            messages: messages,
            targetLanguage: targetLang,
            glossaryFingerprint: glossary.fingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let env = ThreadBriefAiEngine.decodeCache(cachedJson) {
            guard !Task.isCancelled else { return }
            aiReport = env.report
            return
        }

        let anchorId = messages.last?.id
            ?? store.selectedDetail?.summary.id
            ?? brief.decisions.first?.messageId
            ?? brief.openQuestions.first?.messageId

        guard let anchorId, !anchorId.isEmpty else {
            aiReport = ThreadBriefAiEngine.heuristicSynthesis(
                from: brief,
                messages: messages,
                targetLanguage: targetLang,
                glossaryAppliedCount: glossary.entries.count,
                localeCode: localeCode
            )
            return
        }

        isLoadingAiSynthesis = true
        defer { isLoadingAiSynthesis = false }

        let prompt = ThreadBriefAiEngine.buildSynthesisPrompt(
            digest: digest,
            targetLanguage: targetLang,
            uiLocale: localeCode,
            glossaryEntries: glossary.entries
        )

        do {
            let reply = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: prompt,
                outputLanguage: targetLang.aiLanguageCode
            )
            guard !Task.isCancelled else { return }

            let parsed = ThreadBriefAiEngine.parseSynthesisResponse(
                rawText: reply.body,
                brief: brief,
                messages: messages,
                targetLanguage: targetLang,
                glossaryAppliedCount: glossary.entries.count,
                localeCode: localeCode
            )
            aiReport = parsed

            let env = ThreadAiSynthesisCacheEnvelope(report: parsed)
            if let encoded = ThreadBriefAiEngine.encodeCache(env) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiSynthesisError = error.localizedDescription
        }
    }

    func copyAiMarkdownDigest() {
        guard let aiReport else { return }
        let markdown = ThreadBriefAiEngine.exportBilingualMarkdown(
            report: aiReport,
            subject: brief.subject,
            localeCode: localeCode
        )
        guard !markdown.isEmpty else { return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            didCopyAiMarkdown = true
        }
        aiCopyResetTask?.cancel()
        aiCopyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                didCopyAiMarkdown = false
            }
        }
    }
}
