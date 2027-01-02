import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact inline action strip + parallel bilingual summary comparison card rendered below
/// `aiSummarySection` inside `MessageDetailView`'s AI Result Card. Supports 7 secondary
/// languages, active `TranslationGlossaryStore` preservation, deterministic `--demo` fallback,
/// and 1-click Copy Bilingual Markdown without mutating global AI output language preferences.
package struct ReaderAiSummaryBilingualBarView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let summary: AiSummaryResult

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedLanguage: ReaderSummaryBilingualLanguage = .zhHans
    @State private var cachedResults: [ReaderSummaryBilingualLanguage: ReaderSummaryBilingualResult] = [:]
    @State private var isVisible: Bool = false
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var isCopied: Bool = false
    @State private var lastSignature: String = ""
    @State private var activeTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        detail: MessageDetail,
        summary: AiSummaryResult
    ) {
        self.store = store
        self.detail = detail
        self.summary = summary
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var currentResult: ReaderSummaryBilingualResult? { cachedResults[selectedLanguage] }
    private var summarySignature: String {
        "\(detail.summary.id)|\(summary.tldr)|\(summary.bulletPoints.joined(separator: "\u{1F}"))"
    }

    private func s(_ key: String) -> String {
        ReaderAiReasoningL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            actionStrip

            if isVisible {
                if isLoading {
                    loadingCard
                        .transition(
                            PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion)
                        )
                } else if let errorMessage {
                    errorBanner(errorMessage)
                        .transition(
                            PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion)
                        )
                } else if let result = currentResult {
                    bilingualComparisonCard(result)
                        .transition(
                            PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion)
                        )
                }
            }
        }
        .padding(.top, 2)
        .onAppear {
            syncDefaultLanguageIfNeeded(forceReset: true)
        }
        .onChange(of: summarySignature) { _, _ in
            syncDefaultLanguageIfNeeded(forceReset: true)
        }
        .onDisappear {
            activeTask?.cancel()
            activeTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Action Strip

    private var actionStrip: some View {
        HStack(spacing: 6) {
            Menu {
                Section(s("bilingual.menu.title")) {
                    ForEach(ReaderSummaryBilingualLanguage.allCases) { lang in
                        Button {
                            selectLanguage(lang)
                        } label: {
                            HStack {
                                Text(lang.localizedDisplayName(localeCode: localeCode))
                                if lang == selectedLanguage {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "character.book.closed")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(selectedLanguage.shortBadge)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 7.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(s("bilingual.menu.title"))

            Button {
                toggleBilingualPanel()
            } label: {
                HStack(spacing: 4.5) {
                    if isLoading {
                        if reduceMotion {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 5, height: 5)
                        } else {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.68)
                                .frame(width: 11, height: 11)
                        }
                    } else {
                        Image(systemName: isVisible ? "rectangle.split.2x1.fill" : "rectangle.split.2x1")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    Text(
                        s(
                            isLoading
                                ? "bilingual.action.translating"
                                : (isVisible ? "bilingual.action.hide" : "bilingual.action.translate")
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                }
                .foregroundStyle(isVisible ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isVisible ? palette.accentAiSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            isVisible ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .disabled(isLoading)

            Spacer(minLength: 4)

            if isVisible, let result = currentResult {
                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    size: 20,
                    iconSize: 9.5,
                    helpText: s("bilingual.action.refresh_help"),
                    accessibilityLabelText: s("bilingual.action.refresh_help")
                ) {
                    runTranslation(for: selectedLanguage, forceRefresh: true)
                }

                Button {
                    copyBilingualMarkdown(result)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                        Text(s(isCopied ? "bilingual.action.copied" : "bilingual.action.copy"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .help(s("bilingual.action.copy_help"))
            }
        }
    }

    // MARK: - Comparison Card, Loading & Error States

    private var loadingCard: some View {
        HStack(spacing: 7) {
            if reduceMotion {
                Circle()
                    .fill(palette.accentAi)
                    .frame(width: 5.5, height: 5.5)
            } else {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.75)
            }
            Text("\(s("bilingual.action.translating")) (\(selectedLanguage.nativeName))")
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, PlumeMetrics.space3 - 2)
        .padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 4)
            PlumeSubtlePillButton(title: s("bilingual.action.retry")) {
                runTranslation(for: selectedLanguage, forceRefresh: true)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 - 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentDangerSoft)
        )
    }

    private func bilingualComparisonCard(_ result: ReaderSummaryBilingualResult) -> some View {
        let sourceBadge = ReaderAiSummaryBilingualEngine.detectedSourceBadge(for: summary)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                HStack(spacing: 4) {
                    badgePill(text: sourceBadge, fg: palette.inkSecondary, bg: palette.surfaceCard)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    badgePill(text: result.targetLanguage.shortBadge, fg: palette.accentAi, bg: palette.accentAiSoft)
                }

                badgePill(
                    text: s(result.usedLiveAi ? "bilingual.badge.live" : "bilingual.badge.demo"),
                    fg: result.usedLiveAi ? palette.accentPrimary : palette.accentWarning,
                    bg: result.usedLiveAi ? palette.accentPrimarySoft : palette.accentWarningSoft
                )

                if !result.glossaryHits.isEmpty {
                    let glossaryHelp = ReaderAiReasoningL10n.formatted(
                        "bilingual.badge.glossary_help",
                        localeCode: localeCode,
                        result.glossaryHits.joined(separator: ", ")
                    )
                    badgePill(
                        text: ReaderAiReasoningL10n.formatted(
                            "bilingual.badge.glossary",
                            localeCode: localeCode,
                            Int64(result.glossaryHits.count)
                        ),
                        fg: palette.accentSuccess,
                        bg: palette.accentSuccessSoft
                    )
                    .help(glossaryHelp)
                }

                Spacer(minLength: 4)

                if result.elapsedMs > 0 {
                    Text(ReaderAiReasoningL10n.formatElapsed(ms: result.elapsedMs, localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            Text(result.tldr)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if !result.bulletPoints.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(result.bulletPoints.enumerated()), id: \.offset) { _, bp in
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Circle()
                                .fill(palette.accentAi.opacity(0.75))
                                .frame(width: 4, height: 4)
                                .offset(y: -2)
                            Text(bp)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 - 2)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.28 : 0.20), lineWidth: 1)
        )
    }

    private func badgePill(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    // MARK: - Actions

    private func syncDefaultLanguageIfNeeded(forceReset: Bool) {
        let sig = summarySignature
        guard forceReset || sig != lastSignature else { return }
        if sig != lastSignature {
            lastSignature = sig
            activeTask?.cancel()
            activeTask = nil
            cachedResults = [:]
            isVisible = false
            isLoading = false
            errorMessage = nil
            isCopied = false
            selectedLanguage = ReaderSummaryBilingualLanguage.smartDefault(
                for: summary,
                localeCode: localeCode
            )
        }
    }

    private func selectLanguage(_ lang: ReaderSummaryBilingualLanguage) {
        selectedLanguage = lang
        if isVisible {
            runTranslation(for: lang, forceRefresh: false)
        }
    }

    private func toggleBilingualPanel() {
        if isVisible {
            activeTask?.cancel()
            activeTask = nil
            isLoading = false
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isVisible = false
            }
            return
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isVisible = true
        }
        runTranslation(for: selectedLanguage, forceRefresh: false)
    }

    private func runTranslation(
        for targetLanguage: ReaderSummaryBilingualLanguage,
        forceRefresh: Bool
    ) {
        if !forceRefresh, cachedResults[targetLanguage] != nil {
            errorMessage = nil
            isLoading = false
            return
        }

        activeTask?.cancel()
        errorMessage = nil
        isLoading = true

        let glossaryStore = TranslationGlossaryStore.shared
        glossaryStore.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryParams = glossaryStore.rpcGlossaryParams
        let apiClient = store.client
        let liveEnabled = store.settings.ai.enabled
        let demoActive = isDemoActive
        let currentSummary = summary
        let currentDetail = detail
        let currentLocale = localeCode

        let completer: ReaderAiSummaryBilingualEngine.LiveAiTextCompleter = {
            system, prompt, outputLanguage, responseFormat, glossary in
            let response = try await apiClient.aiCompleteText(
                system: system,
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: outputLanguage,
                responseFormat: responseFormat,
                glossary: glossary.isEmpty ? nil : glossary
            )
            return response.text
        }

        activeTask = Task { @MainActor in
            do {
                let translated = try await ReaderAiSummaryBilingualEngine.translateSummary(
                    summary: currentSummary,
                    detail: currentDetail,
                    targetLanguage: targetLanguage,
                    glossaryTerms: glossaryParams,
                    localeCode: currentLocale,
                    isLiveAiEnabled: liveEnabled,
                    isDemoMode: demoActive,
                    liveCompleter: completer
                )
                guard !Task.isCancelled else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    cachedResults[targetLanguage] = translated
                    isLoading = false
                    errorMessage = nil
                }
            } catch {
                guard !Task.isCancelled else { return }
                isLoading = false
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyBilingualMarkdown(_ result: ReaderSummaryBilingualResult) {
        let markdown = ReaderAiSummaryBilingualEngine.formatBilingualMarkdown(
            original: summary,
            translated: result,
            detail: detail,
            localeCode: localeCode
        )
        store.copyWithToast(value: markdown, label: s("bilingual.toast.copied"))

        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isCopied = true
        }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            isCopied = false
        }
    }
}
