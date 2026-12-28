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
                Button(store.l("menu.reply")) {
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: false)
                        openWindow(id: "compose")
                    }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.reply_all")) {
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: true)
                        openWindow(id: "compose")
                    }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Divider()

                Button(store.l("menu.toggle_read")) {
                    if let detail = store.selectedDetail {
                        Task { await store.toggleRead(detail.summary) }
                    }
                }
                .keyboardShortcut("u", modifiers: .command)
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.toggle_star")) {
                    if let detail = store.selectedDetail {
                        Task { await store.toggleStar(detail.summary) }
                    }
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.archive")) {
                    if let detail = store.selectedDetail {
                        Task { await store.archiveMessage(detail.summary) }
                    }
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.delete")) {
                    if let detail = store.selectedDetail {
                        Task { await store.deleteMessage(detail.summary) }
                    }
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(store.selectedDetail == nil)

                Divider()

                Button(store.l("menu.translate")) {
                    if let detail = store.selectedDetail {
                        Task { await store.requestTranslation(for: detail) }
                    }
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Divider()

                Button(store.l("menu.next_message")) {
                    store.selectNextMessage(delta: 1)
                }
                .keyboardShortcut(.downArrow, modifiers: [.option, .command])

                Button(store.l("menu.previous_message")) {
                    store.selectNextMessage(delta: -1)
                }
                .keyboardShortcut(.upArrow, modifiers: [.option, .command])

                Divider()

                Button(store.l("menu.sync_all")) {
                    Task { await store.refreshAll() }
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            CommandMenu(store.l("menu.go")) {
                Button(store.l("menu.command_palette")) {
                    withAnimation(PlumeMotion.snappy) {
                        store.showCommandPalette.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Divider()

                Button(SmartFolder.unifiedInbox.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.selection = .smart(.unifiedInbox)
                }
                .keyboardShortcut("1", modifiers: .command)

                Button(SmartFolder.needsReply.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.selection = .smart(.needsReply)
                }
                .keyboardShortcut("2", modifiers: .command)

                Button(SmartFolder.verificationCodes.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.selection = .smart(.verificationCodes)
                }
                .keyboardShortcut("3", modifiers: .command)

                Button(SmartFolder.starred.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.selection = .smart(.starred)
                }
                .keyboardShortcut("4", modifiers: .command)

                Button(SmartFolder.tempMail.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.selection = .smart(.tempMail)
                }
                .keyboardShortcut("5", modifiers: .command)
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
                    Text(store.totalUnread > 99 ? "99+" : "\(store.totalUnread)")
                        .font(.callout.monospacedDigit())
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
