import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Visual Search 2.0 builder controls: Starter Presets strip, Quick Toggle chips,
/// Recency Window selector, and inline `from:` / `label:` filter append row.
struct SavedViewQueryBuilderView: View {
    enum AppendScope: String, CaseIterable, Identifiable {
        case from
        case label

        var id: String { rawValue }

        var queryPrefix: String { rawValue }

        var systemImage: String {
            switch self {
            case .from: "person"
            case .label: "tag.fill"
            }
        }

        func localizedTitle(localeCode: String) -> String {
            let key = self == .from ? "builder.append.scope.from" : "builder.append.scope.label"
            return SavedViewQueryBuilderL10n.string(key, localeCode: localeCode)
        }

        func localizedPlaceholder(localeCode: String) -> String {
            let key = self == .from ? "builder.append.placeholder.from" : "builder.append.placeholder.label"
            return SavedViewQueryBuilderL10n.string(key, localeCode: localeCode)
        }
    }

    @Binding var draft: SavedViewFormDraft
    let localeCode: String
    let selectedTint: Color

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var appendScope: AppendScope = .from
    @State private var appendValue: String = ""

    private var parsedQuery: StructuredSearchQuery {
        draft.parsedQuery
    }

    private var activeRecency: SavedViewRecencyWindow {
        SavedViewQueryBuilderEngine.detectRecencyWindow(in: draft.query)
    }

