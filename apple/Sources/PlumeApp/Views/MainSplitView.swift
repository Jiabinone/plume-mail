import AppKit
import PlumeModels
import SwiftUI

struct MainSplitView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var keyDownMonitor: Any? = nil
    @State private var showFocusPopover: Bool = false
    @State private var focusController = FocusModeController.shared
    @State private var snoozeController = SmartSnoozeController.shared
    @State private var goToChordController = GoToChordController()
    @State private var showTriageSprintSheet: Bool = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if !store.isConnected, let err = store.statusError {
                    offlineBanner(message: err)
                }

                NavigationSplitView {
                    SidebarView(store: store)
                        .navigationSplitViewColumnWidth(min: 212, ideal: 232, max: 268)
                } content: {
                    Group {
                        if case .smart(.tempMail) = store.selection {
                            TempMailAliasListView(store: store)
                        } else if case .smart(.subscriptions) = store.selection {
                            SubscriptionHubListView(store: store)
                        } else if case .smart(.attachments) = store.selection {
                            AttachmentsHubListView(store: store)
                        } else {
                            MessageListView(store: store)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .background(palette.canvasList.ignoresSafeArea(.container, edges: .top))
                    .navigationSplitViewColumnWidth(min: 300, ideal: 340, max: 440)
                } detail: {
                    Group {
                        if case .smart(.subscriptions) = store.selection {
                            SubscriptionHubDetailView(store: store)
                        } else if case .smart(.attachments) = store.selection {
                            AttachmentsHubDetailView(store: store)
                        } else {
                            MessageDetailView(store: store)
                        }
                    }
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .background(palette.canvasDetail.ignoresSafeArea(.container, edges: .top))
                    .overlay(alignment: .bottom) {
                        floatingToastsOverlay
                    }
                }
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        focusToolbarButton

                        PlumeIconButton(
                            systemImage: "sparkles.rectangle.stack",
                            isActive: store.showBriefingSheet,
                            activeTint: palette.accentAi,
                            size: PlumeMetrics.iconButtonSize,
                            iconSize: 13,
                            helpText: store.l("toolbar.briefing_help"),
                            accessibilityLabelText: store.l("toolbar.briefing")
                        ) {
                            store.openBriefingSheet(mode: .briefing)
                        }

                        PlumeIconButton(
                            systemImage: "command",
                            isActive: store.showCommandPalette,
                            size: PlumeMetrics.iconButtonSize,
                            iconSize: 13,
                            helpText: store.l("toolbar.command_palette_help"),
                            accessibilityLabelText: store.l("toolbar.command_palette")
                        ) {
                            store.showCommandPalette.toggle()
                        }
                    }

                    ToolbarItem(placement: .primaryAction) {
                        PlumeIconButton(
                            systemImage: "square.and.pencil",
                            size: PlumeMetrics.iconButtonSize,
                            iconSize: 13.5,
                            helpText: store.l("toolbar.compose_help"),
                            accessibilityLabelText: store.l("toolbar.compose")
                        ) {
                            store.prepareNewCompose()
                            openWindow(id: "compose")
                        }
                    }
                }
            }
            .disabled(store.showCommandPalette || store.showShortcutsSheet || snoozeController.isPresented || showTriageSprintSheet)

            if goToChordController.isArmed {
                VStack {
                    Spacer()
                    GoToChordHudView(
                        localeCode: store.effectiveLocaleCode,
                        onSelectTarget: { target in
                            goToChordController.cancel()
                            executeGoToChordTarget(target)
                        },
                        onCancel: {
                            goToChordController.cancel()
                        }
                    )
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.bottom, PlumeMetrics.space4)
                }
                .transition(PlumeMotion.scaleRevealTransition(anchor: .bottom, reduceMotion: reduceMotion))
                .zIndex(5)
            }

            // Command Palette Modal Overlay — strictly 0ms open/close, no transition
            if store.showCommandPalette {
                ZStack {
                    Color.black.opacity(palette.isDark ? 0.44 : 0.14)
                        .ignoresSafeArea()
                        .onTapGesture {
                            store.showCommandPalette = false
                        }
                    VStack {
                        CommandPaletteView(store: store)
                            .padding(.top, 52)
                        Spacer()
                    }
                }
            }

            // Keyboard Shortcuts Cheat Sheet Overlay — strictly 0ms open/close, no transition
            if store.showShortcutsSheet {
                ZStack {
                    Color.black.opacity(palette.isDark ? 0.44 : 0.14)
                        .ignoresSafeArea()
                        .onTapGesture {
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                store.showShortcutsSheet = false
                            }
                        }
                    ShortcutsCheatSheetView(store: store)
                        .padding(PlumeMetrics.space5)
                }
            }

            // Smart Snooze Palette Modal Overlay — strictly 0ms open/close, no transition
            if snoozeController.isPresented {
                ZStack {
                    Color.black.opacity(palette.isDark ? 0.44 : 0.14)
                        .ignoresSafeArea()
                        .onTapGesture {
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                snoozeController.dismiss()
                            }
                        }
                    VStack {
                        SmartSnoozePaletteView(store: store, controller: snoozeController)
                            .padding(.top, 52)
                        Spacer()
                    }
                }
            }
        }
        .frame(minWidth: 960, minHeight: 620)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: goToChordController.isArmed)
        .sheet(
            isPresented: $store.showBriefingSheet,
            onDismiss: {
                if store.pendingOpenSettingsFromSheet {
                    store.pendingOpenSettingsFromSheet = false
                    openSettings()
                }
            }
        ) {
            InboxBriefingSheet(store: store)
        }
        .sheet(isPresented: $showTriageSprintSheet) {
            TriageSprintSheetView(store: store)
        }
        .onReceive(NotificationCenter.default.publisher(for: .plumeOpenTriageSprint)) { _ in
            store.showCommandPalette = false
            store.showShortcutsSheet = false
            snoozeController.dismiss()
            showTriageSprintSheet = true
        }
        .task {
            store.onRestoreComposeWindow = {
                openWindow(id: "compose")
            }
            NotificationService.shared.onOpenMessage = { messageId in
                store.openMessageInInbox(id: messageId)
                NSApplication.shared.activate(ignoringOtherApps: true)
                openWindow(id: "main")
            }
            NotificationService.shared.onMailAction = { messageId, action in
                if action.activatesApplication {
                    store.openMessageInInbox(id: messageId)
                    NSApplication.shared.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                    return
                }
                Task { @MainActor in
                    guard let summary = await resolveNotificationMessageSummary(id: messageId) else {
                        return
                    }
                    switch action {
                    case .markRead:
                        if !summary.isRead {
                            await store.toggleRead(summary)
                        }
                    case .archive:
                        await store.archiveMessage(summary)
                    case .star:
                        if !summary.isStarred {
                            await store.toggleStar(summary)
                        }
                    case .snoozeOneHour:
                        await store.snoozeMessage(summary, hours: 1)
                    case .open:
                        break
                    }
                }
            }
            await store.bootstrap()
            focusController.configureDemoModeIfNeeded(
                isDemo: store.isDemoMode || store.launchDemoMode,
                localeCode: store.effectiveLocaleCode
            )
            snoozeController.configureDemoModeIfNeeded(
                isDemo: store.isDemoMode || store.launchDemoMode
            )
            if store.launchOpenShortcuts {
                store.launchOpenShortcuts = false
                store.showShortcutsSheet = true
            }
            if store.isDemoMode && store.launchDemoTriggerAiSearch && !store.searchText.isEmpty {
                await store.parseSearchWithAI()
            }
            if store.pendingOpenSettingsOnLaunch {
                store.pendingOpenSettingsOnLaunch = false
                openSettings()
            }
            if store.launchOpenCompose {
                store.launchOpenCompose = false
                if store.isDemoMode,
                   store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let isZh = store.effectiveLocaleCode.hasPrefix("zh")
                    if store.composeState.to.isEmpty {
                        store.composeState.to = "alex.chen@acme-partner.com"
                    }
                    if store.composeState.subject.isEmpty {
                        store.composeState.subject = isZh
                            ? "关于下周产品发布会议的时间确认"
                            : "Confirming Next Week's Product Launch Sync"
                    }
                    store.composeState.body = isZh
                        ? "Alex 你好，\n\n感谢昨天在电话里同步最新进度。我们已整理好下周二上午 10:00 的产品发布评审议程，并附上了最终版测试清单。\n\n如果你这边时间方便，请回复确认；如需调整到周三下午，我们也可以配合。\n\n祝好，\nJiabin"
                        : "Hi Alex,\n\nThanks for sharing the latest progress on yesterday's call. We have finalized the agenda for Tuesday's 10:00 AM product launch review along with the release checklist.\n\nPlease let us know if that time still works for you, or if Wednesday afternoon is better.\n\nBest regards,\nJiabin"
                }
                openWindow(id: "compose")
            }
            if store.launchOpenBriefing {
                store.launchOpenBriefing = false
                store.openBriefingSheet(mode: store.launchBriefingMode)
                if store.isDemoMode,
                   let demoAsk = store.launchDemoAskQuestion,
                   !demoAsk.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    store.briefingMode = .ask
                    await store.submitAskInbox(question: demoAsk)
                } else if store.launchBriefingMode == .briefing {
                    await store.loadDailyBriefing(forceRefresh: false)
                }
                if store.isDemoMode {
                    try? await Task.sleep(for: .milliseconds(350))
                }
            }
            if store.isDemoMode, let snapshotPath = store.launchSnapshotOutPath {
                try? await Task.sleep(for: .milliseconds(1600))
                Self.captureDemoWindowSnapshot(to: snapshotPath)
                NSApplication.shared.terminate(nil)
            }
        }
        .onAppear {
            installKeyboardMonitorIfNeeded()
        }
        .onDisappear {
            goToChordController.cancel()
            removeKeyboardMonitor()
        }
    }

    private func executeGoToChordTarget(_ target: GoToChordTarget) {
        switch target {
        case .smartFolder(let folder):
            store.selection = .smart(folder)
        case .openSettings:
            openSettings()
        }
    }

    private func installKeyboardMonitorIfNeeded() {
        guard keyDownMonitor == nil else { return }
        let appStore = store
        let chordController = goToChordController
        let openSettingsAction = openSettings
        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let isQuestionMark = event.modifierFlags.intersection([.command, .control, .option]).isEmpty
                && event.characters == "?"
            let disallowed: NSEvent.ModifierFlags = [.command, .control, .option, .shift]
            let isEscape = event.modifierFlags.intersection(disallowed).isEmpty && event.keyCode == 53
            let isCmdZ = event.modifierFlags.intersection([.command, .control, .option, .shift]) == .command
                && event.charactersIgnoringModifiers?.lowercased() == "z"
            let isTriageSprintShortcut = event.modifierFlags.intersection([.command, .control, .option, .shift]) == [.command, .shift]
                && event.charactersIgnoringModifiers?.lowercased() == "i"
            let keyChar = event.modifierFlags.intersection(disallowed).isEmpty
                ? event.charactersIgnoringModifiers?.lowercased()
                : nil
            let isNavKey = keyChar == "j" || keyChar == "k"
            let isReadingKey = keyChar == "t" || keyChar == "s" || keyChar == "h"
            let isArmed = chordController.isArmed
            let isGoToTrigger = keyChar == "g"
            guard isArmed || isGoToTrigger || isQuestionMark || isNavKey || isReadingKey || isEscape || isCmdZ || isTriageSprintShortcut else {
                return event
            }
            if SmartSnoozeController.shared.isPresented {
                chordController.cancel()
                if isEscape {
                    PlumeMotion.perform(PlumeMotion.keyboard) {
                        SmartSnoozeController.shared.dismiss()
                    }
                    return nil
                }
                return event
            }
            guard !appStore.showCommandPalette, !appStore.showEmptyTrashConfirm, !appStore.showBriefingSheet else {
                chordController.cancel()
                return event
            }
            guard let keyWindow = NSApp.keyWindow,
                  keyWindow.parent == nil,
                  keyWindow.sheetParent == nil,
                  keyWindow.attachedSheet == nil else {
                chordController.cancel()
                return event
            }
            guard let rawId = keyWindow.identifier?.rawValue,
                  rawId == "main" || rawId.hasPrefix("main-") else {
                chordController.cancel()
                return event
            }
            if let responder = keyWindow.firstResponder,
               responder is NSText || responder is NSTextView || responder is NSTextField {
                chordController.cancel()
                return event
            }
            if isQuestionMark {
                chordController.cancel()
                PlumeMotion.perform(PlumeMotion.keyboard) {
                    appStore.showShortcutsSheet.toggle()
                }
                return nil
            }
            if isTriageSprintShortcut && !appStore.showShortcutsSheet {
                chordController.cancel()
                NotificationCenter.default.post(name: .plumeOpenTriageSprint, object: nil)
                return nil
            }
            if !appStore.showShortcutsSheet, isArmed || isGoToTrigger {
                let rawCharacters = event.charactersIgnoringModifiers ?? event.characters ?? ""
                switch chordController.handleKeyDown(
                    characters: rawCharacters,
                    keyCode: event.keyCode,
                    modifiers: event.modifierFlags
                ) {
                case .armed:
                    return nil
                case .navigate(let target):
                    switch target {
                    case .smartFolder(let folder):
                        appStore.selection = .smart(folder)
                    case .openSettings:
                        openSettingsAction()
                    }
                    return nil
                case .cancelled(let consumeEvent):
                    if consumeEvent { return nil }
                case .ignored:
                    break
                }
            }
            if isEscape {
                return appStore.handleEscapeShortcut() ? nil : event
            }
            if isCmdZ {
                guard !appStore.showShortcutsSheet, appStore.canUndoTriage else {
                    return event
                }
                Task { @MainActor in
                    await appStore.performTriageUndo()
                }
                return nil
            }
            guard !appStore.showShortcutsSheet else {
                return event
            }
            if case .smart(.tempMail) = appStore.selection { return event }
            if case .smart(.subscriptions) = appStore.selection { return event }
            if case .smart(.attachments) = appStore.selection { return event }
            if case .smart(.scheduled) = appStore.selection { return event }
            if isNavKey {
                appStore.selectNextMessage(delta: keyChar == "j" ? 1 : -1)
                return nil
            }
            if keyChar == "h" {
                let targets = appStore.selectedMessages.filter { !$0.isDraft }
                guard !targets.isEmpty else { return event }
                PlumeMotion.perform(PlumeMotion.keyboard) {
                    SmartSnoozeController.shared.open(for: targets)
                }
                return nil
            }
            guard appStore.selectedDetail != nil else { return event }
            if keyChar == "t" {
                appStore.handleTranslateCycleShortcut()
                return nil
            }
            if keyChar == "s" {
                appStore.triggerAiSummarizeShortcut()
                return nil
            }
            return event
        }
    }

    private func removeKeyboardMonitor() {
        if let monitor = keyDownMonitor {
            NSEvent.removeMonitor(monitor)
            keyDownMonitor = nil
        }
    }

    @ViewBuilder
    private var focusToolbarButton: some View {
        let _ = focusController.clockTick
        let isActive = focusController.isActive()
        let heldCount = focusController.heldNotifications.count
        let localeCode = store.effectiveLocaleCode
        let helpText = isActive
            ? FocusModeL10n.format("focus.toolbar.help_active", localeCode: localeCode, Int64(heldCount))
            : FocusModeL10n.string("focus.toolbar.help_off", localeCode: localeCode)

        PlumeIconButton(
            systemImage: isActive ? "moon.fill" : "moon",
            isActive: isActive || showFocusPopover,
            activeTint: palette.accentPrimary,
            size: PlumeMetrics.iconButtonSize,
            iconSize: 13,
            helpText: helpText,
            accessibilityLabelText: FocusModeL10n.string("focus.title", localeCode: localeCode)
        ) {
            showFocusPopover.toggle()
        }
        .overlay(alignment: .topTrailing) {
            if isActive && heldCount > 0 {
                Text(heldCount > 99 ? "99+" : "\(heldCount)")
                    .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(palette.accentPrimary))
                    .offset(x: 4, y: -3)
                    .allowsHitTesting(false)
            }
        }
        .popover(isPresented: $showFocusPopover, arrowEdge: .bottom) {
            FocusModePopoverView(
                controller: focusController,
                store: store,
                localeCode: localeCode
            ) { messageId in
                showFocusPopover = false
                store.openMessageInInbox(id: messageId)
            }
            .environment(\.plumePalette, palette)
        }
    }

    @ViewBuilder
    private func offlineBanner(message: String) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "wifi.slash")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(message)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: PlumeMetrics.space2)
                Button {
                    Task { await store.reconnect() }
                } label: {
                    Text(store.l("offline.banner.retry"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, PlumeMetrics.space2 + 2)
                        .padding(.vertical, PlumeMetrics.space1)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())

                Button {
                    store.selectedSettingsTab = .connection
                    openSettings()
                } label: {
                    Text(store.l("offline.banner.settings"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, PlumeMetrics.space2 + 2)
                        .padding(.vertical, PlumeMetrics.space1)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimary)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space2)
            .background(palette.accentWarningSoft)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private var floatingToastsOverlay: some View {
        let toastTransition = PlumeMotion.scaleRevealTransition(anchor: .bottom, reduceMotion: reduceMotion)
        let toastAnimation = PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion)

        return VStack(spacing: PlumeMetrics.space2) {
            if let err = store.actionError {
                PlumeFloatingBar(
                    shape: .capsule,
                    borderColor: palette.accentDanger.opacity(palette.isDark ? 0.48 : 0.34)
                ) {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(palette.accentDanger)
                        Text(err)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(2)
                        PlumeIconButton(
                            systemImage: "xmark",
                            size: 22,
                            iconSize: 10,
                            accessibilityLabelText: store.l("compose.translate.preview.close")
                        ) {
                            store.dismissError()
                        }
                    }
                }
                .transition(toastTransition)
            }

            if let label = store.copiedToastLabel {
                PlumeFloatingBar(shape: .capsule) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(palette.accentOtp)
                        Text(label)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                        if let value = store.copiedToastValue, !value.isEmpty {
                            Text(value)
                                .plumeFont(PlumeTypography.otpPill)
                                .foregroundStyle(palette.accentOtp)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                }
                .transition(toastTransition)
            }

            if let toast = store.activeUndoToast {
                let isFailed: Bool = {
                    if case .failed = toast.phase { return true }
                    return false
                }()
                PlumeFloatingBar(
                    shape: .capsule,
                    borderColor: isFailed ? palette.accentDanger.opacity(palette.isDark ? 0.48 : 0.34) : nil
                ) {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        switch toast.phase {
                        case .undoWindow:
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                            Text(store.lf("toast.sending_subject", toast.subject.isEmpty ? store.l("common.no_subject") : toast.subject))
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Button {
                                Task { await store.undoSend(outboxId: toast.id) }
                            } label: {
                                Text(store.l("action.undo"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkOnAccent)
                                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                                    .padding(.vertical, PlumeMetrics.space1)
                                    .background(
                                        Capsule().fill(palette.accentPrimary)
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .disabled(store.cancelingOutboxIds.contains(toast.id))

                        case .sending:
                            ProgressView()
                                .controlSize(.small)
                            Text(store.lf("toast.sending_subject", toast.subject.isEmpty ? store.l("common.no_subject") : toast.subject))
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)

                        case .sent:
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(palette.accentSuccess)
                            Text(store.l("toast.sent"))
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)

                        case .scheduled:
                            Image(systemName: "calendar.badge.checkmark")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.accentOtp)
                            Text(store.l("toast.scheduled"))
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)

                        case .failed(let message):
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.accentDanger)
                            Text(message.isEmpty ? store.l("toast.send_failed_generic") : store.lf("toast.send_failed", message))
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(2)
                            PlumeIconButton(
                                systemImage: "xmark",
                                size: 22,
                                iconSize: 10,
                                accessibilityLabelText: store.l("compose.translate.preview.close")
                            ) {
                                store.dismissUndoToast()
                            }
                        }
                    }
                }
                .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: toast.phase)
                .transition(toastTransition)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.bottom, PlumeMetrics.space5)
        .animation(toastAnimation, value: store.actionError)
        .animation(toastAnimation, value: store.copiedToastLabel)
        .animation(toastAnimation, value: store.activeUndoToast)
    }

    /// Safely resolves a message summary for background notification actions without
    /// assuming the message is currently visible in the active folder or search filter.
    @MainActor
    private func resolveNotificationMessageSummary(id: String) async -> MessageSummary? {
        if let match = store.messages.first(where: { $0.id == id }) {
            return match
        }
        if let match = store.recentUnreadMessages.first(where: { $0.id == id }) {
            return match
        }
        if let detail = store.selectedDetail, detail.summary.id == id {
            return detail.summary
        }
        return try? await store.client.readMessage(id: id, allowRemote: false).summary
    }

    /// Captures the active demo window's view hierarchy directly to PNG for headless/locked-screen UI QA.
    @MainActor
    private static func captureDemoWindowSnapshot(to path: String) {
        let windows = NSApplication.shared.windows.filter { w in
            w.frame.width >= 360 && w.frame.height >= 260
        }
        guard let mainWindow = windows.max(by: { ($0.frame.width * $0.frame.height) < ($1.frame.width * $1.frame.height) }) else {
            return
        }
        let targetWindow = mainWindow.attachedSheet ?? mainWindow
        guard let view = targetWindow.contentView?.superview ?? targetWindow.contentView else {
            return
        }
        view.layoutSubtreeIfNeeded()
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            return
        }
        view.cacheDisplay(in: view.bounds, to: rep)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            return
        }
        let url = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? png.write(to: url)
    }
}
