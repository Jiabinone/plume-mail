import PlumeModels
import SwiftUI

struct CommandPaletteView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @State private var query: String = ""

    private struct PaletteItem: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let searchKeywords: String
        let icon: String
        let action: @MainActor () -> Void
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "command")
                    .foregroundStyle(.secondary)
                TextField(store.l("palette.placeholder"), text: $query)
                    .textFieldStyle(.plain)
                    .font(.title3)
                Button {
                    store.showCommandPalette = false
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .padding(14)

            Divider()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(filteredItems) { item in
                        Button {
                            store.showCommandPalette = false
                            item.action()
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.icon)
                                    .frame(width: 20)
                                    .foregroundStyle(.blue)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title).font(.body)
                                    Text(item.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: 320)
        }
        .frame(width: 480)
        .background(.ultraThickMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.22), radius: 24, y: 12)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
        )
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
