import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Modal Plume Atelier Studio for turning a foreign-language email into an audience-aware
/// bilingual executive forward brief, verified by Fact Guard and ready for Compose handoff.
@MainActor
package struct ReaderBilingualForwardStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var audience: ForwardAudienceRole = .executive
    @State private var intent: ForwardHandoffIntent = .decisionRequest
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var recommendedLanguage: TranslationTargetLanguage
    @State private var customNote: String = ""
    @State private var assemblyOptions = ForwardAssemblyOptions()
    @State private var report: ReaderBilingualForwardReport? = nil
    @State private var isGenerating: Bool = false
    @State private var warningMessage: String? = nil
    @State private var copiedKind: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State private var lastBootstrappedKey: String? = nil

    private var cache: ReaderBilingualForwardCache { .shared }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
        let recommended = ReaderBilingualForwardEngine.recommendedTargetLanguage(
            for: detail,
            appLocaleCode: store.effectiveLocaleCode
        )
        _targetLanguage = State(initialValue: recommended)
        _recommendedLanguage = State(initialValue: recommended)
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
        ReaderBilingualForwardL10n.string(key, localeCode: uiLocaleCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderBilingualForwardL10n.string(key, localeCode: uiLocaleCode)
        return String(format: template, locale: Locale(identifier: uiLocaleCode), arguments: args)
    }

    private var currentCacheKey: String {
        cache.cacheKey(
            messageId: detail.summary.id,
            audience: audience,
            intent: intent,
            targetLanguage: targetLanguage
        )
    }

    private var assembledBody: String {
        guard let report else { return "" }
        return ReaderBilingualForwardEngine.assembleForwardBody(
            report: report,
            detail: detail,
            options: assemblyOptions,
            localeCode: uiLocaleCode
        )
    }

    private var assembledMarkdown: String {
        guard let report else { return "" }
        return ReaderBilingualForwardEngine.assembleMarkdown(
            report: report,
            detail: detail,
            options: assemblyOptions,
            localeCode: uiLocaleCode
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsStrip
            Divider().overlay(palette.borderSubtle)
            statusBanners
            mainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(minWidth: 780, idealWidth: 880, minHeight: 590, idealHeight: 690)
        .background(palette.canvasDetail)
        .onExitCommand {
            cancelActiveGeneration()
            dismiss()
        }
        .onAppear {
            if lastBootstrappedKey != currentCacheKey {
                bootstrapBrief(forceLiveAi: false)
            }
        }
        .onDisappear {
            cancelActiveGeneration()
            copiedResetTask?.cancel()
            copiedResetTask = nil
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
                Image(systemName: "arrowshape.turn.up.right.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("bilingual_forward.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        sourceBadge(for: report)
                        pillTag(
                            text: lf(
                                "bilingual_forward.badge.source_lang",
                                TranslationTargetLanguage.from(code: report.detectedSourceLanguage).nativeName
                            ),
                            fg: palette.inkSecondary,
                            bg: palette.surfaceSubtle
                        )
                    }

                    if isAiEnabled && !isCloudBlockedByPrivacy && !isDemoActive {
                        endpointBadge
                    }
                }
                Text(l("bilingual_forward.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("bilingual_forward.sheet.close"),
                accessibilityLabelText: l("bilingual_forward.sheet.close")
            ) {
                cancelActiveGeneration()
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var controlsStrip: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(l("bilingual_forward.audience.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)

                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(ForwardAudienceRole.allCases) { role in
                            let selected = audience == role
                            Button {
                                guard audience != role else { return }
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    audience = role
                                }
                                bootstrapBrief(forceLiveAi: false)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: role.sfSymbol)
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(role.localizedTitle(localeCode: uiLocaleCode))
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(selected ? .semibold : .medium)
                                }
                                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                                .overlay(
                                    Capsule().strokeBorder(
                                        selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                        }
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                compactMenuPill(
                    title: intent.localizedTitle(localeCode: uiLocaleCode),
                    systemImage: intent.sfSymbol
                ) {
                    ForEach(ForwardHandoffIntent.allCases) { candidate in
                        Button {
                            guard intent != candidate else { return }
                            intent = candidate
                            bootstrapBrief(forceLiveAi: false)
                        } label: {
                            HStack {
                                Text(candidate.localizedTitle(localeCode: uiLocaleCode))
                                if candidate == intent { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }

                compactMenuPill(
                    title: "\(l("bilingual_forward.lang.target")): \(targetLanguage.nativeName)",
                    systemImage: "globe"
                ) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button {
                            guard targetLanguage != lang else { return }
                            targetLanguage = lang
                            bootstrapBrief(forceLiveAi: false)
                        } label: {
                            let label = lang == recommendedLanguage
                                ? "\(lang.nativeName) (\(l("bilingual_forward.badge.recommended")))"
                                : lang.nativeName
                            HStack {
                                Text(label)
                                if lang == targetLanguage { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("bilingual_forward.note.placeholder"), text: $customNote)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle.opacity(0.75))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                    .onSubmit {
                        bootstrapBrief(forceLiveAi: true)
                    }

                PlumeSubtlePillButton(
                    title: l(
                        isGenerating
                            ? "bilingual_forward.action.generating"
                            : (report == nil ? "bilingual_forward.action.generate" : "bilingual_forward.action.regenerate")
                    ),
                    systemImage: "sparkles",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 12,
                    isLoading: isGenerating,
                    isDisabled: isCloudBlockedByPrivacy
                ) {
                    bootstrapBrief(forceLiveAi: true)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Badges & Banners

    private func sourceBadge(for report: ReaderBilingualForwardReport) -> some View {
        let text: String = {
            if report.usedAi {
                let model = report.modelName ?? store.settings.ai.model
                if let latencyMs = report.latencyMs {
                    return lf("bilingual_forward.badge.ai_with_latency", model, Int64(latencyMs))
                }
                return lf("bilingual_forward.badge.ai_source", model)
            }
            return l("bilingual_forward.badge.demo_offline")
        }()
        let fg = report.usedAi ? palette.accentAi : palette.accentPrimary
        let bg = report.usedAi ? palette.accentAiSoft : palette.accentPrimarySoft
        return pillTag(text: text, fg: fg, bg: bg)
    }

    private var endpointBadge: some View {
        let key = isLocalEndpoint ? "bilingual_forward.badge.local_endpoint" : "bilingual_forward.badge.cloud_endpoint"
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

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerStrip(
                icon: "lock.shield.fill",
                tint: palette.accentWarning,
                background: palette.accentWarningSoft,
                text: lf("bilingual_forward.banner.cloud_blocked", endpointHost),
                showSettingsButton: true
            )
        } else if isDemoActive && !isAiEnabled {
            bannerStrip(
                icon: "sparkles",
                tint: palette.accentAi,
                background: palette.accentAiSoft.opacity(0.6),
                text: l("bilingual_forward.banner.demo")
            )
        } else if !isAiEnabled && !isDemoActive {
            bannerStrip(
                icon: "sparkles",
                tint: palette.accentAi,
                background: palette.accentAiSoft.opacity(0.6),
                text: l("bilingual_forward.banner.ai_disabled"),
                showSettingsButton: true
            )
        } else if isAiEnabled && !isDemoActive {
            let noticeKey = isLocalEndpoint ? "bilingual_forward.banner.local_notice" : "bilingual_forward.banner.cloud_notice"
            bannerStrip(
                icon: isLocalEndpoint ? "checkmark.shield.fill" : "icloud.and.arrow.up",
                tint: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                background: (isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft).opacity(0.55),
                text: lf(noticeKey, endpointHost)
            )
        }

        if let warningMessage {
            bannerStrip(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentWarning,
                background: palette.accentWarningSoft,
                text: warningMessage
            )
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
                    title: l("bilingual_forward.banner.settings"),
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 9
                ) {
                    store.selectedSettingsTab = .ai
                    cancelActiveGeneration()
                    dismiss()
                    openSettings()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(background)
    }

    // MARK: - Main Content

    @ViewBuilder
    private var mainContent: some View {
        if isGenerating && report == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("bilingual_forward.loading.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("bilingual_forward.loading.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 460)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    BilingualForwardExecutiveCard(report: report, localeCode: uiLocaleCode)

                    BilingualForwardFactGuardStrip(factGuard: report.factGuard, localeCode: uiLocaleCode)

                    if !report.bilingualExcerpts.isEmpty {
                        BilingualForwardExcerptsCard(excerpts: report.bilingualExcerpts, localeCode: uiLocaleCode)
                    }

                    if !report.riskCallouts.isEmpty || !report.glossaryFootnotes.isEmpty {
                        BilingualForwardRisksGlossaryCard(
                            risks: report.riskCallouts,
                            glossary: report.glossaryFootnotes,
                            localeCode: uiLocaleCode
                        )
                    }

                    BilingualForwardPreviewCard(
                        options: $assemblyOptions,
                        assembledBody: assembledBody,
                        hasExcerpts: !report.bilingualExcerpts.isEmpty,
                        hasGlossary: !report.glossaryFootnotes.isEmpty,
                        localeCode: uiLocaleCode
                    )
                }
                .padding(PlumeMetrics.space5)
            }
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let copiedKind {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(copiedKind)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
            } else {
                Text(l("bilingual_forward.footer.hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if report != nil {
                PlumeSubtlePillButton(
                    title: l("bilingual_forward.action.copy_markdown"),
                    systemImage: "doc.richtext",
                    horizontalPadding: 10,
                    isDisabled: assembledMarkdown.isEmpty
                ) {
                    let msg = l("bilingual_forward.toast.copied_markdown")
                    store.copyWithToast(value: assembledMarkdown, label: msg)
                    showCopiedFeedback(msg)
                }

                PlumeSubtlePillButton(
                    title: l("bilingual_forward.action.copy_plain"),
                    systemImage: "doc.on.doc",
                    horizontalPadding: 10,
                    isDisabled: assembledBody.isEmpty
                ) {
                    let msg = l("bilingual_forward.toast.copied_plain")
                    store.copyWithToast(value: assembledBody, label: msg)
                    showCopiedFeedback(msg)
                }

                PlumeSubtlePillButton(
                    title: l("bilingual_forward.action.open_compose"),
                    systemImage: "paperplane.fill",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 12,
                    isDisabled: assembledBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ) {
                    openInForwardCompose()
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

    private func cancelActiveGeneration() {
        aiTask?.cancel()
        aiTask = nil
        isGenerating = false
    }

    private func bootstrapBrief(forceLiveAi: Bool) {
        cancelActiveGeneration()
        warningMessage = nil
        lastBootstrappedKey = currentCacheKey

        let trimmedNote = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !forceLiveAi && trimmedNote.isEmpty,
           let cached = cache.report(
               messageId: detail.summary.id,
               audience: audience,
               intent: intent,
               targetLanguage: targetLanguage
           ) {
            report = cached
            return
        }

        let corpus = "\(detail.summary.subject)\n\(detail.textBody)\n\(trimmedNote)"
        let glossaryMatch = ReaderBilingualForwardEngine.matchedGlossaryParams(
            for: corpus,
            isDemo: isDemoActive,
            localeCode: uiLocaleCode
        )

        let fallback = ReaderBilingualForwardEngine.buildDeterministicFallback(
            detail: detail,
            audience: audience,
            intent: intent,
            targetLanguage: targetLanguage,
            customNote: trimmedNote.isEmpty ? nil : trimmedNote,
            glossaryTerms: glossaryMatch.entries
        )

        if (isDemoActive && !forceLiveAi) || !isAiEnabled || isCloudBlockedByPrivacy {
            cache.store(fallback, forMessageId: detail.summary.id)
            report = fallback
            return
        }

        if report == nil {
            report = fallback
        }
        runLiveAiSynthesis(
            note: trimmedNote.isEmpty ? nil : trimmedNote,
            glossaryEntries: glossaryMatch.entries,
            glossaryParams: glossaryMatch.params,
            fallback: fallback
        )
    }

    private func runLiveAiSynthesis(
        note: String?,
        glossaryEntries: [TranslationGlossaryEntry],
        glossaryParams: [TranslationGlossaryParam],
        fallback: ReaderBilingualForwardReport
    ) {
        let activeDetail = detail
        let selectedAudience = audience
        let selectedIntent = intent
        let selectedTarget = targetLanguage
        let uiLocale = uiLocaleCode
        let demoOn = isDemoActive
        let configuredModel = store.settings.ai.model
        let client = store.client

        let promptPair = ReaderBilingualForwardEngine.buildPrompt(
            detail: activeDetail,
            audience: selectedAudience,
            intent: selectedIntent,
            targetLanguage: selectedTarget,
            customNote: note,
            glossaryTerms: glossaryEntries
        )

        isGenerating = true
        let start = Date()
        aiTask = Task {
            do {
                let res = try await client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "analysis",
                    outputLanguage: selectedTarget.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }

                let elapsedMs = max(1, Int(Date().timeIntervalSince(start) * 1000))
                if let parsed = ReaderBilingualForwardEngine.parseResponse(
                    res.text,
                    detail: activeDetail,
                    audience: selectedAudience,
                    intent: selectedIntent,
                    targetLanguage: selectedTarget,
                    usedAi: true,
                    modelName: configuredModel,
                    latencyMs: elapsedMs,
                    tokens: nil
                ) {
                    cache.store(parsed, forMessageId: activeDetail.summary.id)
                    report = parsed
                    isGenerating = false
                } else {
                    handleAiFailure(message: "Invalid JSON", fallback: fallback, demoOn: demoOn, uiLocale: uiLocale)
                }
            } catch {
                guard !Task.isCancelled else { return }
                handleAiFailure(message: error.localizedDescription, fallback: fallback, demoOn: demoOn, uiLocale: uiLocale)
            }
        }
    }

    private func handleAiFailure(
        message: String,
        fallback: ReaderBilingualForwardReport,
        demoOn: Bool,
        uiLocale: String
    ) {
        cache.store(fallback, forMessageId: detail.summary.id)
        report = fallback
        isGenerating = false
        if !demoOn {
            warningMessage = ReaderBilingualForwardL10n.format(
                "bilingual_forward.banner.ai_failed",
                localeCode: uiLocale,
                message
            )
        }
    }

    private func openInForwardCompose() {
        guard let report else { return }
        let bodyText = assembledBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bodyText.isEmpty else { return }
        store.prepareForward(detail: detail)
        store.composeState.subject = report.suggestedSubject
        store.composeState.body = bodyText
        store.composeState.suggestedTranslateLanguage = targetLanguage
        store.showActionToast(l("bilingual_forward.toast.opened_compose"))
        cancelActiveGeneration()
        dismiss()
        onOpenCompose()
    }

    private func showCopiedFeedback(_ message: String) {
        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedKind = message
        }
        copiedResetTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedKind = nil
            }
        }
    }
}
