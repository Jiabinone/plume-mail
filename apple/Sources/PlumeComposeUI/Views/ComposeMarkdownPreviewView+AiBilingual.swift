import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeMarkdownPreviewView {
    private var isDemoMode: Bool {
        store?.isDemoMode ?? false
    }

    private var isAiEnabled: Bool {
        store?.settings.ai.enabled ?? false
    }

    private var isLocalEndpoint: Bool {
        store?.settings.ai.isLocalEndpoint ?? false
    }

    private var isCloudBlockedByPrivacy: Bool {
        (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint
    }

    private var isResultStale: Bool {
        aiResult != nil
            && !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && lastTranslatedSource != markdown
    }

    private func mdL10n(_ key: String) -> String {
        ComposeMarkdownAiL10n.string(key, localeCode: localeCode)
    }

    private func mdL10nFmt(_ key: String, _ args: CVarArg...) -> String {
        String(format: mdL10n(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    // MARK: - Header Controls

    @ViewBuilder
    var aiHeaderControls: some View {
        ViewThatFits(in: .horizontal) {
            headerControlsRow(compact: false)
            headerControlsRow(compact: true)
        }
    }

    private func headerControlsRow(compact: Bool) -> some View {
        HStack(spacing: 5) {
            previewModeToggle(compact: compact)

            targetLanguageMenu(compact: compact)

            translateTriggerButton(compact: compact)

            if let aiResult, previewMode != .source {
                integrityMiniBadge(report: aiResult.integrity)
            }

            studioLaunchButton(compact: compact)
        }
    }

    private func previewModeToggle(compact: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 2) {
            ForEach(ComposeMarkdownPreviewMode.allCases) { mode in
                let active = previewMode == mode
                Button {
                    selectPreviewMode(mode)
                } label: {
                    HStack(spacing: 3) {
                        if !compact || active {
                            Image(systemName: mode.sfSymbol)
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(active ? .semibold : .medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                    .padding(.horizontal, compact ? 6 : 7.5)
                    .padding(.vertical, 3)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(active ? palette.accentPrimary : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .fixedSize()
            }
        }
        .padding(2)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func targetLanguageMenu(compact: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    if targetLanguage != lang {
                        targetLanguage = lang
                        if previewMode != .source {
                            runBilingualTranslation(forceRefresh: false, switchToTranslatedIfSource: false)
                        } else {
                            refreshDeterministicBaselineIfNeeded()
                        }
                    }
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(compact ? targetLanguage.rawValue.uppercased() : targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3.5)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            .fixedSize()
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(mdL10n("compose_md_ai.header.target_lang_help"))
    }

    private func translateTriggerButton(compact: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let isEmpty = markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return Button {
            runBilingualTranslation(forceRefresh: true, switchToTranslatedIfSource: true)
        } label: {
            HStack(spacing: 4) {
                if isTranslating {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                if !compact || isTranslating {
                    Text(mdL10n(isTranslating ? "compose_md_ai.header.translating" : "compose_md_ai.header.translate"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(shape.fill(palette.accentAiSoft))
            .overlay(shape.strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .disabled(isEmpty || isTranslating)
        .help(mdL10n("compose_md_ai.header.translate_help"))
    }

    private func integrityMiniBadge(report: ComposeMarkdownIntegrityReport) -> some View {
        let fg = report.isClean ? palette.accentSuccess : palette.accentWarning
        let bg = report.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft
        let text = report.isClean
            ? mdL10n("compose_md_ai.integrity.clean")
            : mdL10nFmt("compose_md_ai.integrity.issues_fmt", Int64(max(1, report.issueCount)))
        return HStack(spacing: 3) {
            Image(systemName: report.isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 3)
        .background(Capsule(style: .continuous).fill(bg))
        .fixedSize()
    }

    private func studioLaunchButton(compact: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            initializeLanguageIfNeeded()
            refreshDeterministicBaselineIfNeeded()
            showAiStudioSheet = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(mdL10n(compact ? "compose_md_ai.header.studio_short" : "compose_md_ai.header.studio"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(shape.fill(palette.surfaceCardElevated))
            .overlay(shape.strokeBorder(palette.borderStrong.opacity(0.6), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(mdL10n("compose_md_ai.header.studio_help"))
    }

    // MARK: - Inline Micro-Status Strip

    @ViewBuilder
    var aiMicroStatusStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let aiResult {
                provenanceBadge(for: aiResult)
                if aiResult.glossaryAppliedCount > 0 {
                    Text(mdL10nFmt("compose_md_ai.status.glossary_fmt", Int64(aiResult.glossaryAppliedCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentAiSoft))
                        .fixedSize()
                }
            }

            if isResultStale {
                HStack(spacing: 5) {
                    Text(mdL10n("compose_md_ai.status.stale"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentWarning)
                        .lineLimit(1)
                    Button(mdL10n("compose_md_ai.status.refresh")) {
                        runBilingualTranslation(forceRefresh: true, switchToTranslatedIfSource: false)
                    }
                    .buttonStyle(.plain)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                }
            } else if let aiErrorMessage, !aiErrorMessage.isEmpty {
                Text(mdL10nFmt("compose_md_ai.status.error_fmt", aiErrorMessage))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 4)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.8))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private func provenanceBadge(for result: ComposeMarkdownAiResult) -> some View {
        let host = store?.settings.ai.endpointDisplayHost ?? "AI"
        let text: String
        let fg: Color
        let bg: Color
        if result.isFromCache {
            text = mdL10n("compose_md_ai.badge.cached")
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if result.source == .ai && isAiEnabled && !isCloudBlockedByPrivacy {
            text = isLocalEndpoint
                ? mdL10nFmt("compose_md_ai.badge.live_local_fmt", host)
                : mdL10nFmt("compose_md_ai.badge.live_cloud_fmt", host)
            fg = isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary
            bg = isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
        } else if isDemoMode {
            text = mdL10n("compose_md_ai.badge.demo")
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else {
            text = mdL10n("compose_md_ai.badge.fallback")
            fg = palette.inkSecondary
            bg = palette.surfaceCard
        }

        return Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    // MARK: - Studio Sheet

    var aiStudioSheetView: some View {
        ComposeMarkdownAiStudioSheetView(
            store: store,
            sourceMarkdown: markdown,
            localeCode: localeCode,
            isDemoMode: isDemoMode,
            previewMode: $previewMode,
            targetLanguage: $targetLanguage,
            tone: $tone,
            aiResult: $aiResult,
            isTranslating: $isTranslating,
            aiErrorMessage: $aiErrorMessage,
            onRunTranslation: { force in
                runBilingualTranslation(forceRefresh: force, switchToTranslatedIfSource: false)
            },
            onApplyMarkdown: { updated in
                onApplyMarkdown?(updated)
            }
        )
        .plumeThemeScope()
    }

    // MARK: - Orchestration (Demo -> SQLite Cache -> Responses API)

    func initializeLanguageIfNeeded() {
        guard !initializedLanguage else { return }
        initializedLanguage = true
        if let suggested = store?.composeState.suggestedTranslateLanguage {
            targetLanguage = suggested
        } else {
            targetLanguage = AppLanguage.from(code: localeCode) == .zhHans ? .en : .zhHans
        }
    }

    func handleSourceMarkdownChanged(_ newValue: String) {
        let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            aiResult = nil
            lastTranslatedSource = ""
            aiErrorMessage = nil
            return
        }
        if previewMode != .source, aiResult?.source != .ai {
            refreshDeterministicBaseline(for: newValue)
        }
    }

    func selectPreviewMode(_ mode: ComposeMarkdownPreviewMode) {
        initializeLanguageIfNeeded()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            previewMode = mode
        }
        guard mode != .source else { return }
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if aiResult == nil || lastTranslatedSource != markdown || aiResult?.targetLanguage != targetLanguage {
            runBilingualTranslation(forceRefresh: false, switchToTranslatedIfSource: false)
        }
    }

    func refreshDeterministicBaselineIfNeeded() {
        let trimmed = markdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            aiResult = nil
            return
        }
        if aiResult == nil || lastTranslatedSource != markdown || aiResult?.targetLanguage != targetLanguage || aiResult?.tone != tone {
            refreshDeterministicBaseline(for: markdown)
        }
    }

    private func refreshDeterministicBaseline(for source: String) {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let baseline = ComposeMarkdownAiEngine.buildDeterministicFallback(
            sourceMarkdown: source,
            targetLanguage: targetLanguage,
            tone: tone,
            localeCode: localeCode,
            glossaryEntries: glossaryEntries,
            glossaryAppliedCount: glossaryEntries.count
        )
        aiResult = baseline
        lastTranslatedSource = source
    }

    func runBilingualTranslation(forceRefresh: Bool, switchToTranslatedIfSource: Bool) {
        initializeLanguageIfNeeded()
        let sourceText = markdown
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        translationTask?.cancel()
        aiErrorMessage = nil

        if switchToTranslatedIfSource && previewMode == .source {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                previewMode = .interleavedBilingual
            }
        }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let selectedLanguage = targetLanguage
        let selectedTone = tone

        let baseline = ComposeMarkdownAiEngine.buildDeterministicFallback(
            sourceMarkdown: sourceText,
            targetLanguage: selectedLanguage,
            tone: selectedTone,
            localeCode: localeCode,
            glossaryEntries: glossaryEntries,
            glossaryAppliedCount: glossaryEntries.count
        )
        aiResult = baseline
        lastTranslatedSource = sourceText

        guard let store, isAiEnabled, !isCloudBlockedByPrivacy else {
            return
        }

        let cacheKey = ComposeMarkdownAiEngine.cacheKey(
            markdown: sourceText,
            targetLanguage: selectedLanguage,
            tone: selectedTone,
            glossaryFingerprint: glossaryFp,
            localeCode: localeCode
        )

        translationTask = Task { @MainActor in
            if !forceRefresh, !isDemoMode,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cachedData = cachedJson.data(using: .utf8),
               var cachedResult = try? JSONDecoder().decode(ComposeMarkdownAiResult.self, from: cachedData) {
                guard !Task.isCancelled else { return }
                cachedResult.isFromCache = true
                aiResult = cachedResult
                lastTranslatedSource = sourceText
                return
            }

            isTranslating = true
            defer { isTranslating = false }

            let prompt = ComposeMarkdownAiEngine.buildTranslationPrompt(
                markdown: sourceText,
                targetLanguage: selectedLanguage,
                tone: selectedTone,
                localeCode: localeCode,
                glossaryEntries: glossaryEntries
            )

            do {
                let response = try await store.client.aiCompleteText(
                    system: prompt.system,
                    prompt: prompt.user,
                    scenario: "translation",
                    outputLanguage: selectedLanguage.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = ComposeMarkdownAiEngine.parseAiResponse(
                    rawText: response.text,
                    sourceMarkdown: sourceText,
                    targetLanguage: selectedLanguage,
                    tone: selectedTone,
                    localeCode: localeCode,
                    glossaryAppliedCount: glossaryEntries.count
                )
                aiResult = parsed
                lastTranslatedSource = sourceText

                if !isDemoMode,
                   parsed.source == .ai,
                   let data = try? JSONEncoder().encode(parsed),
                   let json = String(data: data, encoding: .utf8) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: json)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if !(isDemoMode && AiBriefingHelper.isNotConfiguredError(error.localizedDescription)) {
                    aiErrorMessage = error.localizedDescription
                }
            }
        }
    }
}
