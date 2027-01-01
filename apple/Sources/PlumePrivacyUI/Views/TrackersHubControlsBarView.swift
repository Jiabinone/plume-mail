import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package struct TrackersHubControlsBarView: View {
    @Binding package var selectedCategory: TrackersHubCategory
    @Binding package var searchQuery: String
    @Binding package var showHidden: Bool
    package let summary: TrackersHubSummary
    package let localeCode: String
    package let onClearFilters: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        selectedCategory: Binding<TrackersHubCategory>,
        searchQuery: Binding<String>,
        showHidden: Binding<Bool>,
        summary: TrackersHubSummary,
        localeCode: String,
        onClearFilters: @escaping () -> Void
    ) {
        self._selectedCategory = selectedCategory
        self._searchQuery = searchQuery
        self._showHidden = showHidden
        self.summary = summary
        self.localeCode = localeCode
        self.onClearFilters = onClearFilters
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            searchAndVisibilityRow
            categoryAndResetRow
        }
    }

    private var searchAndVisibilityRow: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)

                TextField(l("trackers.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .help(l("trackers.search.clear"))
                    .accessibilityLabel(l("trackers.search.clear"))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(trackersHubRoundedPill(fill: palette.surfaceCard, border: palette.borderSubtle))

            showHiddenToggle
        }
    }

    private var showHiddenToggle: some View {
        let labelText = TrackersHubControlsPresentation.showHiddenLabel(
            dismissedCount: summary.dismissedCount,
            localeCode: localeCode
        )
        let fill = showHidden ? palette.accentPrimarySoft : palette.surfaceCard
        let border = showHidden ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showHidden.toggle()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: showHidden ? "eye.fill" : "eye.slash")
                    .font(.system(size: 11, weight: .medium))
                Text(labelText)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(showHidden ? .semibold : .medium)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundStyle(showHidden ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(trackersHubRoundedPill(fill: fill, border: border))
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .accessibilityLabel(labelText)
    }

    private var categoryAndResetRow: some View {
        let hasActiveFilters = TrackersHubControlsPresentation.hasActiveFilters(
            category: selectedCategory,
            query: searchQuery,
            showHidden: showHidden
        )
        let activeSummary = TrackersHubControlsPresentation.activeFiltersSummary(
            category: selectedCategory,
            query: searchQuery,
            showHidden: showHidden,
            localeCode: localeCode
        )

        return HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(TrackersHubCategory.allCases) { category in
                    categoryTabPill(category)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(l("trackers.a11y.category_picker"))

            if hasActiveFilters {
                HStack(spacing: 6) {
                    if let activeSummary {
                        Text(activeSummary)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onClearFilters()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 10, weight: .semibold))
                            Text(TrackersHubControlsPresentation.clearFiltersLabel(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(palette.accentPrimarySoft)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.25),
                                lineWidth: 0.75
                            )
                        )
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                    .focusEffectDisabled()
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private func categoryTabPill(_ category: TrackersHubCategory) -> some View {
        let isSelected = selectedCategory == category
        let count = summary.count(for: category)
        let title = category.localizedTitle(localeCode: localeCode)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedCategory = category
            }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                Text("\(count)")
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    )
            }
            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(isSelected ? palette.surfaceCardElevated : palette.surfaceSubtle.opacity(0.65))
            )
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.45 : 0.30) : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    private func l(_ key: String) -> String {
        TrackersHubL10n.string(key, localeCode: localeCode)
    }
}

package func trackersHubRoundedPill(
    radius: CGFloat = PlumeMetrics.radiusSm,
    fill: Color,
    border: Color
) -> some View {
    let shape = PlumeMetrics.roundedShape(radius)
    return shape.fill(fill).overlay(shape.strokeBorder(border, lineWidth: 1))
}
