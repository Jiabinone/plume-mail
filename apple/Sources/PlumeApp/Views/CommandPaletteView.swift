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
        let icon: String
        let action: @MainActor () -> Void
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "command")
                    .foregroundStyle(.secondary)
                TextField("Jump to view, account, or action...", text: $query)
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
            PaletteItem(id: "compose", title: "Compose New Message", subtitle: "Shortcut ⌘N", icon: "square.and.pencil") {
                openWindow(id: "compose")
            },
            PaletteItem(id: "sync", title: "Refresh & Sync All", subtitle: "Reload daemon state", icon: "arrow.clockwise") {
                Task { await store.refreshAll() }
            },
            PaletteItem(id: "settings", title: "Open Settings", subtitle: "Accounts, Connection, Privacy & AI", icon: "gearshape") {
                openSettings()
            },
        ]
        for sf in SmartFolder.allCases {
            all.append(
                PaletteItem(id: "sf-\(sf.id)", title: sf.title, subtitle: "Smart View", icon: sf.systemImage) {
                    store.selection = .smart(sf)
                }
            )
        }
        if query.trimmingCharacters(in: .whitespaces).isEmpty {
            return all
        }
        let q = query.lowercased()
        return all.filter { $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q) }
    }
}
