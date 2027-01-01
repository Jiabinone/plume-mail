import AppKit
import CoreSpotlight
import PlumeModels
import PlumeAppCore
import PlumeTriageUI
import PlumeProductivityKit
import PlumeTriageKit
import SwiftUI

@main
struct PlumeMailApp: App {
    @State private var store = AppStore()
    @State private var didCheckDemoWindow = false
    @Environment(\.openWindow) private var openWindow

    /// True when focus is inside a text input (Search, Compose, Settings, Command Palette, Shortcuts Sheet) or outside the main window.
    private var isEditingTextInput: Bool {
        if store.isAppLocked || store.showCommandPalette || store.showShortcutsSheet { return true }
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
                .modifier(AppLockOverlayModifier(store: store))
                .task(id: store.isDemoMode || store.launchDemoMode) {
                    KeyboardShortcutStore.shared.configureDemoModeIfNeeded(
                        isDemo: store.isDemoMode || store.launchDemoMode
                    )
                }
        }
        .defaultLaunchBehavior(.presented)
        .defaultSize(width: 1200, height: 740)
        .windowToolbarStyle(.unified)
        .commands {
            let activeBindings = KeyboardShortcutStore.shared.resolvedBindings

            CommandGroup(replacing: .newItem) {
                Button(plumeMenuTitle(store.l("menu.new_message"), actionId: .compose, bindings: activeBindings)) {
                    store.prepareNewCompose()
                    openWindow(id: "compose")
                }
                .plumeDynamicShortcut(.compose, bindings: activeBindings)
            }

            CommandGroup(replacing: .printItem) {
                Button(plumeMenuTitle(store.l("export.print"), actionId: .print, bindings: activeBindings)) {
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
                .plumeDynamicShortcut(.print, bindings: activeBindings)
                .disabled(store.selectedDetail == nil)
            }

            CommandMenu(store.l("menu.mail")) {
                Button(plumeMenuTitle(store.l("menu.reply"), actionId: .reply, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: false)
                        openWindow(id: "compose")
                    }
                }
                .plumeDynamicShortcut(.reply, bindings: activeBindings)
                .disabled(store.selectedDetail == nil)

                Button(plumeMenuTitle(store.l("menu.reply_all"), actionId: .replyAll, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        store.prepareReply(detail: detail, replyAll: true)
                        openWindow(id: "compose")
                    }
                }
                .plumeDynamicShortcut(.replyAll, bindings: activeBindings)
                .disabled(store.selectedDetail == nil)

                Button(plumeMenuTitle(store.l("menu.forward"), actionId: .forward, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        store.prepareForward(detail: detail)
                        openWindow(id: "compose")
                    }
                }
                .plumeDynamicShortcut(.forward, bindings: activeBindings)
                .disabled(store.selectedDetail == nil)

                Divider()

                Button(plumeMenuTitle(store.l("menu.toggle_read"), actionId: .toggleRead, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    let targets = store.selectedMessages
                    if !targets.isEmpty {
                        let markRead = targets.contains { !$0.isRead }
                        Task { await store.setMessagesRead(targets, isRead: markRead) }
                    }
                }
                .plumeDynamicShortcut(.toggleRead, bindings: activeBindings)
                .disabled(store.selectedMessages.isEmpty)

                Button(plumeMenuTitle(store.l("menu.toggle_star"), actionId: .toggleStar, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    let targets = store.selectedMessages
                    if !targets.isEmpty {
                        Task { await store.toggleStar(targets) }
                    }
                }
                .plumeDynamicShortcut(.toggleStar, bindings: activeBindings)
                .disabled(store.selectedMessages.isEmpty)

                Button(
                    plumeMenuTitle(
                        store.l(store.selectedDetail?.summary.isMuted == true ? "action.unmute_thread" : "action.mute_thread"),
                        actionId: .toggleMute,
                        bindings: activeBindings
                    )
                ) {
                    guard !isEditingTextInput else { return }
                    if let detail = store.selectedDetail {
                        Task { await store.toggleThreadMute(for: detail.summary) }
                    }
                }
                .plumeDynamicShortcut(.toggleMute, bindings: activeBindings)
                .disabled(store.selectedDetail == nil)

                Button(plumeMenuTitle(store.l("menu.archive"), actionId: .archive, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    let targets = store.selectedMessages.filter {
                        !store.isMessageInTrash($0) && !store.isMessageInArchive($0)
                    }
                    if !targets.isEmpty {
                        Task { await store.archiveMessages(targets) }
                    }
                }
                .plumeDynamicShortcut(.archive, bindings: activeBindings)
                .disabled(
                    store.selectedMessages.isEmpty
                        || store.selectedMessages.allSatisfy { store.isMessageInTrash($0) || store.isMessageInArchive($0) }
                )

                Button(plumeMenuTitle(store.l("menu.snooze"), actionId: .snooze, bindings: activeBindings)) {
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
                .plumeDynamicShortcut(.snooze, bindings: activeBindings)
                .disabled(
                    store.selectedMessages.filter({ !$0.isDraft }).isEmpty
                        && (store.selectedDetail == nil || store.selectedDetail?.summary.isDraft == true)
                )

                Button(plumeMenuTitle(store.l("menu.delete"), actionId: .delete, bindings: activeBindings)) {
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
                .plumeDynamicShortcut(.delete, bindings: activeBindings)
                .disabled(store.selectedMessages.isEmpty)

                Divider()

                Button(plumeMenuTitle(store.l("menu.translate"), actionId: .translate, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    store.handleTranslateCycleShortcut()
                }
                .plumeDynamicShortcut(.translate, bindings: activeBindings)
                .disabled(store.selectedDetail == nil)

                Button(plumeMenuTitle(store.l("menu.ai_summarize"), actionId: .aiSummary, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    store.triggerAiSummarizeShortcut()
                }
                .plumeDynamicShortcut(.aiSummary, bindings: activeBindings)
                .disabled(store.selectedDetail == nil || store.aiLoading)

                Button(store.l("menu.ai_todos")) {
                    guard !isEditingTextInput else { return }
                    store.triggerAiTodosShortcut()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])
                .disabled(store.selectedDetail == nil || store.aiLoading)

                Button(plumeMenuTitle(store.l("menu.ai_draft_reply"), actionId: .aiDraft, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    store.triggerAiDraftReplyShortcut()
                }
                .plumeDynamicShortcut(.aiDraft, bindings: activeBindings)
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

                Button(plumeMenuTitle(store.l("reader.zoom.in"), actionId: .zoomIn, bindings: activeBindings)) {
                    store.zoomInReader()
                }
                .plumeDynamicShortcut(.zoomIn, bindings: activeBindings)
                .disabled(!ReaderZoom.canStepUp(store.readerZoom))

                Button(plumeMenuTitle(store.l("reader.zoom.out"), actionId: .zoomOut, bindings: activeBindings)) {
                    store.zoomOutReader()
                }
                .plumeDynamicShortcut(.zoomOut, bindings: activeBindings)
                .disabled(!ReaderZoom.canStepDown(store.readerZoom))

                Button(plumeMenuTitle(store.l("reader.zoom.reset"), actionId: .zoomReset, bindings: activeBindings)) {
                    store.resetReaderZoom()
                }
                .plumeDynamicShortcut(.zoomReset, bindings: activeBindings)
                .disabled(abs(store.readerZoom - ReaderZoom.defaultValue) <= 0.001)

                Divider()

                Button(plumeMenuTitle(store.l("menu.next_message"), actionId: .nextMessage, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    store.selectNextMessage(delta: 1)
                }
                .plumeDynamicShortcut(.nextMessage, bindings: activeBindings)

                Button(plumeMenuTitle(store.l("menu.previous_message"), actionId: .prevMessage, bindings: activeBindings)) {
                    guard !isEditingTextInput else { return }
                    store.selectNextMessage(delta: -1)
                }
                .plumeDynamicShortcut(.prevMessage, bindings: activeBindings)

                Divider()

                Button(plumeMenuTitle(store.l("menu.sync_all"), actionId: .syncAll, bindings: activeBindings)) {
                    Task { await store.syncAllAccounts() }
                }
                .plumeDynamicShortcut(.syncAll, bindings: activeBindings)

                Divider()

                Button(
                    plumeMenuTitle(
                        AppLockL10n.string("app_lock.menu.lock_now", localeCode: store.effectiveLocaleCode),
                        actionId: .lockApp,
                        bindings: activeBindings
                    )
                ) {
                    store.lockAppNow(reason: .manual)
                }
                .plumeDynamicShortcut(.lockApp, bindings: activeBindings)
                .disabled(store.isAppLockDemoActive || store.isAppLocked)
            }

            CommandMenu(store.l("menu.go")) {
                Button(plumeMenuTitle(store.l("menu.command_palette"), actionId: .commandPalette, bindings: activeBindings)) {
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
                .plumeDynamicShortcut(.commandPalette, bindings: activeBindings)

                Button(plumeMenuTitle(store.l("menu.shortcuts"), actionId: .cheatSheet, bindings: activeBindings)) {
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
                .plumeDynamicShortcut(.cheatSheet, bindings: activeBindings)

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
                .modifier(AppLockSecondaryWindowModifier(store: store))
        }
        // 演示启动只按明确的写信请求打开窗口，避免恢复上次演示的空草稿窗。
        .restorationBehavior(store.launchDemoMode ? .disabled : .automatic)
        .defaultLaunchBehavior(store.launchDemoMode ? .suppressed : .automatic)
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 720, height: 560)

        Settings {
            SettingsView(store: store)
                .environment(\.locale, store.effectiveLocale)
                .preferredColorScheme(store.effectiveAppearance.colorScheme)
                .plumeThemeScope()
                .modifier(AppLockSecondaryWindowModifier(store: store))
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
            .task {
                // 直接启动演示版时，系统有时只恢复菜单栏。只补开一次，尊重之后的手动关窗。
                guard store.launchDemoMode, !didCheckDemoWindow else { return }
                didCheckDemoWindow = true
                guard !NSApp.windows.contains(where: { window in
                    let id = window.identifier?.rawValue ?? ""
                    return id == "main" || id.hasPrefix("main-")
                }) else { return }
                openWindow(id: "main")
            }
        }
        .menuBarExtraStyle(.window)
    }
}
