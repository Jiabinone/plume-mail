import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct SearchHistoryPopoverButton: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var isPresented: Bool = false

    private var helpText: String {
        SearchHistoryL10n.string("search_history.button.help", localeCode: store.effectiveLocaleCode)
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "clock.arrow.circlepath")
                .font(.system(size: 11.5, weight: isPresented ? .semibold : .medium))
                .foregroundStyle(isPresented ? palette.accentPrimary : palette.inkSecondary)
                .frame(width: 20, height: 20)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isPresented ? palette.accentPrimarySoft : .clear)
                )
                .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(helpText)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            SearchHistoryPopoverView(store: store, isPresented: $isPresented)
                .presentationBackground(palette.surfaceCard)
        }
    }
}

struct SearchHistoryPopoverView: View {
    @Bindable var store: AppStore
    @Binding var isPresented: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredEntryId: String? = nil

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var recentEntries: [RecentSearchEntry] {
        store.recentSearchEntries()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            quickOperatorsSection

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            recentSearchesSection
        }
        .padding(12)
        .frame(width: 320)
        .background(palette.surfaceCard)
    }

    private var quickOperatorsSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SearchHistoryL10n.string("search_history.operators.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(QuickSearchOperatorPreset.allCases) { preset in
                    operatorChip(preset)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func operatorChip(_ preset: QuickSearchOperatorPreset) -> some View {
        let isActive = preset.isActive(in: store.searchText)
        let accent = preset == .muted ? palette.accentWarning : palette.accentPrimary
        let activeFill = preset == .muted ? palette.accentWarningSoft : palette.accentPrimarySoft

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.toggleQuickSearchOperator(preset)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: preset.systemImage)
                    .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? accent : palette.inkSecondary)

                Text(preset.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .foregroundStyle(isActive ? accent : palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(isActive ? activeFill : palette.surfaceCardElevated)
            )
            .overlay(
                Capsule().strokeBorder(
                    isActive
                        ? accent.opacity(palette.isDark ? 0.48 : 0.34)
                        : palette.borderStrong,
                    lineWidth: isActive ? 1 : 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(preset.resolvedToken())
    }

    private var recentSearchesSection: some View {
        let entries = recentEntries
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(SearchHistoryL10n.string("search_history.recent.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Spacer()

                if !entries.isEmpty {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            store.clearRecentSearchHistory()
                        }
                    } label: {
                        Text(SearchHistoryL10n.string("search_history.recent.clear", localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(palette.surfaceCardElevated)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .help(SearchHistoryL10n.string("search_history.recent.clear_help", localeCode: localeCode))
                }
            }

            if entries.isEmpty {
                Text(SearchHistoryL10n.string("search_history.recent.empty", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 4)
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 2) {
                        ForEach(entries) { entry in
                            recentEntryRow(entry)
                        }
                    }
                }
                .scrollIndicators(.automatic)
                .frame(maxHeight: min(CGFloat(entries.count) * 32 + 4, 224))
            }
        }
    }

    private func recentEntryRow(_ entry: RecentSearchEntry) -> some View {
        let isHovered = hoveredEntryId == entry.id

        return HStack(spacing: 6) {
            Button {
                store.applyRecentSearchQuery(entry.query)
                isPresented = false
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "clock")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 14)

                    Text(entry.query)
                        .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    Spacer(minLength: 4)

                    if entry.useCount > 1 && !isHovered {
                        Text(
                            SearchHistoryL10n.format(
                                "search_history.recent.count_badge",
                                localeCode: localeCode,
                                Int64(entry.useCount)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    }
                }
                .padding(.vertical, 5)
                .padding(.leading, 7)
                .padding(.trailing, isHovered ? 2 : 7)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985, pressedOpacity: 0.94))
            .focusEffectDisabled()

            if isHovered {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        store.removeRecentSearchEntry(id: entry.id)
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 20, height: 22)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(SearchHistoryL10n.string("search_history.recent.remove_help", localeCode: localeCode))
                .accessibilityLabel(SearchHistoryL10n.string("search_history.recent.remove_help", localeCode: localeCode))
                .padding(.trailing, 3)
            }
        }
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isHovered ? palette.surfaceHover : .clear)
        )
        .onHover { hovering in
            hoveredEntryId = hovering ? entry.id : (hoveredEntryId == entry.id ? nil : hoveredEntryId)
        }
    }
}
