import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Atelier Drafts Readiness & Stale Triage bar shown at the top of `--view drafts`.
/// Provides readiness filter pills with live counts, a compact sort menu,
/// and a one-click Clean Stale action pill to move >7d drafts to Trash.
struct DraftsTriageBarView: View {
    let summary: DraftsTriageSummary
    @Binding var filter: DraftsTriageFilter
    @Binding var sort: DraftsTriageSort
    let selectedMessage: MessageSummary?
    let isCleaningStale: Bool
    let localeCode: String
    let onCleanStale: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var filterNamespace
    @State private var hoveredFilter: DraftsTriageFilter? = nil

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        VStack(alignment: .leading, spacing: 7) {
            filterSegmentedBar
            actionAndSortRow
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
    }

    // MARK: - Readiness Filter Segmented Pills

    private var filterSegmentedBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) {
                ForEach(DraftsTriageFilter.allCases) { item in
                    filterPillButton(for: item, stretch: false)
                }
            }
            .padding(2.5)
            .fixedSize(horizontal: true, vertical: false)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            )

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) {
                        ForEach(DraftsTriageFilter.allCases) { item in
                            filterPillButton(for: item, stretch: false)
                                .id(item)
                        }
                    }
                    .padding(2.5)
                    .padding(.trailing, 4)
                }
                .onAppear {
                    proxy.scrollTo(filter, anchor: .center)
                }
                .onChange(of: filter) { _, newFilter in
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        proxy.scrollTo(newFilter, anchor: .center)
                    }
                }
            }
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .clipShape(Capsule())
        }
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: filter
        )
    }

    private func filterPillButton(for item: DraftsTriageFilter, stretch: Bool) -> some View {
        let isActive = filter == item
        let isHovered = hoveredFilter == item
        let count = summary.count(for: item)
        let tint = filterAccent(for: item, count: count)
        let showCountBadge = count > 0 || item == .all || isActive

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                filter = item
            }
        } label: {
            HStack(spacing: 2.5) {
                Text(item.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(
                        isActive
                            ? palette.inkPrimary
                            : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if showCountBadge {
                    Text(count > 99 ? "99+" : "\(count)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            isActive || (item == .stale && count > 0)
                                ? tint
                                : palette.inkTertiary
                        )
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 0.5)
                        .background {
                            if isActive || (item == .stale && count > 0) {
                                Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.12))
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, stretch ? 4.5 : 6)
            .padding(.vertical, 2)
            .frame(maxWidth: stretch ? .infinity : nil, minHeight: 22)
            .background {
                if isActive {
                    let activePill = Capsule()
                        .fill(palette.surfaceCardElevated)
                        .overlay(
                            Capsule().fill(tint.opacity(palette.isDark ? 0.10 : 0.06))
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                tint.opacity(palette.isDark ? 0.34 : 0.22),
                                lineWidth: 0.75
                            )
                        )
                    if stretch {
                        activePill.matchedGeometryEffect(id: "draftsFilterPill", in: filterNamespace)
                    } else {
                        activePill
                    }
                } else if isHovered {
                    Capsule().fill(palette.surfaceHover)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: !stretch, vertical: false)
        .onHover { hovering in
            hoveredFilter = hovering ? item : (hoveredFilter == item ? nil : hoveredFilter)
        }
        .accessibilityLabel(item.localizedTitle(localeCode: localeCode))
        .accessibilityValue(Text("\(count)"))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - Stale Cleanup Action & Sort Menu Row

    private var actionAndSortRow: some View {
        HStack(spacing: 6) {
            if summary.staleCount > 0 {
                cleanStaleButton
            } else if let selectedMessage {
                selectedReadinessBadge(for: selectedMessage)
            } else {
                Text(DraftsTriageL10n.string("drafts.triage.status.all_fresh", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 4)

            sortMenuButton
        }
    }

    private var cleanStaleButton: some View {
        let count = Int64(summary.staleCount)
        let title = isCleaningStale
            ? DraftsTriageL10n.string("drafts.triage.action.cleaning_stale", localeCode: localeCode)
            : DraftsTriageL10n.format("drafts.triage.action.clean_stale", localeCode: localeCode, count)
        let helpText = DraftsTriageL10n.format("drafts.triage.action.clean_stale_help", localeCode: localeCode, count)

        return Button(action: onCleanStale) {
            HStack(spacing: 4) {
                if isCleaningStale {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.68)
                        .frame(width: 11, height: 11)
                } else {
                    Image(systemName: "trash")
                        .font(.system(size: 10, weight: .semibold))
                }
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentDangerSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isCleaningStale)
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    private func selectedReadinessBadge(for msg: MessageSummary) -> some View {
        let state = DraftsTriageEngine.classify(msg)
        let accent = readinessAccent(for: state)
        let softFill = readinessSoftFill(for: state)

        return HStack(spacing: 4) {
            Circle()
                .fill(accent)
                .frame(width: 5.5, height: 5.5)
            Text(state.localizedTitle(localeCode: localeCode))
                .font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(accent)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(softFill))
        .fixedSize(horizontal: true, vertical: false)
    }

    private var sortMenuButton: some View {
        let isCustomSort = sort != .newestEdited
        let title = sort.localizedTitle(localeCode: localeCode)
        let tooltip = "\(DraftsTriageL10n.string("drafts.triage.sort.tooltip", localeCode: localeCode)): \(title)"

        return Menu {
            ForEach(DraftsTriageSort.allCases) { option in
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        sort = option
                    }
                } label: {
                    if sort == option {
                        Label(option.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                    } else {
                        Text(option.localizedTitle(localeCode: localeCode))
                    }
                }
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(isCustomSort ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isCustomSort ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isCustomSort
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }

    private func filterAccent(for filter: DraftsTriageFilter, count: Int) -> Color {
        switch filter {
        case .all: palette.inkPrimary
        case .ready: palette.accentSuccess
        case .needsAttention: palette.accentWarning
        case .stale: count > 0 ? palette.accentDanger : palette.inkSecondary
        }
    }

    private func readinessAccent(for state: DraftReadinessState) -> Color {
        switch state {
        case .ready: palette.accentSuccess
        case .needsAttention: palette.accentWarning
        case .stale: palette.accentDanger
        }
    }

    private func readinessSoftFill(for state: DraftReadinessState) -> Color {
        switch state {
        case .ready: palette.accentSuccessSoft
        case .needsAttention: palette.accentWarningSoft
        case .stale: palette.accentDangerSoft
        }
    }
}

// MARK: - MessageListView Drafts Triage Bar Wiring

extension MessageListView {
    var draftsTriageBar: some View {
        DraftsTriageBarView(
            summary: DraftsTriageEngine.summarize(store.messages),
            filter: $draftsFilter,
            sort: $draftsSort,
            selectedMessage: store.selectedMessages.first,
            isCleaningStale: isCleaningStaleDrafts,
            localeCode: store.effectiveLocaleCode,
            onCleanStale: {
                Task { await cleanStaleDrafts() }
            }
        )
    }

    func cleanStaleDrafts() async {
        guard !isCleaningStaleDrafts else { return }
        let staleIds = Set(DraftsTriageEngine.summarize(store.messages).staleDraftIds)
        let targets = store.messages.filter { staleIds.contains($0.id) }
        guard !targets.isEmpty else { return }

        isCleaningStaleDrafts = true
        defer { isCleaningStaleDrafts = false }
        await store.moveMessages(targets, toFolder: "Trash")
    }
}