    private var canAppendScopedFilter: Bool {
        !appendValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            starterPresetsSection
            visualFiltersSection
            recencyWindowSection
            quickAppendSection
        }
    }

    // MARK: - Starter Presets Strip

    private var starterPresetsSection: some View {
        let trimmedDraftQuery = draft.trimmedQuery
        return VStack(alignment: .leading, spacing: 6) {
            Text(SavedViewQueryBuilderL10n.string("builder.presets.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(SavedViewStarterPreset.allCases) { preset in
                        let presetTint = plumeSavedViewTintColor(for: preset.color, palette: palette)
                        let isActive = trimmedDraftQuery == preset.query()

                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                draft = SavedViewQueryBuilderEngine.applyPreset(
                                    preset,
                                    to: draft,
                                    localeCode: localeCode
                                )
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: preset.icon)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(presetTint)

                                Text(preset.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(isActive ? .semibold : .medium)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(
                                Capsule().fill(
                                    isActive
                                        ? presetTint.opacity(palette.isDark ? 0.22 : 0.14)
                                        : palette.surfaceSubtle
                                )
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isActive
                                        ? presetTint.opacity(palette.isDark ? 0.55 : 0.42)
                                        : palette.borderSubtle,
                                    lineWidth: isActive ? 1.1 : 0.75
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    // MARK: - Quick Toggle Chips

    private var visualFiltersSection: some View {
        let parsed = parsedQuery
        return VStack(alignment: .leading, spacing: 6) {
            Text(SavedViewQueryBuilderL10n.string("builder.filters.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(SavedViewToggleFilter.allCases) { filter in
                    let isActive = filter.isActive(in: parsed)
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            draft.query = SavedViewQueryBuilderEngine.toggleBooleanFilter(filter, in: draft.query)
                        }
                    } label: {
                        HStack(spacing: 4.5) {
                            Image(systemName: filter.systemImage)
                                .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                                .foregroundStyle(isActive ? selectedTint : palette.inkSecondary)

                            Text(filter.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isActive ? .semibold : .medium)
                                .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(
                                isActive
                                    ? selectedTint.opacity(palette.isDark ? 0.20 : 0.13)
                                    : palette.surfaceSubtle
                            )
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                isActive
                                    ? selectedTint.opacity(palette.isDark ? 0.50 : 0.36)
                                    : palette.borderSubtle,
                                lineWidth: isActive ? 1.0 : 0.75
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Recency Window Selector

    private var recencyWindowSection: some View {
        let current = activeRecency
        return VStack(alignment: .leading, spacing: 6) {
            Text(SavedViewQueryBuilderL10n.string("builder.recency.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            HStack(spacing: 4) {
                ForEach(SavedViewRecencyWindow.allCases) { window in
                    let isSelected = current == window
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            draft.query = SavedViewQueryBuilderEngine.applyRecencyWindow(
                                window,
                                in: draft.query
                            )
                        }
                    } label: {
                        Text(window.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm - 1)
                                    .fill(
                                        isSelected
                                            ? (palette.isDark ? palette.surfaceCardElevated : palette.surfaceCard)
                                            : .clear
                                    )
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm - 1)
                                    .strokeBorder(
                                        isSelected ? selectedTint.opacity(palette.isDark ? 0.45 : 0.32) : .clear,
                                        lineWidth: 0.75
                                    )
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
                    .focusEffectDisabled()
                }
            }
            .padding(3)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
            )
        }
    }

    // MARK: - Quick Sender / Label Append

    private var quickAppendSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SavedViewQueryBuilderL10n.string("builder.append.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(AppendScope.allCases) { scope in
                        let isPicked = appendScope == scope
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                appendScope = scope
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: scope.systemImage)
                                    .font(.system(size: 9.5, weight: .semibold))
                                Text(scope.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(isPicked ? .semibold : .medium)
                            }
                            .foregroundStyle(isPicked ? selectedTint : palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                    .fill(
                                        isPicked
                                            ? selectedTint.opacity(palette.isDark ? 0.20 : 0.12)
                                            : .clear
                                    )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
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
                        .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                )

                TextField(appendScope.localizedPlaceholder(localeCode: localeCode), text: $appendValue)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                    )
                    .onSubmit {
                        commitAppendFilter()
                    }

                PlumeIconButton(
                    systemImage: "plus",
                    isActive: canAppendScopedFilter,
                    activeTint: selectedTint,
                    isDisabled: !canAppendScopedFilter,
                    size: 26,
                    iconSize: 11,
                    helpText: SavedViewQueryBuilderL10n.string("builder.append.add_help", localeCode: localeCode)
                ) {
                    commitAppendFilter()
                }
            }
        }
    }

    private func commitAppendFilter() {
        guard canAppendScopedFilter else { return }
        let value = appendValue
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft.query = SavedViewQueryBuilderEngine.appendScopedFilter(
                prefix: appendScope.queryPrefix,
                value: value,
                to: draft.query
            )
            appendValue = ""
        }
    }
}

// MARK: - Live Local Match Preview Banner

/// Displays deterministic in-memory match count and up to 2 matching subject previews.
struct SavedViewMatchPreviewBanner: View {
    let preview: SavedViewMatchPreview
    let localeCode: String
    let selectedTint: Color

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        Group {
            if preview.isQueryEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(SavedViewQueryBuilderL10n.string("builder.match.empty_query", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(shape.fill(palette.surfaceSubtle))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            } else if preview.totalCount == 0 {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "tray")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                        Text(SavedViewQueryBuilderL10n.matchCountLabel(count: 0, localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Text(SavedViewQueryBuilderL10n.string("builder.match.zero_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(shape.fill(palette.accentWarningSoft))
                .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 0.75))
            } else {
                let remaining = max(0, preview.totalCount - preview.sampleSubjects.count)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                        Text(SavedViewQueryBuilderL10n.matchCountLabel(count: preview.totalCount, localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)

                        Spacer(minLength: 4)

                        if remaining > 0 {
                            Text(
                                SavedViewQueryBuilderL10n.format(
                                    "builder.match.more_suffix",
                                    localeCode: localeCode,
                                    Int64(remaining)
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        }
                    }

                    if !preview.sampleSubjects.isEmpty {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(Array(preview.sampleSubjects.enumerated()), id: \.offset) { _, subject in
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(selectedTint.opacity(0.75))
                                        .frame(width: 4, height: 4)
                                    Text(subject)
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(shape.fill(palette.accentSuccessSoft))
                .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 0.75))
            }
        }
    }
}
