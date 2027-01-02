import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Mutable state container for the AI Bilingual Editorial Desk inside `SubscriptionDigestIssueSheetView`.
struct DigestAiEditorState {
    var isExpanded: Bool = false
    var targetLanguage: TranslationTargetLanguage = .zhHans
    var editionMode: DigestAiEditionMode = .bilingualParallel
    var tone: DigestAiTone = .editorialBrief
    var edition: DigestAiEditionResult? = nil
    var isGenerating: Bool = false
    var errorMessage: String? = nil
    var needsAiSetup: Bool = false
    var glossaryCount: Int = 0
    var didCopyBilingualMarkdown: Bool = false
    var didInitTargetLanguage: Bool = false
    var generation: Int = 0
    var generationTask: Task<Void, Never>? = nil
    var copyResetTask: Task<Void, Never>? = nil

    mutating func cancelAll() {
        generationTask?.cancel()
        generationTask = nil
        copyResetTask?.cancel()
        copyResetTask = nil
        isGenerating = false
    }
}

/// Live AI / `--demo` compilation, SQLite KV caching, glossary injection, Markdown export,
/// and Compose brief handoff for `SubscriptionDigestIssueSheetView`.
extension SubscriptionDigestIssueSheetView {
    var aiEditionTriggerPill: some View {
        let isActive = aiEditor.isExpanded
        return Button {
            toggleAiEditorialDesk()
        } label: {
            HStack(spacing: 5) {
                if aiEditor.isGenerating {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.68)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                Text(SubscriptionDigestAiL10n.string("subs_ai.trigger.button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? palette.inkOnAccent : palette.accentAi)
            .padding(.horizontal, 9.5)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(isActive ? palette.accentAi : palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(isActive ? 0 : (palette.isDark ? 0.36 : 0.24)),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(SubscriptionDigestAiL10n.string("subs_ai.trigger.help", localeCode: localeCode))
    }

    func aiEditorialDrawerSlot(
        issue: SubscriptionDigestIssue,
        onJumpToArticle: @escaping (String) -> Void
    ) -> some View {
        Group {
            if aiEditor.isExpanded {
                SubscriptionDigestAiDrawerView(
                    edition: aiEditor.edition,
                    isLoading: aiEditor.isGenerating,
                    errorMessage: aiEditor.errorMessage,
                    needsAiSetup: aiEditor.needsAiSetup,
                    isDemoActive: isDemoActive,
                    glossaryCount: aiEditor.glossaryCount,
                    localeCode: localeCode,
                    didCopyMarkdown: aiEditor.didCopyBilingualMarkdown,
                    hasArticles: issue.totalArticles > 0,
                    targetLanguage: $aiEditor.targetLanguage,
                    editionMode: $aiEditor.editionMode,
                    tone: $aiEditor.tone,
                    isExpanded: $aiEditor.isExpanded,
                    onGenerate: { force in
                        startAiEditionTask(issue: issue, forceRefresh: force)
                    },
                    onCancel: {
                        aiEditor.generation &+= 1
                        aiEditor.generationTask?.cancel()
                        aiEditor.generationTask = nil
                        aiEditor.isGenerating = false
                    },
                    onJumpToArticle: onJumpToArticle,
                    onCopyMarkdown: {
                        copyBilingualEditionMarkdown(issue: issue)
                    },
                    onShareInCompose: {
                        shareBilingualBriefInCompose(issue: issue)
                    },
                    onOpenAiSettings: {
                        store.selectedSettingsTab = .ai
                        openSettings()
                        dismiss()
                    }
                )
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                .onChange(of: aiEditor.targetLanguage) { _, _ in
                    guard aiEditor.isExpanded else { return }
                    startAiEditionTask(issue: compiledIssue, forceRefresh: false)
                }
                .onChange(of: aiEditor.editionMode) { _, _ in
                    guard aiEditor.isExpanded, aiEditor.edition != nil else { return }
                    startAiEditionTask(issue: compiledIssue, forceRefresh: false)
                }
                .onChange(of: aiEditor.tone) { _, _ in
                    guard aiEditor.isExpanded, aiEditor.edition != nil else { return }
                    startAiEditionTask(issue: compiledIssue, forceRefresh: false)
                }
            }
        }
    }

    private func toggleAiEditorialDesk() {
        syncInitialTargetLanguageIfNeeded()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiEditor.isExpanded.toggle()
        }
        if aiEditor.isExpanded && aiEditor.edition == nil && !aiEditor.isGenerating {
            let issue = compiledIssue
            if issue.totalArticles > 0 {
                startAiEditionTask(issue: issue, forceRefresh: false)
            }
        }
    }

    private func syncInitialTargetLanguageIfNeeded() {
        guard !aiEditor.didInitTargetLanguage else { return }
        aiEditor.didInitTargetLanguage = true
        let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pref.isEmpty {
            aiEditor.targetLanguage = TranslationTargetLanguage.from(code: pref)
        } else {
            aiEditor.targetLanguage = localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en
        }
    }

    private func startAiEditionTask(issue: SubscriptionDigestIssue, forceRefresh: Bool) {
        aiEditor.generationTask?.cancel()
        aiEditor.generation &+= 1
        let gen = aiEditor.generation
        aiEditor.errorMessage = nil
        aiEditor.needsAiSetup = false

        guard issue.totalArticles > 0 else {
            aiEditor.edition = nil
            aiEditor.isGenerating = false
            return
        }

        let targetLang = aiEditor.targetLanguage
        let mode = aiEditor.editionMode
        let tone = aiEditor.tone
        let articles = issue.sections.flatMap(\.articles)
        let corpus = articles.map {
            "\($0.subject)\n\(bodyTextById[$0.messageId] ?? $0.excerpt)"
        }.joined(separator: "\n")

        let glossary = SubscriptionDigestAiEngine.activeGlossary(
            matching: corpus,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        aiEditor.glossaryCount = glossary.entries.count

        if !isDemoActive && !store.settings.ai.enabled {
            aiEditor.needsAiSetup = true
            aiEditor.isGenerating = false
            return
        }

        let cacheKey = SubscriptionDigestAiEngine.digestEditionCacheKey(
            articleIds: articles.map(\.messageId),
            window: issue.window,
            targetLanguage: targetLang,
            editionMode: mode,
            tone: tone,
            glossaryFingerprint: glossary.fingerprint
        )

        aiEditor.isGenerating = true
        aiEditor.generationTask = Task { @MainActor in
            defer {
                if aiEditor.generation == gen {
                    aiEditor.isGenerating = false
                }
            }

            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = SubscriptionDigestAiEngine.decodeCache(cachedJson, as: DigestAiEditionResult.self),
               !(!cached.usedLiveAi && store.settings.ai.enabled && !isDemoActive) {
                guard !Task.isCancelled, aiEditor.generation == gen else { return }
                aiEditor.edition = cached.withFromCache(true)
                return
            }

            if isDemoActive {
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(120)) }
                guard !Task.isCancelled, aiEditor.generation == gen else { return }
                let demoResult = SubscriptionDigestAiEngine.demoDigestEdition(
                    issue: issue,
                    targetLanguage: targetLang,
                    editionMode: mode,
                    tone: tone,
                    appliedGlossaryCount: glossary.entries.count,
                    localeCode: localeCode
                )
                aiEditor.edition = demoResult
                if let encoded = SubscriptionDigestAiEngine.encodeCache(demoResult) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }

            let prompt = SubscriptionDigestAiEngine.buildDigestEditionPrompt(
                issue: issue,
                bodyTextById: bodyTextById,
                targetLanguage: targetLang,
                editionMode: mode,
                tone: tone,
                glossaryEntries: glossary.entries,
                uiLocaleCode: localeCode
            )

            do {
                let res = try await store.client.aiCompleteText(
                    system: prompt.subject,
                    prompt: prompt.body,
                    scenario: "compose",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossary.params.isEmpty ? nil : glossary.params
                )
                guard !Task.isCancelled, aiEditor.generation == gen else { return }
                let parsed = SubscriptionDigestAiEngine.parseDigestEditionResponse(
                    rawText: res.text,
                    issue: issue,
                    bodyTextById: bodyTextById,
                    targetLanguage: targetLang,
                    editionMode: mode,
                    tone: tone,
                    appliedGlossaryCount: glossary.entries.count,
                    usedLiveAi: true,
                    localeCode: localeCode
                )
                aiEditor.edition = parsed
                if let encoded = SubscriptionDigestAiEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled, aiEditor.generation == gen else { return }
                aiEditor.errorMessage = error.localizedDescription
            }
        }
    }

    private func copyBilingualEditionMarkdown(issue: SubscriptionDigestIssue) {
        guard let edition = aiEditor.edition else { return }
        let md = SubscriptionDigestAiEngine.renderBilingualMarkdown(
            issue: issue,
            edition: edition,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)

        aiEditor.copyResetTask?.cancel()
        aiEditor.didCopyBilingualMarkdown = true
        aiEditor.copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            aiEditor.didCopyBilingualMarkdown = false
        }

        let toast = SubscriptionDigestAiL10n.formatted(
            "subs_ai.toast.copied_bilingual_md",
            localeCode: localeCode,
            Int64(issue.totalArticles)
        )
        showFeedback(toast, isError: false)
        store.showActionToast(toast)
    }

    private func shareBilingualBriefInCompose(issue: SubscriptionDigestIssue) {
        guard let edition = aiEditor.edition else { return }
        let brief = SubscriptionDigestAiEngine.renderTeamReadingBriefComposeBody(
            issue: issue,
            edition: edition,
            localeCode: localeCode
        )
        store.prepareNewCompose()
        store.composeState.subject = brief.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: brief.body,
            signature: store.signatureForAccount(id: store.preferredAccountId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = edition.targetLanguage
        openWindow(id: "compose")
        store.showActionToast(SubscriptionDigestAiL10n.string("subs_ai.toast.opened_compose_brief", localeCode: localeCode))
    }
}
