import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

// MARK: - Complexity Audit KPI Strip

package struct ReaderComplexityKpiStripView: View {
    package let metrics: ReaderComplexityMetrics
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(metrics: ReaderComplexityMetrics, localeCode: String) {
        self.metrics = metrics
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        let factPercent = metrics.factPreservationPercent
        let factText = metrics.totalFactCount == 0
            ? l("plain.kpi.facts_none")
            : lf(
                "plain.kpi.facts_value",
                Int64(factPercent),
                Int64(metrics.preservedFactCount),
                Int64(metrics.totalFactCount)
            )
        let factTint = factPercent == 100 ? palette.accentSuccess : palette.accentWarning

        HStack(spacing: PlumeMetrics.space2 + 2) {
            kpiTile(
                title: l("plain.kpi.time_saved"),
                value: lf(
                    "plain.kpi.time_saved_value",
                    Int64(metrics.secondsSaved),
                    Int64(metrics.estimatedOriginalSeconds),
                    Int64(metrics.estimatedSimplifiedSeconds)
                ),
                tint: metrics.secondsSaved > 0 ? palette.accentPrimary : palette.inkSecondary
            )
            kpiTile(
                title: l("plain.kpi.sentence_len"),
                value: lf(
                    "plain.kpi.sentence_len_value",
                    metrics.originalAvgSentenceLength,
                    metrics.simplifiedAvgSentenceLength
                ),
                tint: palette.accentPrimary
            )
            kpiTile(
                title: l("plain.kpi.reduction"),
                value: lf("plain.kpi.reduction_value", Int64(metrics.complexityReductionPercent)),
                tint: metrics.complexityReductionPercent > 0 ? palette.accentAi : palette.inkSecondary
            )
            kpiTile(
                title: l("plain.kpi.facts"),
                value: factText,
                tint: factTint
            )
        }
    }

    private func kpiTile(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 13, weight: .semibold).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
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
}

// MARK: - Executive BLUF & Decision Callout Card

package struct ReaderExecutiveBriefCardView: View {
    package let report: ReaderPlainLanguageReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(report: ReaderPlainLanguageReport, localeCode: String) {
        self.report = report
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi.opacity(0.45)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    Image(systemName: report.tier.sfSymbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("plain.exec.section"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Text(report.tier.badgeLabel(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                }

                Text(report.headline)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                if !report.tldrBullets.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(Array(report.tldrBullets.enumerated()), id: \.offset) { _, bullet in
                            HStack(alignment: .top, spacing: 7) {
                                Circle()
                                    .fill(palette.accentPrimary)
                                    .frame(width: 5, height: 5)
                                    .padding(.top, 5.5)
                                Text(bullet)
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkPrimary)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }

                if !report.decisionCallout.isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "flag.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l("plain.exec.decision_label"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentPrimary)
                            Text(report.decisionCallout)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft.opacity(0.75))
                    )
                }

                if !report.readabilitySummary.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(l("plain.exec.readability_note")):")
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                        Text(report.readabilitySummary)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - Zero-Fact-Loss Guard Card

package struct ReaderFactLossGuardCardView: View {
    package let factChecks: [ReaderFactAnchorCheck]
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(factChecks: [ReaderFactAnchorCheck], localeCode: String) {
        self.factChecks = factChecks
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        let omittedCount = factChecks.filter { !$0.isPreserved }.count
        let statusTint: Color = {
            if factChecks.isEmpty { return palette.inkSecondary }
            return omittedCount == 0 ? palette.accentSuccess : palette.accentWarning
        }()
        let statusText: String = {
            if factChecks.isEmpty {
                return l("plain.fact.none_detected")
            }
            if omittedCount == 0 {
                return lf("plain.fact.all_preserved", Int64(factChecks.count))
            }
            return lf("plain.fact.omitted_alert", Int64(omittedCount))
        }()

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            tint: omittedCount > 0 ? palette.accentWarning : nil
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: omittedCount == 0 ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(statusTint)
                    Text(l("plain.fact.section"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Text(statusText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(statusTint)
                        .lineLimit(1)
                }

                if !factChecks.isEmpty {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 150), spacing: 6)],
                        alignment: .leading,
                        spacing: 6
                    ) {
                        ForEach(factChecks) { check in
                            factBadge(check)
                        }
                    }
                }
            }
        }
    }

    private func factBadge(_ check: ReaderFactAnchorCheck) -> some View {
        let tint = check.isPreserved ? palette.accentSuccess : palette.accentWarning
        let softBg = check.isPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft
        let statusLabel = ReaderPlainLanguageL10n.string(
            check.isPreserved ? "plain.fact.preserved" : "plain.fact.omitted",
            localeCode: localeCode
        )

        return HStack(spacing: 5) {
            Image(systemName: check.isPreserved ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(check.token)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(statusLabel)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4.5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(softBg.opacity(0.85))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(tint.opacity(0.28), lineWidth: 1)
        )
    }
}

