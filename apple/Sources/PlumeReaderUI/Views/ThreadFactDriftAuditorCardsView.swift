import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Consistency scorecard header showing 0-100 score, verdict pill, severity counters, and executive summary.
@MainActor
package struct ThreadFactDriftScorecardView: View {
    package let report: ThreadFactDriftReport
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(report: ThreadFactDriftReport, localeCode: String) {
        self.report = report
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ThreadFactDriftAuditorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ThreadFactDriftAuditorL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var verdictTint: Color {
        switch report.verdict {
        case .consistent: palette.accentSuccess
        case .minorDrift: palette.accentWarning
        case .contradictionDetected: palette.accentDanger
        }
    }

    private var verdictSoftTint: Color {
        switch report.verdict {
        case .consistent: palette.accentSuccessSoft
        case .minorDrift: palette.accentWarningSoft
        case .contradictionDetected: palette.accentDangerSoft
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: verdictTint
        ) {
            HStack(alignment: .center, spacing: PlumeMetrics.space4) {
                VStack(spacing: 2) {
                    Text("\(report.consistencyScore)")
                        .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(verdictTint)
                    Text(l("fact_drift.score.label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                .frame(minWidth: 74)
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(verdictSoftTint.opacity(0.7))
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 7) {
                        badgePill(
                            icon: report.verdict.sfSymbol,
                            text: report.verdict.localizedTitle(localeCode: localeCode),
                            fg: verdictTint,
                            bg: verdictSoftTint
                        )
                        badgePill(
                            icon: "envelope.stack",
                            text: lf("fact_drift.score.messages_analyzed", Int64(report.analyzedMessageCount)),
                            fg: palette.inkSecondary,
                            bg: palette.surfaceSubtle
                        )
                        badgePill(
                            icon: "exclamationmark.bubble",
                            text: lf("fact_drift.score.unresolved_count", Int64(report.unresolvedCount)),
                            fg: report.unresolvedCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                            bg: report.unresolvedCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
                        )

                        Spacer(minLength: 4)

                        if report.criticalCount > 0 {
                            badgePill(icon: nil, text: lf("fact_drift.kpi.critical", Int64(report.criticalCount)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                        }
                        if report.warningCount > 0 {
                            badgePill(icon: nil, text: lf("fact_drift.kpi.warning", Int64(report.warningCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        }
                        if report.watchCount > 0 {
                            badgePill(icon: nil, text: lf("fact_drift.kpi.watch", Int64(report.watchCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }

                    Text(report.executiveSummary)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func badgePill(icon: String?, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
    }
}

/// Wrapping category filter bar for fact-drift findings.
@MainActor
package struct ThreadFactDriftCategoryFilterBar: View {
    package let findings: [FactDriftFinding]
    @Binding package var selectedCategory: FactDriftCategory
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        findings: [FactDriftFinding],
        selectedCategory: Binding<FactDriftCategory>,
        localeCode: String
    ) {
        self.findings = findings
        self._selectedCategory = selectedCategory
        self.localeCode = localeCode
    }

    package var body: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(FactDriftCategory.filterCases) { category in
                let count = category == .all
                    ? findings.count
                    : findings.filter { $0.category == category }.count
                let isSelected = selectedCategory == category
                Button {
                    PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                        selectedCategory = category
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: category.sfSymbol)
                            .font(.system(size: 10, weight: .semibold))
                        Text(category.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                        if count > 0 || category == .all {
                            Text("\(count)")
                                .plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                        }
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                    .overlay(
                        Capsule().strokeBorder(
                            isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }
}

/// Side-by-side Earlier vs Later evidence comparison card with bilingual impact,
/// clarification question, and inclusion checkbox.
@MainActor
package struct ThreadFactDriftFindingCardView: View {
    package let finding: FactDriftFinding
    package let isSelected: Bool
    package let localeCode: String
    package let onToggleSelect: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        finding: FactDriftFinding,
        isSelected: Bool,
        localeCode: String,
        onToggleSelect: @escaping () -> Void
    ) {
        self.finding = finding
        self.isSelected = isSelected
        self.localeCode = localeCode
        self.onToggleSelect = onToggleSelect
    }

    private func l(_ key: String) -> String {
        ThreadFactDriftAuditorL10n.string(key, localeCode: localeCode)
    }

    private var severityTint: Color {
        switch finding.severity {
        case .critical: palette.accentDanger
        case .warning: palette.accentWarning
        case .watch: palette.accentPrimary
        }
    }

    private var severitySoftTint: Color {
        switch finding.severity {
        case .critical: palette.accentDangerSoft
        case .warning: palette.accentWarningSoft
        case .watch: palette.accentPrimarySoft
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
            borderColor: isSelected ? palette.accentAi.opacity(0.35) : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                sideBySideQuotes
                impactAndQuestionSection
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Button(action: onToggleSelect) {
                HStack(spacing: 6) {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                    Text(finding.title)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.plain)
            .help(l("fact_drift.card.include_clarify"))

            Spacer(minLength: PlumeMetrics.space2)

            badgePill(
                icon: finding.category.sfSymbol,
                text: finding.category.localizedTitle(localeCode: localeCode),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
            badgePill(
                icon: finding.severity.sfSymbol,
                text: finding.severity.localizedTitle(localeCode: localeCode),
                fg: severityTint,
                bg: severitySoftTint
            )
        }
    }

    private var sideBySideQuotes: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            quoteBox(
                title: l("fact_drift.card.earlier"),
                quote: finding.earlier,
                accent: palette.accentPrimary,
                fill: palette.surfaceSubtle.opacity(0.65),
                border: palette.borderSubtle
            )
            quoteBox(
                title: l("fact_drift.card.later"),
                quote: finding.later,
                accent: severityTint,
                fill: severitySoftTint.opacity(0.38),
                border: severityTint.opacity(0.28)
            )
        }
    }

    private func quoteBox(
        title: String,
        quote: FactDriftEvidenceQuote,
        accent: Color,
        fill: Color,
        border: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(quote.messageTag)
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(accent.opacity(0.14)))
                Text(title)
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(accent)
                Spacer(minLength: 4)
                Text(quote.timestampLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            Text(quote.senderName)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Text("“\(quote.originalQuote)”")
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)

            if quote.translatedQuote.trimmingCharacters(in: .whitespacesAndNewlines) !=
                quote.originalQuote.trimmingCharacters(in: .whitespacesAndNewlines),
               !quote.translatedQuote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Divider().overlay(palette.borderSubtle)
                Text("\(l("fact_drift.card.translated_quote")): \(quote.translatedQuote)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space2 + 1)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(fill))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(border, lineWidth: 1))
    }

    private var impactAndQuestionSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(l("fact_drift.card.impact"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    Text(finding.bilingualImpact)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "questionmark.bubble.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.accentAi)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text(l("fact_drift.card.clarify_q"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentAi)
                    Text(finding.clarificationQuestion)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.5)))
    }

    private func badgePill(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
    }
}

/// Interactive Clarification Draft preview card showing target-language draft + toggleable native back-translation.
@MainActor
package struct ThreadFactDriftClarificationPreviewCard: View {
    package let targetDraft: String
    package let backTranslation: String
    package let selectedCount: Int
    package let totalCount: Int
    package let replyLanguage: TranslationTargetLanguage
    package let localeCode: String
    @Binding package var showBackTranslation: Bool
    package let onSelectAll: () -> Void
    package let onClearSelection: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        targetDraft: String,
        backTranslation: String,
        selectedCount: Int,
        totalCount: Int,
        replyLanguage: TranslationTargetLanguage,
        localeCode: String,
        showBackTranslation: Binding<Bool>,
        onSelectAll: @escaping () -> Void,
        onClearSelection: @escaping () -> Void
    ) {
        self.targetDraft = targetDraft
        self.backTranslation = backTranslation
        self.selectedCount = selectedCount
        self.totalCount = totalCount
        self.replyLanguage = replyLanguage
        self.localeCode = localeCode
        self._showBackTranslation = showBackTranslation
        self.onSelectAll = onSelectAll
        self.onClearSelection = onClearSelection
    }

    private func l(_ key: String) -> String {
        ThreadFactDriftAuditorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ThreadFactDriftAuditorL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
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
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 8) {
                    Image(systemName: "text.bubble.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("fact_drift.clarify.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(lf("fact_drift.clarify.selected_count", Int64(selectedCount), Int64(totalCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))

                    Spacer()

                    PlumeSubtlePillButton(
                        title: l(showBackTranslation ? "fact_drift.action.hide_back_translation" : "fact_drift.action.show_back_translation"),
                        systemImage: "arrow.left.arrow.right",
                        horizontalPadding: 8
                    ) {
                        showBackTranslation.toggle()
                    }
                    PlumeSubtlePillButton(title: l("fact_drift.action.select_all"), horizontalPadding: 8, isDisabled: selectedCount == totalCount) {
                        onSelectAll()
                    }
                    PlumeSubtlePillButton(title: l("fact_drift.action.clear_selection"), horizontalPadding: 8, isDisabled: selectedCount == 0) {
                        onClearSelection()
                    }
                }

                if targetDraft.isEmpty {
                    Text(l("fact_drift.clarify.none_selected"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 6)
                } else {
                    HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                        draftColumn(
                            title: lf("fact_drift.clarify.target_draft", replyLanguage.nativeName),
                            text: targetDraft,
                            tint: palette.accentPrimary,
                            fill: palette.accentPrimarySoft.opacity(0.32)
                        )
                        if showBackTranslation {
                            draftColumn(
                                title: l("fact_drift.clarify.native_back_translation"),
                                text: backTranslation,
                                tint: palette.inkSecondary,
                                fill: palette.surfaceSubtle.opacity(0.65)
                            )
                        }
                    }
                }
            }
        }
    }

    private func draftColumn(title: String, text: String, tint: Color, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(fill))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}
