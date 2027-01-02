import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Horizontally scrollable Atelier bilingual comparison matrix with executive brief,
/// bilingual/target-only cell toggle, status badges, clickable `[#N]` citations, and open gaps.
package struct CrossInboxMatrixTableView: View {
    package let report: CrossInboxMatrixReport
    @Binding package var displayMode: CrossInboxMatrixCellDisplayMode
    package let localeCode: String
    package let onOpenCitation: (CrossInboxMatrixColumn) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        report: CrossInboxMatrixReport,
        displayMode: Binding<CrossInboxMatrixCellDisplayMode>,
        localeCode: String,
        onOpenCitation: @escaping (CrossInboxMatrixColumn) -> Void
    ) {
        self.report = report
        _displayMode = displayMode
        self.localeCode = localeCode
        self.onOpenCitation = onOpenCitation
    }

    private func t(_ key: String) -> String {
        CrossInboxMatrixL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = CrossInboxMatrixL10n.resolvedLocale(from: localeCode)
        return String(
            format: t(key),
            locale: Locale(identifier: resolved),
            arguments: args
        )
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            executiveDecisionCard
            matrixToolbar
            matrixGridCard

            if !report.openQuestions.isEmpty {
                openQuestionsCard
            }
        }
    }

    // MARK: - Executive Decision Card

    private var executiveDecisionCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .center, spacing: 8) {
                    Image(systemName: "sparkles.rectangle.stack")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(report.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)

                    Spacer(minLength: 8)

                    Text(report.targetLanguage.nativeName)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                }

                Text(report.executiveRecommendation)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)

                if !report.winnerSummary.isEmpty || !report.highestRiskSummary.isEmpty {
                    PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                        if !report.winnerSummary.isEmpty {
                            highlightPill(
                                icon: "checkmark.seal.fill",
                                label: t("cross_matrix.table.winner_label"),
                                detail: report.winnerSummary,
                                tint: palette.accentSuccess,
                                soft: palette.accentSuccessSoft
                            )
                        }
                        if !report.highestRiskSummary.isEmpty {
                            highlightPill(
                                icon: "exclamationmark.triangle.fill",
                                label: t("cross_matrix.table.risk_label"),
                                detail: report.highestRiskSummary,
                                tint: palette.accentDanger,
                                soft: palette.accentDangerSoft
                            )
                        }
                    }
                }
            }
        }
    }

    private func highlightPill(
        icon: String,
        label: String,
        detail: String,
        tint: Color,
        soft: Color
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text("\(label):")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
            Text(detail)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(soft))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(tint.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
        )
    }

    // MARK: - Matrix Toolbar

    private var matrixToolbar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text("\(report.columns.count) × \(report.rows.count)")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.surfaceSubtle))

            Spacer(minLength: 8)

            Text(t("cross_matrix.table.display_mode"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 2) {
                ForEach(CrossInboxMatrixCellDisplayMode.allCases) { mode in
                    let active = displayMode == mode
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            displayMode = mode
                        }
                    } label: {
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(active ? .semibold : .medium)
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm - 1)
                                    .fill(active ? palette.surfaceCardElevated : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
            .padding(2)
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

    // MARK: - Matrix Grid

    private var matrixGridCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return Group {
            if report.rows.isEmpty {
                Text(t("cross_matrix.table.no_rows"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(PlumeMetrics.space4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(shape.fill(palette.surfaceCard))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            } else {
                ScrollView(.horizontal, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 0) {
                        headerRow
                        Rectangle().fill(palette.borderStrong).frame(height: 1)

                        ForEach(Array(report.rows.enumerated()), id: \.element.id) { index, row in
                            matrixRowView(row, rowIndex: index)
                            if index < report.rows.count - 1 {
                                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                            }
                        }
                    }
                    .background(palette.surfaceCard)
                }
                .clipShape(shape)
                .overlay(shape.strokeBorder(palette.borderStrong, lineWidth: 1))
            }
        }
    }

    private var headerRow: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t("cross_matrix.table.criterion_header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(10)
            .frame(width: 168, alignment: .leading)
            .background(palette.surfaceSubtle)

            ForEach(report.columns) { column in
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                columnHeaderCell(column)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func columnHeaderCell(_ column: CrossInboxMatrixColumn) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Button {
                    onOpenCitation(column)
                } label: {
                    HStack(spacing: 3) {
                        Text("[#\(column.citationIndex)]")
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.bold)
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 8.5, weight: .bold))
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(tf("cross_matrix.table.open_email_help", Int64(column.citationIndex)))

                Text(column.sourceLanguageCode)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentAiSoft))

                Spacer(minLength: 2)

                if !column.dateLabel.isEmpty {
                    Text(column.dateLabel)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }

            Text(column.entityLabel)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)

            if !column.senderLabel.isEmpty && column.senderLabel != column.entityLabel {
                Text(column.senderLabel)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .frame(width: 224, alignment: .leading)
        .background(palette.surfaceSubtle.opacity(0.75))
    }

    private func matrixRowView(_ row: CrossInboxMatrixRow, rowIndex: Int) -> some View {
        let rowBg = rowIndex.isMultiple(of: 2) ? palette.surfaceCard : palette.surfaceSubtle.opacity(0.35)
        return HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.criterion)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if displayMode == .bilingual,
                   !row.criterionOriginal.isEmpty,
                   row.criterionOriginal != row.criterion {
                    Text(row.criterionOriginal)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(10)
            .frame(width: 168, alignment: .topLeading)
            .frame(maxHeight: .infinity, alignment: .topLeading)
            .background(rowBg)

            ForEach(report.columns) { column in
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                let cell = row.cell(for: column.id)
                    ?? CrossInboxMatrixCell(columnId: column.id, translatedValue: "—", originalValue: "", status: .missing)
                matrixValueCell(cell, column: column, baseBackground: rowBg)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func matrixValueCell(
        _ cell: CrossInboxMatrixCell,
        column: CrossInboxMatrixColumn,
        baseBackground: Color
    ) -> some View {
        let tint = statusTint(cell.status)
        let soft = statusSoft(cell.status)
        let cellFill: Color = switch cell.status {
        case .best: palette.accentSuccessSoft.opacity(palette.isDark ? 0.35 : 0.45)
        case .risk: palette.accentDangerSoft.opacity(palette.isDark ? 0.35 : 0.42)
        case .missing, .neutral: baseBackground
        }

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                HStack(spacing: 3) {
                    Image(systemName: cell.status.systemImage)
                        .font(.system(size: 9, weight: .semibold))
                    Text(cell.status.localizedBadge(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(soft))

                Spacer(minLength: 4)

                Button {
                    onOpenCitation(column)
                } label: {
                    Text("[#\(column.citationIndex)]")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(tf("cross_matrix.table.open_email_help", Int64(column.citationIndex)))
            }

            Text(cell.translatedValue)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(cell.status == .best ? .semibold : .regular)
                .foregroundStyle(cell.status == .missing ? palette.inkTertiary : palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if displayMode == .bilingual,
               !cell.originalValue.isEmpty,
               cell.originalValue != cell.translatedValue {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)
                Text(cell.originalValue)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !cell.note.isEmpty {
                Text(cell.note)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .frame(width: 224, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(cellFill)
    }

    // MARK: - Open Questions Card

    private var openQuestionsCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentWarning
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "questionmark.bubble.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)
                    Text(tf("cross_matrix.table.open_questions_title", Int64(report.openQuestions.count)))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                }

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(Array(report.openQuestions.enumerated()), id: \.offset) { idx, question in
                        HStack(alignment: .top, spacing: 7) {
                            Text("\(idx + 1)")
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.bold)
                                .foregroundStyle(palette.accentWarning)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(palette.accentWarningSoft))
                            Text(question)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }

    // MARK: - Status Tints

    private func statusTint(_ status: CrossInboxMatrixCellStatus) -> Color {
        switch status {
        case .best: palette.accentSuccess
        case .risk: palette.accentDanger
        case .missing: palette.inkSecondary
        case .neutral: palette.inkSecondary
        }
    }

    private func statusSoft(_ status: CrossInboxMatrixCellStatus) -> Color {
        switch status {
        case .best: palette.accentSuccessSoft
        case .risk: palette.accentDangerSoft
        case .missing: palette.surfaceSubtle
        case .neutral: palette.surfaceSubtle
        }
    }
}
