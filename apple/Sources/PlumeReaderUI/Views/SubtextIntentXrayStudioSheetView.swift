import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Atelier macOS sheet rendering the 5-layer Cross-Language Subtext, Cultural Pragmatics
/// & Hidden Intent X-Ray Studio with live AI analysis, heuristic/`--demo` fallback, and
/// one-click reply pre-fill into Compose.
package struct SubtextIntentXrayStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var outputLanguage: TranslationTargetLanguage
    @State private var report: SubtextIntentXrayReport? = nil
    @State private var isAnalyzing: Bool = false
    @State private var warningMessage: String? = nil
    @State private var selectedBlueprintIndex: Int = 0
    @State private var showBackTranslation: Bool = true
    @State private var analysisTask: Task<Void, Never>? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State private var lastBootstrappedMessageId: String? = nil

    private var cache: SubtextIntentXrayCache { .shared }
    private var glossaryStore: TranslationGlossaryStore { .shared }

    package init(store: AppStore, detail: MessageDetail, onOpenCompose: @escaping () -> Void) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
        _outputLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
    }

    private var uiLocaleCode: String { store.effectiveLocaleCode }
    private var outputLocaleCode: String { outputLanguage.rawValue }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        SubtextIntentXrayL10n.string(key, localeCode: uiLocaleCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = SubtextIntentXrayL10n.string(key, localeCode: uiLocaleCode)
        return String(format: template, locale: Locale(identifier: uiLocaleCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isDemoActive && !isAiEnabled {
                bannerStrip(icon: "sparkles", tint: palette.accentAi, background: palette.accentAiSoft.opacity(0.65), text: l("xray.demo.banner"))
            } else if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
            }

            if let warningMessage {
                bannerStrip(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, background: palette.accentWarningSoft, text: warningMessage)
            }

            mainContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(minWidth: 780, idealWidth: 880, minHeight: 580, idealHeight: 680)
        .background(palette.canvasDetail)
        .onAppear {
            glossaryStore.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: uiLocaleCode)
            if lastBootstrappedMessageId != detail.summary.id {
                lastBootstrappedMessageId = detail.summary.id
                loadOrRunAnalysis(forceRefresh: false)
            }
        }
        .onDisappear {
            analysisTask?.cancel(); analysisTask = nil
            feedbackResetTask?.cancel(); feedbackResetTask = nil
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "waveform.and.magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(l("xray.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if let report {
                        sourceBadge(for: report)
                        pillTag(text: lf("xray.meta.source_lang", report.detectedSourceLanguage), foreground: palette.inkSecondary, background: palette.surfaceSubtle)
                        pillTag(text: report.culturalNormLabel, foreground: palette.accentPrimary, background: palette.accentPrimarySoft)
                    }
                }
                Text(l("xray.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            outputLanguageMenu

            PlumeSubtlePillButton(
                title: l(isAnalyzing ? "xray.action.analyzing" : "xray.action.reanalyze"),
                systemImage: "arrow.clockwise",
                isLoading: isAnalyzing
            ) { loadOrRunAnalysis(forceRefresh: true) }

            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("xray.sheet.close"), accessibilityLabelText: l("xray.sheet.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func sourceBadge(for report: SubtextIntentXrayReport) -> some View {
        let (key, fg, bg): (String, Color, Color) = if report.isAiGenerated {
            ("xray.badge.ai", palette.accentAi, palette.accentAiSoft)
        } else if isDemoActive {
            ("xray.badge.demo", palette.accentPrimary, palette.accentPrimarySoft)
        } else {
            ("xray.badge.heuristic", palette.accentOtp, palette.accentOtpSoft)
        }
        return pillTag(text: l(key), foreground: fg, background: bg)
    }

    private func pillTag(text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
            .foregroundStyle(foreground)
            .padding(.horizontal, 7.5).padding(.vertical, 2)
            .background(Capsule().fill(background))
            .lineLimit(1)
    }

    private var outputLanguageMenu: some View {
        let supported: [TranslationTargetLanguage] = [.zhHans, .en, .ja, .de, .fr, .ko, .es]
        return Menu {
            ForEach(supported) { lang in
                Button {
                    outputLanguage = lang
                    loadOrRunAnalysis(forceRefresh: false)
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == outputLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11, weight: .semibold))
                Text("\(l("xray.lang.output")): \(outputLanguage.nativeName)")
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
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("xray.ai_disabled.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
            PlumeSubtlePillButton(
                title: l("xray.ai_disabled.settings"), prominentTint: palette.accentPrimary, horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 8)
        .background(palette.accentAiSoft.opacity(0.65))
    }

    private func bannerStrip(icon: String, tint: Color, background: Color, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7)
        .background(background)
    }

    // MARK: - Main Content

    @ViewBuilder
    private var mainContent: some View {
        if isAnalyzing && report == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("xray.loading.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("xray.loading.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 420)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    heroVerdictCard(report)
                    if !report.signals.isEmpty {
                        SubtextIntentXraySignalsSectionView(signals: report.signals, localeCode: uiLocaleCode)
                    }
                    asksAndTrapsRow(report)
                    if !report.replyBlueprints.isEmpty {
                        replyBlueprintsSection(report)
                    }
                }
                .padding(PlumeMetrics.space5)
            }
        } else {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "waveform.and.magnifyingglass").font(.system(size: 28)).foregroundStyle(palette.inkTertiary)
                Text(l("xray.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("xray.empty.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 420)
                PlumeSubtlePillButton(
                    title: l("xray.action.analyze"), systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 14
                ) { loadOrRunAnalysis(forceRefresh: true) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space5)
        }
    }

    // MARK: - Hero Verdict Card

    private func heroVerdictCard(_ report: SubtextIntentXrayReport) -> some View {
        let toneTint = color(for: report.tone)
        let urgencyTint = color(forUrgency: report.urgencyScore)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(top: PlumeMetrics.space4, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space4),
            elevation: .card,
            accentBarColor: toneTint
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("xray.hero.tone_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                        HStack(spacing: 5) {
                            Image(systemName: report.tone.sfSymbol).font(.system(size: 11.5, weight: .semibold))
                            Text(report.tone.localizedTitle(localeCode: uiLocaleCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                        .foregroundStyle(toneTint)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(toneTint.opacity(palette.isDark ? 0.22 : 0.13)))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("xray.hero.directness_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                        HStack(spacing: 5) {
                            Image(systemName: report.directness.sfSymbol).font(.system(size: 11.5, weight: .semibold))
                            Text(report.directness.localizedTitle(localeCode: uiLocaleCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .help(report.directness.localizedSubtitle(localeCode: uiLocaleCode))
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(l("xray.hero.urgency_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                            Text("\(report.urgencyScore)/100 · \(urgencyLabel(for: report.urgencyScore))")
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(urgencyTint)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.surfaceSubtle)
                                Capsule().fill(urgencyTint)
                                    .frame(width: max(8, geo.size.width * CGFloat(report.urgencyScore) / 100.0))
                            }
                        }
                        .frame(width: 190, height: 6)
                    }
                }

                Divider().overlay(palette.borderSubtle)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("xray.hero.verdict_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                    Text(report.executiveVerdict)
                        .plumeFont(PlumeTypography.body).fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                }
            }
        }
    }

    // MARK: - Hidden Asks & Misreading Traps

    private func asksAndTrapsRow(_ report: SubtextIntentXrayReport) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            PlumeGlassCard(elevation: .card) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 6) {
                        Image(systemName: "checklist").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(l("xray.section.hidden_asks.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    }
                    if report.hiddenAsks.isEmpty {
                        Text(l("xray.section.hidden_asks.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    } else {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                            ForEach(Array(report.hiddenAsks.enumerated()), id: \.offset) { idx, ask in
                                HStack(alignment: .top, spacing: 8) {
                                    Text("\(idx + 1)")
                                        .plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.accentPrimary)
                                        .frame(width: 18, height: 18).background(Circle().fill(palette.accentPrimarySoft))
                                    Text(ask).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)

            PlumeGlassCard(elevation: .card) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.bubble").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentWarning)
                        Text(l("xray.section.traps.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    }
                    if report.misreadingTraps.isEmpty {
                        Text(l("xray.section.traps.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    } else {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                            ForEach(report.misreadingTraps) { trap in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(trap.trapTitle).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.accentWarning)
                                    Text("\(l("xray.section.traps.why_misread")): \(trap.whyMisread)")
                                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                                    Text("\(l("xray.section.traps.reality_check")): \(trap.realityCheck)")
                                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                                }
                                .padding(PlumeMetrics.space2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Calibrated Cross-Language Replies

    private func replyBlueprintsSection(_ report: SubtextIntentXrayReport) -> some View {
        let clampedIdx = min(max(selectedBlueprintIndex, 0), max(0, report.replyBlueprints.count - 1))
        let active = report.replyBlueprints[clampedIdx]

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "arrowshape.turn.up.left.2.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                Text(l("xray.section.replies.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Spacer()
            }
            Text(l("xray.section.replies.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            HStack(spacing: PlumeMetrics.space2) {
                ForEach(Array(report.replyBlueprints.enumerated()), id: \.element.id) { idx, item in
                    let isSelected = idx == clampedIdx
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { selectedBlueprintIndex = idx }
                    } label: {
                        HStack(spacing: 6) {
                            Text("\(idx + 1).").plumeFont(PlumeTypography.badgeCount)
                            Text(item.strategyTitle).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium).lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
                Spacer()
            }

            PlumeGlassCard(elevation: .card, accentBarColor: palette.accentSuccess) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    HStack(spacing: 8) {
                        Text(active.strategyTitle).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                        pillTag(text: active.toneTag, foreground: palette.accentSuccess, background: palette.accentSuccessSoft)
                        pillTag(text: lf("xray.reply.target_draft", active.targetLanguageCode), foreground: palette.accentPrimary, background: palette.accentPrimarySoft)
                        Spacer()
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBackTranslation.toggle() }
                        } label: {
                            Text(l(showBackTranslation ? "xray.reply.hide_back_translation" : "xray.reply.show_back_translation"))
                                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentPrimary)
                        }
                        .buttonStyle(.plain)
                    }

                    Text(active.targetReplyBody.trimmingCharacters(in: .whitespacesAndNewlines))
                        .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                    if showBackTranslation {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l("xray.reply.back_translation")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                            Text(active.nativeBackTranslation).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        }
                        .padding(PlumeMetrics.space2).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft.opacity(0.45)))
                    }

                    HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                        Image(systemName: "lightbulb.fill").font(.system(size: 11)).foregroundStyle(palette.accentStar)
                        Text("\(l("xray.reply.why_works")): \(active.whyItWorks)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        Spacer()
                    }

                    HStack(spacing: PlumeMetrics.space2) {
                        Spacer()
                        PlumeSubtlePillButton(title: l("xray.reply.copy"), systemImage: "doc.on.doc", horizontalPadding: 11) {
                            copyReply(active.targetReplyBody)
                        }
                        PlumeSubtlePillButton(
                            title: l("xray.reply.open_compose"), systemImage: "square.and.pencil", prominentTint: palette.accentAi, horizontalPadding: 13
                        ) { openInCompose(active) }
                    }
                }
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                }
            } else {
                Text(lf("xray.footer.glossary_active", Int64(glossaryStore.enabledCount)))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
            Spacer()
            if let report {
                let timeStr = report.generatedAt.formatted(
                    Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: uiLocaleCode))
                )
                Text(lf("xray.footer.generated_at", timeStr))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    // MARK: - Execution & Actions

    private func loadOrRunAnalysis(forceRefresh: Bool) {
        analysisTask?.cancel()
        warningMessage = nil
        selectedBlueprintIndex = 0

        let targetDetail = detail
        let outLocale = outputLocaleCode
        let aiLangCode = outputLanguage.aiLanguageCode
        let demoOn = isDemoActive
        let aiOn = isAiEnabled
        let locale = uiLocaleCode

        if !forceRefresh,
           let cached = cache.report(forMessageId: targetDetail.summary.id, outputLocaleCode: outLocale) {
            report = cached
            isAnalyzing = false
            return
        }

        let plainBody = SubtextIntentXrayEngine.extractPlainBody(from: targetDetail)
        let subject = targetDetail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if plainBody.isEmpty && subject.isEmpty {
            warningMessage = l("xray.error.empty_email")
            isAnalyzing = false
            return
        }

        if !aiOn {
            let fallback = SubtextIntentXrayEngine.heuristicFallbackReport(for: targetDetail, outputLocaleCode: outLocale, isDemo: demoOn)
            cache.store(fallback)
            report = fallback
            isAnalyzing = false
            return
        }

        isAnalyzing = true
        let glossaryEntries = glossaryStore.enabledEntries
        let glossaryParams = glossaryStore.rpcGlossaryParams
        let client = store.client

        analysisTask = Task {
            do {
                let prompts = SubtextIntentXrayEngine.buildPrompt(for: targetDetail, outputLocaleCode: outLocale, glossary: glossaryEntries)
                let res = try await client.aiCompleteText(
                    system: prompts.system, prompt: prompts.user, scenario: "analysis",
                    outputLanguage: aiLangCode, responseFormat: "json", glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }

                if let parsed = SubtextIntentXrayEngine.parseAiResponse(res.text, messageId: targetDetail.summary.id, outputLocaleCode: outLocale) {
                    cache.store(parsed)
                    report = parsed
                    isAnalyzing = false
                } else {
                    applyFallback(for: targetDetail, outLocale: outLocale, isDemo: demoOn, warning: demoOn ? nil : SubtextIntentXrayL10n.format("xray.error.failed", localeCode: locale, "Invalid JSON"))
                }
            } catch {
                guard !Task.isCancelled else { return }
                applyFallback(for: targetDetail, outLocale: outLocale, isDemo: demoOn, warning: demoOn ? nil : SubtextIntentXrayL10n.format("xray.error.failed", localeCode: locale, error.localizedDescription))
            }
        }
    }

    private func applyFallback(for targetDetail: MessageDetail, outLocale: String, isDemo: Bool, warning: String?) {
        let fallback = SubtextIntentXrayEngine.heuristicFallbackReport(for: targetDetail, outputLocaleCode: outLocale, isDemo: isDemo)
        cache.store(fallback)
        report = fallback
        isAnalyzing = false
        warningMessage = warning
    }

    private func copyReply(_ body: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(body.trimmingCharacters(in: .whitespacesAndNewlines), forType: .string)
        let msg = l("xray.toast.copied_reply")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func openInCompose(_ blueprint: SubtextReplyBlueprint) {
        let trimmed = blueprint.targetReplyBody.trimmingCharacters(in: .whitespacesAndNewlines)
        store.prepareReply(detail: detail, replyAll: false)
        store.composeState.body = ReplyTemplateRenderer.insertRendered(trimmed, into: store.composeState.body)
        store.showActionToast(l("xray.toast.opened_compose"))
        dismiss()
        onOpenCompose()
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

    private func color(for tone: SubtextToneCategory) -> Color {
        switch tone {
        case .calmConstructive: palette.accentPrimary
        case .warmCollaborative: palette.accentSuccess
        case .guardedCautious: palette.accentAi
        case .firmEscalating: palette.accentWarning
        case .politeDecline, .urgentBlunt: palette.accentDanger
        }
    }

    private func color(forUrgency score: Int) -> Color {
        if score >= 80 { return palette.accentDanger }
        if score >= 60 { return palette.accentWarning }
        if score >= 35 { return palette.accentPrimary }
        return palette.accentSuccess
    }

    private func urgencyLabel(for score: Int) -> String {
        if score >= 80 { return l("xray.urgency.critical") }
        if score >= 60 { return l("xray.urgency.high") }
        if score >= 35 { return l("xray.urgency.moderate") }
        return l("xray.urgency.low")
    }
}
