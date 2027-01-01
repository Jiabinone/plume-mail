import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

extension MainSplitView {
    func executeGoToChordTarget(_ target: GoToChordTarget) {
        switch target {
        case .smartFolder(let folder):
            store.selection = .smart(folder)
        case .openSettings:
            openSettings()
        }
    }

    func installKeyboardMonitorIfNeeded() {
        KeyboardShortcutStore.shared.configureDemoModeIfNeeded(
            isDemo: store.isDemoMode || store.launchDemoMode
        )
        guard keyDownMonitor == nil else { return }

        let appStore = store
        let chordController = goToChordController
        let openWindowAction = openWindow
        let openSettingsAction = openSettings

        keyDownMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = Self.canonicalModifierMask(from: event.modifierFlags)
            let isEscape = modifiers.isEmpty && event.keyCode == 53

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

            guard !appStore.isAppLocked,
                  !appStore.showCommandPalette,
                  !appStore.showEmptyTrashConfirm,
                  !appStore.showBriefingSheet else {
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

            let descriptor = KeyEventDescriptor(
                key: event.charactersIgnoringModifiers ?? "",
                modifiers: modifiers,
                keyCode: event.keyCode,
                characters: event.characters ?? ""
            )
            let eventCombo = KeyboardShortcutMatcher.normalizedCombo(for: descriptor)

            let isTextInputFocused: Bool = {
                guard let responder = keyWindow.firstResponder else { return false }
                return responder is NSText || responder is NSTextView || responder is NSTextField
            }()

            if isTextInputFocused {
                chordController.cancel()
                guard !appStore.showShortcutsSheet,
                      let combo = eventCombo,
                      KeyboardShortcutEngine.systemReservedSignatures[combo.normalizedSignature] == nil,
                      !KeyboardShortcutMatcher.isSingleKeyCombo(combo),
                      combo.modifiers.contains(.command) else {
                    return event
                }
                let result = KeyboardShortcutMatcher.match(
                    event: descriptor,
                    bindings: KeyboardShortcutStore.shared.resolvedBindings,
                    excludedActions: KeyboardShortcutMatcher.defaultMainWindowExcludedActions
                )
                if case .matched(let action) = result,
                   KeyboardShortcutMatcher.isAllowedOnNonListHub(action) {
                    return Self.dispatchShortcutAction(
                        action,
                        store: appStore,
                        openWindow: openWindowAction
                    ) ? nil : event
                }
                return event
            }

            // Escape closes active panels/sheets; ⌘Z triggers triage undo outside text inputs.
            if isEscape {
                chordController.cancel()
                return appStore.handleEscapeShortcut() ? nil : event
            }

            if !appStore.showShortcutsSheet,
               modifiers == [.command],
               eventCombo?.key == "z" {
                chordController.cancel()
                guard appStore.canUndoTriage else { return event }
                Task { @MainActor in
                    await appStore.performTriageUndo()
                }
                return nil
            }

            // Never intercept macOS editing/system commands (⌘Q, ⌘W, ⌘C, ⌘V, ⌘X, ⌘A, ⌘,, etc.).
            if let combo = eventCombo,
               KeyboardShortcutEngine.systemReservedSignatures[combo.normalizedSignature] != nil {
                chordController.cancel()
                return event
            }

            let resolvedBindings = KeyboardShortcutStore.shared.resolvedBindings

            // When the cheat sheet is visible, allow its configured toggle shortcut to dismiss it.
            if appStore.showShortcutsSheet {
                if case .matched(.cheatSheet) = KeyboardShortcutMatcher.match(
                    event: descriptor,
                    bindings: resolvedBindings,
                    excludedActions: KeyboardShortcutMatcher.defaultMainWindowExcludedActions
                ) {
                    PlumeMotion.perform(PlumeMotion.keyboard) {
                        appStore.showShortcutsSheet.toggle()
                    }
                    return nil
                }
                return event
            }

            // Complete an already-armed `g` Go-To chord before matching single-key actions.
            if chordController.isArmed {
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

            switch KeyboardShortcutMatcher.match(
                event: descriptor,
                bindings: resolvedBindings,
                excludedActions: KeyboardShortcutMatcher.defaultMainWindowExcludedActions
            ) {
            case .matched(let action):
                if Self.isNonListHubSelection(appStore.selection),
                   !KeyboardShortcutMatcher.isAllowedOnNonListHub(action) {
                    return event
                }
                return Self.dispatchShortcutAction(
                    action,
                    store: appStore,
                    openWindow: openWindowAction
                ) ? nil : event

            case .ambiguousDuplicate(let actionIds, let combo):
                let locale = appStore.effectiveLocaleCode
                let firstTitle = actionIds.first?.localizedTitle(localeCode: locale) ?? ""
                let conflictNames = actionIds.dropFirst()
                    .map { $0.localizedTitle(localeCode: locale) }
                    .joined(separator: " / ")
                let label = "\(firstTitle) — \(KeyboardShortcutL10n.format("shortcuts.studio.conflict_duplicate", localeCode: locale, conflictNames))"
                appStore.presentToast(label: label, value: combo.displayString)
                return nil

            case .none:
                break
            }

            // Preserve ⌘⇧I Triage Sprint shortcut when not overridden.
            if modifiers == [.command, .shift], eventCombo?.key == "i" {
                chordController.cancel()
                NotificationCenter.default.post(name: .plumeOpenTriageSprint, object: nil)
                return nil
            }

            // Arm Go-To chord on unmodified `g` when not bound to a custom shortcut.
            if modifiers.isEmpty, eventCombo?.key == "g" {
                let rawCharacters = event.charactersIgnoringModifiers ?? event.characters ?? ""
                if case .armed = chordController.handleKeyDown(
                    characters: rawCharacters,
                    keyCode: event.keyCode,
                    modifiers: event.modifierFlags
                ) {
                    return nil
                }
            }

            return event
        }
    }

    func removeKeyboardMonitor() {
        if let monitor = keyDownMonitor {
            NSEvent.removeMonitor(monitor)
            keyDownMonitor = nil
        }
    }

    @MainActor
    static func dispatchShortcutAction(
        _ action: KeyboardActionId,
        store: AppStore,
        openWindow: OpenWindowAction
    ) -> Bool {
        switch action {
        case .commandPalette:
            store.showCommandPalette.toggle()
            return true

        case .nextMessage:
            store.selectNextMessage(delta: 1)
            return true

        case .prevMessage:
            store.selectNextMessage(delta: -1)
            return true

        case .cheatSheet:
            PlumeMotion.perform(PlumeMotion.keyboard) {
                store.showShortcutsSheet.toggle()
            }
            return true

        case .compose:
            store.prepareNewCompose()
            openWindow(id: "compose")
            return true

        case .reply:
            guard let detail = store.selectedDetail else { return false }
            store.prepareReply(detail: detail, replyAll: false)
            openWindow(id: "compose")
            return true

        case .replyAll:
            guard let detail = store.selectedDetail else { return false }
            store.prepareReply(detail: detail, replyAll: true)
            openWindow(id: "compose")
            return true

        case .forward:
            guard let detail = store.selectedDetail else { return false }
            store.prepareForward(detail: detail)
            openWindow(id: "compose")
            return true

        case .quickSend, .print:
            return false

        case .archive:
            let targets = store.selectedMessages.filter {
                !store.isMessageInTrash($0) && !store.isMessageInArchive($0)
            }
            guard !targets.isEmpty else { return false }
            Task { @MainActor in
                await store.archiveMessages(targets)
            }
            return true

        case .delete:
            let targets = store.selectedMessages
            guard !targets.isEmpty else { return false }
            Task { @MainActor in
                await store.deleteMessages(targets)
            }
            return true

        case .toggleRead:
            let targets = store.selectedMessages
            guard !targets.isEmpty else { return false }
            let markRead = targets.contains { !$0.isRead }
            Task { @MainActor in
                await store.setMessagesRead(targets, isRead: markRead)
            }
            return true

        case .toggleStar:
            let targets = store.selectedMessages
            guard !targets.isEmpty else { return false }
            Task { @MainActor in
                await store.toggleStar(targets)
            }
            return true

        case .toggleMute:
            guard let detail = store.selectedDetail else { return false }
            Task { @MainActor in
                await store.toggleThreadMute(for: detail.summary)
            }
            return true

        case .snooze:
            let selectedNonDrafts = store.selectedMessages.filter { !$0.isDraft }
            let targets: [MessageSummary]
            if !selectedNonDrafts.isEmpty {
                targets = selectedNonDrafts
            } else if let summary = store.selectedDetail?.summary, !summary.isDraft {
                targets = [summary]
            } else {
                targets = []
            }
            guard !targets.isEmpty else { return false }
            PlumeMotion.perform(PlumeMotion.keyboard, reduceMotion: store.shouldReduceMotion) {
                SmartSnoozeController.shared.open(for: targets)
            }
            return true

        case .zoomIn:
            if ReaderZoom.canStepUp(store.readerZoom) {
                store.zoomInReader()
            }
            return true

        case .zoomOut:
            if ReaderZoom.canStepDown(store.readerZoom) {
                store.zoomOutReader()
            }
            return true

        case .zoomReset:
            if abs(store.readerZoom - ReaderZoom.defaultValue) > 0.001 {
                store.resetReaderZoom()
            }
            return true

        case .translate:
            guard store.selectedDetail != nil else { return false }
            store.handleTranslateCycleShortcut()
            return true

        case .aiSummary:
            guard store.selectedDetail != nil, !store.aiLoading else { return false }
            store.triggerAiSummarizeShortcut()
            return true

        case .aiDraft:
            guard store.selectedDetail != nil,
                  !(store.aiLoading && !store.isStreamingSummary) else { return false }
            store.triggerAiDraftReplyShortcut()
            return true

        case .syncAll:
            Task { @MainActor in
                await store.syncAllAccounts()
            }
            return true

        case .lockApp:
            if store.isAppLockDemoActive {
                store.enterLockPreview()
            } else if !store.isAppLocked {
                store.lockAppNow(reason: .manual)
            }
            return true
        }
    }

    private static func isNonListHubSelection(_ selection: SidebarSelection) -> Bool {
        switch selection {
        case .smart(.tempMail), .smart(.subscriptions), .smart(.attachments), .smart(.scheduled):
            return true
        default:
            return false
        }
    }

    private static func canonicalModifierMask(from flags: NSEvent.ModifierFlags) -> KeyModifierMask {
        let masked = flags.intersection(.deviceIndependentFlagsMask)
        var result: KeyModifierMask = []
        if masked.contains(.control) { result.insert(.control) }
        if masked.contains(.option) { result.insert(.option) }
        if masked.contains(.shift) { result.insert(.shift) }
        if masked.contains(.command) { result.insert(.command) }
        return result
    }
}
