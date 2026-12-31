import PlumeModels
import SwiftUI

struct CommandPaletteView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.colorScheme) var colorScheme
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var hoveredId: String? = nil
    @State private var shouldScrollToSelection: Bool = false
    @FocusState private var searchFocused: Bool

    enum PaletteGroup {
        case selection
        case action
        case view
    }

    struct PaletteItem: Identifiable {
        let id: String
        let group: PaletteGroup
        let title: String
        let subtitle: String
        let searchKeywords: String
        let icon: String
        let shortcut: String?
        let action: @MainActor () -> Void
    }

    var body: some View {
        let items = filteredItems
        let selectionItems = items.enumerated().filter { $0.element.group == .selection }
        let actionItems = items.enumerated().filter { $0.element.group == .action }
        let viewItems = items.enumerated().filter { $0.element.group == .view }
        let sectionCount = (selectionItems.isEmpty ? 0 : 1) + (actionItems.isEmpty ? 0 : 1) + (viewItems.isEmpty ? 0 : 1)
        let computedHeight: CGFloat = items.isEmpty
            ? 84
            : min(348, CGFloat(items.count) * 48 + CGFloat(sectionCount) * 24 + 8)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(),
            elevation: .floating
        ) {
            VStack(spacing: 0) {
                // Search Bar
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(query.isEmpty ? palette.inkSecondary : palette.accentPrimary)

                    TextField(store.l("palette.placeholder"), text: $query)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($searchFocused)
                        .onSubmit {
                            executeSelected(from: items)
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.l("list.search.clear"))
                    }

                    Button {
                        closePalette()
                    } label: {
                        PlumeKeycapBadge(text: "ESC")
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3 + 1)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Results List (0ms filtering & navigation)
                if items.isEmpty {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(palette.inkTertiary)
                        Text(store.l("palette.empty"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: computedHeight)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                if !selectionItems.isEmpty {
                                    sectionHeader(selectionSectionTitle)
                                    ForEach(selectionItems, id: \.element.id) { entry in
                                        paletteRow(item: entry.element, index: entry.offset)
                                    }
                                }

                                if !actionItems.isEmpty {
                                    sectionHeader(store.l("palette.section.actions"))
                                        .padding(.top, selectionItems.isEmpty ? 0 : PlumeMetrics.space2)
                                    ForEach(actionItems, id: \.element.id) { entry in
                                        paletteRow(item: entry.element, index: entry.offset)
                                    }
                                }

                                if !viewItems.isEmpty {
                                    sectionHeader(store.l("palette.section.views"))
                                        .padding(.top, (selectionItems.isEmpty && actionItems.isEmpty) ? 0 : PlumeMetrics.space2)
                                    ForEach(viewItems, id: \.element.id) { entry in
                                        paletteRow(item: entry.element, index: entry.offset)
                                    }
                                }
                            }
                            .padding(.horizontal, PlumeMetrics.space2)
                        }
                        .contentMargins(.vertical, PlumeMetrics.space2 - 2, for: .scrollContent)
                        .frame(height: computedHeight)
                        .onChange(of: selectedIndex) { _, newIdx in
                            guard shouldScrollToSelection, items.indices.contains(newIdx) else { return }
                            shouldScrollToSelection = false
                            // Strictly 0ms keyboard scroll (PlumeMotion.keyboard == nil)
                            proxy.scrollTo(items[newIdx].id, anchor: .center)
                        }
                    }
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Footer Hint Bar
                HStack(spacing: PlumeMetrics.space2) {
                    Text(store.l("palette.footer_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    Text("\(items.count)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space2)
                .background(palette.surfaceSubtle.opacity(0.6))
            }
        }
        .frame(width: 500)
        .onAppear {
            shouldScrollToSelection = false
            selectedIndex = 0
            searchFocused = true
        }
        .task {
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled else { return }
            searchFocused = true
        }
        .onChange(of: query) { _, _ in
            shouldScrollToSelection = false
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            guard !items.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex + 1) % items.count
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !items.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex - 1 + items.count) % items.count
            return .handled
        }
        .onKeyPress(.return) {
            executeSelected(from: items)
            return .handled
        }
        .onKeyPress(.escape) {
            closePalette()
            return .handled
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.inkTertiary)
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.top, PlumeMetrics.space1)
            .padding(.bottom, 2)
    }

    @ViewBuilder
    private func paletteRow(item: PaletteItem, index: Int) -> some View {
        let isSelected = index == selectedIndex
        let isHovered = hoveredId == item.id
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        Button {
            store.recordCommandPaletteUse(commandId: item.id)
            closePalette()
            item.action()
        } label: {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            isSelected
                                ? palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.22)
                                : palette.borderSubtle,
                            lineWidth: 1
                        )
                    Image(systemName: item.icon)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .plumeFont(isSelected ? PlumeTypography.rowSenderUnread : PlumeTypography.rowSenderRead)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(item.subtitle)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    if let shortcut = item.shortcut {
                        PlumeKeycapBadge(text: shortcut, prominent: isSelected)
                    }
                    if isSelected {
                        PlumeKeycapBadge(text: "⏎", prominent: true)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 7)
            .background(
                rowShape.fill(
                    isSelected
                        ? palette.surfaceSelection
                        : (isHovered ? palette.surfaceHover : Color.clear)
                )
            )
            .overlay(
                rowShape.strokeBorder(
                    isSelected ? palette.surfaceSelectionBorder : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.94))
        .id(item.id)
        .onHover { hovering in
            hoveredId = hovering ? item.id : (hoveredId == item.id ? nil : hoveredId)
            if hovering {
                shouldScrollToSelection = false
                selectedIndex = index
            }
        }
    }

    private func closePalette() {
        // Strictly 0ms open/close (PlumeMotion.keyboard == nil)
        PlumeMotion.perform(PlumeMotion.keyboard) {
            store.showCommandPalette = false
        }
    }

    private func executeSelected(from items: [PaletteItem]) {
        guard items.indices.contains(selectedIndex) else { return }
        let target = items[selectedIndex]
        store.recordCommandPaletteUse(commandId: target.id)
        closePalette()
        target.action()
    }

    private var selectionSectionTitle: String {
        let targets = store.selectedMessages
        let localeCode = store.effectiveLocaleCode
        if targets.count > 1 {
            return TriageFlowL10n.format("palette.section.selection_batch", localeCode: localeCode, Int64(targets.count))
        }
        return TriageFlowL10n.string("palette.section.selection", localeCode: localeCode)
    }

    func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    func runExport(_ operation: @escaping @MainActor () async throws -> URL?) {
        Task {
            do {
                if let url = try await operation() {
                    store.showActionToast(store.lf("export.toast.saved", url.lastPathComponent))
                }
            } catch {
                store.showActionToast(store.lf("export.toast.failed", error.localizedDescription))
            }
        }
    }

    func shortcutForSmartFolder(_ sf: SmartFolder) -> String? {
        switch sf {
        case .unifiedInbox: "⌘1"
        case .needsReply: "⌘2"
        case .verificationCodes: "⌘3"
        case .starred: "⌘4"
        case .tempMail: "⌘5"
        default: nil
        }
    }
}
