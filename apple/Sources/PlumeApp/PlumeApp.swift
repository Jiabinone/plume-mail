import AppKit
import PlumeModels
import SwiftUI

@main
struct PlumeMailApp: App {
    @State private var store = AppStore()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        WindowGroup(store.l("app.name"), id: "main") {
            MainSplitView(store: store)
                .environment(\.locale, store.effectiveLocale)
        }
        .defaultSize(width: 1240, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(store.l("menu.new_message")) {
                    openWindow(id: "compose")
                }
                .keyboardShortcut("n", modifiers: .command)
            }
            CommandMenu(store.l("menu.mail")) {
                Button(store.l("menu.command_palette")) {
                    withAnimation(PlumeMotion.snappy) {
                        store.showCommandPalette.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Button(store.l("menu.reply")) {
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: false)
                        openWindow(id: "compose")
                    }
                }
                .keyboardShortcut("r", modifiers: .command)

                Divider()

                Button(store.l("menu.next_message")) {
                    store.selectNextMessage(delta: 1)
                }
                .keyboardShortcut("j", modifiers: [])

                Button(store.l("menu.previous_message")) {
                    store.selectNextMessage(delta: -1)
                }
                .keyboardShortcut("k", modifiers: [])

                Button(store.l("menu.archive")) {
                    if let detail = store.selectedDetail {
                        Task { await store.archiveMessage(detail.summary) }
                    }
                }
                .keyboardShortcut("e", modifiers: .command)

                Button(store.l("menu.toggle_read")) {
                    if let detail = store.selectedDetail {
                        Task { await store.toggleRead(detail.summary) }
                    }
                }
                .keyboardShortcut("u", modifiers: .command)

                Button(store.l("menu.translate")) {
                    if let detail = store.selectedDetail {
                        Task { await store.requestTranslation(for: detail) }
                    }
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
            }
        }

        Window(store.l("window.compose"), id: "compose") {
            ComposeWindowView(store: store)
                .environment(\.locale, store.effectiveLocale)
        }
        .defaultSize(width: 660, height: 520)

        Settings {
            SettingsView(store: store)
                .environment(\.locale, store.effectiveLocale)
        }

        MenuBarExtra {
            MenuBarView(store: store)
                .environment(\.locale, store.effectiveLocale)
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
