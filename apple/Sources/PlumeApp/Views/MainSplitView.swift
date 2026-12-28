import PlumeModels
import SwiftUI

struct MainSplitView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ZStack(alignment: .bottom) {
            VStack(spacing: 0) {
                if !store.isConnected, let err = store.statusError {
                    HStack(spacing: 10) {
                        Image(systemName: "wifi.slash")
                            .foregroundStyle(.orange)
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        Button(store.l("offline.banner.retry")) {
                            Task { await store.refreshAll() }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Button(store.l("offline.banner.settings")) {
                            store.selectedSettingsTab = .connection
                            openSettings()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.orange.opacity(0.14))
                    Divider()
                }

                NavigationSplitView {
                    SidebarView(store: store)
                        .navigationSplitViewColumnWidth(min: 220, ideal: 244, max: 285)
                } content: {
                    if case .smart(.tempMail) = store.selection {
                        TempMailAliasListView(store: store)
                            .navigationSplitViewColumnWidth(min: 300, ideal: 350, max: 460)
                    } else {
                        MessageListView(store: store)
                            .navigationSplitViewColumnWidth(min: 300, ideal: 350, max: 460)
                    }
                } detail: {
                    MessageDetailView(store: store)
                }
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        Button {
                            Task { await store.refreshAll() }
                        } label: {
                            Label(store.l("toolbar.sync"), systemImage: "arrow.clockwise")
                        }
                        .help(store.l("toolbar.sync_help"))

                        Button {
                            withAnimation(PlumeMotion.snappy) {
                                store.showCommandPalette.toggle()
                            }
                        } label: {
                            Label(store.l("toolbar.command_palette"), systemImage: "command")
                        }
                        .help(store.l("toolbar.command_palette_help"))
                    }

                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            openWindow(id: "compose")
                        } label: {
                            Label(store.l("toolbar.compose"), systemImage: "square.and.pencil")
                        }
                        .help(store.l("toolbar.compose_help"))
                    }
                }
            }
            .disabled(store.showCommandPalette)

            // Floating Copied Toast Pill
            if let label = store.copiedToastLabel, let value = store.copiedToastValue {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.teal)
                    Text(label)
                        .font(.callout)
                    Text(value)
                        .font(.callout.monospaced().weight(.bold))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThickMaterial)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.16), radius: 12, y: 6)
                .padding(.bottom, 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Floating Undo Send Toast
            if let toast = store.activeUndoToast {
                HStack(spacing: 12) {
                    Image(systemName: "paperplane.fill")
                        .foregroundStyle(.blue)
                    Text(store.lf("toast.sending_subject", toast.subject.isEmpty ? store.l("common.no_subject") : toast.subject))
                        .font(.callout)
                        .lineLimit(1)
                    Button(store.l("action.undo")) {
                        Task { await store.undoSend(outboxId: toast.id) }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.ultraThickMaterial)
                .clipShape(Capsule())
                .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
                .padding(.bottom, 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            // Command Palette Modal Overlay
            if store.showCommandPalette {
                Color.black.opacity(0.36)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(PlumeMotion.snappy) {
                            store.showCommandPalette = false
                        }
                    }
                VStack {
                    CommandPaletteView(store: store)
                        .padding(.top, 72)
                    Spacer()
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .frame(minWidth: 1020, minHeight: 660)
        .task {
            await store.bootstrap()
        }
    }
}
