import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 760×620 Plume Atelier studio unifying multi-language email threads into one chronological
/// glossary-locked bilingual transcript, convergence brief, Markdown export, and reply seed.
@MainActor
package struct ThreadBilingualTranscriptStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenReplyWithSummary: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var selectedTone: ThreadTranscriptTone = .natural
    @State private var showOriginal: Bool = true
    @State private var state: ThreadBilingualTranscriptState = .idle
    @State private var hydratedBodies: [String: String] = [:]
    @State private var cachedResults: [String: ThreadBilingualTranscriptResult] = [:]
    @State private var warningMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var unifyTask: Task<Void, Never>? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State private var hasBootstrapped: Bool = false

    private var glossaryStore: TranslationGlossaryStore { .shared }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenReplyWithSummary: @escaping (String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenReplyWithSummary = onOpenReplyWithSummary
        _targetLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
    }

    private var uiLocaleCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool {
        store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint
    }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        ThreadBilingualTranscriptL10n.string(key, localeCode: uiLocaleCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ThreadBilingualTranscriptL10n.string(key, localeCode: uiLocaleCode)
        return String(format: template, locale: Locale(identifier: uiLocaleCode), arguments: args)
    }

    private var currentCacheKey: String {
        let turnsCount = max(1, store.threadMessages.count)
        return "\(detail.summary.id)|\(turnsCount)|\(targetLanguage.rawValue)|\(selectedTone.rawValue)|\(glossaryStore.glossaryFingerprint)"
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsToolbar
            Divider().overlay(palette.borderSubtle)
            statusBanners
            mainContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 760, height: 620)
        .background(palette.canvasDetail)
        .onExitCommand {
            unifyTask?.cancel()
            unifyTask = nil
            dismiss()
        }
        .onAppear {
            glossaryStore.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: uiLocaleCode)
            if !hasBootstrapped {
                hasBootstrapped = true
                runUnifier(forceRefresh: false)
            }
        }
        .onDisappear {
            unifyTask?.cancel()
            unifyTask = nil
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "captions.bubble")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("transcript.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let result = state.result { originBadge(for: result.origin) }
                    if isAiEnabled && !isCloudBlockedByPrivacy && !isDemoActive { endpointBadge }
                    if glossaryStore.enabledCount > 0 {
                        pillTag(
                            text: lf("transcript.badge.glossary_count", Int64(glossaryStore.enabledCount)),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                    }
                }
                Text(l("transcript.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: l(state.isLoading ? "transcript.control.reunifying" : "transcript.control.reunify"),
                systemImage: "arrow.triangle.2.circlepath",
                prominentTint: palette.accentAi,
                horizontalPadding: 11,
                isLoading: state.isLoading,
                isDisabled: isCloudBlockedByPrivacy && !isDemoActive
            ) {
                runUnifier(forceRefresh: true)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("transcript.sheet.close"),
                accessibilityLabelText: l("transcript.sheet.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var controlsToolbar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        targetLanguage = lang
                        runUnifier(forceRefresh: false)
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "globe").font(.system(size: 11, weight: .semibold))
                    Text("\(l("transcript.control.target_lang")): \(targetLanguage.nativeName)")
                        .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 9).padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Picker("", selection: $selectedTone) {
                ForEach(ThreadTranscriptTone.allCases) { tone in
                    Text(tone.localizedTitle(localeCode: uiLocaleCode)).tag(tone)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 240)
            .onChange(of: selectedTone) { _, _ in runUnifier(forceRefresh: false) }

            Spacer(minLength: PlumeMetrics.space2)

            Toggle(isOn: $showOriginal) {
                Text(l("transcript.control.show_original"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func originBadge(for origin: ThreadTranscriptOrigin) -> some View {
        let (key, fg, bg): (String, Color, Color) = switch origin {
        case .liveAi: ("transcript.badge.ai", palette.accentAi, palette.accentAiSoft)
        case .demo: ("transcript.badge.demo", palette.accentPrimary, palette.accentPrimarySoft)
        case .localFallback: ("transcript.badge.local", palette.accentOtp, palette.accentOtpSoft)
        }
        return pillTag(text: l(key), fg: fg, bg: bg)
    }

    private var endpointBadge: some View {
        let key = isLocalEndpoint ? "transcript.badge.local_endpoint" : "transcript.badge.cloud_endpoint"
        let fg = isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary
        let bg = isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
        return pillTag(text: lf(key, endpointHost), fg: fg, bg: bg)
    }

    private func pillTag(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    // MARK: - Banners

    @ViewBuilder
    private var statusBanners: some View {
        if isDemoActive && (!isAiEnabled || state.result?.origin == .demo) {
            bannerStrip(icon: "sparkles", tint: palette.accentAi, bg: palette.accentAiSoft.opacity(0.6), text: l("transcript.banner.demo"))
        } else if isCloudBlockedByPrivacy {
            bannerStrip(icon: "lock.shield.fill", tint: palette.accentWarning, bg: palette.accentWarningSoft, text: lf("transcript.banner.privacy_blocked", endpointHost), showSettings: true)
        } else if !isAiEnabled && !isDemoActive {
            bannerStrip(icon: "sparkles", tint: palette.accentAi, bg: palette.accentAiSoft.opacity(0.6), text: l("transcript.banner.ai_disabled"), showSettings: true)
        } else if isAiEnabled && !isDemoActive {
            let noticeKey = isLocalEndpoint ? "transcript.banner.local_notice" : "transcript.banner.cloud_notice"
            bannerStrip(
                icon: isLocalEndpoint ? "checkmark.shield.fill" : "icloud.and.arrow.up",
                tint: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: (isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft).opacity(0.55),
                text: lf(noticeKey, endpointHost)
            )
        }
        if let warningMessage {
            bannerStrip(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, bg: palette.accentWarningSoft, text: warningMessage)
        }
    }

    private func bannerStrip(icon: String, tint: Color, bg: Color, text: String, showSettings: Bool = false) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
            if showSettings {
                PlumeSubtlePillButton(title: l("transcript.banner.settings"), prominentTint: palette.accentPrimary, horizontalPadding: 9) {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7)
        .background(bg)
    }

    // MARK: - Main Content

    @ViewBuilder
    private var mainContent: some View {
        switch state {
        case .idle, .loading:
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("transcript.loading.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("transcript.loading.subtitle"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 440)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .error(let message):
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle").font(.system(size: 24)).foregroundStyle(palette.accentWarning)
                Text(message)
                    .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 440)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .loaded(let result):
            if result.turns.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "text.bubble").font(.system(size: 24)).foregroundStyle(palette.inkTertiary)
                    Text(l("transcript.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l("transcript.empty.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ThreadLanguageFlowRibbonCard(
                            flowStats: result.flowStats,
                            glossaryAppliedCount: result.glossaryAppliedCount,
                            glossaryTermsUsed: result.glossaryTermsUsed,
                            localeCode: uiLocaleCode
                        )
                        ThreadConvergenceBriefCard(
                            brief: result.convergenceBrief,
                            targetLanguage: result.targetLanguage,
                            localeCode: uiLocaleCode
                        )
                        ForEach(result.turns) { turn in
                            ThreadBilingualTurnCard(
                                turn: turn,
                                targetLanguage: result.targetLanguage,
                                showOriginal: showOriginal,
                                localeCode: uiLocaleCode
                            )
                        }
                    }
                    .padding(PlumeMetrics.space5)
                }
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                }
            } else if let result = state.result {
                Text(lf("transcript.footer.summary_hint", Int64(result.turns.count), Int64(result.glossaryAppliedCount)))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let result = state.result {
                PlumeSubtlePillButton(
                    title: l("transcript.action.copy_markdown"),
                    systemImage: "doc.on.doc",
                    horizontalPadding: 10,
                    isDisabled: result.turns.isEmpty
                ) { copyMarkdownTranscript(result) }

                PlumeSubtlePillButton(
                    title: l("transcript.action.insert_reply"),
                    systemImage: "arrowshape.turn.up.left",
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 11,
                    isDisabled: result.turns.isEmpty
                ) { insertSummaryIntoReply(result) }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 10)
        .background(palette.surfaceCard)
    }

    // MARK: - Hydration & AI Orchestration

    private func runUnifier(forceRefresh: Bool) {
        unifyTask?.cancel()
        warningMessage = nil
        let key = currentCacheKey

        if !forceRefresh, let cached = cachedResults[key] {
            state = .loaded(cached)
            return
        }

        let activeDetail = detail, threadList = store.threadMessages
        let chosenTarget = targetLanguage, chosenTone = selectedTone, uiLocale = uiLocaleCode
        let demoOn = isDemoActive, aiReady = isAiEnabled && !isCloudBlockedByPrivacy
        let canHydrateRemote = store.isConnected && !demoOn
        let glossaryEntries = glossaryStore.entries, glossaryParams = glossaryStore.rpcGlossaryParams
        let client = store.client

        if demoOn && (!forceRefresh || !aiReady) {
            let demo = ThreadBilingualTranscriptEngine.buildDemoResult(
                detail: activeDetail, threadMessages: threadList, targetLanguage: chosenTarget,
                tone: chosenTone, glossaryEntries: glossaryEntries, uiLocaleCode: uiLocale
            )
            cachedResults[key] = demo
            state = .loaded(demo)
            return
        }

        state = .loading
        unifyTask = Task {
            var bodies = hydratedBodies
            bodies[activeDetail.summary.id] = activeDetail.textBody

            if canHydrateRemote {
                var combined = threadList
                if !combined.contains(where: { $0.id == activeDetail.summary.id }) { combined.append(activeDetail.summary) }
                let ordered = ThreadTimelineHelper.orderedChronologically(combined)
                for msg in ordered.suffix(ThreadBilingualTranscriptEngine.maxThreadTurns) where bodies[msg.id] == nil {
                    if Task.isCancelled { return }
                    if let msgDetail = try? await client.readMessage(id: msg.id, allowRemote: false) {
                        bodies[msg.id] = msgDetail.textBody
                    }
                }
            }
            guard !Task.isCancelled else { return }
            hydratedBodies = bodies

            let turnInputs = ThreadBilingualTranscriptEngine.buildTurnInputs(
                detail: activeDetail, threadMessages: threadList, hydratedBodiesById: bodies
            )
            let flowStats = ThreadBilingualTranscriptEngine.analyzeLanguageFlow(turns: turnInputs)
            let localBaseline = ThreadBilingualTranscriptEngine.buildLocalFallbackResult(
                detail: activeDetail, turns: turnInputs, targetLanguage: chosenTarget,
                tone: chosenTone, glossaryEntries: glossaryEntries, uiLocaleCode: uiLocale
            )

            guard aiReady else {
                let fallback = demoOn
                    ? ThreadBilingualTranscriptEngine.buildDemoResult(
                        detail: activeDetail, threadMessages: threadList, targetLanguage: chosenTarget,
                        tone: chosenTone, glossaryEntries: glossaryEntries, uiLocaleCode: uiLocale
                    )
                    : localBaseline
                cachedResults[key] = fallback
                state = .loaded(fallback)
                return
            }

            let promptPair = ThreadBilingualTranscriptEngine.buildPrompts(
                detail: activeDetail, turns: turnInputs, targetLanguage: chosenTarget,
                tone: chosenTone, glossary: glossaryParams, uiLocaleCode: uiLocale
            )

            do {
                let response = try await client.aiCompleteText(
                    system: promptPair.system, prompt: promptPair.prompt, scenario: "analysis",
                    outputLanguage: chosenTarget.aiLanguageCode, responseFormat: "json", glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }

                if let parsed = ThreadBilingualTranscriptEngine.parseAiResponse(
                    response.text, detail: activeDetail, turns: turnInputs, flowStats: flowStats,
                    targetLanguage: chosenTarget, tone: chosenTone, glossaryEntries: glossaryEntries
                ) {
                    cachedResults[key] = parsed
                    state = .loaded(parsed)
                } else {
                    applyFallback(localBaseline, demoOn: demoOn, cacheKey: key, errorMessage: "Invalid JSON")
                }
            } catch {
                guard !Task.isCancelled else { return }
                applyFallback(localBaseline, demoOn: demoOn, cacheKey: key, errorMessage: error.localizedDescription)
            }
        }
    }

    private func applyFallback(_ baseline: ThreadBilingualTranscriptResult, demoOn: Bool, cacheKey: String, errorMessage: String) {
        let effective = demoOn
            ? ThreadBilingualTranscriptEngine.buildDemoResult(
                detail: detail, threadMessages: store.threadMessages, targetLanguage: targetLanguage,
                tone: selectedTone, glossaryEntries: glossaryStore.entries, uiLocaleCode: uiLocaleCode
            )
            : baseline
        cachedResults[cacheKey] = effective
        state = .loaded(effective)
        if !demoOn { warningMessage = lf("transcript.error.ai_failed", errorMessage) }
    }

    // MARK: - Actions

    private func copyMarkdownTranscript(_ result: ThreadBilingualTranscriptResult) {
        let markdown = ThreadBilingualTranscriptEngine.renderMarkdownTranscript(result, showOriginal: showOriginal, localeCode: uiLocaleCode)
        let msg = l("transcript.toast.copied_markdown")
        store.copyWithToast(value: markdown, label: msg)
        showFeedback(msg)
    }

    private func insertSummaryIntoReply(_ result: ThreadBilingualTranscriptResult) {
        let seed = ThreadBilingualTranscriptEngine.buildReplySeed(result, localeCode: uiLocaleCode)
        store.showActionToast(l("transcript.toast.inserted_reply"))
        dismiss()
        onOpenReplyWithSummary(seed)
    }

    private func showFeedback(_ text: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = text }
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = nil }
        }
    }
}
