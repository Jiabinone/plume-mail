import PlumeModels
import PlumeAppCore
import PlumeReaderUI
import PlumeReaderKit
import SwiftUI

extension MessageDetailView {
    // MARK: - Email Table Extractor & Export Studio

    func demoTableHtmlBody(for detail: MessageDetail) -> String? {
        guard store.isDemoMode || store.launchDemoMode else { return nil }
        return EmailTableDemoData.demoHtmlBody(
            for: detail.summary.id,
            localeCode: store.effectiveLocaleCode
        )
    }

    func extractedTables(for detail: MessageDetail, effectiveHtml: String?) -> [ExtractedEmailTable] {
        EmailTableExtractor.extract(
            sanitizedHtml: effectiveHtml,
            bodyText: detail.textBody
        )
    }

    @ViewBuilder
    func emailTablesStrip(_ detail: MessageDetail, effectiveHtml: String?) -> some View {
        if !isDraftDetail(detail) {
            let tables = extractedTables(for: detail, effectiveHtml: effectiveHtml)
            if !tables.isEmpty {
                let localeCode = store.effectiveLocaleCode
                let label = EmailTableExtractorL10n.pillLabel(
                    tableCount: tables.count,
                    localeCode: localeCode
                )
                let helpText = EmailTableExtractorL10n.string(
                    "table_extractor.pill.help",
                    localeCode: localeCode
                )
                let a11yLabel = EmailTableExtractorL10n.string(
                    "table_extractor.pill.accessibility",
                    localeCode: localeCode
                )

                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showTableExtractorSheet = true
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "tablecells")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(showTableExtractorSheet ? palette.accentPrimary : palette.inkSecondary)

                            Text(label)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .monospacedDigit()
                                .foregroundStyle(showTableExtractorSheet ? palette.accentPrimary : palette.inkSecondary)
                                .lineLimit(1)

                            if let first = tables.first {
                                Text("\(first.rowCount)×\(first.columnCount)")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkTertiary)
                            }

                            Image(systemName: "chevron.right")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(showTableExtractorSheet ? palette.accentPrimary : palette.inkTertiary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(
                                showTableExtractorSheet ? palette.accentPrimarySoft : palette.surfaceSubtle
                            )
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                showTableExtractorSheet
                                    ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
                                    : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                    .help(helpText)
                    .accessibilityLabel("\(a11yLabel): \(label)")

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, PlumeMetrics.space6)
                .padding(.bottom, PlumeMetrics.space3)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
    }

    @ViewBuilder
    func tableExtractorSheetContent(_ detail: MessageDetail, effectiveHtml: String?) -> some View {
        let tables = extractedTables(for: detail, effectiveHtml: effectiveHtml)
        EmailTableExtractorSheetView(
            tables: tables,
            subject: detail.summary.subject,
            localeCode: store.effectiveLocaleCode
        )
    }
}
