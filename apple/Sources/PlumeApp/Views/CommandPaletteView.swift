import PlumeModels
import SwiftUI

struct CommandPaletteView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var hoveredId: String? = nil
    @FocusState private var searchFocused: Bool

    private enum PaletteGroup {
        case action
        case view
    }

    private struct PaletteItem: Identifiable {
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
        let actionItems = items.enumerated().filter { $0.element.group == .action }
        let viewItems = items.enumerated().filter { $0.element.group == .view }
        let sectionCount = (actionItems.isEmpty ? 0 : 1) + (viewItems.isEmpty ? 0 : 1)
        let computedHeight: CGFloat = items.isEmpty
            ? 76
            : min(336, CGFloat(items.count) * 46 + CGFloat(sectionCount) * 26 + 14)

        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(store.l("palette.placeholder"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                    .focused($searchFocused)
                    .onSubmit {
                        executeSelected(from: items)
                    }
                Button {
                    closePalette()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)

            Divider()

            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.tertiary)
                    Text(store.l("palette.empty"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: computedHeight)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            if !actionItems.isEmpty {
                                sectionHeader(store.l("palette.section.actions"))
                                ForEach(actionItems, id: \.element.id) { entry in
                                    paletteRow(item: entry.element, index: entry.offset)
                                }
                            }

                            if !viewItems.isEmpty {
                                sectionHeader(store.l("palette.section.views"))
                                    .padding(.top, actionItems.isEmpty ? 0 : 6)
                                ForEach(viewItems, id: \.element.id) { entry in
                                    paletteRow(item: entry.element, index: entry.offset)
                                }
                            }
                        }
                        .padding(.horizontal, 8)
                    }
                    .contentMargins(.vertical, 6, for: .scrollContent)
                    .frame(height: computedHeight)
                    .onChange(of: selectedIndex) { _, newIdx in
                        if items.indices.contains(newIdx) {
                            withAnimation(.easeOut(duration: 0.12)) {
                                proxy.scrollTo(items[newIdx].id, anchor: .center)
                            }
                        }
                    }
                }
            }

            Divider()

            HStack {
                Text(store.l("palette.footer_hint"))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(width: 480)
        .background(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.32), radius: 28, y: 14)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.18), lineWidth: 1)
        )
        .onAppear {
            selectedIndex = 0
            searchFocused = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                searchFocused = true
            }
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            guard !items.isEmpty else { return .ignored }
            selectedIndex = (selectedIndex + 1) % items.count
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !items.isEmpty else { return .ignored }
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
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.tertiary)
            .padding(.horizontal, 12)
            .padding(.top, 4)
            .padding(.bottom, 2)
    }

    @ViewBuilder
    private func paletteRow(item: PaletteItem, index: Int) -> some View {
        let isSelected = index == selectedIndex
        let isHovered = hoveredId == item.id
        Button {
            store.showCommandPalette = false
            item.action()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 13, weight: .regular))
                    .frame(width: 20)
                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .font(.body)
                        .foregroundStyle(.primary)
                    Text(item.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 6) {
                    if let shortcut = item.shortcut {
                        Text(shortcut)
                            .font(.caption2.monospaced().weight(.medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(Color.primary.opacity(0.07))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5)
                            )
                    }
                    if isSelected {
                        Text("⏎")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(
                        isSelected
                            ? Color.accentColor.opacity(0.16)
                            : (isHovered ? Color.primary.opacity(0.06) : Color.clear)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(item.id)
        .onHover { hovering in
            hoveredId = hovering ? item.id : (hoveredId == item.id ? nil : hoveredId)
            if hovering {
                selectedIndex = index
            }
        }
    }

    private func closePalette() {
        withAnimation(PlumeMotion.snappy) {
            store.showCommandPalette = false
        }
    }

    private func executeSelected(from items: [PaletteItem]) {
        guard items.indices.contains(selectedIndex) else { return }
        let target = items[selectedIndex]
        store.showCommandPalette = false
        target.action()
    }

    private func shortcutForSmartFolder(_ sf: SmartFolder) -> String? {
        switch sf {
        case .unifiedInbox: "⌘1"
        case .needsReply: "⌘2"
        case .verificationCodes: "⌘3"
        case .starred: "⌘4"
        case .tempMail: "⌘5"
        default: nil
        }
    }

    private var filteredItems: [PaletteItem] {
        var all: [PaletteItem] = [
            PaletteItem(
                id: "compose",
                group: .action,
                title: store.l("palette.compose.title"),
                subtitle: store.l("palette.compose.subtitle"),
                searchKeywords: "compose new message write 写邮件 新建",
                icon: "square.and.pencil",
                shortcut: "⌘N"
            ) {
                openWindow(id: "compose")
            },
            PaletteItem(
                id: "sync",
                group: .action,
                title: store.l("palette.sync.title"),
                subtitle: store.l("palette.sync.subtitle"),
                searchKeywords: "refresh sync reload 刷新 同步",
                icon: "arrow.clockwise",
                shortcut: "⇧⌘N"
            ) {
                Task { await store.refreshAll() }
            },
            PaletteItem(
                id: "settings",
                group: .action,
                title: store.l("palette.settings.title"),
                subtitle: store.l("palette.settings.subtitle"),
                searchKeywords: "settings preferences language account 设置 语言 账户",
                icon: "gearshape",
                shortcut: "⌘,"
            ) {
                store.selectedSettingsTab = .general
                openSettings()
            },
        ]
        for sf in SmartFolder.allCases {
            let localized = sf.localizedTitle(localeCode: store.effectiveLocaleCode)
            let en = sf.localizedTitle(localeCode: "en")
            all.append(
                PaletteItem(
                    id: "sf-\(sf.id)",
                    group: .view,
                    title: localized,
                    subtitle: store.l("palette.smart_view"),
                    searchKeywords: "\(localized) \(en) \(sf.rawValue)",
                    icon: sf.systemImage,
                    shortcut: shortcutForSmartFolder(sf)
                ) {
                    store.selection = .smart(sf)
                }
            )
        }
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            return all
        }
        let q = query.lowercased()
        return all.filter {
            $0.title.lowercased().contains(q)
                || $0.subtitle.lowercased().contains(q)
                || $0.searchKeywords.lowercased().contains(q)
        }
    }
}
