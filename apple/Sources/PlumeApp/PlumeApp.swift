import AppKit
import PlumeModels
import SwiftUI

@main
struct PlumeMailApp: App {
    @State private var store = AppStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup("Plume", id: "main") {
            MainSplitView(store: store)
        }
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Message") {
                    openWindow(id: "compose")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu("Mail") {
                Button("Command Palette") {
                    withAnimation(PlumeMotion.snappy) {
                        store.showCommandPalette.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Reply") {
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: false)
                        openWindow(id: "compose")
                    }
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()

                Button("Next Message") {
                    store.selectNextMessage(delta: 1)
                }
                .keyboardShortcut("j", modifiers: [])

                Button("Previous Message") {
                    store.selectNextMessage(delta: -1)
                }
                .keyboardShortcut("k", modifiers: [])

                Button("Archive") {
                    if let detail = store.selectedDetail {
                        Task { await store.archiveMessage(detail.summary) }
                    }
                }
                .keyboardShortcut("e", modifiers: .command)

                Button("Toggle Read") {
                    if let detail = store.selectedDetail {
                        Task { await store.toggleRead(detail.summary) }
                    }
                }
                .keyboardShortcut("u", modifiers: .command)
            }
        }

        Window("New Message", id: "compose") {
            ComposeWindowView(store: store)
        }
        .defaultSize(width: 660, height: 520)

        Settings {
            SettingsView(store: store)
        }

        MenuBarExtra {
            MenuBarView(store: store)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: store.totalUnread > 0 ? "envelope.badge.fill" : "envelope.fill")
                if store.totalUnread > 0 {
                    Text("\(store.totalUnread)")
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
