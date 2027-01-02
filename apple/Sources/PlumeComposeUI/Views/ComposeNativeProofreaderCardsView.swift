import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - 4-Axis Native Fluency Scorecard

/// Compact Atelier scorecard summarizing overall native fluency and four linguistic axes.
package struct ComposeNativeFluencyScorecardView: View {
    package let scores: FluencyAxisScores
    package let detectedLanguageName: String
    package let summaryVerdict: String
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        scores: FluencyAxisScores,
        detectedLanguageName: String,
        summaryVerdict: String,
        localeCode: String
    ) {
        self.scores = scores
        self.detectedLanguageName = detectedLanguageName
        self.summaryVerdict = summaryVerdict
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeNativeProofreaderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeNativeProofreaderL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private func scoreColor(_ value: Int) -> Color {
        if value >= 85 { return palette.accentSuccess }
        if value >= 65 { return palette.accentWarning }
        return palette.accentDanger
    }

    package var body: some View {
        let overallTint = scoreColor(scores.overall)
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            borderColor: palette.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    VStack(spacing: 1) {
                        Text("\(scores.overall)")
                            .plumeFont(PlumeTypography.cardTitle)
                            .fontWeight(.bold)
                            .foregroundStyle(overallTint)
                        Text(l("native_proof.score.overall"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(overallTint.opacity(palette.isDark ? 0.16 : 0.10))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(overallTint.opacity(0.28), lineWidth: 1)
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(lf("native_proof.score.detected_lang_fmt", detectedLanguageName))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentAiSoft))
                        }
                        Text(summaryVerdict)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                HStack(spacing: PlumeMetrics.space3) {
                    axisMeter(title: l("native_proof.score.grammar"), score: scores.grammar)
                    axisMeter(title: l("native_proof.score.idiomaticity"), score: scores.idiomaticity)
                    axisMeter(title: l("native_proof.score.honorifics"), score: scores.honorificConsistency)
                    axisMeter(title: l("native_proof.score.flow"), score: scores.naturalFlow)
                }
            }
        }
    }

    private func axisMeter(title: String, score: Int) -> some View {
        let tint = scoreColor(score)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text("\(score)")
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(tint)
            }
            ProgressView(value: Double(score), total: 100)
                .progressViewStyle(.linear)
                .tint(tint)
                .controlSize(.small)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Span-Level Finding Card

/// Individual L1-interference, grammar, false-friend, or honorific span card with
/// Original -> Native diff, bilingual linguistic explanation, rule tag, and checkbox toggle.
package struct ComposeNativeProofreadFindingCardView: View {
    package let finding: ProofreadSpanFinding
    package let isSelected: Bool
    package let localeCode: String
    package let onToggle: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        finding: ProofreadSpanFinding,
        isSelected: Bool,
        localeCode: String,
        onToggle: @escaping () -> Void
    ) {
        self.finding = finding
        self.isSelected = isSelected
        self.localeCode = localeCode
        self.onToggle = onToggle
    }

    private func l(_ key: String) -> String {
        ComposeNativeProofreaderL10n.string(key, localeCode: localeCode)
    }

    private var severityTint: Color {
        switch finding.severity {
        case .critical: palette.accentDanger
        case .moderate: palette.accentWarning
        case .polish: palette.accentPrimary
        }
    }

    private var severitySoft: Color {
        switch finding.severity {
        case .critical: palette.accentDangerSoft
        case .moderate: palette.accentWarningSoft
        case .polish: palette.accentPrimarySoft
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: severityTint,
            borderColor: isSelected ? severityTint.opacity(0.32) : palette.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                diffComparisonRow
                whyBlock
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Toggle(
                l("native_proof.finding.include_fix"),
                isOn: Binding(
                    get: { isSelected },
                    set: { _ in onToggle() }
                )
            )
            .toggleStyle(.checkbox)
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkPrimary)

            Label(finding.category.localizedTitle(localeCode: localeCode), systemImage: finding.category.sfSymbol)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.surfaceSubtle))

            Text(finding.severity.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(severityTint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(severitySoft))

            Text(finding.nativeRuleTag)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space2)

            Text(finding.isFromAi ? l("native_proof.finding.source_ai") : l("native_proof.finding.source_local"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(finding.isFromAi ? palette.accentAi : palette.inkTertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(finding.isFromAi ? palette.accentAiSoft : palette.surfaceSubtle))
        }
    }

    private var diffComparisonRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l("native_proof.finding.original_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentDanger)
                Text(finding.originalText)
                    .plumeFont(PlumeTypography.caption)
                    .strikethrough(true, color: palette.accentDanger.opacity(0.65))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentDangerSoft.opacity(0.55))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentDanger.opacity(0.22), lineWidth: 1)
            )

            Image(systemName: "arrow.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .padding(.top, 18)

            VStack(alignment: .leading, spacing: 3) {
                Text(l("native_proof.finding.suggested_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentSuccess)
                Text(finding.suggestedText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentSuccessSoft.opacity(0.62))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentSuccess.opacity(0.24), lineWidth: 1)
            )
        }
    }

    private var whyBlock: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l("native_proof.finding.why_label"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
            Text(finding.whyNativeNotices)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
    }
}

// MARK: - Live Preview & Fact-Guard Card

/// Real-time preview of the resulting editable draft with fact-token preservation verification.
package struct ComposeNativeLivePreviewCardView: View {
    package let selectivePreviewText: String
    package let fullRewriteText: String
    package let factGuard: ProofreadFactGuardResult
    @Binding package var showFullRewriteTab: Bool
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        selectivePreviewText: String,
        fullRewriteText: String,
        factGuard: ProofreadFactGuardResult,
        showFullRewriteTab: Binding<Bool>,
        localeCode: String
    ) {
        self.selectivePreviewText = selectivePreviewText
        self.fullRewriteText = fullRewriteText
        self.factGuard = factGuard
        self._showFullRewriteTab = showFullRewriteTab
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeNativeProofreaderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeNativeProofreaderL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let displayedText = showFullRewriteTab && !fullRewriteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? fullRewriteText
            : selectivePreviewText

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            borderColor: factGuard.isSafe ? palette.accentSuccess.opacity(0.26) : palette.accentWarning.opacity(0.36)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("native_proof.preview.title"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("native_proof.preview.subtitle"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    Picker("", selection: $showFullRewriteTab) {
                        Text(l("native_proof.preview.selective_tab")).tag(false)
                        Text(l("native_proof.preview.full_rewrite_tab")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 260)
                }

                factGuardBanner

                Text(displayedText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
        }
    }

    private var factGuardBanner: some View {
        let tint = factGuard.isSafe ? palette.accentSuccess : palette.accentWarning
        let bg = factGuard.isSafe ? palette.accentSuccessSoft : palette.accentWarningSoft
        let altered = (factGuard.missingTokens + factGuard.addedTokens).prefix(4).joined(separator: ", ")
        let message = factGuard.isSafe
            ? l("native_proof.fact_guard.safe")
            : lf("native_proof.fact_guard.warn_fmt", altered)

        return HStack(spacing: 6) {
            Image(systemName: factGuard.isSafe ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }
}
