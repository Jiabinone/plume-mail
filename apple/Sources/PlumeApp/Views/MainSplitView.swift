import PlumeModels
import SwiftUI

struct MainSplitView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationSplitView {
                SidebarView(store: store)
                    .navigationSplitViewColumnWidth(min: 205, ideal: 228, max: 270)
            } content: {
                MessageListView(store: store)
                    .navigationSplitViewColumnWidth(min: 300, ideal: 350, max: 460)
            } detail: {
                MessageDetailView(store: store)
            }
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        Task { await store.refreshAll() }
                    } label: {
                        Label("Sync", systemImage: "arrow.clockwise")
                    }
                    .help("Refresh & Sync")

                    Button {
                        openWindow(id: "compose")
                    } label: {
                        Label("Compose", systemImage: "square.and.pencil")
                    }
                    .help("New Message (⌘N)")

                    Button {
                        withAnimation(PlumeMotion.snappy) {
                            store.showCommandPalette.toggle()
                        }
                    } label: {
                        Label("Command Palette", systemImage: "command")
                    }
                    .help("Quick Switcher (⌘K)")
                }
            }

            // Floating Copied OTP Pill
            if let code = store.copiedOtpBanner {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.teal)
                    Text("Copied verification code")
                        .font(.callout)
                    Text(code)
                        .font(.callout.monospaced().weight(.bold))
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
                    Text("Sending \"\(toast.subject.isEmpty ? "(No Subject)" : toast.subject)\"...")
                        .font(.callout)
                        .lineLimit(1)
                    Button("Undo") {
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
                Color.black.opacity(0.22)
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