// MARK: - Side-by-Side Bilingual Paragraph Card

package struct ReaderBilingualParagraphCardView: View {
    package let pair: ReaderPlainParagraphPair
    package let localeCode: String
    package let onCopySimplified: (ReaderPlainParagraphPair) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        pair: ReaderPlainParagraphPair,
        localeCode: String,
        onCopySimplified: @escaping (ReaderPlainParagraphPair) -> Void
    ) {
        self.pair = pair
        self.localeCode = localeCode
        self.onCopySimplified = onCopySimplified
    }

    private func l(_ key: String) -> String {
        ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(lf("plain.para.index", Int64(pair.index)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))

                    if let note = pair.clarificationNote, !note.isEmpty {
                        Text(note)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                    }

                    Spacer()

                    PlumeIconButton(
                        systemImage: "doc.on.doc",
                        size: 22,
                        iconSize: 10.5,
                        helpText: l("plain.para.copy"),
                        accessibilityLabelText: l("plain.para.copy")
                    ) {
                        onCopySimplified(pair)
                    }
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("plain.para.original_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(pair.originalText)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle.opacity(0.75))
                    )

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("plain.para.simplified_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                        Text(pair.simplifiedText)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft.opacity(0.38))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.18), lineWidth: 1)
                    )
                }

                if !pair.bilingualGloss.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(l("plain.para.gloss_label")):")
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                        Text(pair.bilingualGloss)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
}

// MARK: - Learner Vocabulary Gloss Card

package struct ReaderLearnerVocabCardView: View {
    package let item: ReaderLearnerVocabItem
    package let localeCode: String
    package let isLockedInGlossary: Bool
    package let onLockToGlossary: (ReaderLearnerVocabItem) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        item: ReaderLearnerVocabItem,
        localeCode: String,
        isLockedInGlossary: Bool,
        onLockToGlossary: @escaping (ReaderLearnerVocabItem) -> Void
    ) {
        self.item = item
        self.localeCode = localeCode
        self.isLockedInGlossary = isLockedInGlossary
        self.onLockToGlossary = onLockToGlossary
    }

    private func l(_ key: String) -> String {
        ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: 7) {
                    Text(item.term)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)

                    if !item.readingOrRegister.isEmpty {
                        Text(item.readingOrRegister)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                    }

                    Spacer()

                    PlumeSubtlePillButton(
                        title: isLockedInGlossary ? l("plain.vocab.locked") : l("plain.vocab.lock"),
                        systemImage: isLockedInGlossary ? "checkmark.seal.fill" : "lock.fill",
                        prominentTint: isLockedInGlossary ? palette.accentSuccess : palette.accentPrimary,
                        horizontalPadding: 9,
                        isDisabled: isLockedInGlossary
                    ) {
                        onLockToGlossary(item)
                    }
                }

                Text(item.plainMeaning)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 6) {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(item.nativeTranslation)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .textSelection(.enabled)
                }

                if !item.exampleContext.isEmpty {
                    Text("\(l("plain.vocab.example_prefix"))\(item.exampleContext)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(2)
                }
            }
        }
    }
}
