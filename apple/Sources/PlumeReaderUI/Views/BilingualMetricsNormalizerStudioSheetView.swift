import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Modal Plume Atelier Studio for cross-locale numeric, currency, fiscal, date, timezone
/// normalization, original-vs-translation drift auditing, and bilingual confirmation reply handoff.
package struct BilingualMetricsNormalizerStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenReplyWithSnippet: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: BilingualMetricsNormalizerReport? = nil
    @State private var selectedCategory: MetricNormalizerCategory = .all
    @State private var isRunningAi: Bool = false
    @State private var errorMessage: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenReplyWithSnippet: @escaping (String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenReplyWithSnippet = onOpenReplyWithSnippet
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var matchedTranslation: EmailTranslationResult? {
        guard let active = store.activeTranslation, active.messageId == detail.summary.id else {
            return nil
        }
        return active
    }

    private func l(_ key: String) -> String {
        BilingualMetricsNormalizerL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BilingualMetricsNormalizerL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if isDemoActive || report?.isDemoData == true {
                demoBanner
                Divider().overlay(palette.borderSubtle)
            } else if !isAiEnabled {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }
            if let errorMessage {
                errorBanner(errorMessage)
                Divider().overlay(palette.borderSubtle)
            }
            if let report {
                kpiSummaryStrip(report)
                Divider().overlay(palette.borderSubtle)
                categoryFilterBar(report)
                Divider().overlay(palette.borderSubtle)
                mainScrollBody(report)
            }
            Divider().overlay(palette.borderSubtle)
            fxDisclaimerFooter
        }
        .frame(minWidth: 700, minHeight: 540)
        .frame(width: 780, height: 610)
        .background(palette.canvasDetail)
        .onAppear {
            store.configureTranslationGlossaryForCurrentMode()
            bootstrapReport()
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1)
                Image(systemName: "number.circle")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("metrics.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("metrics.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            if isAiEnabled {
                PlumeSubtlePillButton(
                    title: isRunningAi
                        ? l("metrics.sheet.running_ai")
                        : (report?.isAiEnriched == true ? l("metrics.sheet.reanalyze") : l("metrics.sheet.run_ai")),
                    systemImage: "sparkles",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 11,
                    isLoading: isRunningAi
                ) {
                    runLiveAiAudit()
                }
            } else {
                PlumeSubtlePillButton(
                    title: l("metrics.sheet.load_demo"),
                    systemImage: "play.rectangle",
                    horizontalPadding: 10
                ) {
                    loadDemoSample()
                }
                PlumeSubtlePillButton(
                    title: l("metrics.sheet.refresh_local"),
                    systemImage: "arrow.clockwise",
                    horizontalPadding: 10
                ) {
                    runLocalScan()
                }
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("metrics.sheet.close"),
                accessibilityLabelText: l("metrics.sheet.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(l("metrics.banner.ai_disabled"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            PlumeSubtlePillButton(
                title: l("metrics.banner.open_settings"),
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

    private var demoBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("metrics.banner.demo"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(palette.accentAiSoft.opacity(0.6))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft.opacity(0.7))
    }

    // MARK: - KPI Strip & Category Filter

    private func kpiSummaryStrip(_ report: BilingualMetricsNormalizerReport) -> some View {
        let kpi = report.scanSummary
        let modeText: String = {
            if report.isDemoData { return l("metrics.mode.demo") }
            if report.isAiEnriched { return l("metrics.mode.ai") }
            return l("metrics.mode.local")
        }()
        let modeColor: Color = {
            if report.isDemoData { return palette.accentAi }
            if report.isAiEnriched { return palette.accentSuccess }
            return palette.accentPrimary
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                kpiTile(
                    title: l("metrics.kpi.facts"),
                    value: "\(kpi.totalFacts)",
                    tint: palette.accentPrimary
                )
                kpiTile(
                    title: l("metrics.kpi.ambiguity"),
                    value: "\(kpi.ambiguityAlerts)",
                    tint: kpi.ambiguityAlerts > 0 ? palette.accentWarning : palette.accentSuccess
                )
                kpiTile(
                    title: l("metrics.kpi.drift"),
                    value: kpi.driftCount > 0 ? "\(kpi.driftCount)" : l("metrics.kpi.drift_clean"),
                    tint: kpi.criticalDriftCount > 0
                        ? palette.accentDanger
                        : (kpi.driftCount > 0 ? palette.accentWarning : palette.accentSuccess)
                )
                kpiTile(
                    title: l("metrics.kpi.mode"),
                    value: modeText,
                    tint: modeColor
                )
            }

            HStack(spacing: 8) {
                Label(
                    lf("metrics.sheet.sender_locale", report.senderLocaleInference),
                    systemImage: "globe.americas"
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

                Text("·")
                    .foregroundStyle(palette.inkTertiary)

                Label(
                    lf("metrics.sheet.local_tz", report.localTimezoneIdentifier),
                    systemImage: "clock"
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

                Spacer()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func kpiTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 14, weight: .semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func categoryFilterBar(_ report: BilingualMetricsNormalizerReport) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(MetricNormalizerCategory.allCases) { category in
                    let isSelected = selectedCategory == category
                    let count = countForCategory(category, in: report)
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                            selectedCategory = category
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: category.systemImage)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(category.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                            Text("\(count)")
                                .plumeFont(PlumeTypography.timestamp)
                                .monospacedDigit()
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule().fill(isSelected ? palette.inkOnAccent.opacity(0.22) : palette.surfaceSubtle)
                                )
                        }
                        .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(isSelected ? palette.accentPrimary : palette.surfaceCard)
                        )
                        .overlay(
                            Capsule().strokeBorder(isSelected ? Color.clear : palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, 8)
        }
        .background(palette.canvasDetail)
    }

    // MARK: - Main Content

    private func mainScrollBody(_ report: BilingualMetricsNormalizerReport) -> some View {
        let filteredItems = report.items(matching: selectedCategory)
        let showDriftSection = (selectedCategory == .all || selectedCategory == .translationDrift)

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                Text(report.summaryBanner)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )

                if selectedCategory != .translationDrift {
                    if filteredItems.isEmpty {
                        emptyStateBox(
                            message: report.items.isEmpty ? l("metrics.empty.all") : l("metrics.empty.category")
                        )
                    } else {
                        LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                            ForEach(filteredItems) { item in
                                MetricNormalizedItemCardView(
                                    item: item,
                                    localeCode: localeCode,
                                    onCopy: { value in
                                        store.copyWithToast(
                                            value: value,
                                            label: lf("metrics.card.copied_toast", value)
                                        )
                                    }
                                )
                            }
                        }
                    }
                }

                if showDriftSection {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                        Label(l("metrics.drift.section_title"), systemImage: "checkmark.shield")
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkSecondary)

                        if report.driftFindings.isEmpty {
                            let driftEmptyText = (matchedTranslation != nil || report.isDemoData)
                                ? l("metrics.drift.empty_active")
                                : l("metrics.drift.no_translation")
                            emptyStateBox(message: driftEmptyText)
                        } else {
                            LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                                ForEach(report.driftFindings) { finding in
                                    TranslationDriftCardView(
                                        finding: finding,
                                        localeCode: localeCode,
                                        onCopyFix: { fix in
                                            store.copyWithToast(
                                                value: fix,
                                                label: l("metrics.drift.copied_fix_toast")
                                            )
                                        }
                                    )
                                }
                            }
                        }
                    }
                }

                BilingualConfirmationCardView(
                    draft: report.confirmationDraft,
                    localeCode: localeCode,
                    onCopyBilingual: {
                        store.copyWithToast(
                            value: report.confirmationDraft.combinedBilingualText,
                            label: l("metrics.confirm.copied_bilingual_toast")
                        )
                    },
                    onCopyTarget: {
                        store.copyWithToast(
                            value: report.confirmationDraft.targetLanguageText,
                            label: l("metrics.confirm.copied_target_toast")
                        )
                    },
                    onOpenReply: {
                        let snippet = report.confirmationDraft.combinedBilingualText
                        dismiss()
                        onOpenReplyWithSnippet(snippet)
                    }
                )
            }
            .padding(PlumeMetrics.space5)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func emptyStateBox(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 13))
                .foregroundStyle(palette.inkTertiary)
            Text(message)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(12)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private var fxDisclaimerFooter: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle")
                .font(.system(size: 11))
                .foregroundStyle(palette.inkTertiary)
            Text(l("metrics.banner.fx_disclaimer"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(palette.surfaceCard.opacity(0.85))
    }

    // MARK: - Actions & Orchestration

    private func countForCategory(_ category: MetricNormalizerCategory, in report: BilingualMetricsNormalizerReport) -> Int {
        switch category {
        case .all:
            return report.items.count + report.driftFindings.count
        case .translationDrift:
            return report.driftFindings.count
        default:
            return report.items(matching: category).count
        }
    }

    private func bootstrapReport() {
        if isDemoActive {
            loadDemoSample()
            return
        }
        runLocalScan()
        if isAiEnabled {
            runLiveAiAudit()
        }
    }

    private func runLocalScan() {
        errorMessage = nil
        report = BilingualMetricsNormalizerEngine.localPreScan(
            detail: detail,
            activeTranslation: matchedTranslation,
            localeCode: localeCode
        )
    }

    private func loadDemoSample() {
        errorMessage = nil
        report = BilingualMetricsNormalizerEngine.buildDemoReport(
            detail: detail,
            localeCode: localeCode
        )
    }

    private func runLiveAiAudit() {
        let plainText = BilingualMetricsNormalizerEngine.extractPlainSourceText(from: detail)
        guard !plainText.isEmpty else {
            errorMessage = l("metrics.error.empty_email")
            return
        }

        let baseline = BilingualMetricsNormalizerEngine.localPreScan(
            detail: detail,
            activeTranslation: matchedTranslation,
            localeCode: localeCode
        )
        if report == nil {
            report = baseline
        }

        aiTask?.cancel()
        isRunningAi = true
        errorMessage = nil

        let promptPair = BilingualMetricsNormalizerEngine.buildAiPrompt(
            detail: detail,
            activeTranslation: matchedTranslation,
            localReport: baseline,
            outputLocaleCode: localeCode
        )
        let uiAiLang = localeCode.lowercased().hasPrefix("zh") ? "zh-CN" : "en"
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let client = store.client
        let currentLocale = localeCode

        aiTask = Task {
            do {
                let res = try await client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "analysis",
                    outputLanguage: uiAiLang,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                if let parsed = BilingualMetricsNormalizerEngine.parseAiResponse(
                    res.text,
                    fallback: baseline,
                    localeCode: currentLocale
                ) {
                    report = parsed
                } else {
                    report = baseline
                }
                isRunningAi = false
            } catch {
                guard !Task.isCancelled else { return }
                isRunningAi = false
                errorMessage = lf("metrics.error.ai_failed", error.localizedDescription)
            }
        }
    }
}
