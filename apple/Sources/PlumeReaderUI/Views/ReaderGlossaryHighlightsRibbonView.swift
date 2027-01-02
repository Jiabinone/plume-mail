import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Plume Atelier inline glossary ribbon mounted below the reader translation controls.
/// Displays total matched terms, drift alerts, interactive term chips, occurrence jump arrows,
/// and a quick hide toggle.
package struct ReaderGlossaryHighlightsRibbonView: View {
    package let report: InlineGlossaryAuditReport
    package let selectedGlossaryId: String?
    package let localeCode: String
    package let isDemoMode: Bool
    package let onSelectItem: (InlineGlossaryTermAudit) -> Void
    package let onJumpPrevious: () -> Void
    package let onJumpNext: () -> Void
    package let onHideHighlights: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        report: InlineGlossaryAuditReport,
        selectedGlossaryId: String?,
        localeCode: String,
        isDemoMode: Bool,
        onSelectItem: @escaping (InlineGlossaryTermAudit) -> Void,
        onJumpPrevious: @escaping () -> Void,
        onJumpNext: @escaping () -> Void,
        onHideHighlights: @escaping () -> Void
    ) {
        self.report = report
        self.selectedGlossaryId = selectedGlossaryId
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onSelectItem = onSelectItem
        self.onJumpPrevious = onJumpPrevious
        self.onJumpNext = onJumpNext
        self.onHideHighlights = onHideHighlights
    }

    private func s(_ key: String) -> String {
        InlineGlossaryHighlightL10n.string(key, localeCode: localeCode)
    }

    private var summaryText: String {
        if report.driftCount > 0 {
            return InlineGlossaryHighlightL10n.format(
                "ribbon.hits_with_drift",
                localeCode: localeCode,
                Int64(report.totalCount),
                Int64(report.driftCount)
            )
        }
        return InlineGlossaryHighlightL10n.format(
            "ribbon.hits_summary",
            localeCode: localeCode,
            Int64(report.totalCount)
        )
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let accentBorder = report.driftCount > 0
            ? palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.28)
            : palette.borderSubtle

        HStack(spacing: PlumeMetrics.space2) {
            leadingSummaryBadge

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(report.items) { item in
                        termChip(item)
                    }
                }
                .padding(.vertical, 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            trailingControls
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceCard.opacity(palette.isDark ? 0.92 : 0.96)))
        .overlay(shape.strokeBorder(accentBorder, lineWidth: 1))
    }

    private var leadingSummaryBadge: some View {
        HStack(spacing: 5) {
            Image(systemName: report.driftCount > 0 ? "exclamationmark.triangle.fill" : "character.book.closed.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(report.driftCount > 0 ? palette.accentWarning : palette.accentSuccess)

            Text(summaryText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(report.driftCount > 0 ? palette.accentWarning : palette.inkPrimary)
                .lineLimit(1)
                .fixedSize()

            if isDemoMode && report.hasDemoSyntheticItems {
                Text(s("ribbon.demo_badge"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(palette.accentAiSoft))
                    .fixedSize()
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            Capsule().fill(
                report.driftCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
            )
        )
    }

    private func termChip(_ item: InlineGlossaryTermAudit) -> some View {
        let isSelected = selectedGlossaryId == item.glossaryId
        let fg = statusAccentColor(item.status)
        let bg = statusSoftBackground(item.status)
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                onSelectItem(item)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: item.status.systemImage)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(fg)

                Text(item.sourceTerm)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if !item.preserveOriginal && !item.targetTerm.isEmpty
                    && item.targetTerm.caseInsensitiveCompare(item.sourceTerm) != .orderedSame {
                    Text("→ \(item.targetTerm)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(fg)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: 118, alignment: .leading)
                }

                if item.occurrenceCount > 1 {
                    Text("×\(item.occurrenceCount)")
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(chipShape.fill(isSelected ? bg : palette.surfaceSubtle))
            .overlay(
                chipShape.strokeBorder(
                    isSelected ? fg.opacity(0.75) : fg.opacity(item.status == .drift ? 0.45 : 0.24),
                    lineWidth: isSelected ? 1.2 : 1
                )
            )
            .contentShape(chipShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .help(s("status.\(item.status.rawValue).desc"))
    }

    private var trailingControls: some View {
        HStack(spacing: 3) {
            PlumeIconButton(
                systemImage: "chevron.up",
                size: 20,
                iconSize: 9,
                helpText: s("ribbon.prev_help"),
                accessibilityLabelText: s("ribbon.prev_help")
            ) {
                onJumpPrevious()
            }

            PlumeIconButton(
                systemImage: "chevron.down",
                size: 20,
                iconSize: 9,
                helpText: s("ribbon.next_help"),
                accessibilityLabelText: s("ribbon.next_help")
            ) {
                onJumpNext()
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 12)
                .padding(.horizontal, 2)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onHideHighlights()
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "eye.slash")
                        .font(.system(size: 9.5, weight: .medium))
                    Text(s("ribbon.hide"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .help(s("toggle.help.on"))
        }
    }

    private func statusAccentColor(_ status: InlineGlossaryMatchStatus) -> Color {
        switch status {
        case .matchedTarget: return palette.accentSuccess
        case .preservedOriginal: return palette.accentPrimary
        case .drift: return palette.accentWarning
        }
    }

    private func statusSoftBackground(_ status: InlineGlossaryMatchStatus) -> Color {
        switch status {
        case .matchedTarget: return palette.accentSuccessSoft
        case .preservedOriginal: return palette.accentPrimarySoft
        case .drift: return palette.accentWarningSoft
        }
    }
}
