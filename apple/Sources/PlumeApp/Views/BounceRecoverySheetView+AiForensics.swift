import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import PlumePrivacyUI
import SwiftUI

extension BounceRecoverySheetView {
    // MARK: - Header & Row Controls

    var aiForensicsHeaderButton: some View {
        Button {
            toggleAiForensicsDrawer()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(BounceAiForensicsL10n.string("bounce_ai.sheet.header_button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(showAiForensicsDrawer ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(showAiForensicsDrawer ? palette.accentAi : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiForensicsDrawer ? palette.accentAiSoft : palette.surfaceCard)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                showAiForensicsDrawer ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(BounceAiForensicsL10n.string("bounce_ai.sheet.header_button_help", localeCode: localeCode))
    }

    func rowAiForensicsButton(_ item: BounceDiagnosticItem) -> some View {
        Button {
            aiSelectedItemId = item.id
            aiOutreachIntent = BounceAiOutreachIntent.defaultIntent(
                for: item.failureKind,
                diagnosticReason: item.diagnosticReason
            )
            aiOutreachItem = item
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(BounceAiForensicsL10n.string("bounce_ai.card.outreach_button", localeCode: localeCode))
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 0.75)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Drawer Slot & Outreach Sheet

    @ViewBuilder
    var aiForensicsDrawerSlot: some View {
        if showAiForensicsDrawer {
            let activeItem = selectedAiItem
            BounceAiForensicsDrawerView(
                item: activeItem,
                selectableItems: filteredItems,
                report: aiReport,
                isLoading: aiIsRunning,
                errorMessage: aiErrorMessage,
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                maxContentHeight: 205,
                targetLanguage: $aiTargetLanguage,
                audience: $aiAudience,
                onSelectItem: { chosen in
                    aiSelectedItemId = chosen.id
                    scheduleAiForensicDecode(for: chosen, forceRefresh: false)
                },
                onChangeLanguage: { _ in
                    if let target = selectedAiItem {
                        scheduleAiForensicDecode(for: target, forceRefresh: false)
                    }
                },
                onChangeAudience: { _ in
                    if let target = selectedAiItem {
                        scheduleAiForensicDecode(for: target, forceRefresh: false)
                    }
                },
                onRefresh: {
                    if let target = selectedAiItem {
                        scheduleAiForensicDecode(for: target, forceRefresh: true)
                    }
                },
                onCopyMarkdown: { copyAiForensicMarkdown() },
                onCopySnippet: { snippet, toast in
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(snippet, forType: .string)
                    setFeedback(toast, isError: false)
                },
                onDraftOutreach: { chosen, intent in
                    aiOutreachIntent = intent
                    aiOutreachItem = chosen
                },
                onOpenSettings: {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiForensicsDrawer = false
                    }
                }
            )
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.top, PlumeMetrics.space3)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    func aiOutreachSheetContent(for item: BounceDiagnosticItem) -> some View {
        BounceAiOutreachSheetView(
            store: store,
            item: item,
            initialIntent: aiOutreachIntent
        ) { to, subject, body, targetLanguage in
            handoffAiOutreachToCompose(
                item: item,
                to: to,
                subject: subject,
                body: body,
                targetLanguage: targetLanguage
            )
        }
    }

    // MARK: - Orchestration & Caching

    var selectedAiItem: BounceDiagnosticItem? {
        if let aiSelectedItemId,
           let match = filteredItems.first(where: { $0.id == aiSelectedItemId }) {
            return match
        }
        return filteredItems.first ?? allItems.first
    }

    func initializeAiForensicsIfNeeded() {
        if !hasInitializedAiPrefs {
            hasInitializedAiPrefs = true
            let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            aiTargetLanguage = pref.isEmpty
                ? TranslationTargetLanguage.from(code: localeCode)
                : TranslationTargetLanguage.from(code: pref)
        }
        if aiSelectedItemId == nil {
            aiSelectedItemId = filteredItems.first?.id ?? allItems.first?.id
        }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
    }

    func toggleAiForensicsDrawer() {
        let opening = !showAiForensicsDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiForensicsDrawer = opening
        }
        if opening, let target = selectedAiItem {
            let needsDecode = aiReport == nil
                || aiReport?.itemId != target.id
                || aiReport?.targetLanguage != aiTargetLanguage
                || aiReport?.audience != aiAudience
            if needsDecode {
                scheduleAiForensicDecode(for: target, forceRefresh: false)
            }
        }
    }

    func scheduleAiForensicDecode(for item: BounceDiagnosticItem, forceRefresh: Bool) {
        aiTask?.cancel()
        aiTask = Task {
            await runAiForensicDecode(for: item, forceRefresh: forceRefresh)
        }
    }

    func runAiForensicDecode(for item: BounceDiagnosticItem, forceRefresh: Bool) async {
        aiErrorMessage = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let isAiLive = store.settings.ai.enabled

        let cacheKey = BounceAiForensicsEngine.cacheKey(
            item: item,
            allItems: allItems,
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
                allItems: allItems,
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
                    allItems: allItems,
                    targetLanguage: aiTargetLanguage,
                    audience: aiAudience,
                    glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
                )
                let rawResponse: String
                if let anchorId = resolveForensicAnchorMessageId(for: item) {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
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
                        responseFormat: "json"
                    )
                    rawResponse = res.text
                }
                guard !Task.isCancelled else { return }
                let parsed = BounceAiForensicsEngine.parseForensicResponse(
                    rawResponse,
                    item: item,
                    allItems: allItems,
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
            allItems: allItems,
            targetLanguage: aiTargetLanguage,
            audience: aiAudience,
            localeCode: localeCode,
            isDemoFallback: isDemoActive
        )
    }

    func copyAiForensicMarkdown() {
        guard let report = aiReport, let item = selectedAiItem else { return }
        let md = BounceAiForensicsEngine.buildForensicMarkdown(
            item: item,
            report: report,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        setFeedback(BounceAiForensicsL10n.string("bounce_ai.drawer.toast_copied_md", localeCode: localeCode), isError: false)
    }

    private func handoffAiOutreachToCompose(
        item: BounceDiagnosticItem,
        to: String,
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage
    ) {
        store.cancelActiveDraftStream()
        let accountId = store.accounts.contains(where: { $0.id == item.accountId })
            ? item.accountId
            : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: body,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: to,
            cc: "",
            bcc: "",
            subject: subject,
            body: bodyWithSignature,
            inReplyTo: nil,
            references: [],
            suggestedTranslateLanguage: targetLanguage
        )
        store.lastComposeError = nil
        aiOutreachItem = nil
        dismiss()
        openWindow(id: "compose")
        store.showActionToast(BounceAiForensicsL10n.string("bounce_ai.studio.toast_compose_ready", localeCode: localeCode))
    }

    private func resolveForensicAnchorMessageId(for item: BounceDiagnosticItem) -> String? {
        if !item.isDemoSample && store.messages.contains(where: { $0.id == item.messageId }) {
            return item.messageId
        }
        return store.selectedMessageId ?? store.messages.first?.id
    }
}
