import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Modal Plume Atelier Studio for extracting competing email/thread proposals into a live
/// weighted bilingual decision matrix, detecting missing-info gaps, and drafting replies.
@MainActor
package struct ReaderDecisionMatrixStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case matrix
        case gaps
        case reply

        var id: String { rawValue }
    }

    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var weights: DecisionWeightProfile = .preset(.balanced)
    @State private var report: ReaderDecisionMatrixReport? = nil
    @State private var selectedTab: StudioTab = .matrix
    @State private var selectedOptionId: String? = nil
    @State private var selectedGapIds: Set<String> = []
    @State private var replyMode: DecisionReplyMode = .announceDecision
    @State private var replyFormat: DecisionReplyFormat = .bilingualParallel
    @State private var hydratedBodies: [String: String] = [:]
    @State private var isAnalyzing: Bool = false
    @State private var warningMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State private var lastBootstrappedKey: String? = nil

    private var cache: ReaderDecisionMatrixCache { .shared }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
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
        ReaderDecisionMatrixL10n.string(key, localeCode: uiLocaleCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderDecisionMatrixL10n.string(key, localeCode: uiLocaleCode)
        return String(format: template, locale: Locale(identifier: uiLocaleCode), arguments: args)
    }

    private var rankedOptions: [DecisionRankedOption] {
        guard let report else { return [] }
        return ReaderDecisionMatrixEngine.rankOptions(report: report, weights: weights)
    }

    private var replyDraft: (subject: String, body: String) {
        guard let report else { return ("", "") }
        return ReaderDecisionMatrixEngine.buildReplyDraft(
            report: report,
            ranked: rankedOptions,
            selectedOptionId: selectedOptionId,
            selectedGapIds: selectedGapIds,
            mode: replyMode,
            format: replyFormat,
            detail: detail,
            localeCode: uiLocaleCode
        )
    }

    private var currentCacheKey: String {
        cache.cacheKey(
            messageId: detail.summary.id,
            threadCount: max(1, store.threadMessages.count),
            targetLanguageCode: targetLanguage.rawValue,
            uiLocaleCode: uiLocaleCode
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)
            statusBanners
            mainBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(minWidth: 780, idealWidth: 880, minHeight: 580, idealHeight: 680)
        .background(palette.canvasDetail)
        .onExitCommand {
            aiTask?.cancel()
            aiTask = nil
            dismiss()
        }
        .onAppear {
            if lastBootstrappedKey != currentCacheKey {
                lastBootstrappedKey = currentCacheKey
                bootstrapMatrix(forceLiveAi: false)
            }
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "scale.3d")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("decision_matrix.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let report {
                        modeBadge(for: report)
                    }
                    if isAiEnabled && !isCloudBlockedByPrivacy && !isDemoActive {
                        endpointBadge
                    }
                }
                Text(l("decision_matrix.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report {
                PlumeSubtlePillButton(
                    title: l("decision_matrix.action.copy_markdown"),
                    systemImage: "tablecells",
                    horizontalPadding: 10,
                    isDisabled: rankedOptions.isEmpty
                ) {
                    copyMarkdownMatrix(report)
                }
            }

            PlumeSubtlePillButton(
                title: l(
                    isAnalyzing
                        ? "decision_matrix.action.analyzing"
                        : (report?.sourceMode == .liveAi ? "decision_matrix.action.refresh" : "decision_matrix.action.analyze")
                ),
                systemImage: "sparkles",
                prominentTint: palette.accentAi,
                horizontalPadding: 11,
                isLoading: isAnalyzing,
                isDisabled: isCloudBlockedByPrivacy
            ) {
                bootstrapMatrix(forceLiveAi: true)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("decision_matrix.sheet.close"),
                accessibilityLabelText: l("decision_matrix.sheet.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                tabButton(.matrix, title: l("decision_matrix.tab.matrix"), icon: "square.grid.2x2")
                tabButton(
                    .gaps,
                    title: lf("decision_matrix.tab.gaps", Int64(report?.missingGaps.count ?? 0)),
                    icon: "exclamationmark.triangle"
                )
                tabButton(.reply, title: l("decision_matrix.tab.reply"), icon: "arrowshape.turn.up.left")
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report {
                Text(lf("decision_matrix.lang.detected_source", TranslationTargetLanguage.from(code: report.detectedSourceLanguage).nativeName))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceSubtle))
            }

            compactMenuPill(
                title: "\(l("decision_matrix.lang.target")): \(targetLanguage.nativeName)",
                systemImage: "globe"
            ) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        targetLanguage = lang
                        bootstrapMatrix(forceLiveAi: false)
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func tabButton(_ tab: StudioTab, title: String, icon: String) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedTab = tab
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    private func modeBadge(for report: ReaderDecisionMatrixReport) -> some View {
        let fg = report.sourceMode == .liveAi ? palette.accentAi : palette.accentPrimary
        let bg = report.sourceMode == .liveAi ? palette.accentAiSoft : palette.accentPrimarySoft
        return pillTag(text: report.sourceMode.localizedBadge(localeCode: uiLocaleCode), fg: fg, bg: bg)
    }

    private var endpointBadge: some View {
        let key = isLocalEndpoint ? "decision_matrix.badge.local_endpoint" : "decision_matrix.badge.cloud_endpoint"
        let fg = isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary
        let bg = isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
        return pillTag(text: lf(key, endpointHost), fg: fg, bg: bg)
    }

    private func pillTag(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    // MARK: - Banners

    @ViewBuilder
    private var statusBanners: some View {
        if isDemoActive && !isAiEnabled {
            bannerStrip(icon: "sparkles", tint: palette.accentAi, background: palette.accentAiSoft.opacity(0.6), text: l("decision_matrix.banner.demo"))
        } else if isCloudBlockedByPrivacy {
            bannerStrip(icon: "lock.shield.fill", tint: palette.accentWarning, background: palette.accentWarningSoft, text: lf("decision_matrix.banner.cloud_blocked", endpointHost), showSettingsButton: true)
        } else if !isAiEnabled && !isDemoActive {
            bannerStrip(icon: "sparkles", tint: palette.accentAi, background: palette.accentAiSoft.opacity(0.6), text: l("decision_matrix.banner.ai_disabled"), showSettingsButton: true)
        } else if isAiEnabled && !isDemoActive {
            let noticeKey = isLocalEndpoint ? "decision_matrix.banner.local_notice" : "decision_matrix.banner.cloud_notice"
            bannerStrip(
                icon: isLocalEndpoint ? "checkmark.shield.fill" : "icloud.and.arrow.up",
                tint: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                background: (isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft).opacity(0.55),
                text: lf(noticeKey, endpointHost)
            )
        }

        if let warningMessage {
            bannerStrip(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, background: palette.accentWarningSoft, text: warningMessage)
        }
    }

    private func bannerStrip(
        icon: String,
        tint: Color,
        background: Color,
        text: String,
        showSettingsButton: Bool = false
    ) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
            if showSettingsButton {
                PlumeSubtlePillButton(
                    title: l("decision_matrix.banner.settings"),
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 9
                ) {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(background)
    }

    // MARK: - Main Body

    @ViewBuilder
    private var mainBody: some View {
        if isAnalyzing && report == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("decision_matrix.loading.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("decision_matrix.loading.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    DecisionMatrixWeightControlsCard(weights: $weights, localeCode: uiLocaleCode)

                    switch selectedTab {
                    case .matrix:
                        DecisionMatrixExecutiveCard(
                            report: report,
                            ranked: rankedOptions,
                            localeCode: uiLocaleCode
                        )

                        ForEach(rankedOptions) { item in
                            DecisionOptionScorecardView(
                                rankedOption: item,
                                isSelectedForReply: selectedOptionId == item.option.id,
                                localeCode: uiLocaleCode
                            ) {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    selectedOptionId = item.option.id
                                }
                            }
                        }

                        DecisionBilingualComparisonGridCard(
                            ranked: rankedOptions,
                            weights: weights,
                            localeCode: uiLocaleCode
                        )

                    case .gaps:
                        DecisionMissingGapsCard(
                            gaps: report.missingGaps,
                            selectedGapIds: $selectedGapIds,
                            localeCode: uiLocaleCode
                        )

                    case .reply:
                        replyStudioCard(report)
                    }
                }
                .padding(PlumeMetrics.space5)
            }
        }
    }

    private func replyStudioCard(_ report: ReaderDecisionMatrixReport) -> some View {
        let draft = replyDraft
        let chosen = rankedOptions.first(where: { $0.option.id == selectedOptionId }) ?? rankedOptions.first
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("decision_matrix.reply.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("decision_matrix.reply.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }

                HStack(spacing: PlumeMetrics.space3) {
                    Picker("", selection: $replyMode) {
                        ForEach(DecisionReplyMode.allCases) { mode in
                            Text(mode.localizedTitle(localeCode: uiLocaleCode)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 280)

                    Picker("", selection: $replyFormat) {
                        ForEach(DecisionReplyFormat.allCases) { fmt in
                            Text(fmt.localizedTitle(localeCode: uiLocaleCode)).tag(fmt)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)

                    Spacer()

                    if replyMode == .announceDecision, let chosen {
                        pillTag(
                            text: lf("decision_matrix.reply.target_option", chosen.option.localizedName),
                            fg: palette.accentSuccess,
                            bg: palette.accentSuccessSoft
                        )
                    } else if replyMode == .requestClarifications {
                        let count = selectedGapIds.isEmpty ? report.missingGaps.count : selectedGapIds.count
                        pillTag(
                            text: lf("decision_matrix.reply.gaps_included", Int64(count)),
                            fg: palette.accentWarning,
                            bg: palette.accentWarningSoft
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("decision_matrix.reply.subject_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    Text(draft.subject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("decision_matrix.reply.body_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    Text(draft.body)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
            } else {
                Text(l("decision_matrix.footer.hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if report != nil {
                compactMenuPill(
                    title: replyMode.localizedTitle(localeCode: uiLocaleCode),
                    systemImage: replyMode.sfSymbol
                ) {
                    ForEach(DecisionReplyMode.allCases) { mode in
                        Button {
                            replyMode = mode
                        } label: {
                            HStack {
                                Text(mode.localizedTitle(localeCode: uiLocaleCode))
                                if mode == replyMode { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }

                compactMenuPill(
                    title: replyFormat.localizedTitle(localeCode: uiLocaleCode),
                    systemImage: "globe"
                ) {
                    ForEach(DecisionReplyFormat.allCases) { fmt in
                        Button {
                            replyFormat = fmt
                        } label: {
                            HStack {
                                Text(fmt.localizedTitle(localeCode: uiLocaleCode))
                                if fmt == replyFormat { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }

                PlumeSubtlePillButton(
                    title: l("decision_matrix.action.draft_compose"),
                    systemImage: "square.and.pencil",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 12,
                    isDisabled: replyDraft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    openDraftInCompose()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 10)
        .background(palette.surfaceCard)
    }

    private func compactMenuPill<Items: View>(
        title: String,
        systemImage: String,
        @ViewBuilder items: () -> Items
    ) -> some View {
        Menu {
            items()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Execution & Actions

    private func bootstrapMatrix(forceLiveAi: Bool) {
        aiTask?.cancel()
        warningMessage = nil
        let key = currentCacheKey
        lastBootstrappedKey = key

        if !forceLiveAi, let cached = cache.report(forKey: key) {
            applyReport(cached)
            isAnalyzing = false
            return
        }

        let demoFallback = ReaderDecisionMatrixEngine.makeDemoReport(
            detail: detail,
            targetLanguage: targetLanguage,
            localeCode: uiLocaleCode
        )

        if (isDemoActive && !forceLiveAi) || !isAiEnabled || isCloudBlockedByPrivacy {
            cache.store(demoFallback, forKey: key)
            applyReport(demoFallback)
            isAnalyzing = false
            return
        }

        if report == nil {
            applyReport(demoFallback)
        }
        runLiveAiAnalysis(cacheKey: key, fallback: demoFallback)
    }

    private func runLiveAiAnalysis(cacheKey: String, fallback: ReaderDecisionMatrixReport) {
        let activeDetail = detail
        let threadList = store.threadMessages
        let chosenTarget = targetLanguage
        let uiLocale = uiLocaleCode
        let demoOn = isDemoActive
        let client = store.client

        isAnalyzing = true
        aiTask = Task {
            var bodies = hydratedBodies
            bodies[activeDetail.summary.id] = activeDetail.textBody
            let ordered = ThreadTimelineHelper.orderedChronologically(
                threadList.isEmpty ? [activeDetail.summary] : threadList
            )
            for msg in ordered.suffix(ReaderDecisionMatrixEngine.maxThreadMessages) where bodies[msg.id] == nil {
                if Task.isCancelled { return }
                if let fetched = try? await client.readMessage(id: msg.id, allowRemote: false) {
                    bodies[msg.id] = fetched.textBody
                }
            }
            guard !Task.isCancelled else { return }
            hydratedBodies = bodies

            let corpus = ReaderDecisionMatrixEngine.buildCorpusDigest(
                detail: activeDetail,
                threadMessages: threadList,
                messageBodiesById: bodies
            )
            let glossaryMatch = ReaderDecisionMatrixEngine.matchedGlossaryParams(
                for: corpus,
                isDemo: demoOn,
                localeCode: uiLocale
            )
            let promptPair = ReaderDecisionMatrixEngine.buildPrompt(
                detail: activeDetail,
                threadMessages: threadList,
                messageBodiesById: bodies,
                targetLanguage: chosenTarget,
                localeCode: uiLocale,
                glossaryEntries: glossaryMatch.entries
            )

            do {
                let res = try await client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "analysis",
                    outputLanguage: chosenTarget.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryMatch.params
                )
                guard !Task.isCancelled else { return }

                if let parsed = ReaderDecisionMatrixEngine.parseReport(
                    rawJson: res.text,
                    targetLanguage: chosenTarget,
                    sourceMode: .liveAi
                ) {
                    cache.store(parsed, forKey: cacheKey)
                    applyReport(parsed)
                    isAnalyzing = false
                } else {
                    handleAiFailure(message: "Invalid JSON", fallback: fallback, demoOn: demoOn, cacheKey: cacheKey, uiLocale: uiLocale)
                }
            } catch {
                guard !Task.isCancelled else { return }
                handleAiFailure(message: error.localizedDescription, fallback: fallback, demoOn: demoOn, cacheKey: cacheKey, uiLocale: uiLocale)
            }
        }
    }

    private func handleAiFailure(
        message: String,
        fallback: ReaderDecisionMatrixReport,
        demoOn: Bool,
        cacheKey: String,
        uiLocale: String
    ) {
        cache.store(fallback, forKey: cacheKey)
        applyReport(fallback)
        isAnalyzing = false
        if !demoOn {
            warningMessage = ReaderDecisionMatrixL10n.format("decision_matrix.banner.ai_failed", localeCode: uiLocale, message)
        }
    }

    private func applyReport(_ newReport: ReaderDecisionMatrixReport) {
        report = newReport
        let initialRanked = ReaderDecisionMatrixEngine.rankOptions(report: newReport, weights: weights)
        selectedOptionId = initialRanked.first?.option.id ?? newReport.options.first?.id
        selectedGapIds = Set(newReport.missingGaps.map(\.id))
    }

    private func copyMarkdownMatrix(_ report: ReaderDecisionMatrixReport) {
        let md = ReaderDecisionMatrixEngine.buildMarkdownTable(
            report: report,
            ranked: rankedOptions,
            weights: weights,
            localeCode: uiLocaleCode
        )
        let msg = l("decision_matrix.toast.copied_markdown")
        store.copyWithToast(value: md, label: msg)
        showFeedback(msg)
    }

    private func openDraftInCompose() {
        let draft = replyDraft
        let trimmedBody = draft.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return }
        store.prepareReply(detail: detail, replyAll: false)
        if !draft.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.composeState.subject = draft.subject
        }
        store.composeState.body = ReplyTemplateRenderer.insertRendered(
            trimmedBody,
            into: store.composeState.body
        )
        store.showActionToast(l("decision_matrix.toast.opened_compose"))
        dismiss()
        onOpenCompose()
    }

    private func showFeedback(_ text: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = text
        }
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }
}
