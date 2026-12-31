import AppKit
import CoreSpotlight
import PlumeModels
import SwiftUI

@main
struct PlumeMailApp: App {
    @State private var store = AppStore()
    @Environment(\.openWindow) private var openWindow

    /// True when focus is inside a text input (Search, Compose, Settings, Command Palette, Shortcuts Sheet) or outside the main window.
    private var isEditingTextInput: Bool {
        if store.showCommandPalette || store.showShortcutsSheet { return true }
        guard let keyWindow = NSApp.keyWindow else { return true }
        if keyWindow.parent != nil || keyWindow.sheetParent != nil { return true }
        guard let rawId = keyWindow.identifier?.rawValue,
              rawId == "main" || rawId.hasPrefix("main-") else {
            return true
        }
        if let responder = keyWindow.firstResponder,
           responder is NSTextView || responder is NSTextField {
            return true
        }
        return false
    }

    var body: some Scene {
        Window(store.l("app.name"), id: "main") {
            MainSplitView(store: store)
                .environment(\.locale, store.effectiveLocale)
                .preferredColorScheme(store.effectiveAppearance.colorScheme)
                .plumeThemeScope()
                .onOpenURL { url in
                    DeepLinkRouter.handle(
                        url,
                        store: store,
                        openComposeWindow: { openWindow(id: "compose") },
                        openMainWindow: { openWindow(id: "main") }
                    )
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                          let messageId = SpotlightSearchableRecord.parseMessageId(fromUniqueIdentifier: identifier) else {
                        return
                    }
                    store.showCommandPalette = false
                    store.showShortcutsSheet = false
                    store.showBriefingSheet = false
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                    Task { @MainActor in
                        await store.openMessageById(messageId)
                        if store.selectedDetail?.summary.id != messageId,
                           store.statusError == nil,
                           store.actionError == nil {
                            store.showError(
                                SpotlightIndexingL10n.string(
                                    "spotlight.error.open_failed",
                                    localeCode: store.effectiveLocaleCode
                                )
                            )
                        }
                    }
                }
                .modifier(SpotlightIndexSyncModifier(store: store))
        }
        .defaultLaunchBehavior(.presented)
        .defaultSize(width: 1200, height: 740)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(store.l("menu.new_message")) {
                    store.prepareNewCompose()
                    openWindow(id: "compose")
                }
                .keyboardShortcut("n", modifiers: .command)
            }

            CommandGroup(replacing: .printItem) {
                Button(store.l("export.print")) {
                    guard let detail = store.selectedDetail else { return }
                    let labelNames = detail.summary.labels.map(\.name)
                    let localeCode = store.effectiveLocaleCode
                    Task {
                        do {
                            try await MessageExportService.printMessage(
                                detail: detail,
                                labels: labelNames,
                                localeCode: localeCode
                            )
                        } catch {
                            store.showActionToast(store.lf("export.toast.failed", error.localizedDescription))
                        }
                    }
                }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(store.selectedDetail == nil)
            }

