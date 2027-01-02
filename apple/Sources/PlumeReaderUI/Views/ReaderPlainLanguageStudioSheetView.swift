import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Modal Plume Atelier Studio (`760×660`) for 4-tier bilingual plain-language simplification,
/// Zero-Fact-Loss verification, learner vocabulary glossary locking, and draft brief handoff.
@MainActor
package struct ReaderPlainLanguageStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenComposeWithBrief: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTier: ReaderReadingLevelTier = .executive30s
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var report: ReaderPlainLanguageReport? = nil
    @State private var isGenerating: Bool = false
    @State private var warningMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var hasBootstrapped: Bool = false

    private var cache: ReaderPlainLanguageCache { .shared }
    private var glossaryStore: TranslationGlossaryStore { .shared }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenComposeWithBrief: @escaping (String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenComposeWithBrief = onOpenComposeWithBrief
        let initialTarget = TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
        _targetLanguage = State(initialValue: initialTarget)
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
        ReaderPlainLanguageL10n.string(key, localeCode: uiLocaleCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderPlainLanguageL10n.string(key, localeCode: uiLocaleCode)
        return String(format: template, locale: Locale(identifier: uiLocaleCode), arguments: args)
    }

    private func isLockedInGlossary(_ item: ReaderLearnerVocabItem) -> Bool {
        let trimmed = item.term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return glossaryStore.entries.contains {
            $0.isEnabled &&
                $0.source.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            if isCloudBlockedByPrivacy {
                privacyBlockedBanner
                Divider().overlay(palette.borderSubtle)
            } else if isDemoActive && !isAiEnabled {
                bannerStrip(
                    icon: "sparkles",
                    tint: palette.accentAi,
                    background: palette.accentAiSoft.opacity(0.65),
                    text: l("plain.banner.demo")
                )
                Divider().overlay(palette.borderSubtle)
            } else if !isAiEnabled {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            if let warningMessage {
                bannerStrip(
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft.opacity(0.75),
                    text: warningMessage
                )
                Divider().overlay(palette.borderSubtle)
            }

            if let report {
                mainScrollContent(report)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer()
            }

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(minWidth: 700, minHeight: 560)
        .frame(width: 760, height: 660)
        .background(palette.canvasDetail)
        .onAppear {
            glossaryStore.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: uiLocaleCode)
            if !hasBootstrapped {
                hasBootstrapped = true
                loadReport(forceRefresh: false)
            }
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
            feedbackTask?.cancel()
            feedbackTask = nil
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
                Image(systemName: "text.badge.star")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("plain.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let report {
                        originBadge(for: report.origin)
                    }
                    glossaryStatusBadge
                }
                Text(l("plain.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isAiEnabled {
                PlumeSubtlePillButton(
                    title: isGenerating
                        ? l("plain.sheet.running_ai")
                        : (report?.origin == .ai ? l("plain.sheet.regenerate") : l("plain.sheet.run_ai")),
                    systemImage: "sparkles",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 11,
                    isLoading: isGenerating,
                    isDisabled: isCloudBlockedByPrivacy
                ) {
                    loadReport(forceRefresh: true)
                }
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("plain.sheet.close"),
                accessibilityLabelText: l("plain.sheet.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func originBadge(for origin: ReaderPlainLanguageOrigin) -> some View {
        let title: String
        let tint: Color
        let bg: Color
        switch origin {
        case .ai:
            title = l("plain.origin.ai")
            tint = palette.accentSuccess
            bg = palette.accentSuccessSoft
        case .demo:
            title = l("plain.origin.demo")
            tint = palette.accentAi
            bg = palette.accentAiSoft
        case .local:
            title = l("plain.origin.local")
            tint = palette.accentPrimary
            bg = palette.accentPrimarySoft
        }
        return Text(title)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private var glossaryStatusBadge: some View {
        let count = glossaryStore.enabledCount
        let label = count > 0
            ? lf("plain.sheet.glossary_badge", Int64(count))
            : l("plain.sheet.glossary_empty")
        return HStack(spacing: 4) {
            Image(systemName: "character.book.closed")
                .font(.system(size: 10, weight: .semibold))
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(count > 0 ? palette.accentPrimary : palette.inkTertiary)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(
            Capsule().fill(count > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle)
        )
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ReaderReadingLevelTier.allCases) { tier in
                        let isSelected = selectedTier == tier
                        Button {
                            guard selectedTier != tier else { return }
                            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                                selectedTier = tier
                            }
                            loadReport(forceRefresh: false)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: tier.sfSymbol)
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(tier.localizedTitle(localeCode: uiLocaleCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(isSelected ? palette.accentPrimary : palette.surfaceCard)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isSelected ? Color.clear : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .help(tier.localizedSubtitle(localeCode: uiLocaleCode))
                    }
                }
            }

            targetLanguageMenu
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 9)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private var targetLanguageMenu: some View {
        let supported: [TranslationTargetLanguage] = [.zhHans, .en, .ja, .ko, .fr, .de, .es]
        return Menu {
            ForEach(supported) { lang in
                Button {
                    guard targetLanguage != lang else { return }
                    targetLanguage = lang
                    loadReport(forceRefresh: false)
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
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .medium))
                Text(lf("plain.sheet.target_lang", targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Banners

    private var privacyBlockedBanner: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(lf("plain.banner.privacy_blocked", endpointHost))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            PlumeSubtlePillButton(
                title: l("plain.banner.open_settings"),
                systemImage: "gearshape",
                horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .privacy
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 8)
        .background(palette.accentWarningSoft.opacity(0.65))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(l("plain.banner.ai_disabled"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            PlumeSubtlePillButton(
                title: l("plain.banner.open_settings"),
                systemImage: "gearshape",
                horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 8)
        .background(palette.accentWarningSoft.opacity(0.65))
    }

    private func bannerStrip(
        icon: String,
        tint: Color,
        background: Color,
        text: String
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7.5)
        .background(background)
    }

    // MARK: - Main Content

    private func mainScrollContent(_ report: ReaderPlainLanguageReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                ReaderComplexityKpiStripView(
                    metrics: report.metrics,
                    localeCode: uiLocaleCode
                )

                ReaderExecutiveBriefCardView(
                    report: report,
                    localeCode: uiLocaleCode
                )

                ReaderFactLossGuardCardView(
                    factChecks: report.factChecks,
                    localeCode: uiLocaleCode
                )

                if !report.paragraphs.isEmpty {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                        Label(l("plain.para.section"), systemImage: "rectangle.split.2x1")
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkSecondary)

                        LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                            ForEach(report.paragraphs) { pair in
                                ReaderBilingualParagraphCardView(
                                    pair: pair,
                                    localeCode: uiLocaleCode,
                                    onCopySimplified: { copiedPair in
                                        copyParagraph(copiedPair)
                                    }
                                )
                            }
                        }
                    }
                }

                if !report.vocabItems.isEmpty {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        HStack(spacing: 6) {
                            Label(l("plain.vocab.section"), systemImage: "character.book.closed")
                                .plumeFont(PlumeTypography.sectionHeader)
                                .foregroundStyle(palette.inkSecondary)
                            Spacer()
                            Text(l("plain.vocab.subtitle"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                        }

                        LazyVStack(spacing: PlumeMetrics.space2) {
                            ForEach(report.vocabItems) { item in
                                ReaderLearnerVocabCardView(
                                    item: item,
                                    localeCode: uiLocaleCode,
                                    isLockedInGlossary: isLockedInGlossary(item),
                                    onLockToGlossary: { vocabItem in
                                        lockVocabToGlossary(vocabItem)
                                    }
                                )
                            }
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space5)
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            if let feedbackMessage {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                        .lineLimit(1)
                }
            } else if let report {
                Text(
                    lf(
                        "plain.footer.density",
                        Int64(report.metrics.originalTokenCount),
                        Int64(report.paragraphs.count)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            }

            Spacer()

            if let report {
                PlumeSubtlePillButton(
                    title: l("plain.footer.copy_brief"),
                    systemImage: "doc.on.doc",
                    horizontalPadding: 11
                ) {
                    copyMarkdownBrief(report)
                }

                PlumeSubtlePillButton(
                    title: l("plain.footer.open_draft"),
                    systemImage: "square.and.pencil",
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 12
                ) {
                    openDraftWithBrief(report)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard.opacity(0.9))
    }

    // MARK: - Orchestration & Actions

    private func loadReport(forceRefresh: Bool) {
        aiTask?.cancel()
        aiTask = nil
        warningMessage = nil

        let chosenTier = selectedTier
        let chosenLanguage = targetLanguage
        let fingerprint = glossaryStore.glossaryFingerprint
        let locale = uiLocaleCode
        let paragraphs = ReaderPlainLanguageEngine.extractSourceParagraphs(from: detail)

        guard !paragraphs.isEmpty else {
            warningMessage = l("plain.error.empty_email")
            report = ReaderPlainLanguageEngine.buildLocalBaselineReport(
                detail: detail,
                tier: chosenTier,
                targetLanguage: chosenLanguage,
                glossaryFingerprint: fingerprint,
                localeCode: locale
            )
            return
        }

        if !forceRefresh,
           let cached = cache.report(
               forMessageId: detail.summary.id,
               targetLanguage: chosenLanguage,
               tier: chosenTier,
               glossaryFingerprint: fingerprint
           ) {
            report = cached
            isGenerating = false
            return
        }

        let localBaseline = ReaderPlainLanguageEngine.buildLocalBaselineReport(
            detail: detail,
            tier: chosenTier,
            targetLanguage: chosenLanguage,
            glossaryFingerprint: fingerprint,
            localeCode: locale
        )

        if !isAiEnabled || isCloudBlockedByPrivacy {
            let result = isDemoActive
                ? ReaderPlainLanguageEngine.buildDemoReport(
                    detail: detail,
                    paragraphs: paragraphs,
                    tier: chosenTier,
                    targetLanguage: chosenLanguage,
                    glossaryFingerprint: fingerprint,
                    localeCode: locale
                )
                : localBaseline
            cache.store(result)
            report = result
            isGenerating = false
            return
        }

        if report == nil {
            report = isDemoActive
                ? ReaderPlainLanguageEngine.buildDemoReport(
                    detail: detail,
                    paragraphs: paragraphs,
                    tier: chosenTier,
                    targetLanguage: chosenLanguage,
                    glossaryFingerprint: fingerprint,
                    localeCode: locale
                )
                : localBaseline
        }

        isGenerating = true
        let activeDetail = detail
        let client = store.client
        let glossaryParams = glossaryStore.rpcGlossaryParams
        let modelLabel = store.settings.ai.model.isEmpty ? "AI" : store.settings.ai.model
        let demoOn = isDemoActive

        let promptPair = ReaderPlainLanguageEngine.buildPrompt(
            detail: activeDetail,
            paragraphs: paragraphs,
            tier: chosenTier,
            targetLanguage: chosenLanguage,
            uiLocale: locale,
            glossary: glossaryParams
        )

        aiTask = Task {
            do {
                let res = try await client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "translation",
                    outputLanguage: chosenLanguage.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }

                if let parsed = ReaderPlainLanguageEngine.parseAiResponse(
                    res.text,
                    detail: activeDetail,
                    paragraphs: paragraphs,
                    tier: chosenTier,
                    targetLanguage: chosenLanguage,
                    glossaryFingerprint: fingerprint,
                    modelLabel: modelLabel
                ) {
                    cache.store(parsed)
                    report = parsed
                    isGenerating = false
                } else {
                    applyFallback(
                        baseline: demoOn
                            ? ReaderPlainLanguageEngine.buildDemoReport(
                                detail: activeDetail,
                                paragraphs: paragraphs,
                                tier: chosenTier,
                                targetLanguage: chosenLanguage,
                                glossaryFingerprint: fingerprint,
                                localeCode: locale
                            )
                            : localBaseline,
                        warning: demoOn ? nil : ReaderPlainLanguageL10n.string("plain.error.invalid_json", localeCode: locale)
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                applyFallback(
                    baseline: demoOn
                        ? ReaderPlainLanguageEngine.buildDemoReport(
                            detail: activeDetail,
                            paragraphs: paragraphs,
                            tier: chosenTier,
                            targetLanguage: chosenLanguage,
                            glossaryFingerprint: fingerprint,
                            localeCode: locale
                        )
                        : localBaseline,
                    warning: demoOn
                        ? nil
                        : ReaderPlainLanguageL10n.format("plain.error.ai_failed", localeCode: locale, error.localizedDescription)
                )
            }
        }
    }

    private func applyFallback(baseline: ReaderPlainLanguageReport, warning: String?) {
        cache.store(baseline)
        report = baseline
        isGenerating = false
        warningMessage = warning
    }

    private func copyParagraph(_ pair: ReaderPlainParagraphPair) {
        let text = pair.bilingualGloss.isEmpty
            ? pair.simplifiedText
            : "\(pair.simplifiedText)\n(\(pair.bilingualGloss))"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        let msg = lf("plain.para.copied", Int64(pair.index))
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func lockVocabToGlossary(_ item: ReaderLearnerVocabItem) {
        let note = item.readingOrRegister.isEmpty
            ? item.plainMeaning
            : "\(item.readingOrRegister) — \(item.plainMeaning)"
        let added = glossaryStore.addEntry(
            source: item.term,
            target: item.nativeTranslation,
            preserveOriginal: false,
            note: note
        )
        if added {
            let msg = lf("plain.vocab.locked_toast", item.term)
            showFeedback(msg)
            store.showActionToast(msg)
        }
    }

    private func copyMarkdownBrief(_ report: ReaderPlainLanguageReport) {
        let md = ReaderPlainLanguageEngine.exportMarkdown(
            report: report,
            detail: detail,
            localeCode: uiLocaleCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        let msg = l("plain.footer.copied_brief")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func openDraftWithBrief(_ report: ReaderPlainLanguageReport) {
        let md = ReaderPlainLanguageEngine.exportMarkdown(
            report: report,
            detail: detail,
            localeCode: uiLocaleCode
        )
        store.showActionToast(l("plain.footer.opened_draft"))
        dismiss()
        onOpenComposeWithBrief(md)
    }

    private func showFeedback(_ text: String) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = text
        }
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }
}
