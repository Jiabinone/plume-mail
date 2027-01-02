#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension BounceDiagnosticCardView {
    // MARK: - Inline AI Action Buttons & Drawer Slot

    @ViewBuilder
    var aiForensicActionButtons: some View {
        PlumeSubtlePillButton(
            title: BounceAiForensicsL10n.string(
                showAiForensicsDrawer ? "bounce_ai.card.hide_decode" : "bounce_ai.card.decode_button",
                localeCode: localeCode
            ),
            systemImage: "sparkles",
            prominentTint: showAiForensicsDrawer ? palette.accentAi : nil,
            horizontalPadding: 8,
            isLoading: aiIsRunning
        ) {
            toggleAiForensicDrawer()
        }
        .fixedSize(horizontal: true, vertical: false)

        PlumeSubtlePillButton(
            title: BounceAiForensicsL10n.string("bounce_ai.card.outreach_button", localeCode: localeCode),
            systemImage: "sparkles.rectangle.stack",
            horizontalPadding: 8
        ) {
            aiOutreachIntent = BounceAiOutreachIntent.defaultIntent(
                for: item.failureKind,
                diagnosticReason: item.diagnosticReason
            )
            showAiOutreachSheet = true
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    var aiForensicDrawerSlot: some View {
        if showAiForensicsDrawer {
            BounceAiForensicsDrawerView(
                item: item,
                selectableItems: [],
                report: aiReport,
                isLoading: aiIsRunning,
                errorMessage: aiErrorMessage,
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                maxContentHeight: nil,
                targetLanguage: $aiTargetLanguage,
                audience: $aiAudience,
                onSelectItem: nil,
                onChangeLanguage: { _ in scheduleAiForensicDecode(forceRefresh: false) },
                onChangeAudience: { _ in scheduleAiForensicDecode(forceRefresh: false) },
                onRefresh: { scheduleAiForensicDecode(forceRefresh: true) },
                onCopyMarkdown: { copyAiForensicMarkdown() },
                onCopySnippet: { snippet, toast in
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(snippet, forType: .string)
                    store.showActionToast(toast)
                },
                onDraftOutreach: { _, intent in
                    aiOutreachIntent = intent
                    showAiOutreachSheet = true
                },
                onOpenSettings: {
                    store.selectedSettingsTab = .ai
                    openSettings()
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiForensicsDrawer = false
                    }
                }
            )
            .padding(.top, PlumeMetrics.space1)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    var aiOutreachSheetContent: some View {
        BounceAiOutreachSheetView(
            store: store,
            item: item,
            initialIntent: aiOutreachIntent
        )
    }

    // MARK: - Orchestration & SQLite KV Cache

    func initializeAiForensicsIfNeeded() {
        if !hasInitializedAiPrefs {
            hasInitializedAiPrefs = true
            let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            aiTargetLanguage = pref.isEmpty
                ? TranslationTargetLanguage.from(code: localeCode)
                : TranslationTargetLanguage.from(code: pref)
        }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
    }

    func toggleAiForensicDrawer() {
        let opening = !showAiForensicsDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiForensicsDrawer = opening
        }
        if opening && (aiReport == nil || aiReport?.itemId != item.id || aiReport?.targetLanguage != aiTargetLanguage || aiReport?.audience != aiAudience) {
            scheduleAiForensicDecode(forceRefresh: false)
        }
    }

    func scheduleAiForensicDecode(forceRefresh: Bool) {
        aiTask?.cancel()
        aiTask = Task {
            await runAiForensicDecode(forceRefresh: forceRefresh)
        }
    }

    private func runAiForensicDecode(forceRefresh: Bool) async {
        aiErrorMessage = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let isAiLive = store.settings.ai.enabled

        let cacheKey = BounceAiForensicsEngine.cacheKey(
            item: item,
            allItems: [item],
            targetLanguage: aiTargetLanguage,
            audience: aiAudience,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           !item.isDemoSample,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = BounceAiForensicsEngine.decodeCache(cachedJson),
           !(isAiLive && cached.isDemoFallback)
        {
            aiReport = cached
            return
        }

        if isDemoActive && !isAiLive {
            aiReport = BounceAiForensicsEngine.demoForensicReport(
                for: item,
                allItems: [item],
                targetLanguage: aiTargetLanguage,
                audience: aiAudience,
                localeCode: localeCode
            )
            return
        }

        if isAiLive {
            aiIsRunning = true
            defer { aiIsRunning = false }
            do {
                let prompt = BounceAiForensicsEngine.buildForensicPrompt(
                    item: item,
                    allItems: [item],
                    targetLanguage: aiTargetLanguage,
                    audience: aiAudience,
                    glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
                )
                let rawResponse: String
                if !item.isDemoSample {
                    let res = try await store.client.aiDraftReply(
                        messageId: item.messageId,
                        instruction: prompt,
                        outputLanguage: aiTargetLanguage.aiLanguageCode
                    )
                    rawResponse = res.body
                } else {
                    let res = try await store.client.aiCompleteText(
                        system: "Bounce Forensic Analysis",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: aiTargetLanguage.aiLanguageCode,
                        responseFormat: "json",
                        glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    )
                    rawResponse = res.text
                }
                guard !Task.isCancelled else { return }
                let parsed = BounceAiForensicsEngine.parseForensicResponse(
                    rawResponse,
                    item: item,
                    allItems: [item],
                    targetLanguage: aiTargetLanguage,
                    audience: aiAudience,
                    localeCode: localeCode
                )
                aiReport = parsed
                if !item.isDemoSample, let encoded = BounceAiForensicsEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !isDemoActive {
                    aiErrorMessage = error.localizedDescription
                }
            }
        }

        aiReport = BounceAiForensicsEngine.heuristicForensicReport(
            for: item,
            allItems: [item],
            targetLanguage: aiTargetLanguage,
            audience: aiAudience,
            localeCode: localeCode,
            isDemoFallback: isDemoActive
        )
    }

    private func copyAiForensicMarkdown() {
        guard let aiReport else { return }
        let md = BounceAiForensicsEngine.buildForensicMarkdown(
            item: item,
            report: aiReport,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        store.showActionToast(BounceAiForensicsL10n.string("bounce_ai.drawer.toast_copied_md", localeCode: localeCode))
    }
}
