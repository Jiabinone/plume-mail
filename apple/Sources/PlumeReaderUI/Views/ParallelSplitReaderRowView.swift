import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Synchronized dual-column paragraph row for the Side-by-Side Bilingual Split Studio.
/// Renders `¶N` gutter index, paired original & translated blocks with inline glossary
/// and search highlights, active/hover cross-highlighting, and quick action pills.
@MainActor
package struct ParallelSplitReaderRowView: View {
    package let pair: ParallelSplitParagraphPair
    package let ratio: ParallelSplitRatio
    package let contentWidth: CGFloat
    package let fontScale: CGFloat
    package let isSelected: Bool
    package let searchQuery: String
    package let showGlossaryHighlights: Bool
    package let glossaryDescriptors: [InlineGlossaryDescriptor]
    package let localeCode: String
    package let onSelect: () -> Void
    package let onAnalyzeSentences: () -> Void
    package let onRetranslateRegister: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    package init(
        pair: ParallelSplitParagraphPair,
        ratio: ParallelSplitRatio,
        contentWidth: CGFloat,
        fontScale: CGFloat,
        isSelected: Bool,
        searchQuery: String,
        showGlossaryHighlights: Bool,
        glossaryDescriptors: [InlineGlossaryDescriptor],
        localeCode: String,
        onSelect: @escaping () -> Void,
        onAnalyzeSentences: @escaping () -> Void,
        onRetranslateRegister: @escaping () -> Void
    ) {
        self.pair = pair
        self.ratio = ratio
        self.contentWidth = contentWidth
        self.fontScale = fontScale
        self.isSelected = isSelected
        self.searchQuery = searchQuery
        self.showGlossaryHighlights = showGlossaryHighlights
        self.glossaryDescriptors = glossaryDescriptors
        self.localeCode = localeCode
        self.onSelect = onSelect
        self.onAnalyzeSentences = onAnalyzeSentences
        self.onRetranslateRegister = onRetranslateRegister
    }

    private func l(_ key: String) -> String {
        ParallelSplitReaderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = l(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var columnsAvailableWidth: CGFloat {
        // Gutter (46) + inner spacing (28) + divider (1) + horizontal card padding (24)
        max(280, contentWidth - 99)
    }

    private var leftColumnWidth: CGFloat {
        floor(columnsAvailableWidth * CGFloat(ratio.leftFraction))
    }

    private var rightColumnWidth: CGFloat {
        max(120, columnsAvailableWidth - leftColumnWidth)
    }

    private var cardBackground: Color {
        if isSelected {
            return palette.surfaceSelection.opacity(palette.isDark ? 0.52 : 0.70)
        }
        if isHovered {
            return palette.surfaceHover
        }
        return palette.isDark ? palette.surfaceCard : palette.surfaceCardElevated
    }

    private var cardBorder: Color {
        if isSelected {
            return palette.accentPrimary.opacity(palette.isDark ? 0.72 : 0.58)
        }
        if isHovered {
            return palette.borderStrong
        }
        return palette.borderSubtle
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                gutterBadge
                    .frame(width: 46, alignment: .leading)

                // Left Column: Original Text
                Text(highlightedAttributedText(pair.original))
                    .font(.system(size: round(13 * fontScale)))
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineSpacing(4.5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(width: leftColumnWidth, alignment: .leading)

                Rectangle()
                    .fill(isSelected ? palette.accentPrimary.opacity(0.32) : palette.borderSubtle)
                    .frame(width: 1)
                    .padding(.vertical, 2)

                // Right Column: Translated Text
                Group {
                    if pair.hasTranslation {
                        Text(highlightedAttributedText(pair.translated))
                            .font(.system(size: round(13.5 * fontScale)))
                            .foregroundStyle(palette.inkPrimary)
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, pair.isEdited ? 8 : 0)
                            .overlay(alignment: .leading) {
                                if pair.isEdited {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(palette.accentPrimary)
                                        .frame(width: 2.5)
                                }
                            }
                    } else {
                        Text(l("split.row.empty_translation"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .italic()
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(width: rightColumnWidth, alignment: .leading)
            }

            if isSelected || isHovered || pair.isEdited || !pair.matchedGlossaryTerms.isEmpty {
                footerActionStrip
                    .padding(.leading, 56)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(shape.fill(cardBackground))
        .overlay(shape.strokeBorder(cardBorder, lineWidth: isSelected ? 1.25 : 1))
        .contentShape(shape)
        .onHover { hovering in
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                isHovered = hovering
            }
        }
        .onTapGesture {
            onSelect()
        }
    }

    private var gutterBadge: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(lf("split.row.badge", Int64(pair.displayIndex)))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    Capsule().fill(isSelected ? palette.accentPrimary : palette.surfaceSubtle)
                )

            if pair.isEdited {
                Text(l("split.row.edited"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            }
        }
    }

    private var footerActionStrip: some View {
        HStack(spacing: 6) {
            if !pair.matchedGlossaryTerms.isEmpty {
                HStack(spacing: 4) {
                    ForEach(pair.matchedGlossaryTerms.prefix(3), id: \.self) { term in
                        HStack(spacing: 3) {
                            Image(systemName: "character.book.closed")
                                .font(.system(size: 9, weight: .semibold))
                            Text(term)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                    }
                }
            }

            Spacer(minLength: 8)

            Button {
                onAnalyzeSentences()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "text.alignleft")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("split.row.align_btn"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))

            Button {
                onRetranslateRegister()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("split.row.rewrite_btn"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(
                    Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        }
    }

    private func highlightedAttributedText(_ raw: String) -> AttributedString {
        var attributed: AttributedString
        if showGlossaryHighlights && !glossaryDescriptors.isEmpty {
            attributed = InlineGlossaryHighlightEngine.buildAttributedText(
                raw,
                descriptors: glossaryDescriptors,
                isDark: palette.isDark
            )
        } else {
            attributed = AttributedString(raw)
        }

        let needle = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty, !raw.isEmpty else { return attributed }

        var searchStart = raw.startIndex
        while searchStart < raw.endIndex,
              let range = raw.range(of: needle, options: .caseInsensitive, range: searchStart..<raw.endIndex) {
            if let lower = AttributedString.Index(range.lowerBound, within: attributed),
               let upper = AttributedString.Index(range.upperBound, within: attributed),
               lower < upper {
                attributed[lower..<upper].backgroundColor = palette.accentStarSoft
                attributed[lower..<upper].foregroundColor = palette.inkPrimary
            }
            searchStart = range.upperBound
        }
        return attributed
    }
}
