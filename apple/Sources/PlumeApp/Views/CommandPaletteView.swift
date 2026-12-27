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

    private struct PaletteItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let searchKeywords: String
        let icon: String
        let action: @MainActor () -> Void
    }

    var body: some View {
        let items = filteredItems
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "command")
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

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            let isSelected = index == selectedIndex
                            let isHovered = hoveredId == item.id
                            Button {
                                store.showCommandPalette = false
                                item.action()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: item.icon)
                                        .frame(width: 20)
                                        .foregroundStyle(isSelected ? Color.accentColor : .blue)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title)
                                            .font(.body)
                                            .foregroundStyle(.primary)
                                        Text(item.subtitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if isSelected {
                                        Text("⏎")
                                            .font(.caption2.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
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
                    }
                    .padding(.horizontal, 8)
                }
                .contentMargins(.vertical, 6, for: .scrollContent)
                .frame(height: 336)
                .onChange(of: selectedIndex) { _, newIdx in
                    if items.indices.contains(newIdx) {
                        withAnimation(.easeOut(duration: 0.12)) {
                            proxy.scrollTo(items[newIdx].id, anchor: .center)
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

    private var filteredItems: [PaletteItem] {
        var all: [PaletteItem] = [
            PaletteItem(
                id: "compose",
                title: store.l("palette.compose.title"),
                subtitle: store.l("palette.compose.subtitle"),
                searchKeywords: "compose new message write 写邮件 新建",
                icon: "square.and.pencil"
            ) {
                openWindow(id: "compose")
            },
            PaletteItem(
                id: "sync",
                title: store.l("palette.sync.title"),
                subtitle: store.l("palette.sync.subtitle"),
                searchKeywords: "refresh sync reload 刷新 同步",
                icon: "arrow.clockwise"
            ) {
                Task { await store.refreshAll() }
            },
            PaletteItem(
                id: "settings",
                title: store.l("palette.settings.title"),
                subtitle: store.l("palette.settings.subtitle"),
                searchKeywords: "settings preferences language account 设置 语言 账户",
                icon: "gearshape"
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
                    title: localized,
                    subtitle: store.l("palette.smart_view"),
                    searchKeywords: "\(localized) \(en) \(sf.rawValue)",
                    icon: sf.systemImage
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
