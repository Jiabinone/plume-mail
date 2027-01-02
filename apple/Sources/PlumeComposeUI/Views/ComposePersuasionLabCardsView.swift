import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - Local Pre-Scan Metric Strip

package struct PersuasionLocalMetricsStripView: View {
    package let metrics: ComposePersuasionLocalMetrics
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(metrics: ComposePersuasionLocalMetrics, localeCode: String) {
        self.metrics = metrics
        self.localeCode = localeCode
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposePersuasionLabL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private func l(_ key: String) -> String {
        ComposePersuasionLabL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            metricPill(
                icon: "stopwatch",
                text: lf("persuasion.local.metric.skim_fmt", Int64(metrics.estimatedSkimSeconds)),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
            metricPill(
                icon: "text.alignleft",
                text: lf("persuasion.local.metric.words_fmt", Int64(metrics.wordCount)),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
            metricPill(
                icon: metrics.askBuriedWarning ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                text: lf("persuasion.local.metric.ask_fmt", metrics.askPositionLabel),
                fg: metrics.askBuriedWarning ? palette.accentWarning : palette.accentSuccess,
                bg: metrics.askBuriedWarning ? palette.accentWarningSoft : palette.accentSuccessSoft
            )
            metricPill(
                icon: "chart.bar.doc.horizontal",
                text: lf("persuasion.local.metric.evidence_fmt", Int64(metrics.evidenceSignalCount)),
                fg: metrics.evidenceSignalCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: metrics.evidenceSignalCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )
            metricPill(
                icon: metrics.hedgeCount > 0 ? "bubble.left.and.exclamationmark.bubble.right" : "bolt.fill",
                text: metrics.hedgeCount > 0
                    ? lf("persuasion.local.metric.hedge_fmt", Int64(metrics.hedgeCount))
                    : l("persuasion.local.metric.hedge_clean"),
                fg: metrics.hedgeCount > 0 ? palette.accentWarning : palette.accentSuccess,
                bg: metrics.hedgeCount > 0 ? palette.accentWarningSoft : palette.accentSuccessSoft
            )
            metricPill(
                icon: "globe",
                text: lf("persuasion.local.metric.lang_fmt", metrics.detectedLanguageCode.uppercased()),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
        }
    }

    private func metricPill(icon: String, text: String, fg: Color, bg: Color) -> some View {
        Label(text, systemImage: icon)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }
}

// MARK: - Verdict & First-Impression Card

package struct PersuasionVerdictCardView: View {
    package let report: ComposePersuasionLabReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(report: ComposePersuasionLabReport, localeCode: String) {
        self.report = report
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposePersuasionLabL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposePersuasionLabL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var scoreColor: Color {
        if report.readinessScore >= 75 { return palette.accentSuccess }
        if report.readinessScore >= 55 { return palette.accentWarning }
        return palette.accentDanger
    }

    private var scoreSoftBg: Color {
        if report.readinessScore >= 75 { return palette.accentSuccessSoft }
        if report.readinessScore >= 55 { return palette.accentWarningSoft }
        return palette.accentDangerSoft
    }

    private var likelihoodColors: (fg: Color, bg: Color) {
        switch report.replyLikelihood {
        case .high: (palette.accentSuccess, palette.accentSuccessSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .low: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let likePalette = likelihoodColors

        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: report.persona.sfSymbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("persuasion.verdict.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("· \(report.persona.localizedTitle(localeCode: localeCode))")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space2)

                Label(
                    report.replyLikelihood.localizedTitle(localeCode: localeCode),
                    systemImage: "arrowshape.turn.up.left.fill"
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(likePalette.fg)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(likePalette.bg))

                HStack(spacing: 4) {
                    Text(lf("persuasion.verdict.score_fmt", Int64(report.readinessScore)))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(scoreColor)
                    Text(l("persuasion.verdict.score_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(Capsule().fill(scoreSoftBg))
                .overlay(Capsule().strokeBorder(scoreColor.opacity(0.28), lineWidth: 1))
            }

            // Inner monologue box
            VStack(alignment: .leading, spacing: 4) {
                Label(l("persuasion.verdict.monologue_label"), systemImage: "quote.opening")
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(report.firstImpressionMonologue)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(PlumeMetrics.space2 + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft.opacity(palette.isDark ? 0.38 : 0.56))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1)
            )

            if !report.askClarityDiagnosis.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Text(l("persuasion.verdict.ask_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    Text(report.askClarityDiagnosis)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

// MARK: - Selectable Objection & Preemption Clause Card

package struct PersuasionObjectionCardView: View {
    package let objection: PredictedRecipientObjection
    package let index: Int
    package let isSelected: Bool
    package let isCopied: Bool
    package let localeCode: String
    package let onToggleSelect: () -> Void
    package let onCopyClause: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        objection: PredictedRecipientObjection,
        index: Int,
        isSelected: Bool,
        isCopied: Bool,
        localeCode: String,
        onToggleSelect: @escaping () -> Void,
        onCopyClause: @escaping () -> Void
    ) {
        self.objection = objection
        self.index = index
        self.isSelected = isSelected
        self.isCopied = isCopied
        self.localeCode = localeCode
        self.onToggleSelect = onToggleSelect
        self.onCopyClause = onCopyClause
    }

    private func l(_ key: String) -> String {
        ComposePersuasionLabL10n.string(key, localeCode: localeCode)
    }

    private var severityTint: (fg: Color, bg: Color) {
        switch objection.severity {
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .low: (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let tint = severityTint

        HStack(alignment: .top, spacing: 0) {
            Rectangle()
                .fill(tint.fg.opacity(0.85))
                .frame(width: 3.5)

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Button(action: onToggleSelect) {
                        HStack(spacing: 6) {
                            Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                            Text("#\(index + 1) \(objection.title)")
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()

                    Spacer(minLength: 4)

                    Text(objection.severity.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(tint.fg)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(tint.bg))

                    Button(action: onCopyClause) {
                        Label(
                            isCopied ? l("persuasion.objections.copied") : l("persuasion.objections.copy_clause"),
                            systemImage: isCopied ? "checkmark" : "doc.on.doc"
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(isCopied ? palette.accentSuccess : palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }

                if !objection.recipientThought.isEmpty || !objection.culturalRootCause.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        if !objection.recipientThought.isEmpty {
                            HStack(alignment: .top, spacing: 4) {
                                Text(l("persuasion.objections.thought_label"))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkSecondary)
                                Text(objection.recipientThought)
                                    .foregroundStyle(palette.inkPrimary)
                            }
                            .plumeFont(PlumeTypography.caption)
                        }
                        if !objection.culturalRootCause.isEmpty {
                            HStack(alignment: .top, spacing: 4) {
                                Text(l("persuasion.objections.cause_label"))
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkSecondary)
                                Text(objection.culturalRootCause)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .plumeFont(PlumeTypography.caption)
                        }
                    }
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("persuasion.objections.clause_target_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                        Text(objection.preemptionClauseTarget)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.accentPrimarySoft.opacity(0.45) : palette.surfaceSubtle)
                    )

                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("persuasion.objections.clause_back_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                        Text(objection.preemptionClauseBackTranslation)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                }
            }
            .padding(PlumeMetrics.space3)
        }
        .clipShape(cardShape)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                isSelected ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }
}

// MARK: - Strengthened Draft + Back-Translation Verification Card

package struct PersuasionUpgradedDraftCardView: View {
    package let report: ComposePersuasionLabReport
    package let localeCode: String
    @Binding package var isSideBySide: Bool
    package let copiedDraft: Bool
    package let onCopyDraft: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        report: ComposePersuasionLabReport,
        localeCode: String,
        isSideBySide: Binding<Bool>,
        copiedDraft: Bool,
        onCopyDraft: @escaping () -> Void
    ) {
        self.report = report
        self.localeCode = localeCode
        self._isSideBySide = isSideBySide
        self.copiedDraft = copiedDraft
        self.onCopyDraft = onCopyDraft
    }

    private func l(_ key: String) -> String {
        ComposePersuasionLabL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                Text(l("persuasion.upgraded.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Spacer(minLength: PlumeMetrics.space2)

                Picker("", selection: $isSideBySide) {
                    Text(l("persuasion.upgraded.layout_side")).tag(true)
                    Text(l("persuasion.upgraded.layout_stacked")).tag(false)
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 168)

                Button(action: onCopyDraft) {
                    Label(
                        copiedDraft ? l("persuasion.objections.copied") : l("persuasion.upgraded.copy_draft"),
                        systemImage: copiedDraft ? "checkmark" : "doc.on.doc"
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(copiedDraft ? palette.accentSuccess : palette.inkSecondary)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
            }

            if !report.upgradedSubject.isEmpty {
                HStack(spacing: 6) {
                    Text(l("persuasion.upgraded.subject_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)
                    Text(report.upgradedSubject)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }

            if isSideBySide {
                HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                    draftPane(
                        title: l("persuasion.upgraded.target_col"),
                        text: report.upgradedBodyTarget,
                        tint: palette.accentSuccess,
                        bg: palette.surfaceCardElevated
                    )
                    draftPane(
                        title: l("persuasion.upgraded.back_col"),
                        text: report.upgradedBodyBackTranslation,
                        tint: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    draftPane(
                        title: l("persuasion.upgraded.target_col"),
                        text: report.upgradedBodyTarget,
                        tint: palette.accentSuccess,
                        bg: palette.surfaceCardElevated
                    )
                    draftPane(
                        title: l("persuasion.upgraded.back_col"),
                        text: report.upgradedBodyBackTranslation,
                        tint: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func draftPane(title: String, text: String, tint: Color, bg: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }
}
