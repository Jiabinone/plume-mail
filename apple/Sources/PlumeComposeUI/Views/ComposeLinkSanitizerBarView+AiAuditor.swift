import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Mutable UI state for the Compose Outbound Link AI Auditor drawer & studio sheet.
package struct ComposeLinkAiAuditorViewState: Equatable {
    package var report: ComposeLinkAiAuditReport? = nil
    package var editedGuideText: String = ""
    package var editedBackTranslation: String = ""
    package var isAuditing: Bool = false
    package var isBackTranslating: Bool = false
    package var errorMessage: String? = nil
    package var selectedTargetLanguage: TranslationTargetLanguage = .en
    package var selectedTone: ComposeLinkAiGuideTone = .clientFriendly
    package var useMarkdown: Bool = true
    package var initializedDefaults: Bool = false
    package var auditTask: Task<Void, Never>? = nil
    package var backTranslationTask: Task<Void, Never>? = nil

    package init() {}

    package static func == (lhs: ComposeLinkAiAuditorViewState, rhs: ComposeLinkAiAuditorViewState) -> Bool {
        lhs.report == rhs.report
            && lhs.editedGuideText == rhs.editedGuideText
            && lhs.editedBackTranslation == rhs.editedBackTranslation
            && lhs.isAuditing == rhs.isAuditing
            && lhs.isBackTranslating == rhs.isBackTranslating
            && lhs.errorMessage == rhs.errorMessage
            && lhs.selectedTargetLanguage == rhs.selectedTargetLanguage
            && lhs.selectedTone == rhs.selectedTone
            && lhs.useMarkdown == rhs.useMarkdown
            && lhs.initializedDefaults == rhs.initializedDefaults
    }

    @MainActor
    mutating func initializeDefaultsIfNeeded(store: AppStore?, localeCode: String) {
        guard !initializedDefaults else { return }
        initializedDefaults = true
        if let suggested = store?.composeState.suggestedTranslateLanguage {
            selectedTargetLanguage = suggested
        } else {
            selectedTargetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .en : .zhHans
        }
    }

    mutating func syncEditableGuide(from report: ComposeLinkAiAuditReport) {
        editedGuideText = useMarkdown ? report.suggestedGuideMarkdown : report.suggestedGuidePlainText
        editedBackTranslation = report.backTranslation
    }

    mutating func cancelTasks() {
        auditTask?.cancel()
        auditTask = nil
        backTranslationTask?.cancel()
        backTranslationTask = nil
        isAuditing = false
        isBackTranslating = false
    }
}

extension ComposeLinkSanitizerBarView {
    var effectiveSenderDomain: String? {
        guard let store else { return nil }
        let selectedAddress = store.accounts.first(where: { $0.id == store.composeState.accountId })?.email.address
            ?? store.accounts.first?.email.address
        guard let selectedAddress else { return nil }
        return ComposeIdentityMatcher.extractDomain(from: selectedAddress)
    }

    var effectiveRecipients: [String] {
        if !recipientAddresses.isEmpty {
            return recipientAddresses
        }
        if isDemoMode, !ComposeLinkAiEngine.extractAllUrls(in: bodyText).isEmpty {
            return ["partner@client-global.io"]
        }
        return []
    }

    var effectiveTargetLanguage: TranslationTargetLanguage {
        if aiAuditorState.initializedDefaults {
            return aiAuditorState.selectedTargetLanguage
        }
        if let suggested = store?.composeState.suggestedTranslateLanguage {
            return suggested
        }
        return AppLanguage.from(code: localeCode) == .zhHans ? .en : .zhHans
    }

    func computeDeterministicAiReport() -> ComposeLinkAiAuditReport {
        ComposeLinkAiEngine.buildDeterministicReport(
            subject: draftSubject,
            body: bodyText,
            recipients: effectiveRecipients,
            senderDomain: effectiveSenderDomain,
            targetLanguage: effectiveTargetLanguage,
            tone: aiAuditorState.selectedTone,
            localeCode: localeCode,
            glossaryAppliedCount: TranslationGlossaryStore.shared.enabledCount
        )
    }

    func effectiveStripAccent(baseline: ComposeLinkAiAuditReport) -> Color {
        if baseline.verdict == .block || report.punycodeCount > 0 {
            return palette.accentDanger
        }
        if baseline.verdict == .caution || report.insecureCount > 0 {
            return palette.accentWarning
        }
        return palette.accentPrimary
    }

