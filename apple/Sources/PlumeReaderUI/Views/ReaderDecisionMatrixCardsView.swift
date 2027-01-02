import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Interactive weight presets and 4 live priority sliders (0...100) that re-score options on-device.
@MainActor
package struct DecisionMatrixWeightControlsCard: View {
    @Binding package var weights: DecisionWeightProfile
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        weights: Binding<DecisionWeightProfile>,
        localeCode: String
    ) {
        self._weights = weights
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderDecisionMatrixL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let activePreset = weights.matchingPreset()
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("decision_matrix.weights.title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("decision_matrix.weights.subtitle"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(DecisionWeightPreset.allCases) { preset in
                            let isSelected = activePreset == preset
                            Button {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    weights = preset.profile
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: preset.sfSymbol)
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(preset.localizedTitle(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(isSelected ? .semibold : .medium)
                                }
                                .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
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

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: PlumeMetrics.space3),
                        GridItem(.flexible(), spacing: PlumeMetrics.space3),
                    ],
                    spacing: PlumeMetrics.space2
                ) {
                    ForEach(DecisionCriterionKey.allCases) { criterion in
                        sliderCell(for: criterion)
                    }
                }
            }
        }
    }

    private func sliderCell(for criterion: DecisionCriterionKey) -> some View {
        let binding = Binding<Double>(
            get: { weights[criterion] },
            set: { weights[criterion] = $0 }
        )
        let pct = weights.normalizedPercent(for: criterion)

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: criterion.sfSymbol)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(criterion.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                Text("\(pct)%")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentAiSoft))
            }

            Slider(value: binding, in: 0...100, step: 5)
                .controlSize(.mini)
                .tint(palette.accentAi)
        }
        .padding(.horizontal, 9).padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