            CommandMenu(store.l("menu.mail")) {
                Button(store.l("menu.reply")) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: false)
                        openWindow(id: "compose")
                    }
                }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.reply_all")) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: true)
                        openWindow(id: "compose")
                    }
                }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.forward")) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        store.prepareForward(detail: detail)
                        openWindow(id: "compose")
                    }
                }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Divider()

                Button(store.l("menu.toggle_read")) {
                    guard !isEditingTextInput else { return }
                    let targets = store.selectedMessages
                    if !targets.isEmpty {
                        let markRead = targets.contains { !$0.isRead }
                        Task { await store.setMessagesRead(targets, isRead: markRead) }
                    }
                }
                .keyboardShortcut("u", modifiers: .command)
                .disabled(store.selectedMessages.isEmpty)

                Button(store.l("menu.toggle_star")) {
                    guard !isEditingTextInput else { return }
                    let targets = store.selectedMessages
                    if !targets.isEmpty {
                        Task { await store.toggleStar(targets) }
                    }
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])
                .disabled(store.selectedMessages.isEmpty)

                Button(store.l(store.selectedDetail?.summary.isMuted == true ? "action.unmute_thread" : "action.mute_thread")) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        Task { await store.toggleThreadMute(for: detail.summary) }
                    }
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.archive")) {
                    guard !isEditingTextInput else { return }
                    let targets = store.selectedMessages.filter {
                        !store.isMessageInTrash($0) && !store.isMessageInArchive($0)
                    }
                    if !targets.isEmpty {
                        Task { await store.archiveMessages(targets) }
                    }
                }
                .keyboardShortcut("e", modifiers: .command)
                .disabled(
                    store.selectedMessages.isEmpty
                        || store.selectedMessages.allSatisfy { store.isMessageInTrash($0) || store.isMessageInArchive($0) }
                )

                Button(store.l("menu.snooze")) {
                    guard !isEditingTextInput else { return }
                    let selectedNonDrafts = store.selectedMessages.filter { !$0.isDraft }
                    let targets: [MessageSummary]
                    if !selectedNonDrafts.isEmpty {
                        targets = selectedNonDrafts
                    } else if let summary = store.selectedDetail?.summary, !summary.isDraft {
                        targets = [summary]
                    } else {
                        targets = []
                    }
                    guard !targets.isEmpty else { return }
                    PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: store.shouldReduceMotion) {
                        SmartSnoozeController.shared.open(for: targets)
                    }
                }
                .keyboardShortcut("h", modifiers: [.command, .shift])
                .disabled(
                    store.selectedMessages.filter({ !$0.isDraft }).isEmpty
                        && (store.selectedDetail == nil || store.selectedDetail?.summary.isDraft == true)
                )

                Button(store.l("menu.delete")) {
                    if isEditingTextInput {
                        if let tv = NSApp.keyWindow?.firstResponder as? NSTextView {
                            tv.deleteToBeginningOfLine(nil)
                        }
                        return
                    }
                    let targets = store.selectedMessages
                    if !targets.isEmpty {
                        Task { await store.deleteMessages(targets) }
                    }
                }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(store.selectedMessages.isEmpty)

                Divider()

                Button(store.l("menu.translate")) {
                    guard !isEditingTextInput else { return }
                    store.handleTranslateCycleShortcut()
                }
                .keyboardShortcut("t", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Button(store.l("menu.ai_summarize")) {
                    guard !isEditingTextInput else { return }
                    store.triggerAiSummarizeShortcut()
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil || store.aiLoading)

                Button(store.l("menu.ai_todos")) {
                    guard !isEditingTextInput else { return }
                    store.triggerAiTodosShortcut()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil || store.aiLoading)

                Button(store.l("menu.ai_draft_reply")) {
                    guard !isEditingTextInput else { return }
                    store.triggerAiDraftReplyShortcut()
                }
                .keyboardShortcut("r", modifiers: [.command, .option])
                .disabled(store.selectedDetail == nil || (store.aiLoading && !store.isStreamingSummary))

                Divider()

                Button(DeepLinkL10n.string("deeplink.menu.copy_deep_link", localeCode: store.effectiveLocaleCode)) {
                    guard !isEditingTextInput, let summary = store.selectedDetail?.summary else { return }
                    DeepLinkCopyService.copy(.deepLink, for: summary, store: store)
                }
                .disabled(store.selectedDetail == nil)

                Button(DeepLinkL10n.string("deeplink.menu.copy_markdown_link", localeCode: store.effectiveLocaleCode)) {
                    guard !isEditingTextInput, let summary = store.selectedDetail?.summary else { return }
                    DeepLinkCopyService.copy(.markdownLink, for: summary, store: store)
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil)

                Divider()

                Button(store.l("reader.zoom.in")) {
                    store.zoomInReader()
                }
                .keyboardShortcut("=", modifiers: .command)
                .disabled(!ReaderZoom.canStepUp(store.readerZoom))

                Button(store.l("reader.zoom.out")) {
                    store.zoomOutReader()
                }
                .keyboardShortcut("-", modifiers: .command)
                .disabled(!ReaderZoom.canStepDown(store.readerZoom))

                Button(store.l("reader.zoom.reset")) {
                    store.resetReaderZoom()
                }
                .keyboardShortcut("0", modifiers: .command)
                .disabled(abs(store.readerZoom - ReaderZoom.defaultValue) <= 0.001)

                Divider()

                Button(store.l("menu.next_message")) {
                    guard !isEditingTextInput else { return }
                    store.selectNextMessage(delta: 1)
                }
                .keyboardShortcut(.downArrow, modifiers: [.option, .command])

                Button(store.l("menu.previous_message")) {
                    guard !isEditingTextInput else { return }
                    store.selectNextMessage(delta: -1)
                }
                .keyboardShortcut(.upArrow, modifiers: [.option, .command])

                Divider()

                Button(store.l("menu.sync_all")) {
                    Task { await store.syncAllAccounts() }
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            }

            CommandMenu(store.l("menu.go")) {
                Button(store.l("menu.command_palette")) {
                    if let mainWindow = NSApp.windows.first(where: {
                        let rawId = $0.identifier?.rawValue ?? ""
                        return rawId == "main" || rawId.hasPrefix("main-")
                    }), NSApp.keyWindow !== mainWindow {
                        mainWindow.makeKeyAndOrderFront(nil)
                        store.showCommandPalette = true
                    } else {
                        store.showCommandPalette.toggle()
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Button(store.l("menu.shortcuts")) {
                    if let mainWindow = NSApp.windows.first(where: {
                        let rawId = $0.identifier?.rawValue ?? ""
                        return rawId == "main" || rawId.hasPrefix("main-")
                    }), NSApp.keyWindow !== mainWindow {
                        mainWindow.makeKeyAndOrderFront(nil)
                        store.showShortcutsSheet = true
                    } else {
                        store.showShortcutsSheet.toggle()
                    }
                }
                .keyboardShortcut("/", modifiers: .command)

                Divider()

                Button(SmartFolder.unifiedInbox.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.showCommandPalette = false
                    store.selectSidebar(.smart(.unifiedInbox))
                }
                .keyboardShortcut("1", modifiers: .command)

                Button(SmartFolder.needsReply.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.showCommandPalette = false
                    store.selectSidebar(.smart(.needsReply))
                }
                .keyboardShortcut("2", modifiers: .command)

                Button(SmartFolder.verificationCodes.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.showCommandPalette = false
                    store.selectSidebar(.smart(.verificationCodes))
                }
                .keyboardShortcut("3", modifiers: .command)

                Button(SmartFolder.starred.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.showCommandPalette = false
                    store.selectSidebar(.smart(.starred))
                }
                .keyboardShortcut("4", modifiers: .command)

                Button(SmartFolder.tempMail.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                    store.showCommandPalette = false
                    store.selectSidebar(.smart(.tempMail))
                }
                .keyboardShortcut("5", modifiers: .command)

                Divider()

                ForEach(InboxTriageFilter.allCases) { split in
                    Button(split.localizedTitle(localeCode: store.effectiveLocaleCode)) {
                        store.showCommandPalette = false
                        store.selection = .smart(.unifiedInbox)
                        store.clearSearch(reload: false)
                        Task { await store.setInboxTriageFilter(split) }
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(split.shortcutIndex)")), modifiers: .control)
                }
            }

            CommandGroup(after: .toolbar) {
                Menu(store.l("menu.appearance")) {
                    ForEach(AppAppearance.allCases) { mode in
                        Button {
                            store.setAppearance(mode)
                        } label: {
                            if store.effectiveAppearance == mode {
                                Label(mode.localizedTitle(localeCode: store.effectiveLocaleCode), systemImage: "checkmark")
                            } else {
                                Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                            }
                        }
                    }
                }
            }
        }

        Window(store.l("window.compose"), id: "compose") {
            ComposeWindowView(store: store)
                .environment(\.locale, store.effectiveLocale)
                .preferredColorScheme(store.effectiveAppearance.colorScheme)
                .plumeThemeScope()
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 660, height: 520)

        Settings {
            SettingsView(store: store)
                .environment(\.locale, store.effectiveLocale)
                .preferredColorScheme(store.effectiveAppearance.colorScheme)
                .plumeThemeScope()
        }

        MenuBarExtra {
            MenuBarView(store: store)
                .environment(\.locale, store.effectiveLocale)
                .preferredColorScheme(store.effectiveAppearance.colorScheme)
                .plumeThemeScope()
        } label: {
            let visibleUnread = FocusModeController.shared.shouldHideUnreadBadges ? 0 : store.totalUnread
            HStack(spacing: 3) {
                Image(systemName: visibleUnread > 0 ? "envelope.badge.fill" : "envelope.fill")
                if visibleUnread > 0 {
                    Text(visibleUnread > 99 ? "99+" : "\(visibleUnread)")
                        .font(.callout.monospacedDigit())
                }
            }
        }
        .menuBarExtraStyle(.window)
    }
}
