import PlumeModels
import PlumeAppCore
import SwiftUI

/// Atelier-styled popover showing reading time metrics, optional search filter,
/// and indented section headings for quick in-email navigation.
package struct ReaderOutlinePopoverView: View {
    package let summary: ReaderOutlineSummary
    package let localeCode: String
    package let canJumpToAnchor: Bool
    package let onSelectHeading: (ReaderOutlineHeading) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchQuery: String = ""
    @State private var hoveredHeadingId: String? = nil

    private var showsSearchField: Bool {
        summary.headings.count > 6
    }

    private var minHeadingLevel: Int {
        summary.headings.map(\.level).min() ?? 1
    }

    private var filteredHeadings: [ReaderOutlineHeading] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return summary.headings }
        return summary.headings.filter { $0.title.lowercased().contains(q) }
    }


    package init(
        summary: ReaderOutlineSummary,
        localeCode: String,
        canJumpToAnchor: Bool,
        onSelectHeading: @escaping (ReaderOutlineHeading) -> Void
    ) {
        self.summary = summary
        self.localeCode = localeCode
        self.canJumpToAnchor = canJumpToAnchor
        self.onSelectHeading = onSelectHeading
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            if showsSearchField {
                searchField
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            contentSection

            if !summary.headings.isEmpty {
                footerSection
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 316)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: "list.bullet.indent")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            VStack(alignment: .leading, spacing: 2) {
                Text(ReaderOutlineL10n.string("reader_outline.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(ReaderOutlineL10n.statsLabel(for: summary, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }

            Spacer(minLength: 0)

            if summary.headings.count >= ReaderOutlineExtractor.maxHeadings {
                Text(ReaderOutlineL10n.format("reader_outline.truncated_badge", localeCode: localeCode, Int64(ReaderOutlineExtractor.maxHeadings)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.surfaceSubtle)
                    )
            }
        }
    }

    // MARK: - Search

    private var searchField: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            TextField(
                ReaderOutlineL10n.string("reader_outline.search.placeholder", localeCode: localeCode),
                text: $searchQuery
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkPrimary)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(ReaderOutlineL10n.string("reader_outline.search.clear", localeCode: localeCode))
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Content

    @ViewBuilder
    private var contentSection: some View {
        if summary.headings.isEmpty {
            Text(ReaderOutlineL10n.string("reader_outline.empty.no_headings", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, PlumeMetrics.space2)
        } else if filteredHeadings.isEmpty {
            Text(ReaderOutlineL10n.string("reader_outline.empty.no_search_matches", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, PlumeMetrics.space4)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(filteredHeadings) { heading in
                        headingRow(heading)
                    }
                }
            }
            .frame(maxHeight: 280)
        }
    }

    @ViewBuilder
    private func headingRow(_ heading: ReaderOutlineHeading) -> some View {
        let relativeLevel = max(0, heading.level - minHeadingLevel)
        let indent = CGFloat(relativeLevel) * 14
        let isHovered = canJumpToAnchor && hoveredHeadingId == heading.id
        let isPrimary = relativeLevel == 0

        if canJumpToAnchor {
            Button {
                onSelectHeading(heading)
            } label: {
                headingRowLabel(heading: heading, indent: indent, isPrimary: isPrimary, isHovered: isHovered)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
            .focusEffectDisabled()
            .onHover { hovering in
                withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                    hoveredHeadingId = hovering ? heading.id : (hoveredHeadingId == heading.id ? nil : hoveredHeadingId)
                }
            }
        } else {
            headingRowLabel(heading: heading, indent: indent, isPrimary: isPrimary, isHovered: false)
        }
    }

    private func headingRowLabel(
        heading: ReaderOutlineHeading,
        indent: CGFloat,
        isPrimary: Bool,
        isHovered: Bool
    ) -> some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .center, spacing: 8) {
            Circle()
                .fill(isHovered ? palette.accentPrimary : (isPrimary ? palette.accentPrimary.opacity(0.75) : palette.inkTertiary.opacity(0.55)))
                .frame(width: isPrimary ? 5 : 4, height: isPrimary ? 5 : 4)
                .padding(.leading, indent)

            Text(heading.title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isPrimary ? .semibold : .regular)
                .foregroundStyle(isHovered ? palette.accentPrimary : (isPrimary ? palette.inkPrimary : palette.inkSecondary))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isHovered {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            rowShape.fill(isHovered ? palette.accentPrimarySoft : Color.clear)
        )
        .contentShape(rowShape)
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: 5) {
            Image(systemName: canJumpToAnchor ? "arrow.down.to.line.compact" : "doc.plaintext")
                .font(.system(size: 10, weight: .medium))
            Text(
                ReaderOutlineL10n.string(
                    canJumpToAnchor ? "reader_outline.hint.jump_html" : "reader_outline.hint.readonly_plaintext",
                    localeCode: localeCode
                )
            )
            .plumeFont(PlumeTypography.timestamp)
        }
        .foregroundStyle(palette.inkTertiary)
        .padding(.top, 2)
    }
}
