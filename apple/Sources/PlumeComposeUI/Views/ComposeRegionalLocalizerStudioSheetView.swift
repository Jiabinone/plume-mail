import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Modal studio sheet (`780×670`) for adapting regional vocabulary, spelling (`ß/ss`, `-ize/-ise`),
/// currencies/taxes, business conventions, and disambiguating numeric dates.
package struct ComposeRegionalLocalizerStudioSheetView: View {
    package let localeCode: String
    package let originalSubject: String
    package let originalEditableBody: String
    package let hasDraftContent: Bool
    package let hasSignature: Bool
    package let isDemoMode: Bool
    package let isAiEnabled: Bool
    package let isLocalEndpoint: Bool
    package let endpointHost: String
    package let isCloudBlockedByPrivacy: Bool
    package let glossaryCount: Int
    package let recommendedTargetLocale: ComposeRegionalLocale

    @Binding package var sourceLocale: ComposeRegionalLocale
    @Binding package var targetLocale: ComposeRegionalLocale
    @Binding package var selectedCategory: RegionalAdaptationCategory?

    package let isGenerating: Bool
    package let errorMessage: String?
    package let report: ComposeRegionalLocalizerReport?
    package let isCopied: Bool

    package let onAnalyze: () -> Void
    package let onToggleAdaptation: (String) -> Void
    package let onSetAllAdaptations: (Bool) -> Void
    package let onApplyLocalization: (ComposeRegionalLocalizerReport, Bool) -> Void
    package let onCopyLocalized: () -> Void
    package let onLoadDemoSample: (() -> Void)?
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        localeCode: String,
        originalSubject: String,
        originalEditableBody: String,
        hasDraftContent: Bool,
        hasSignature: Bool,
        isDemoMode: Bool,
        isAiEnabled: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String,
        isCloudBlockedByPrivacy: Bool,
        glossaryCount: Int,
        recommendedTargetLocale: ComposeRegionalLocale,
        sourceLocale: Binding<ComposeRegionalLocale>,
        targetLocale: Binding<ComposeRegionalLocale>,
        selectedCategory: Binding<RegionalAdaptationCategory?>,
        isGenerating: Bool,
        errorMessage: String?,
        report: ComposeRegionalLocalizerReport?,
        isCopied: Bool,
        onAnalyze: @escaping () -> Void,
        onToggleAdaptation: @escaping (String) -> Void,
        onSetAllAdaptations: @escaping (Bool) -> Void,
        onApplyLocalization: @escaping (ComposeRegionalLocalizerReport, Bool) -> Void,
        onCopyLocalized: @escaping () -> Void,
        onLoadDemoSample: (() -> Void)? = nil,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.originalSubject = originalSubject
        self.originalEditableBody = originalEditableBody
        self.hasDraftContent = hasDraftContent
        self.hasSignature = hasSignature
        self.isDemoMode = isDemoMode
        self.isAiEnabled = isAiEnabled
        self.isLocalEndpoint = isLocalEndpoint
        self.endpointHost = endpointHost
        self.isCloudBlockedByPrivacy = isCloudBlockedByPrivacy
        self.glossaryCount = glossaryCount
        self.recommendedTargetLocale = recommendedTargetLocale
        self._sourceLocale = sourceLocale
        self._targetLocale = targetLocale
        self._selectedCategory = selectedCategory
        self.isGenerating = isGenerating
        self.errorMessage = errorMessage
        self.report = report
        self.isCopied = isCopied
        self.onAnalyze = onAnalyze
        self.onToggleAdaptation = onToggleAdaptation
        self.onSetAllAdaptations = onSetAllAdaptations
        self.onApplyLocalization = onApplyLocalization
        self.onCopyLocalized = onCopyLocalized
        self.onLoadDemoSample = onLoadDemoSample
        self.onOpenAiSettings = onOpenAiSettings
    }

    private func l(_ key: String) -> String {
        ComposeRegionalLocalizerL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeRegionalLocalizerL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners

                    if !hasDraftContent && !isDemoMode && report == nil {
                        emptyStateCard
                    } else if isGenerating && report == nil {
                        loadingCard
                    } else if let report {
                        if !report.ambiguousDateAlerts.isEmpty {
                            ComposeRegionalAmbiguousDateBannerCard(
                                alerts: report.ambiguousDateAlerts,
                                localeCode: localeCode
                            )
                        }

                        ComposeRegionalFactGuardStripView(
                            factGuard: report.factGuard,
                            summaryNote: report.summaryNote,
                            localeCode: localeCode
                        )

                        adaptationsSection(report: report)

                        let composed = ComposeRegionalLocalizerEngine.composeSelectedOutput(
                            originalSubject: originalSubject,
                            originalBody: originalEditableBody,
                            report: report
                        )
                        ComposeRegionalPreviewCardView(
                            previewSubject: composed.subject,
                            previewBody: composed.body,
                            targetLocale: report.targetLocale,
                            isCopied: isCopied,
                            localeCode: localeCode,
                            onCopy: onCopyLocalized,
                            onApplyBodyOnly: {
                                onApplyLocalization(report, false)
                                dismiss()
                            },
                            onApplySubjectAndBody: {
                                onApplyLocalization(report, true)
                                dismiss()
                            }
                        )
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar {
                footerContent
            }
        }
        .frame(minWidth: 740, idealWidth: 780, minHeight: 580, idealHeight: 670)
        .background(palette.canvasDetail)
        .onAppear {
            if report == nil && (hasDraftContent || isDemoMode) {
                onAnalyze()
            }
        }
        .onChange(of: targetLocale) { _, _ in
            if hasDraftContent || isDemoMode { onAnalyze() }
        }
        .onChange(of: sourceLocale) { _, _ in
            if hasDraftContent || isDemoMode { onAnalyze() }
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "globe.badge.chevron.backward")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("regional.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("regional.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if glossaryCount > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "lock.doc").font(.system(size: 10, weight: .semibold))
                    Text(lf("regional.badge.glossary_locked", Int64(glossaryCount)))
                }
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentPrimarySoft))
            }

            sourceBadge

            Button(l("regional.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var sourceBadge: some View {
        let isDemoBadge = report?.isDemoFallback == true || (!isAiEnabled && isDemoMode) || isCloudBlockedByPrivacy
        if isDemoBadge {
            pillBadge(l("regional.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if isLocalEndpoint {
            let host = endpointHost.isEmpty ? "Local" : endpointHost
            pillBadge(lf("regional.badge.local_ai", host), icon: "desktopcomputer", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else {
            let host = endpointHost.isEmpty ? "Cloud" : endpointHost
            pillBadge(lf("regional.badge.cloud_ai", host), icon: "cloud", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        Label(text, systemImage: icon)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    Text(l("regional.sheet.source_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    localeMenu(selection: $sourceLocale, accent: false)
                }

                Image(systemName: "arrow.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                HStack(spacing: 6) {
                    Text(l("regional.sheet.target_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    localeMenu(selection: $targetLocale, accent: true)

                    if targetLocale == recommendedTargetLocale {
                        Text(l("regional.sheet.recommended_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentSuccessSoft))
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    onAnalyze()
                } label: {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                        } else {
                            Image(systemName: report == nil ? "sparkles" : "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        Text(
                            isGenerating
                                ? l("regional.sheet.analyzing")
                                : (report == nil ? l("regional.sheet.analyze") : l("regional.sheet.regenerate"))
                        )
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || (!hasDraftContent && !isDemoMode))
                .focusEffectDisabled()
            }

            PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 5) {
                conventionPill(label: l("regional.conventions.date_prefix"), value: targetLocale.dateConventionHint)
                conventionPill(label: l("regional.conventions.tax_prefix"), value: targetLocale.currencyTaxHint)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private func localeMenu(selection: Binding<ComposeRegionalLocale>, accent: Bool) -> some View {
        let current = selection.wrappedValue
        return Menu {
            ForEach(ComposeRegionalLanguageFamily.allCases) { family in
                Section(family.localizedTitle(localeCode: localeCode)) {
                    ForEach(ComposeRegionalLocale.locales(for: family)) { item in
                        Button {
                            selection.wrappedValue = item
                        } label: {
                            let labelText = "\(item.flagEmoji) \(item.localizedTitle(localeCode: localeCode))"
                            if current == item {
                                Label(labelText, systemImage: "checkmark")
                            } else {
                                Text(labelText)
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(current.flagEmoji)
                    .font(.system(size: 12))
                Text(current.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .foregroundStyle(accent ? palette.accentPrimary : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(accent ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        accent ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
    }

    private func conventionPill(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text("\(label):")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.surfaceSubtle))
    }

    // MARK: - Adaptations List & Category Filters

    private func adaptationsSection(report: ComposeRegionalLocalizerReport) -> some View {
        let filtered = report.adaptations.filter { item in
            selectedCategory == nil || item.category == selectedCategory
        }
        let enabledCount = report.adaptations.filter(\.isEnabled).count

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(lf("regional.sheet.adaptations_header", Int64(enabledCount), Int64(report.adaptations.count)))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    if !report.adaptations.isEmpty {
                        Button(l("regional.sheet.select_all")) { onSetAllAdaptations(true) }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                        Button(l("regional.sheet.deselect_all")) { onSetAllAdaptations(false) }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()
                    }
                }

                if !report.adaptations.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        filterChip(category: nil, count: report.adaptations.count)
                        ForEach(RegionalAdaptationCategory.allCases) { cat in
                            let count = report.adaptations.filter { $0.category == cat }.count
                            if count > 0 {
                                filterChip(category: cat, count: count)
                            }
                        }
                    }
                }

                if report.adaptations.isEmpty {
                    Text(lf("regional.sheet.no_adaptations_needed", report.targetLocale.nativeDisplayName))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, PlumeMetrics.space2)
                } else if filtered.isEmpty {
                    Text(l("regional.sheet.no_adaptations_filter"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, PlumeMetrics.space1)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(filtered) { item in
                            ComposeRegionalAdaptationRowView(
                                item: item,
                                localeCode: localeCode,
                                onToggle: { onToggleAdaptation(item.id) }
                            )
                        }
                    }
                }
            }
        }
    }

    private func filterChip(category: RegionalAdaptationCategory?, count: Int) -> some View {
        let isSelected = selectedCategory == category
        let title: String = if let category {
            "\(category.localizedTitle(localeCode: localeCode)) (\(count))"
        } else {
            lf("regional.sheet.filter_all", Int64(count))
        }
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedCategory = category
            }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                .overlay(
                    Capsule().strokeBorder(
                        isSelected ? palette.accentPrimary.opacity(0.36) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Banners, Empty & Loading States

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerCard(
                icon: "lock.shield.fill",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("regional.banner.privacy_title"),
                subtitle: l("regional.banner.privacy_subtitle"),
                actionTitle: l("regional.banner.open_settings"),
                action: onOpenAiSettings
            )
        } else if !isAiEnabled && !isDemoMode {
            bannerCard(
                icon: "cpu",
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                title: l("regional.banner.disabled_title"),
                subtitle: l("regional.banner.disabled_subtitle"),
                actionTitle: l("regional.banner.open_settings"),
                action: onOpenAiSettings
            )
        }

        if let errorMessage {
            bannerCard(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentDanger,
                bg: palette.accentDangerSoft,
                title: lf("regional.banner.error_prefix", errorMessage),
                subtitle: nil,
                actionTitle: nil,
                action: nil
            )
        }
    }

    private func bannerCard(
        icon: String, tint: Color, bg: Color, title: String, subtitle: String?,
        actionTitle: String?, action: (() -> Void)?
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                if let subtitle {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    private var emptyStateCard: some View {
        PlumeGlassCard(elevation: .flat) {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "globe.badge.chevron.backward")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.accentPrimary)
                Text(l("regional.empty.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("regional.empty.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                if let onLoadDemoSample {
                    Button(l("regional.empty.load_demo")) {
                        onLoadDemoSample()
                        onAnalyze()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, PlumeMetrics.space4)
        }
    }

    private var loadingCard: some View {
        PlumeGlassCard(elevation: .flat, accentBarColor: palette.accentPrimary) {
            HStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.small)
                Text(l("regional.sheet.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(.vertical, PlumeMetrics.space2)
        }
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerContent: some View {
        if hasSignature {
            HStack(spacing: 5) {
                Image(systemName: "signature")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("regional.footer.signature_note"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
        }
        Spacer(minLength: PlumeMetrics.space2)
        if let report, let latencyMs = report.latencyMs, latencyMs > 0 {
            Text(lf("regional.sheet.elapsed_ms", Int64(latencyMs)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        Button(l("regional.sheet.close")) { dismiss() }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
    }
}