    func effectiveStripSoftTint(baseline: ComposeLinkAiAuditReport) -> Color {
        if baseline.verdict == .block || report.punycodeCount > 0 {
            return palette.accentDangerSoft
        }
        if baseline.verdict == .caution || report.insecureCount > 0 {
            return palette.accentWarningSoft
        }
        return palette.accentPrimarySoft
    }

    func effectiveStripIcon(baseline: ComposeLinkAiAuditReport) -> String {
        if baseline.verdict == .block || report.punycodeCount > 0 {
            return "exclamationmark.triangle.fill"
        }
        if baseline.verdict == .caution || report.insecureCount > 0 {
            return "exclamationmark.shield.fill"
        }
        return "link.badge.plus"
    }

    func effectiveStripSummary(baseline: ComposeLinkAiAuditReport) -> String {
        var parts: [String] = []
        if baseline.internalOrSecretCount > 0 {
            parts.append(ComposeLinkAiL10n.format("compose_link_ai.strip.internal_fmt", localeCode: localeCode, Int64(baseline.internalOrSecretCount)))
        }
        if baseline.accessWallCount > 0 {
            parts.append(ComposeLinkAiL10n.format("compose_link_ai.strip.access_wall_fmt", localeCode: localeCode, Int64(baseline.accessWallCount)))
        }
        let shortenerCount = baseline.items.filter { $0.hazards.contains(.urlShortener) }.count
        if shortenerCount > 0 {
            parts.append(ComposeLinkAiL10n.format("compose_link_ai.strip.shortener_fmt", localeCode: localeCode, Int64(shortenerCount)))
        }
        let baseSummary = OutboundLinkSanitizerL10n.pillSummary(for: report, localeCode: localeCode)
        if !baseSummary.isEmpty {
            parts.append(baseSummary)
        }
        return parts.joined(separator: " · ")
    }

    func aiAuditorPillButton(baseline: ComposeLinkAiAuditReport) -> some View {
        let isBlocking = baseline.verdict == .block
        let fg: Color = isBlocking ? palette.accentDanger : palette.accentAi
        let bg: Color = isBlocking ? palette.accentDangerSoft : palette.accentAiSoft

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                aiAuditorState.initializeDefaultsIfNeeded(store: store, localeCode: localeCode)
                showAiLinkDrawer.toggle()
            }
            if showAiLinkDrawer && aiAuditorState.report == nil {
                runAiLinkAudit(forceRefresh: false)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: showAiLinkDrawer ? "sparkles" : "wand.and.sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(ComposeLinkAiL10n.string("compose_link_ai.pill.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(bg))
            .overlay(
                Capsule().strokeBorder(
                    fg.opacity(showAiLinkDrawer ? 0.55 : 0.28),
                    lineWidth: showAiLinkDrawer ? 1 : 0.75
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
        .help(ComposeLinkAiL10n.string("compose_link_ai.pill.help", localeCode: localeCode))
    }

    func aiLinkDrawerSection(baseline: ComposeLinkAiAuditReport) -> some View {
        ComposeLinkAiDrawerView(
            report: aiAuditorState.report ?? baseline,
            localeCode: localeCode,
            isDemoMode: isDemoMode,
            isAuditing: aiAuditorState.isAuditing,
            onApplyCleanLinks: {
                cleanAllLinks()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiLinkDrawer = false
                }
            },
            onOpenStudio: {
                aiAuditorState.initializeDefaultsIfNeeded(store: store, localeCode: localeCode)
                showAiLinkStudio = true
            },
            onDismiss: {
                showAiLinkDrawer = false
            }
        )
    }

    func aiLinkStudioSheet(baseline: ComposeLinkAiAuditReport) -> some View {
        ComposeLinkAiStudioSheetView(
            store: store,
            baseline: baseline,
            localeCode: localeCode,
            isDemoMode: isDemoMode,
            auditorState: $aiAuditorState,
            onRefreshAudit: { runAiLinkAudit(forceRefresh: true) },
            onGuideSettingsChanged: { generateBilingualLinkGuide() },
            onRefreshBackTranslation: {
                let targetLang = aiAuditorState.selectedTargetLanguage
                let text = aiAuditorState.editedGuideText
                aiAuditorState.backTranslationTask?.cancel()
                aiAuditorState.backTranslationTask = Task {
                    await runBackTranslation(guideText: text, targetLanguage: targetLang)
                }
            },
            onReplaceLink: { rawUrl, replacement in
                replaceLinkInDraft(rawUrl: rawUrl, with: replacement)
            },
            onRemoveLink: { rawUrl in
                removeLinkFromDraft(rawUrl)
            },
            onCleanOnly: {
                cleanAllLinks()
            },
            onCleanAndInsertGuide: { guideBlock, useMarkdown in
                applyCleanLinksAndGuide(cleanLinks: true, guideBlock: guideBlock, useMarkdown: useMarkdown)
            },
            onLoadDemoDraft: {
                loadAiDemoDraft()
            }
        )
        .plumeThemeScope()
    }

