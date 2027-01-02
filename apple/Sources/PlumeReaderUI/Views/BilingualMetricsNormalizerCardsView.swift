import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Card rendering a normalized regional date, timezone conversion, currency/fiscal term, or unit fact.
package struct MetricNormalizedItemCardView: View {
    package let item: NormalizedMetricItem
    package let localeCode: String
    package let onCopy: (String) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        item: NormalizedMetricItem,
        localeCode: String,
        onCopy: @escaping (String) -> Void
    ) {
        self.item = item
        self.localeCode = localeCode
        self.onCopy = onCopy
    }

    private func l(_ key: String) -> String {
        BilingualMetricsNormalizerL10n.string(key, localeCode: localeCode)
    }

    private var severityTone: (fg: Color, bg: Color) {
        switch item.severity {
        case .verified:
            (palette.accentSuccess, palette.accentSuccessSoft)
        case .warning:
            (palette.accentWarning, palette.accentWarningSoft)
        case .critical:
            (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    package var body: some View {
        let tone = severityTone
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: item.isAmbiguous ? tone.fg : palette.accentPrimary.opacity(0.65),
            tint: item.isAmbiguous ? tone.fg : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 8) {
                    Label(item.category.localizedTitle(localeCode: localeCode), systemImage: item.category.systemImage)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))

                    Label(item.severity.localizedTitle(localeCode: localeCode), systemImage: item.severity.systemImage)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(tone.fg)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(tone.bg))

                    if item.isAmbiguous {
                        Text(l("metrics.card.ambiguous_tag"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentWarning)
                    }

                    Spacer()

                    Text(item.sourceOrigin.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    PlumeIconButton(
                        systemImage: "doc.on.doc",
                        size: 24,
                        iconSize: 11,
                        helpText: l("metrics.card.copy_item"),
                        accessibilityLabelText: l("metrics.card.copy_item")
                    ) {
                        onCopy(item.normalizedValue)
                    }
                }

                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("metrics.card.original"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(item.originalExcerpt)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }

                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("metrics.card.normalized"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(item.normalizedValue)
                            .font(.system(size: 13.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }

                    Spacer(minLength: 0)
                }

                if !item.secondaryDisplay.isEmpty {
                    Text(item.secondaryDisplay)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .textSelection(.enabled)
                }

                if !item.bilingualExplanation.isEmpty {
                    Text(item.bilingualExplanation)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }

                if !item.disambiguationNote.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(tone.fg)
                        Text(item.disambiguationNote)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

/// Card surfacing numeric, currency, or date fidelity drift between original email text and active translation.
package struct TranslationDriftCardView: View {
    package let finding: TranslationDriftFinding
    package let localeCode: String
    package let onCopyFix: (String) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        finding: TranslationDriftFinding,
        localeCode: String,
        onCopyFix: @escaping (String) -> Void
    ) {
        self.finding = finding
        self.localeCode = localeCode
        self.onCopyFix = onCopyFix
    }

    private func l(_ key: String) -> String {
        BilingualMetricsNormalizerL10n.string(key, localeCode: localeCode)
    }

    private var accentColor: Color {
        finding.severity == .critical ? palette.accentDanger : palette.accentWarning
    }

    private var softColor: Color {
        finding.severity == .critical ? palette.accentDangerSoft : palette.accentWarningSoft
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: accentColor,
            tint: accentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 8) {
                    Label(finding.severity.localizedTitle(localeCode: localeCode), systemImage: finding.severity.systemImage)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(softColor))

                    Spacer()

                    PlumeSubtlePillButton(
                        title: l("metrics.drift.copy_fix"),
                        systemImage: "doc.on.doc",
                        horizontalPadding: 9
                    ) {
                        onCopyFix(finding.suggestedFix)
                    }
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("metrics.drift.original_token"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(finding.originalToken)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("metrics.drift.translated_token"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(finding.translatedToken)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .foregroundStyle(accentColor)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text(finding.issueSummary)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Text("\(l("metrics.drift.suggested_fix")):")
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentSuccess)
                    Text(finding.suggestedFix)
                        .font(.system(size: 12, weight: .medium).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentSuccessSoft.opacity(0.65))
                )
            }
        }
    }
}

/// Bottom action card offering side-by-side bilingual confirmation snippets and reply handoff.
package struct BilingualConfirmationCardView: View {
    package let draft: BilingualConfirmationDraft
    package let localeCode: String
    package let onCopyBilingual: () -> Void
    package let onCopyTarget: () -> Void
    package let onOpenReply: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        draft: BilingualConfirmationDraft,
        localeCode: String,
        onCopyBilingual: @escaping () -> Void,
        onCopyTarget: @escaping () -> Void,
        onOpenReply: @escaping () -> Void
    ) {
        self.draft = draft
        self.localeCode = localeCode
        self.onCopyBilingual = onCopyBilingual
        self.onCopyTarget = onCopyTarget
        self.onOpenReply = onOpenReply
    }

    private func l(_ key: String) -> String {
        BilingualMetricsNormalizerL10n.string(key, localeCode: localeCode)
    }

    private var hasDistinctNativeText: Bool {
        let a = draft.targetLanguageText.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = draft.nativeLanguageText.trimmingCharacters(in: .whitespacesAndNewlines)
        return !b.isEmpty && a != b
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 13, leading: 15, bottom: 13, trailing: 15),
            elevation: .floating,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: 8) {
                    Image(systemName: "text.badge.checkmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(l("metrics.confirm.title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("metrics.confirm.subtitle"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    snippetPane(
                        title: l("metrics.confirm.target_pane"),
                        text: draft.targetLanguageText
                    )

                    if hasDistinctNativeText {
                        snippetPane(
                            title: l("metrics.confirm.native_pane"),
                            text: draft.nativeLanguageText
                        )
                    }
                }

                HStack(spacing: PlumeMetrics.space2) {
                    PlumeSubtlePillButton(
                        title: l("metrics.confirm.copy_bilingual"),
                        systemImage: "doc.on.doc",
                        horizontalPadding: 10
                    ) {
                        onCopyBilingual()
                    }

                    PlumeSubtlePillButton(
                        title: l("metrics.confirm.copy_target"),
                        systemImage: "doc.plaintext",
                        horizontalPadding: 10
                    ) {
                        onCopyTarget()
                    }

                    Spacer()

                    PlumeSubtlePillButton(
                        title: l("metrics.confirm.open_reply"),
                        systemImage: "arrowshape.turn.up.left.fill",
                        prominentTint: palette.accentPrimary,
                        horizontalPadding: 12
                    ) {
                        onOpenReply()
                    }
                }
            }
        }
    }

    private func snippetPane(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)
            Text(text)
                .plumeFont(PlumeTypography.callout)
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
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