/// Executive recommendation banner showing top weighted pick, decision headline, and KPI pills.
@MainActor
package struct DecisionMatrixExecutiveCard: View {
    package let report: ReaderDecisionMatrixReport
    package let ranked: [DecisionRankedOption]
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        report: ReaderDecisionMatrixReport,
        ranked: [DecisionRankedOption],
        localeCode: String
    ) {
        self.report = report
        self.ranked = ranked
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderDecisionMatrixL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderDecisionMatrixL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        let winner = ranked.first
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4),
            elevation: .card,
            accentBarColor: palette.accentSuccess
        ) {
            HStack(alignment: .center, spacing: PlumeMetrics.space4) {
                if let winner {
                    VStack(spacing: 2) {
                        Text("\(winner.roundedScore)")
                            .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(palette.accentSuccess)
                        Text(l("decision_matrix.exec.winner_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                    }
                    .frame(minWidth: 84)
                    .padding(.vertical, 6)
                    .padding(.horizontal, 8)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentSuccessSoft.opacity(0.7))
                    )
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(report.decisionHeadline)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        pillTag(
                            icon: "square.stack.3d.up",
                            text: lf("decision_matrix.exec.options_count", Int64(report.options.count)),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                        pillTag(
                            icon: report.missingGaps.isEmpty ? "checkmark.circle" : "exclamationmark.triangle",
                            text: lf("decision_matrix.exec.gaps_count", Int64(report.missingGaps.count)),
                            fg: report.missingGaps.isEmpty ? palette.accentSuccess : palette.accentWarning,
                            bg: report.missingGaps.isEmpty ? palette.accentSuccessSoft : palette.accentWarningSoft
                        )
                    }

                    if let winner {
                        Text("\(winner.option.localizedName) · \(winner.option.headlineMetric)")
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentSuccess)
                    }

                    Text(report.executiveRecommendation)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                }
            }
        }
    }

    private func pillTag(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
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

/// Ranked option scorecard with winner badge, live score bar, criteria cells, pros/cons, and source quote.
@MainActor
package struct DecisionOptionScorecardView: View {
    package let rankedOption: DecisionRankedOption
    package let isSelectedForReply: Bool
    package let localeCode: String
    package let onSelectForReply: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var showSourceQuote: Bool = false

    package init(
        rankedOption: DecisionRankedOption,
        isSelectedForReply: Bool,
        localeCode: String,
        onSelectForReply: @escaping () -> Void
    ) {
        self.rankedOption = rankedOption
        self.isSelectedForReply = isSelectedForReply
        self.localeCode = localeCode
        self.onSelectForReply = onSelectForReply
    }

    private func l(_ key: String) -> String {
        ReaderDecisionMatrixL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ReaderDecisionMatrixL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var option: DecisionOptionItem { rankedOption.option }

    private var accentColor: Color {
        if rankedOption.isRecommended { return palette.accentSuccess }
        return isSelectedForReply ? palette.accentAi : palette.accentPrimary
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .card,
            accentBarColor: accentColor,
            borderColor: isSelectedForReply ? palette.accentAi.opacity(0.45) : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow

                Text(option.summaryBilingual)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)

                scoreBarRow

                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: PlumeMetrics.space2),
                        GridItem(.flexible(), spacing: PlumeMetrics.space2),
                    ],
                    spacing: PlumeMetrics.space2
                ) {
                    ForEach(option.cells) { cell in
                        criterionCellBox(cell)
                    }
                }

                if !option.pros.isEmpty || !option.cons.isEmpty {
                    prosConsRow
                }

                if let risk = option.hiddenRisk {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accentWarning)
                            .padding(.top, 2)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(l("decision_matrix.card.hidden_risk"))
                                .plumeFont(PlumeTypography.sectionHeader)
                                .foregroundStyle(palette.accentWarning)
                            Text(risk)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentWarningSoft.opacity(0.55))
                    )
                }

                DisclosureGroup(isExpanded: $showSourceQuote) {
                    Text("“\(option.sourceQuote)”")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .padding(.top, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Text(l("decision_matrix.card.source_quote"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Text(
                rankedOption.isRecommended
                    ? l("decision_matrix.card.recommended")
                    : lf("decision_matrix.card.rank", Int64(rankedOption.rank))
            )
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.bold)
            .foregroundStyle(rankedOption.isRecommended ? palette.accentSuccess : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 2.5)
            .background(
                Capsule().fill(rankedOption.isRecommended ? palette.accentSuccessSoft : palette.surfaceSubtle)
            )

            VStack(alignment: .leading, spacing: 1) {
                Text(option.localizedName)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                if option.name != option.localizedName {
                    Text(option.name)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Text(option.headlineMetric)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentPrimarySoft))

            Button(action: onSelectForReply) {
                HStack(spacing: 4) {
                    Image(systemName: isSelectedForReply ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(l(isSelectedForReply ? "decision_matrix.card.selected_for_reply" : "decision_matrix.card.select_for_reply"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(isSelectedForReply ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(isSelectedForReply ? palette.accentAiSoft : palette.surfaceSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
        }
    }

    private var scoreBarRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(l("decision_matrix.card.weighted_score"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.surfaceSubtle)
                    Capsule()
                        .fill(accentColor)
                        .frame(width: max(6, geo.size.width * CGFloat(rankedOption.roundedScore) / 100.0))
                }
            }
            .frame(height: 6)

            Text("\(rankedOption.roundedScore)/100")
                .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(accentColor)
        }
    }

    private func criterionCellBox(_ cell: DecisionCriterionCell) -> some View {
        let tone: Color = cell.score >= 80
            ? palette.accentSuccess
            : (cell.score >= 60 ? palette.accentPrimary : palette.accentWarning)

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Image(systemName: cell.criterion.sfSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(tone)
                Text(cell.criterion.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                Text("\(cell.score)")
                    .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tone)
            }

            Text(cell.translatedDetail)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)

            if cell.originalExcerpt != cell.translatedDetail && cell.originalExcerpt != "—" {
                Text("\(l("decision_matrix.card.original_excerpt")): \(cell.originalExcerpt)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var prosConsRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            bulletBox(
                title: l("decision_matrix.card.pros"),
                items: option.pros,
                icon: "plus.circle.fill",
                tint: palette.accentSuccess,
                fill: palette.accentSuccessSoft.opacity(0.35)
            )
            bulletBox(
                title: l("decision_matrix.card.cons"),
                items: option.cons,
                icon: "minus.circle.fill",
                tint: palette.accentWarning,
                fill: palette.surfaceSubtle.opacity(0.6)
            )
        }
    }

    private func bulletBox(
        title: String,
        items: [String],
        icon: String,
        tint: Color,
        fill: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(tint)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 9.5))
                        .foregroundStyle(tint)
                        .padding(.top, 2.5)
                    Text(item)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(fill))
    }
}