    // MARK: - AI Orchestration

    func runAiLinkAudit(forceRefresh: Bool) {
        aiAuditorState.auditTask?.cancel()
        aiAuditorState.initializeDefaultsIfNeeded(store: store, localeCode: localeCode)
        aiAuditorState.errorMessage = nil

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let targetLang = aiAuditorState.selectedTargetLanguage
        let tone = aiAuditorState.selectedTone
        let recipients = effectiveRecipients
        let senderDom = effectiveSenderDomain

        let baseline = ComposeLinkAiEngine.buildDeterministicReport(
            subject: draftSubject,
            body: bodyText,
            recipients: recipients,
            senderDomain: senderDom,
            targetLanguage: targetLang,
            tone: tone,
            localeCode: localeCode,
            glossaryAppliedCount: glossaryEntries.count
        )
        aiAuditorState.report = baseline
        aiAuditorState.syncEditableGuide(from: baseline)

        let isAiEnabled = store?.settings.ai.enabled ?? false
        let isCloudBlocked = (store?.composeTranslateLocalOnly ?? false) && !(store?.settings.ai.isLocalEndpoint ?? false)
        guard let store, isAiEnabled, !isCloudBlocked, !baseline.items.isEmpty else {
            return
        }

        let cacheKey = ComposeLinkAiEngine.cacheKey(
            subject: draftSubject,
            body: bodyText,
            recipients: recipients,
            targetLanguage: targetLang,
            tone: tone,
            glossaryFingerprint: glossaryFp,
            localeCode: localeCode
        )

        aiAuditorState.auditTask = Task { @MainActor in
            if !forceRefresh, !isDemoMode,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = ComposeLinkAiEngine.decodeCacheEnvelope(from: cachedJson) {
                guard !Task.isCancelled else { return }
                aiAuditorState.report = cached
                aiAuditorState.syncEditableGuide(from: cached)
                return
            }

            aiAuditorState.isAuditing = true
            defer { aiAuditorState.isAuditing = false }

            let prompt = ComposeLinkAiEngine.buildAuditPrompt(
                subject: draftSubject,
                body: bodyText,
                recipients: recipients,
                senderDomain: senderDom,
                baseline: baseline,
                targetLanguage: targetLang,
                tone: tone,
                glossaryEntries: glossaryEntries,
                localeCode: localeCode
            )

            do {
                let res = try await store.client.aiCompleteText(
                    system: prompt.system,
                    prompt: prompt.user,
                    scenario: "analysis",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard !Task.isCancelled else { return }
                var parsed = ComposeLinkAiEngine.parseAuditResponse(rawText: res.text, fallback: baseline)
                aiAuditorState.report = parsed
                aiAuditorState.syncEditableGuide(from: parsed)

                let guideForBack = aiAuditorState.useMarkdown
                    ? parsed.suggestedGuideMarkdown
                    : parsed.suggestedGuidePlainText
                await runBackTranslation(guideText: guideForBack, targetLanguage: targetLang)
                parsed.backTranslation = aiAuditorState.editedBackTranslation
                aiAuditorState.report = parsed

                if !isDemoMode, let encoded = ComposeLinkAiEngine.encodeCacheEnvelope(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if !(isDemoMode && AiBriefingHelper.isNotConfiguredError(error.localizedDescription)) {
                    aiAuditorState.errorMessage = error.localizedDescription
                }
            }
        }
    }

    func generateBilingualLinkGuide() {
        let targetLang = aiAuditorState.selectedTargetLanguage
        let tone = aiAuditorState.selectedTone
        let currentItems = (aiAuditorState.report ?? computeDeterministicAiReport()).items
        let guides = ComposeLinkAiEngine.buildGuideTexts(
            for: currentItems,
            targetLanguage: targetLang,
            tone: tone
        )
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
        let fallbackBack = targetLang == uiLang
            ? guides.markdown
            : ComposeLinkAiEngine.buildGuideTexts(for: currentItems, targetLanguage: uiLang, tone: tone).markdown

        if var updated = aiAuditorState.report {
            updated.targetLanguage = targetLang
            updated.tone = tone
            updated.suggestedGuideMarkdown = guides.markdown
            updated.suggestedGuidePlainText = guides.plainText
            updated.backTranslation = fallbackBack
            aiAuditorState.report = updated
            aiAuditorState.syncEditableGuide(from: updated)
        } else {
            let fresh = computeDeterministicAiReport()
            aiAuditorState.report = fresh
            aiAuditorState.syncEditableGuide(from: fresh)
        }

        let activeGuideText = aiAuditorState.editedGuideText
        aiAuditorState.backTranslationTask?.cancel()
        aiAuditorState.backTranslationTask = Task {
            await runBackTranslation(guideText: activeGuideText, targetLanguage: targetLang)
        }
    }

    @MainActor
    func runBackTranslation(guideText: String, targetLanguage: TranslationTargetLanguage) async {
        let trimmed = guideText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
        if targetLanguage == uiLang {
            aiAuditorState.editedBackTranslation = trimmed
            return
        }

        let isAiEnabled = store?.settings.ai.enabled ?? false
        let isCloudBlocked = (store?.composeTranslateLocalOnly ?? false) && !(store?.settings.ai.isLocalEndpoint ?? false)
        guard let store, isAiEnabled, !isCloudBlocked else {
            let currentItems = (aiAuditorState.report ?? computeDeterministicAiReport()).items
            aiAuditorState.editedBackTranslation = ComposeLinkAiEngine.buildGuideTexts(
                for: currentItems,
                targetLanguage: uiLang,
                tone: aiAuditorState.selectedTone
            ).markdown
            return
        }

        aiAuditorState.isBackTranslating = true
        defer { aiAuditorState.isBackTranslating = false }

        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        if let res = try? await store.client.aiTranslateText(
            subject: "",
            body: trimmed,
            targetLanguage: uiLang.aiLanguageCode,
            tone: "natural",
            glossary: glossaryParams.isEmpty ? nil : glossaryParams
        ) {
            let translated = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !translated.isEmpty {
                aiAuditorState.editedBackTranslation = translated
            }
        }
    }

    // MARK: - Draft Mutations (Undo-Safe)

    func applyCleanLinksAndGuide(cleanLinks: Bool, guideBlock: String?, useMarkdown: Bool) {
        let before = bodyText
        let result = ComposeLinkAiEngine.buildGuideInsertionBody(
            originalBody: before,
            cleanLinks: cleanLinks,
            guideBlock: guideBlock,
            useMarkdown: useMarkdown,
            signature: signatureBlock
        )
        guard result.body != before else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = before
            undoExpectedAfterBody = result.body
            undoCleanedLinks = max(result.cleanedLinks, guideBlock != nil ? 1 : 0)
            undoRemovedParams = result.removedParams
            bodyText = result.body
            if useMarkdown, guideBlock != nil {
                onSwitchToMarkdownMode?()
            }
            showAiLinkDrawer = false
        }
        aiAuditorState.report = nil
        onBodyCommitted()
    }

    func replaceLinkInDraft(rawUrl: String, with replacement: String) {
        let before = bodyText
        let result = ComposeLinkAiEngine.replaceLinkOccurrences(rawUrl, with: replacement, in: before)
        guard result.replacedCount > 0 else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = before
            undoExpectedAfterBody = result.body
            undoCleanedLinks = result.replacedCount
            undoRemovedParams = 0
            bodyText = result.body
        }
        onBodyCommitted()
        runAiLinkAudit(forceRefresh: false)
    }

    func removeLinkFromDraft(_ rawUrl: String) {
        let before = bodyText
        let result = ComposeLinkAiEngine.removeLinkOccurrences(rawUrl, in: before)
        guard result.removedCount > 0 else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = before
            undoExpectedAfterBody = result.body
            undoCleanedLinks = result.removedCount
            undoRemovedParams = 0
            bodyText = result.body
        }
        onBodyCommitted()
        runAiLinkAudit(forceRefresh: false)
    }

    func loadAiDemoDraft() {
        let sample = ComposeLinkAiEngine.demoSampleDraftBody(localeCode: localeCode)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = nil
            undoExpectedAfterBody = nil
            bodyText = ComposeSignatureHelper.rejoin(
                editableBody: sample,
                trailingSignatureBlock: signatureBlock
            )
        }
        onBodyCommitted()
        runAiLinkAudit(forceRefresh: false)
    }
}
