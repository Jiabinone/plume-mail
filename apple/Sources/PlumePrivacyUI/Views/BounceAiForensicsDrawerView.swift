#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Atelier forensic drawer displaying root-cause owner, retryability verdict,
/// bilingual explanation, copyable DNS/CLI remediation checklist, typo fixes, batch patterns,
/// and one-click launch into `BounceAiOutreachSheetView`.
package struct BounceAiForensicsDrawerView: View {
    package let item: BounceDiagnosticItem?
    package let selectableItems: [BounceDiagnosticItem]
    package let report: BounceAiForensicReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String
    package let maxContentHeight: CGFloat?

    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var audience: BounceAiAudience

    package let onSelectItem: ((BounceDiagnosticItem) -> Void)?
    package let onChangeLanguage: (TranslationTargetLanguage) -> Void
    package let onChangeAudience: (BounceAiAudience) -> Void
    package let onRefresh: () -> Void
    package let onCopyMarkdown: () -> Void
    package let onCopySnippet: (String, String) -> Void
    package let onDraftOutreach: (BounceDiagnosticItem, BounceAiOutreachIntent?) -> Void
    package let onOpenSettings: () -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showCounterpart: Bool = true

    package init(
        item: BounceDiagnosticItem?,
        selectableItems: [BounceDiagnosticItem] = [],
        report: BounceAiForensicReport?,
        isLoading: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        maxContentHeight: CGFloat? = 235,
        targetLanguage: Binding<TranslationTargetLanguage>,
        audience: Binding<BounceAiAudience>,
        onSelectItem: ((BounceDiagnosticItem) -> Void)? = nil,
        onChangeLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onChangeAudience: @escaping (BounceAiAudience) -> Void,
        onRefresh: @escaping () -> Void,
        onCopyMarkdown: @escaping () -> Void,
        onCopySnippet: @escaping (String, String) -> Void,
        onDraftOutreach: @escaping (BounceDiagnosticItem, BounceAiOutreachIntent?) -> Void,
        onOpenSettings: @escaping () -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.item = item
        self.selectableItems = selectableItems
        self.report = report
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self.maxContentHeight = maxContentHeight
        self._targetLanguage = targetLanguage
        self._audience = audience
        self.onSelectItem = onSelectItem
        self.onChangeLanguage = onChangeLanguage
        self.onChangeAudience = onChangeAudience
        self.onRefresh = onRefresh
        self.onCopyMarkdown = onCopyMarkdown
        self.onCopySnippet = onCopySnippet
        self.onDraftOutreach = onDraftOutreach
        self.onOpenSettings = onOpenSettings
        self.onCollapse = onCollapse
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow

                if selectableItems.count > 1, let onSelectItem {
                    itemSelectorStrip(onSelectItem: onSelectItem)
                }

                if !isAiEnabled && !isDemoActive {
                    aiDisabledBanner
                }

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                if isLoading {
                    loadingBanner
                } else if let report, let item {
                    reportScrollContainer(report: report, item: item)
                } else {
                    Text(l("bounce_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 4)
                }
            }
        }
    }

    // MARK: - Header & Selectors

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("bounce_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                sourceBadge(for: report)
            }

            Spacer(minLength: PlumeMetrics.space2)

            audienceToggle
            languageMenu

            PlumeSubtlePillButton(
                title: l("bounce_ai.drawer.copy_markdown"),
                systemImage: "doc.on.doc",
                horizontalPadding: 7,
                isDisabled: report == nil || isLoading
            ) {
                onCopyMarkdown()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: l(report == nil ? "bounce_ai.drawer.analyze" : "bounce_ai.drawer.refresh"),
                systemImage: "arrow.clockwise",
                prominentTint: report == nil ? palette.accentAi : nil,
                horizontalPadding: 7,
                isLoading: isLoading,
                isDisabled: item == nil
            ) {
                onRefresh()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 22,
                iconSize: 10.5,
                helpText: l("bounce_ai.drawer.collapse"),
                accessibilityLabelText: l("bounce_ai.drawer.collapse")
            ) {
                onCollapse()
            }
        }
    }

    private var audienceToggle: some View {
        HStack(spacing: 2) {
            ForEach(BounceAiAudience.allCases) { mode in
                let isSelected = audience == mode
                Button {
                    guard audience != mode else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        audience = mode
                    }
                    onChangeAudience(mode)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(isSelected ? palette.accentAiSoft : .clear)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    onChangeLanguage(lang)
                } label: {
                    if targetLanguage == lang {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func itemSelectorStrip(onSelectItem: @escaping (BounceDiagnosticItem) -> Void) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text(l("bounce_ai.drawer.item_selector"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                ForEach(selectableItems) { candidate in
                    let isSelected = candidate.id == item?.id
                    let label = candidate.failedRecipient.isEmpty ? candidate.bounceSender : candidate.failedRecipient
                    Button {
                        onSelectItem(candidate)
                    } label: {
                        HStack(spacing: 4) {
                            if let code = candidate.smtpStatusCode {
                                Text(code)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            }
                            Text(label)
                                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium, design: .monospaced))
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                        .overlay(
                            Capsule().strokeBorder(
                                isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    // MARK: - Report Content

    @ViewBuilder
    private func reportScrollContainer(report: BounceAiForensicReport, item: BounceDiagnosticItem) -> some View {
        let bodyContent = VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            verdictRow(report: report, item: item)

            VStack(alignment: .leading, spacing: 3) {
                Text(report.headline)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(report.plainExplanation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let typoFix = report.suggestedTypoFix, !typoFix.isEmpty {
                typoSuggestionStrip(typoFix)
            }

            if let pattern = report.batchPatternNote, !pattern.isEmpty {
                batchPatternStrip(pattern)
            }

            if let counterpart = report.bilingualCounterpart, !counterpart.isEmpty {
                counterpartDisclosure(counterpart)
            }

            if !report.steps.isEmpty {
                stepsSection(report.steps)
            }
        }

        if let maxContentHeight {
            ScrollView {
                bodyContent
            }
            .frame(maxHeight: maxContentHeight)
        } else {
            bodyContent
        }
    }

    private func verdictRow(report: BounceAiForensicReport, item: BounceDiagnosticItem) -> some View {
        HStack(spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: report.owner.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(report.owner.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(ownerTint(report.owner))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(ownerSoftFill(report.owner)))
            .fixedSize(horizontal: true, vertical: false)

            HStack(spacing: 4) {
                Image(systemName: report.retryVerdict.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(report.retryVerdict.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(verdictTint(report.retryVerdict))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(verdictSoftFill(report.retryVerdict)))
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 6)

            PlumeSubtlePillButton(
                title: l("bounce_ai.drawer.cta_outreach"),
                systemImage: "sparkles.rectangle.stack",
                prominentTint: palette.accentPrimary,
                horizontalPadding: 8
            ) {
                let defaultIntent = BounceAiOutreachIntent.defaultIntent(
                    for: item.failureKind,
                    diagnosticReason: item.diagnosticReason
                )
                onDraftOutreach(item, defaultIntent)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func typoSuggestionStrip(_ typoFix: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: "wand.and.stars")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(l("bounce_ai.drawer.typo_suggestion_label"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Text(typoFix)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
            Spacer(minLength: 4)
            PlumeSubtlePillButton(
                title: l("bounce_ai.drawer.copy_typo"),
                systemImage: "doc.on.doc",
                prominentTint: palette.accentSuccess,
                horizontalPadding: 7
            ) {
                onCopySnippet(
                    typoFix,
                    BounceAiForensicsL10n.format("bounce_ai.drawer.toast_copied_typo", localeCode: localeCode, typoFix)
                )
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft))
    }

    private func batchPatternStrip(_ pattern: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("bounce_ai.drawer.batch_pattern_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(pattern)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
    }

    private func counterpartDisclosure(_ counterpart: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showCounterpart.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showCounterpart ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l("bounce_ai.drawer.bilingual_counterpart"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)

            if showCounterpart {
                Text(counterpart)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }
        }
    }

    private func stepsSection(_ steps: [BounceAiRecoveryStep]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("bounce_ai.drawer.steps_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            ForEach(Array(steps.enumerated()), id: \.element.id) { idx, step in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(idx + 1).")
                            .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.accentAi)
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(step.title)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text(step.detail)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }

                    if let cmd = step.commandOrSnippet, !cmd.isEmpty {
                        HStack(spacing: 6) {
                            Text(cmd)
                                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Spacer(minLength: 4)
                            Button {
                                onCopySnippet(cmd, l("bounce_ai.drawer.toast_copied_cmd"))
                            } label: {
                                Label(l("bounce_ai.drawer.copy_command"), systemImage: "doc.on.doc")
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Status & Banners

    private func sourceBadge(for report: BounceAiForensicReport) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if report.isFromCache {
            key = "bounce_ai.drawer.badge_cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if report.isDemoFallback {
            key = "bounce_ai.drawer.badge_demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if isAiEnabled {
            key = "bounce_ai.drawer.badge_live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            key = "bounce_ai.drawer.badge_heuristic"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }
        return Text(l(key))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("bounce_ai.drawer.disabled_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("bounce_ai.drawer.disabled_body"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: 4)
            Button(l("bounce_ai.drawer.open_settings")) {
                onOpenSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var loadingBanner: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("bounce_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    // MARK: - Helpers

    private func ownerTint(_ owner: BounceAiRootCauseOwner) -> Color {
        switch owner {
        case .recipientInvalid, .senderReputationBlocklist: palette.accentDanger
        case .senderAuthDmarc: palette.accentAi
        case .recipientQuota, .messageSizeOrAttachment, .transientGreylistServer: palette.accentWarning
        }
    }

    private func ownerSoftFill(_ owner: BounceAiRootCauseOwner) -> Color {
        switch owner {
        case .recipientInvalid, .senderReputationBlocklist: palette.accentDangerSoft
        case .senderAuthDmarc: palette.accentAiSoft
        case .recipientQuota, .messageSizeOrAttachment, .transientGreylistServer: palette.accentWarningSoft
        }
    }

    private func verdictTint(_ verdict: BounceAiRetryVerdict) -> Color {
        switch verdict {
        case .doNotRetrySuppress: palette.accentDanger
        case .fixDnsThenRetry: palette.accentAi
        case .verifyAddressAndResend: palette.accentWarning
        case .retryAfterDelay: palette.accentSuccess
        }
    }

    private func verdictSoftFill(_ verdict: BounceAiRetryVerdict) -> Color {
        switch verdict {
        case .doNotRetrySuppress: palette.accentDangerSoft
        case .fixDnsThenRetry: palette.accentAiSoft
        case .verifyAddressAndResend: palette.accentWarningSoft
        case .retryAfterDelay: palette.accentSuccessSoft
        }
    }

    private func l(_ key: String) -> String {
        BounceAiForensicsL10n.string(key, localeCode: localeCode)
    }
}
