import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - Ambiguous Numeric Date Warning Card

/// Highlights numeric dates like `03/04/2027` that carry US vs UK/EU month/day ambiguity
/// and surfaces unambiguous month-name rewrites.
package struct ComposeRegionalAmbiguousDateBannerCard: View {
    package let alerts: [AmbiguousDateAlert]
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(alerts: [AmbiguousDateAlert], localeCode: String) {
        self.alerts = alerts
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeRegionalLocalizerL10n.string(key, localeCode: localeCode)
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
            accentBarColor: palette.accentWarning
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)
                    Text(l("regional.dates.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Text("\(alerts.count)")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentWarningSoft))
                }

                Text(l("regional.dates.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(alerts) { alert in
                        dateRow(alert)
                    }
                }
            }
        }
    }

    private func dateRow(_ alert: AmbiguousDateAlert) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                Text(alert.rawToken)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentDangerSoft)
                    )

                dateChip(label: l("regional.dates.us_label"), value: alert.usInterpretation, tint: palette.inkSecondary, bg: palette.surfaceSubtle)
                dateChip(label: l("regional.dates.intl_label"), value: alert.intlInterpretation, tint: palette.inkSecondary, bg: palette.surfaceSubtle)
                dateChip(label: l("regional.dates.rewrite_label"), value: alert.recommendedRewrite, tint: palette.accentSuccess, bg: palette.accentSuccessSoft)
            }
            Text(alert.rationale)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1)
        )
    }

    private func dateChip(label: String, value: String, tint: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Text("\(label):")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }
}

// MARK: - Fact & Glossary Guard Strip

package struct ComposeRegionalFactGuardStripView: View {
    package let factGuard: RegionalFactGuardReport
    package let summaryNote: String
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        factGuard: RegionalFactGuardReport,
        summaryNote: String,
        localeCode: String
    ) {
        self.factGuard = factGuard
        self.summaryNote = summaryNote
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeRegionalLocalizerL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeRegionalLocalizerL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let tint = factGuard.isClean ? palette.accentSuccess : palette.accentWarning
        let bg = factGuard.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft
        let statusText: String = if factGuard.isClean {
            factGuard.totalCount > 0
                ? lf("regional.fact.clean", Int64(factGuard.preservedCount))
                : l("regional.fact.clean_zero")
        } else {
            lf("regional.fact.warning_fmt", Int64(factGuard.missingTokens.count))
        }

        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: PlumeMetrics.space2) {
                Label(statusText, systemImage: factGuard.isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(bg))

                if !summaryNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(summaryNote)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            if !factGuard.missingTokens.isEmpty {
                Text(lf("regional.fact.missing_fmt", factGuard.missingTokens.joined(separator: ", ")))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentWarning)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(tint.opacity(0.24), lineWidth: 1)
        )
    }
}

// MARK: - Interactive Adaptation Diff Row

package struct ComposeRegionalAdaptationRowView: View {
    package let item: RegionalAdaptationItem
    package let localeCode: String
    package let onToggle: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        item: RegionalAdaptationItem,
        localeCode: String,
        onToggle: @escaping () -> Void
    ) {
        self.item = item
        self.localeCode = localeCode
        self.onToggle = onToggle
    }

    private var categoryTint: Color {
        switch item.category {
        case .vocabulary: palette.accentPrimary
        case .dateTime: palette.accentWarning
        case .currencyTax: palette.accentSuccess
        case .spelling: palette.accentAi
        case .businessConvention: palette.accentPrimary
        case .units: palette.inkSecondary
        }
    }

    package var body: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            Button(action: onToggle) {
                Image(systemName: item.isEnabled ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(item.isEnabled ? palette.accentPrimary : palette.inkTertiary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .padding(.top, 2)

            VStack(alignment: .leading, spacing: 5) {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
                    Label(item.category.localizedTitle(localeCode: localeCode), systemImage: item.category.sfSymbol)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(categoryTint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(categoryTint.opacity(palette.isDark ? 0.18 : 0.12)))

                    Text(item.originalText)
                        .plumeFont(PlumeTypography.caption)
                        .strikethrough(item.isEnabled, color: palette.inkTertiary)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceCard)
                        )

                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    Text(item.localizedText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(item.isEnabled ? palette.accentPrimary : palette.inkTertiary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(item.isEnabled ? palette.accentPrimarySoft : palette.surfaceCard)
                        )
                }

                if !item.explanation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(item.explanation)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(PlumeMetrics.space2 + 2)
        .opacity(item.isEnabled ? 1.0 : 0.62)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(
                    item.isEnabled ? categoryTint.opacity(0.26) : palette.borderSubtle,
                    lineWidth: 1
                )
        )
    }
}

// MARK: - Localized Subject + Body Preview Card

package struct ComposeRegionalPreviewCardView: View {
    package let previewSubject: String
    package let previewBody: String
    package let targetLocale: ComposeRegionalLocale
    package let isCopied: Bool
    package let localeCode: String
    package let onCopy: () -> Void
    package let onApplyBodyOnly: () -> Void
    package let onApplySubjectAndBody: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        previewSubject: String,
        previewBody: String,
        targetLocale: ComposeRegionalLocale,
        isCopied: Bool,
        localeCode: String,
        onCopy: @escaping () -> Void,
        onApplyBodyOnly: @escaping () -> Void,
        onApplySubjectAndBody: @escaping () -> Void
    ) {
        self.previewSubject = previewSubject
        self.previewBody = previewBody
        self.targetLocale = targetLocale
        self.isCopied = isCopied
        self.localeCode = localeCode
        self.onCopy = onCopy
        self.onApplyBodyOnly = onApplyBodyOnly
        self.onApplySubjectAndBody = onApplySubjectAndBody
    }

    private func l(_ key: String) -> String {
        ComposeRegionalLocalizerL10n.string(key, localeCode: localeCode)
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
            accentBarColor: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(l("regional.preview.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Text("\(targetLocale.flagEmoji) \(targetLocale.nativeDisplayName)")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }

                if !previewSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("regional.preview.subject_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                        Text(previewSubject)
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(PlumeMetrics.space2 + 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("regional.preview.body_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)
                    Text(previewBody)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                HStack(spacing: PlumeMetrics.space2) {
                    Button(action: onApplySubjectAndBody) {
                        Label(l("regional.preview.apply_all"), systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()

                    Button(action: onApplyBodyOnly) {
                        Label(l("regional.preview.apply_body"), systemImage: "text.insert")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()

                    Button(action: onCopy) {
                        HStack(spacing: 4) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(l(isCopied ? "regional.preview.copied" : "regional.preview.copy"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()

                    Spacer()
                }
            }
        }
    }
}
