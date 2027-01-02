import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Top fidelity score ring + verdict summary card.
package struct TranslationFidelityQaScoreBannerCard: View {
    package let report: TranslationQaReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(report: TranslationQaReport, localeCode: String) {
        self.report = report
        self.localeCode = localeCode
    }

    private var verdictColor: Color {
        switch report.verdict {
        case .verified: palette.accentSuccess
        case .reviewRecommended: palette.accentWarning
        case .criticalRisk: palette.accentDanger
        }
    }

    private var verdictSoftColor: Color {
        switch report.verdict {
        case .verified: palette.accentSuccessSoft
        case .reviewRecommended: palette.accentWarningSoft
        case .criticalRisk: palette.accentDangerSoft
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: verdictColor,
            tint: verdictColor.opacity(0.6)
        ) {
            HStack(spacing: PlumeMetrics.space4) {
                scoreRing
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: report.verdict.systemImage)
                                .font(.system(size: 11, weight: .semibold))
                            Text(report.verdict.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(verdictColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(verdictSoftColor))

                        pillBadge(
                            TranslationFidelityQaL10n.format(
                                "qa.score.findings_count",
                                localeCode: localeCode,
                                Int64(report.findings.count)
                            ),
                            fg: palette.inkSecondary,
                            bg: palette.surfaceSubtle
                        )

                        if report.appliedCount > 0 {
                            pillBadge(
                                TranslationFidelityQaL10n.format(
                                    "qa.score.applied_count",
                                    localeCode: localeCode,
                                    Int64(report.appliedCount)
                                ),
                                fg: palette.accentSuccess,
                                bg: palette.accentSuccessSoft
                            )
                        }
                    }

                    Text(report.localizedSummary(localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var scoreRing: some View {
        let progress = Double(min(100, max(0, report.fidelityScore))) / 100.0
        return ZStack {
            Circle()
                .stroke(palette.borderSubtle, lineWidth: 5)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(verdictColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(report.fidelityScore)")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkPrimary)
                Text("/ 100")
                    .font(.system(size: 9, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .frame(width: 58, height: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(TranslationFidelityQaL10n.string("qa.score.title", localeCode: localeCode)): \(report.fidelityScore)")
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
    }
}

/// 4-tile zero-token deterministic pre-audit telemetry strip.
package struct TranslationFidelityQaLocalChecksStrip: View {
    package let checks: TranslationQaLocalCheckSummary
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(checks: TranslationQaLocalCheckSummary, localeCode: String) {
        self.checks = checks
        self.localeCode = localeCode
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "bolt.shield")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(TranslationFidelityQaL10n.string("qa.local.section_title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Text(TranslationFidelityQaL10n.string("qa.local.zero_token_badge", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                Spacer()
            }

            HStack(spacing: PlumeMetrics.space2) {
                numericTile
                polarityTile
                collapseTile
                glossaryTile
            }
        }
    }

    private var numericTile: some View {
        let hasIssue = !checks.missingNumbers.isEmpty
        let detail = hasIssue
            ? TranslationFidelityQaL10n.format(
                "qa.local.numeric.missing",
                localeCode: localeCode,
                Int64(checks.missingNumbers.count),
                checks.missingNumbers.prefix(2).joined(separator: ", ")
            )
            : TranslationFidelityQaL10n.format(
                "qa.local.numeric.ok",
                localeCode: localeCode,
                Int64(checks.numericMatchCount)
            )
        return checkTile(
            title: TranslationFidelityQaL10n.string("qa.local.numeric.title", localeCode: localeCode),
            detail: detail,
            icon: "number.circle",
            isAlert: hasIssue,
            isCritical: hasIssue
        )
    }

    private var polarityTile: some View {
        let hasIssue = !checks.negationRiskParagraphs.isEmpty
        let detail = hasIssue
            ? TranslationFidelityQaL10n.format(
                "qa.local.polarity.risk",
                localeCode: localeCode,
                checks.negationRiskParagraphs.map(String.init).joined(separator: ",")
            )
            : TranslationFidelityQaL10n.string("qa.local.polarity.ok", localeCode: localeCode)
        return checkTile(
            title: TranslationFidelityQaL10n.string("qa.local.polarity.title", localeCode: localeCode),
            detail: detail,
            icon: "arrow.left.arrow.right.circle",
            isAlert: hasIssue,
            isCritical: hasIssue
        )
    }

    private var collapseTile: some View {
        let hasIssue = !checks.lengthCollapseParagraphs.isEmpty
        let detail = hasIssue
            ? TranslationFidelityQaL10n.format(
                "qa.local.collapse.risk",
                localeCode: localeCode,
                checks.lengthCollapseParagraphs.map(String.init).joined(separator: ",")
            )
            : TranslationFidelityQaL10n.string("qa.local.collapse.ok", localeCode: localeCode)
        return checkTile(
            title: TranslationFidelityQaL10n.string("qa.local.collapse.title", localeCode: localeCode),
            detail: detail,
            icon: "text.alignleft",
            isAlert: hasIssue,
            isCritical: false
        )
    }

    private var glossaryTile: some View {
        let hasMiss = !checks.glossaryMissedTerms.isEmpty
        let detail: String = {
            if hasMiss {
                return TranslationFidelityQaL10n.format(
                    "qa.local.glossary.missed",
                    localeCode: localeCode,
                    Int64(checks.glossaryMissedTerms.count),
                    checks.glossaryMissedTerms.first ?? ""
                )
            }
            if checks.glossaryCheckedCount == 0 {
                return TranslationFidelityQaL10n.string("qa.local.glossary.none", localeCode: localeCode)
            }
            return TranslationFidelityQaL10n.format(
                "qa.local.glossary.ok",
                localeCode: localeCode,
                Int64(checks.glossaryCheckedCount)
            )
        }()
        return checkTile(
            title: TranslationFidelityQaL10n.string("qa.local.glossary.title", localeCode: localeCode),
            detail: detail,
            icon: "character.book.closed",
            isAlert: hasMiss,
            isCritical: false
        )
    }

    private func checkTile(
        title: String,
        detail: String,
        icon: String,
        isAlert: Bool,
        isCritical: Bool
    ) -> some View {
        let tint: Color = isAlert
            ? (isCritical ? palette.accentDanger : palette.accentWarning)
            : palette.accentSuccess
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            Text(detail)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(isAlert ? tint : palette.inkPrimary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                isAlert ? tint.opacity(0.38) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }
}

/// Detailed bilingual comparison card for a single `TranslationQaFinding`,
/// displaying Source -> Current Translation -> Blind Back-Translation -> Suggested Patch.
package struct TranslationFidelityQaFindingCard: View {
    package let finding: TranslationQaFinding
    package let localeCode: String
    package let isTermAlreadyLocked: Bool
    package let onApplyFix: () -> Void
    package let onLockGlossary: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        finding: TranslationQaFinding,
        localeCode: String,
        isTermAlreadyLocked: Bool,
        onApplyFix: @escaping () -> Void,
        onLockGlossary: @escaping () -> Void
    ) {
        self.finding = finding
        self.localeCode = localeCode
        self.isTermAlreadyLocked = isTermAlreadyLocked
        self.onApplyFix = onApplyFix
        self.onLockGlossary = onLockGlossary
    }

    private var severityColor: Color {
        if finding.isApplied { return palette.accentSuccess }
        switch finding.severity {
        case .critical: return palette.accentDanger
        case .warning: return palette.accentWarning
        case .info: return palette.accentPrimary
        }
    }

    private var severitySoft: Color {
        if finding.isApplied { return palette.accentSuccessSoft }
        switch finding.severity {
        case .critical: return palette.accentDangerSoft
        case .warning: return palette.accentWarningSoft
        case .info: return palette.accentPrimarySoft
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: severityColor,
            tint: finding.isApplied ? palette.accentSuccess.opacity(0.45) : nil
        ) {
            VStack(alignment: .leading, spacing: 10) {
                headerRow
                explanationRow
                comparisonGrid
                if !finding.suggestedReplacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    suggestedPatchBox
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 7) {
            HStack(spacing: 4) {
                Image(systemName: finding.severity.systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(finding.severity.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(severityColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(severitySoft))

            HStack(spacing: 4) {
                Image(systemName: finding.category.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(finding.category.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.surfaceSubtle))

            Text(
                TranslationFidelityQaL10n.format(
                    "qa.card.paragraph_badge",
                    localeCode: localeCode,
                    Int64(finding.paragraphIndex)
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(palette.inkTertiary)

            Spacer()

            if finding.hasGlossarySuggestion {
                if isTermAlreadyLocked {
                    Label(
                        TranslationFidelityQaL10n.string("qa.card.glossary_locked_badge", localeCode: localeCode),
                        systemImage: "checkmark.circle.fill"
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentAiSoft))
                } else {
                    PlumeSubtlePillButton(
                        title: TranslationFidelityQaL10n.string("qa.card.lock_glossary", localeCode: localeCode),
                        systemImage: "character.book.closed",
                        prominentTint: palette.accentAi,
                        horizontalPadding: 8
                    ) {
                        onLockGlossary()
                    }
                }
            }

            if finding.isApplied {
                Label(
                    TranslationFidelityQaL10n.string("qa.card.applied_badge", localeCode: localeCode),
                    systemImage: "checkmark.seal.fill"
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(palette.accentSuccessSoft))
            } else if finding.canApplyFix {
                PlumeSubtlePillButton(
                    title: TranslationFidelityQaL10n.string("qa.card.apply_fix", localeCode: localeCode),
                    systemImage: "wand.and.stars",
                    prominentTint: severityColor,
                    horizontalPadding: 10
                ) {
                    onApplyFix()
                }
            }
        }
    }

    private var explanationRow: some View {
        Text(finding.localizedExplanation(localeCode: localeCode))
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var comparisonGrid: some View {
        VStack(alignment: .leading, spacing: 7) {
            if !finding.sourceExcerpt.isEmpty {
                excerptBox(
                    label: TranslationFidelityQaL10n.string("qa.card.source_excerpt", localeCode: localeCode),
                    text: finding.sourceExcerpt,
                    accent: palette.inkSecondary,
                    fill: palette.surfaceSubtle.opacity(0.65),
                    border: palette.borderSubtle,
                    hint: nil
                )
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                if !finding.currentTranslationExcerpt.isEmpty {
                    excerptBox(
                        label: TranslationFidelityQaL10n.string("qa.card.current_translation", localeCode: localeCode),
                        text: finding.currentTranslationExcerpt,
                        accent: finding.isApplied ? palette.inkTertiary : palette.inkSecondary,
                        fill: palette.surfaceCard,
                        border: palette.borderSubtle,
                        hint: nil,
                        strikethrough: finding.isApplied
                    )
                }

                if !finding.blindBackTranslation.isEmpty {
                    excerptBox(
                        label: TranslationFidelityQaL10n.string("qa.card.blind_backtranslation", localeCode: localeCode),
                        text: finding.blindBackTranslation,
                        accent: finding.isApplied ? palette.inkTertiary : severityColor,
                        fill: finding.isApplied ? palette.surfaceSubtle.opacity(0.4) : severitySoft.opacity(0.42),
                        border: finding.isApplied ? palette.borderSubtle : severityColor.opacity(0.35),
                        hint: TranslationFidelityQaL10n.string("qa.card.blind_backtranslation_hint", localeCode: localeCode)
                    )
                }
            }
        }
    }

    private var suggestedPatchBox: some View {
        excerptBox(
            label: TranslationFidelityQaL10n.string("qa.card.suggested_fix", localeCode: localeCode),
            text: finding.suggestedReplacement,
            accent: palette.accentSuccess,
            fill: palette.accentSuccessSoft.opacity(0.5),
            border: palette.accentSuccess.opacity(0.36),
            hint: nil
        )
    }

    private func excerptBox(
        label: String,
        text: String,
        accent: Color,
        fill: Color,
        border: Color,
        hint: String?,
        strikethrough: Bool = false
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(label)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(accent)
                if let hint, !hint.isEmpty {
                    Text("· \(hint)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(strikethrough ? palette.inkTertiary : palette.inkPrimary)
                .strikethrough(strikethrough, color: palette.inkTertiary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(fill))
        .overlay(shape.strokeBorder(border, lineWidth: 1))
    }
}

/// Severity & category filter pills for the QA Studio.
package struct TranslationFidelityQaFilterStrip: View {
    package let report: TranslationQaReport
    package let localeCode: String
    @Binding package var severityFilter: TranslationQaSeverityFilter
    @Binding package var categoryFilter: TranslationQaCategoryFilter

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        report: TranslationQaReport,
        localeCode: String,
        severityFilter: Binding<TranslationQaSeverityFilter>,
        categoryFilter: Binding<TranslationQaCategoryFilter>
    ) {
        self.report = report
        self.localeCode = localeCode
        self._severityFilter = severityFilter
        self._categoryFilter = categoryFilter
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(TranslationQaSeverityFilter.allCases) { filter in
                        let count: Int = switch filter {
                        case .all: report.findings.count
                        case .critical: report.findings.filter { $0.severity == .critical }.count
                        case .warning: report.findings.filter { $0.severity == .warning }.count
                        case .info: report.findings.filter { $0.severity == .info }.count
                        }
                        filterPill(
                            title: filter.localizedTitle(localeCode: localeCode),
                            count: count,
                            isSelected: severityFilter == filter,
                            tint: palette.accentPrimary
                        ) {
                            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                                severityFilter = filter
                            }
                        }
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(TranslationQaCategoryFilter.allCases) { cat in
                        let count: Int = switch cat {
                        case .all: report.findings.count
                        case .polarityFlip: report.findings.filter { $0.category == .polarityFlip }.count
                        case .omission: report.findings.filter { $0.category == .omission }.count
                        case .numericDrift: report.findings.filter { $0.category == .numericDrift }.count
                        case .modalityShift: report.findings.filter { $0.category == .modalityShift }.count
                        case .glossaryDrift: report.findings.filter { $0.category == .glossaryDrift }.count
                        }
                        filterPill(
                            title: cat.localizedTitle(localeCode: localeCode),
                            count: count,
                            isSelected: categoryFilter == cat,
                            tint: palette.accentAi
                        ) {
                            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                                categoryFilter = cat
                            }
                        }
                    }
                }
            }
        }
    }

    private func filterPill(
        title: String,
        count: Int,
        isSelected: Bool,
        tint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(isSelected ? .semibold : .medium)
                Text("\(count)")
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 0.5)
                    .background(Capsule().fill(isSelected ? tint.opacity(0.20) : palette.surfaceSubtle))
            }
            .foregroundStyle(isSelected ? tint : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? tint.opacity(0.11) : palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? tint.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
    }
}
