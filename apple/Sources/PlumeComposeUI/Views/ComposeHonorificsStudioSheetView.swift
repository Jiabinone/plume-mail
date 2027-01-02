import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Modal studio sheet (`780×670`) for auditing cross-cultural honorifics,
/// generating 3 calibrated salutation/opener/closing packages, and harmonizing full drafts.
package struct ComposeHonorificsStudioSheetView: View {
    package let localeCode: String
    package let hasDraftContent: Bool
    package let hasSignature: Bool
    package let isDemoMode: Bool
    package let isAiEnabled: Bool
    package let isLocalEndpoint: Bool
    package let endpointHost: String
    package let isCloudBlockedByPrivacy: Bool
    package let glossaryCount: Int

    @Binding package var selectedCulture: ComposeEtiquetteCulture
    @Binding package var selectedHierarchy: ComposeRecipientHierarchy
    @Binding package var recipientContext: String

    package let localDiagnostic: ComposeHonorificDiagnostic
    package let isGenerating: Bool
    package let errorMessage: String?
    package let report: ComposeHonorificsReport?
    package let copiedId: String?

    package let onAnalyze: () -> Void
    package let onApplyPackage: (ComposeHonorificPackage) -> Void
    package let onApplyFullDraft: (ComposeHonorificsReport) -> Void
    package let onCopyPackage: (ComposeHonorificPackage) -> Void
    package let onCopyFullDraft: (ComposeHonorificsReport) -> Void
    package let onLoadDemoSample: (() -> Void)?
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        localeCode: String,
        hasDraftContent: Bool,
        hasSignature: Bool,
        isDemoMode: Bool,
        isAiEnabled: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String,
        isCloudBlockedByPrivacy: Bool,
        glossaryCount: Int,
        selectedCulture: Binding<ComposeEtiquetteCulture>,
        selectedHierarchy: Binding<ComposeRecipientHierarchy>,
        recipientContext: Binding<String>,
        localDiagnostic: ComposeHonorificDiagnostic,
        isGenerating: Bool,
        errorMessage: String?,
        report: ComposeHonorificsReport?,
        copiedId: String?,
        onAnalyze: @escaping () -> Void,
        onApplyPackage: @escaping (ComposeHonorificPackage) -> Void,
        onApplyFullDraft: @escaping (ComposeHonorificsReport) -> Void,
        onCopyPackage: @escaping (ComposeHonorificPackage) -> Void,
        onCopyFullDraft: @escaping (ComposeHonorificsReport) -> Void,
        onLoadDemoSample: (() -> Void)? = nil,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.hasDraftContent = hasDraftContent
        self.hasSignature = hasSignature
        self.isDemoMode = isDemoMode
        self.isAiEnabled = isAiEnabled
        self.isLocalEndpoint = isLocalEndpoint
        self.endpointHost = endpointHost
        self.isCloudBlockedByPrivacy = isCloudBlockedByPrivacy
        self.glossaryCount = glossaryCount
        self._selectedCulture = selectedCulture
        self._selectedHierarchy = selectedHierarchy
        self._recipientContext = recipientContext
        self.localDiagnostic = localDiagnostic
        self.isGenerating = isGenerating
        self.errorMessage = errorMessage
        self.report = report
        self.copiedId = copiedId
        self.onAnalyze = onAnalyze
        self.onApplyPackage = onApplyPackage
        self.onApplyFullDraft = onApplyFullDraft
        self.onCopyPackage = onCopyPackage
        self.onCopyFullDraft = onCopyFullDraft
        self.onLoadDemoSample = onLoadDemoSample
        self.onOpenAiSettings = onOpenAiSettings
    }

    private func l(_ key: String) -> String {
        ComposeHonorificsL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeHonorificsL10n.formatArgs(key, localeCode: localeCode, arguments: args)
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
                    } else {
                        ComposeHonorificDiagnosticBannerCard(
                            diagnostic: report?.diagnostic ?? localDiagnostic,
                            culture: selectedCulture,
                            localeCode: localeCode
                        )

                        if isGenerating && report == nil {
                            loadingCard
                        } else if let report {
                            ForEach(report.packages) { pkg in
                                ComposeHonorificPackageCardView(
                                    package: pkg,
                                    isCopied: copiedId == pkg.id,
                                    localeCode: localeCode,
                                    onApplyOpeningAndClosing: {
                                        onApplyPackage(pkg)
                                        dismiss()
                                    },
                                    onCopyCard: { onCopyPackage(pkg) }
                                )
                            }

                            ComposeHonorificFullDraftCardView(
                                harmonizedBody: report.fullHarmonizedBody,
                                backTranslation: report.fullDraftBackTranslation,
                                factGuard: report.factGuard,
                                isCopied: copiedId == "full_draft",
                                localeCode: localeCode,
                                onApplyFullDraft: {
                                    onApplyFullDraft(report)
                                    dismiss()
                                },
                                onCopyFullDraft: { onCopyFullDraft(report) }
                            )
                        }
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
        .onChange(of: selectedCulture) { _, _ in
            if hasDraftContent || isDemoMode { onAnalyze() }
        }
        .onChange(of: selectedHierarchy) { _, _ in
            if hasDraftContent || isDemoMode { onAnalyze() }
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "character.book.closed")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("honorifics.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("honorifics.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if glossaryCount > 0 {
                HStack(spacing: 4) {
                    Image(systemName: "lock.doc").font(.system(size: 10, weight: .semibold))
                    Text(lf("honorifics.badge.glossary_locked", Int64(glossaryCount)))
                }
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentPrimarySoft))
            }

            sourceBadge

            Button(l("honorifics.sheet.close")) { dismiss() }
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
            pillBadge(l("honorifics.badge.demo"), icon: "wand.and.stars", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if isLocalEndpoint {
            let host = endpointHost.isEmpty ? "Local" : endpointHost
            pillBadge(lf("honorifics.badge.local_ai", host), icon: "desktopcomputer", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else {
            let host = endpointHost.isEmpty ? "Cloud" : endpointHost
            pillBadge(lf("honorifics.badge.cloud_ai", host), icon: "cloud", fg: palette.accentWarning, bg: palette.accentWarningSoft)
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
                    Text(l("honorifics.sheet.culture_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    Menu {
                        ForEach(ComposeEtiquetteCulture.allCases) { culture in
                            Button {
                                selectedCulture = culture
                            } label: {
                                if selectedCulture == culture {
                                    Label(culture.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                                } else {
                                    Text(culture.localizedTitle(localeCode: localeCode))
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: selectedCulture.sfSymbol)
                                .font(.system(size: 11, weight: .semibold))
                            Text(selectedCulture.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.accentPrimary.opacity(0.30), lineWidth: 1)
                        )
                    }
                    .menuStyle(.button)
                    .buttonStyle(.plain)
                    .menuIndicator(.hidden)
                    .focusEffectDisabled()
                }

                HStack(spacing: 6) {
                    Text(l("honorifics.sheet.recipient_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    TextField(l("honorifics.sheet.recipient_placeholder"), text: $recipientContext)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .onSubmit {
                            if !isGenerating && (hasDraftContent || isDemoMode) { onAnalyze() }
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .frame(minWidth: 170)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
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
                                ? l("honorifics.sheet.analyzing")
                                : (report == nil ? l("honorifics.sheet.analyze") : l("honorifics.sheet.regenerate"))
                        )
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || (!hasDraftContent && !isDemoMode))
                .focusEffectDisabled()
            }

            HStack(spacing: 6) {
                Text(l("honorifics.sheet.hierarchy_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(ComposeRecipientHierarchy.allCases) { item in
                        let isSelected = selectedHierarchy == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                selectedHierarchy = item
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: item.sfSymbol)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(isSelected ? .semibold : .medium)
                            }
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(
                                Capsule().strokeBorder(
                                    isSelected ? palette.accentAi.opacity(0.38) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .help(item.localizedSubtitle(localeCode: localeCode))
                        .focusEffectDisabled()
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Banners, Empty & Loading States

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerCard(
                icon: "lock.shield.fill",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("honorifics.banner.privacy_title"),
                subtitle: l("honorifics.banner.privacy_subtitle"),
                actionTitle: l("honorifics.banner.open_settings"),
                action: onOpenAiSettings
            )
        } else if !isAiEnabled && !isDemoMode {
            bannerCard(
                icon: "cpu",
                tint: palette.accentPrimary,
                bg: palette.accentPrimarySoft,
                title: l("honorifics.banner.disabled_title"),
                subtitle: l("honorifics.banner.disabled_subtitle"),
                actionTitle: l("honorifics.banner.open_settings"),
                action: onOpenAiSettings
            )
        }

        if let errorMessage {
            bannerCard(
                icon: "exclamationmark.triangle.fill",
                tint: palette.accentDanger,
                bg: palette.accentDangerSoft,
                title: lf("honorifics.banner.error_prefix", errorMessage),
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
                Image(systemName: "character.book.closed")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.accentAi)
                Text(l("honorifics.empty.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("honorifics.empty.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                if let onLoadDemoSample {
                    Button(l("honorifics.empty.load_demo")) {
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
        PlumeGlassCard(elevation: .flat, accentBarColor: palette.accentAi) {
            HStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.small)
                Text(l("honorifics.sheet.loading"))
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
                Text(l("honorifics.footer.signature_note"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
        }
        Spacer(minLength: PlumeMetrics.space2)
        if let report, report.elapsedMs > 0 {
            Text(lf("honorifics.sheet.elapsed_ms", Int64(report.elapsedMs)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        Button(l("honorifics.sheet.close")) { dismiss() }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
    }
}