/// Side-by-side bilingual comparison matrix table across criteria and live weighted total.
@MainActor
package struct DecisionBilingualComparisonGridCard: View {
    package let ranked: [DecisionRankedOption]
    package let weights: DecisionWeightProfile
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        ranked: [DecisionRankedOption],
        weights: DecisionWeightProfile,
        localeCode: String
    ) {
        self.ranked = ranked
        self.weights = weights
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderDecisionMatrixL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "tablecells")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(l("decision_matrix.grid.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                }

                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 8) {
                    GridRow {
                        Text(l("decision_matrix.grid.criterion"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                            .frame(minWidth: 130, alignment: .leading)
                        ForEach(ranked) { item in
                            Text(item.option.localizedName)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(item.isRecommended ? palette.accentSuccess : palette.inkPrimary)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    Divider().overlay(palette.borderSubtle)

                    ForEach(DecisionCriterionKey.allCases) { criterion in
                        GridRow {
                            Text("\(criterion.localizedTitle(localeCode: localeCode)) (\(weights.normalizedPercent(for: criterion))%)")
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)

                            ForEach(ranked) { item in
                                let cell = item.option.cell(for: criterion)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(cell?.score ?? 50)/100")
                                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(palette.accentPrimary)
                                    Text(cell?.translatedDetail ?? "—")
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(2)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        Divider().overlay(palette.borderSubtle.opacity(0.6))
                    }

                    GridRow {
                        Text(l("decision_matrix.grid.weighted_total"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.bold)
                            .foregroundStyle(palette.inkPrimary)
                        ForEach(ranked) { item in
                            Text("\(item.roundedScore) / 100")
                                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(item.isRecommended ? palette.accentSuccess : palette.inkPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }
}

/// Checklist of missing terms/blind spots with suggested original + translated follow-up questions.
@MainActor
package struct DecisionMissingGapsCard: View {
    package let gaps: [DecisionMissingGap]
    @Binding package var selectedGapIds: Set<String>
    package let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        gaps: [DecisionMissingGap],
        selectedGapIds: Binding<Set<String>>,
        localeCode: String
    ) {
        self.gaps = gaps
        self._selectedGapIds = selectedGapIds
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ReaderDecisionMatrixL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4),
            elevation: .card,
            accentBarColor: gaps.isEmpty ? palette.accentSuccess : palette.accentWarning
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("decision_matrix.gaps.title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("decision_matrix.gaps.subtitle"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    if !gaps.isEmpty {
                        PlumeSubtlePillButton(
                            title: l("decision_matrix.action.select_all_gaps"),
                            horizontalPadding: 8,
                            isDisabled: selectedGapIds.count == gaps.count
                        ) {
                            selectedGapIds = Set(gaps.map(\.id))
                        }
                        PlumeSubtlePillButton(
                            title: l("decision_matrix.action.clear_gaps"),
                            horizontalPadding: 8,
                            isDisabled: selectedGapIds.isEmpty
                        ) {
                            selectedGapIds.removeAll()
                        }
                    }
                }

                if gaps.isEmpty {
                    Text(l("decision_matrix.gaps.empty"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 6)
                } else {
                    ForEach(gaps) { gap in
                        gapRow(gap)
                    }
                }
            }
        }
    }

    private func gapRow(_ gap: DecisionMissingGap) -> some View {
        let isSelected = selectedGapIds.contains(gap.id)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if isSelected {
                            selectedGapIds.remove(gap.id)
                        } else {
                            selectedGapIds.insert(gap.id)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                        Text(gap.missingItem)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 4)

                Text(gap.optionName)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            Text("\(l("decision_matrix.gaps.why_matters")): \(gap.whyItMatters)")
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .textSelection(.enabled)

            VStack(alignment: .leading, spacing: 2) {
                Text("\(l("decision_matrix.gaps.suggested_question")): \(gap.suggestedQuestionTranslated)")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                if gap.suggestedQuestionOriginal != gap.suggestedQuestionTranslated {
                    Text(gap.suggestedQuestionOriginal)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .textSelection(.enabled)
                }
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
    }
}
