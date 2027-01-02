import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - Consistency Health Score Banner

/// Compact Atelier scorecard summarizing overall consistency score (0-100),
/// draft language, glossary rules checked, fact checks run, and category counts.
package struct ComposeConsistencyScoreBannerView: View {
    package let report: ComposeConsistencyAuditReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(report: ComposeConsistencyAuditReport, localeCode: String) {
        self.report = report
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeConsistencyAuditL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeConsistencyAuditL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private func scoreColor(_ score: Int) -> Color {
        if score >= 85 { return palette.accentSuccess }
        if score >= 65 { return palette.accentWarning }
        return palette.accentDanger
    }

    package var body: some View {
        let tint = scoreColor(report.consistencyScore)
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
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    VStack(spacing: 1) {
                        Text("\(report.consistencyScore)")
                            .plumeFont(PlumeTypography.windowTitle)
                            .fontWeight(.bold)
                            .foregroundStyle(tint)
                        Text(l("consistency.banner.score_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(tint.opacity(palette.isDark ? 0.16 : 0.10))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                    )

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            metricChip(
                                text: lf("consistency.banner.lang_fmt", report.detectedDraftLanguage),
                                fg: palette.accentAi,
                                bg: palette.accentAiSoft
                            )
                            metricChip(
                                text: lf("consistency.banner.glossary_checked_fmt", Int64(report.glossaryCheckedCount)),
                                fg: palette.accentPrimary,
                                bg: palette.accentPrimarySoft
                            )
                            metricChip(
                                text: lf("consistency.banner.fact_checks_fmt", Int64(report.factChecksCount)),
                                fg: palette.inkSecondary,
                                bg: palette.surfaceSubtle
                            )
                            if report.openFindingsCount > 0 {
                                metricChip(
                                    text: lf("consistency.banner.open_issues_fmt", Int64(report.openFindingsCount)),
                                    fg: palette.accentWarning,
                                    bg: palette.accentWarningSoft
                                )
                            }
                        }

                        Text(report.summaryBilingual)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func metricChip(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1)
    }
}

// MARK: - Individual Finding Card

/// Displays an actionable consistency finding with red/green diff pill, source evidence,
/// bilingual rationale, and 1-click Apply / Dismiss / Restore controls.
package struct ComposeConsistencyFindingCardView: View {
    package let finding: ConsistencyAuditFinding
    package let localeCode: String
    package let onApply: () -> Void
    package let onDismiss: () -> Void
    package let onRestore: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        finding: ConsistencyAuditFinding,
        localeCode: String,
        onApply: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onRestore: @escaping () -> Void
    ) {
        self.finding = finding
        self.localeCode = localeCode
        self.onApply = onApply
        self.onDismiss = onDismiss
        self.onRestore = onRestore
    }

    private func l(_ key: String) -> String {
        ComposeConsistencyAuditL10n.string(key, localeCode: localeCode)
    }

    private var severityTint: Color {
        switch finding.severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentPrimary
        }
    }

    private var severitySoft: Color {
        switch finding.severity {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .low: palette.accentPrimarySoft
        }
    }

    package var body: some View {
        let effectiveAccent: Color = finding.isApplied
            ? palette.accentSuccess
            : (finding.isDismissed ? palette.borderStrong : severityTint)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: effectiveAccent,
            borderColor: finding.isOpen ? severityTint.opacity(0.28) : palette.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow

                Text(finding.title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .opacity(finding.isDismissed ? 0.65 : 1.0)
                    .fixedSize(horizontal: false, vertical: true)

                if !finding.foundText.isEmpty || !finding.suggestedText.isEmpty {
                    diffComparisonRow
                }

                if let evidence = finding.sourceReference, !evidence.isEmpty {
                    evidenceCallout(evidence)
                }

                rationaleBlock
                actionRow
            }
            .opacity(finding.isDismissed ? 0.72 : 1.0)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Label(
                finding.category.localizedTitle(localeCode: localeCode),
                systemImage: finding.category.sfSymbol
            )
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

            Text(finding.field.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.accentPrimarySoft))

            Spacer(minLength: PlumeMetrics.space2)

            Text(finding.isFromAi ? l("consistency.finding.source_ai") : l("consistency.finding.source_local"))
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
                Text(l("consistency.finding.found_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentDanger)
                Text(finding.foundText)
                    .plumeFont(PlumeTypography.caption)
                    .strikethrough(true, color: palette.accentDanger.opacity(0.68))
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
                Text(l("consistency.finding.suggested_label"))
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

    private func evidenceCallout(_ evidence: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("consistency.finding.evidence_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(evidence)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentAiSoft.opacity(0.55))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1)
        )
    }

    private var rationaleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(l("consistency.finding.rationale_label"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
            Text(finding.bilingualRationale)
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

    private var actionRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer(minLength: 0)

            if finding.isApplied {
                Label(l("consistency.action.applied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentSuccessSoft))
            } else if finding.isDismissed {
                Text(l("consistency.action.dismissed"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Button(l("consistency.action.restore_finding")) {
                    onRestore()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            } else {
                Button(l("consistency.action.dismiss")) {
                    onDismiss()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                if finding.canApplyFix {
                    Button {
                        onApply()
                    } label: {
                        Label(l("consistency.action.apply_fix"), systemImage: "wand.and.stars")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
        }
    }
}

// MARK: - Glossary Lock Strip

/// Suggested domain-term strip enabling 1-click persistence into `TranslationGlossaryStore`.
package struct ComposeConsistencyGlossaryLockStripView: View {
    package let candidates: [ConsistencyGlossaryCandidate]
    package let localeCode: String
    package let onLockCandidate: (ConsistencyGlossaryCandidate) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        candidates: [ConsistencyGlossaryCandidate],
        localeCode: String,
        onLockCandidate: @escaping (ConsistencyGlossaryCandidate) -> Void
    ) {
        self.candidates = candidates
        self.localeCode = localeCode
        self.onLockCandidate = onLockCandidate
    }

    private func l(_ key: String) -> String {
        ComposeConsistencyAuditL10n.string(key, localeCode: localeCode)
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
            borderColor: palette.accentPrimary.opacity(0.24)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "character.book.closed.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(l("consistency.glossary.section_title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }

                Text(l("consistency.glossary.section_subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)

                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(candidates) { candidate in
                        candidateRow(candidate)
                    }
                }
            }
        }
    }

    private func candidateRow(_ candidate: ConsistencyGlossaryCandidate) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(candidate.sourceTerm)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: "arrow.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Text(
                        candidate.preserveOriginal || candidate.targetTerm.isEmpty
                            ? l("consistency.glossary.preserve_original")
                            : candidate.targetTerm
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                }
                if !candidate.note.isEmpty {
                    Text(candidate.note)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            if candidate.isLocked {
                Label(l("consistency.action.locked_term"), systemImage: "lock.fill")
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentSuccessSoft))
            } else {
                Button {
                    onLockCandidate(candidate)
                } label: {
                    Label(l("consistency.action.lock_term"), systemImage: "lock.badge.plus")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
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
