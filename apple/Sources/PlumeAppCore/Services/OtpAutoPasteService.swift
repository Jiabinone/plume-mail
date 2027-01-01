import AppKit
import ApplicationServices
import Carbon
import Foundation

package struct OtpShortcut: Codable, Equatable, Sendable {
    package var keyCode: UInt32
    package var carbonModifiers: UInt32

    package static let `default` = OtpShortcut(
        keyCode: UInt32(kVK_ANSI_V),
        carbonModifiers: UInt32(controlKey | optionKey)
    )

    package var displayString: String {
        var parts = ""
        if (carbonModifiers & UInt32(controlKey)) != 0 { parts += "⌃" }
        if (carbonModifiers & UInt32(optionKey)) != 0 { parts += "⌥" }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { parts += "⇧" }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { parts += "⌘" }
        parts += Self.keyLabel(for: keyCode)
        return parts
    }


    package init(
        keyCode: UInt32,
        carbonModifiers: UInt32
    ) {
        self.keyCode = keyCode
        self.carbonModifiers = carbonModifiers
    }
    package static func from(event: NSEvent) -> OtpShortcut? {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbon: UInt32 = 0
        if flags.contains(.control) { carbon |= UInt32(controlKey) }
        if flags.contains(.option) { carbon |= UInt32(optionKey) }
        if flags.contains(.shift) { carbon |= UInt32(shiftKey) }
        if flags.contains(.command) { carbon |= UInt32(cmdKey) }

        // Require at least one primary modifier (Control, Option, or Command) so normal typing is never hijacked.
        let hasPrimaryModifier = (carbon & UInt32(controlKey | optionKey | cmdKey)) != 0
        guard hasPrimaryModifier else { return nil }

        let code = UInt32(event.keyCode)
        // Reject bare modifier key presses.
        let modifierOnlyKeyCodes: Set<UInt32> = [54, 55, 56, 57, 58, 59, 60, 61, 62, 63]
        guard !modifierOnlyKeyCodes.contains(code) else { return nil }

        return OtpShortcut(keyCode: code, carbonModifiers: carbon)
    }

    package static func keyLabel(for keyCode: UInt32) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_Space: return "Space"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_Delete: return "⌫"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Grave: return "`"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default: return "#\(keyCode)"
        }
    }
}

package enum OtpPasteResult: Sendable, Equatable {
    case pasted
    case needsAccessibilityPermission
    case emptyCode
}

@MainActor
package final class OtpAutoPasteService {
    package static let shared = OtpAutoPasteService()

    /// Invoked on the main actor when the user presses the global shortcut.
    package var onGlobalHotkeyTriggered: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var activeShortcut: OtpShortcut = .default
    private var isHotkeyEnabled: Bool = false

    private static let hotKeySignature: OSType = 0x504C_4D56 // 'PLMV'
    private static let hotKeyID: UInt32 = 1
    private static let transientPasteboardType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private init() {}

    // MARK: - Accessibility Permission

    package func isAccessibilityGranted() -> Bool {
        AXIsProcessTrusted()
    }

    @discardableResult
    package func requestAccessibilityPrompt() -> Bool {
        let key = "AXTrustedCheckOptionPrompt" as CFString
        let options = [key: kCFBooleanTrue as Any] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    package func openSystemAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Global Hotkey Registration

    package func configureGlobalHotkey(enabled: Bool, shortcut: OtpShortcut) {
        isHotkeyEnabled = enabled
        activeShortcut = shortcut
        unregisterGlobalHotkey()
        if enabled {
            registerGlobalHotkey(shortcut: shortcut)
        }
    }

    package func suspendGlobalHotkeyForRecording() {
        unregisterGlobalHotkey()
    }

    package func resumeGlobalHotkeyAfterRecording() {
        if isHotkeyEnabled {
            registerGlobalHotkey(shortcut: activeShortcut)
        }
    }

    private func registerGlobalHotkey(shortcut: OtpShortcut) {
        guard hotKeyRef == nil else { return }

        if eventHandlerRef == nil {
            var eventType = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            let status = InstallEventHandler(
                GetApplicationEventTarget(),
                { _, eventRef, _ -> OSStatus in
                    guard let eventRef else { return noErr }
                    var hkID = EventHotKeyID()
                    let err = GetEventParameter(
                        eventRef,
                        EventParamName(kEventParamDirectObject),
                        EventParamType(typeEventHotKeyID),
                        nil,
                        MemoryLayout<EventHotKeyID>.size,
                        nil,
                        &hkID
                    )
                    if err == noErr,
                       hkID.signature == OtpAutoPasteService.hotKeySignature,
                       hkID.id == OtpAutoPasteService.hotKeyID {
                        Task { @MainActor in
                            OtpAutoPasteService.shared.onGlobalHotkeyTriggered?()
                        }
                    }
                    return noErr
                },
                1,
                &eventType,
                nil,
                &eventHandlerRef
            )
            if status != noErr {
                return
            }
        }

        let hkID = EventHotKeyID(signature: Self.hotKeySignature, id: Self.hotKeyID)
        var ref: EventHotKeyRef?
        let regStatus = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hkID,
            GetApplicationEventTarget(),
            0,
            &ref
        )
        if regStatus == noErr {
            hotKeyRef = ref
        }
    }

    private func unregisterGlobalHotkey() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
    }

    // MARK: - Paste & Restore Clipboard

    package func pasteCodeIntoActiveApp(
        _ rawCode: String,
        restoreClipboard: Bool = true,
        waitForModifierRelease: Bool = false,
        initialDelayMs: UInt64 = 40
    ) async -> OtpPasteResult {
        let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return .emptyCode }
        guard isAccessibilityGranted() else {
            return .needsAccessibilityPermission
        }

        // When triggered from a global hotkey (e.g. ⌃⌥V), wait briefly until the user lifts
        // physical modifier keys so synthetic ⌘V doesn't collide into ⌃⌥⌘V.
        if waitForModifierRelease {
            await waitUntilPhysicalModifiersReleased(maxWaitMs: 650)
        }

        let pasteboard = NSPasteboard.general
        let savedSnapshot: [[NSPasteboard.PasteboardType: Data]] = restoreClipboard
            ? snapshotPasteboard(pasteboard)
            : []

        pasteboard.clearContents()
        pasteboard.setString(code, forType: .string)
        // Mark as transient so third-party clipboard history managers skip recording temporary OTPs.
        pasteboard.setData(Data(), forType: Self.transientPasteboardType)
        let expectedChangeCount = pasteboard.changeCount

        if initialDelayMs > 0 {
            try? await Task.sleep(nanoseconds: initialDelayMs * 1_000_000)
        }

        synthesizeCommandV()

        if restoreClipboard && !savedSnapshot.isEmpty {
            try? await Task.sleep(nanoseconds: 280_000_000)
            // Only restore if nothing else overwrote the clipboard while pasting.
            if pasteboard.changeCount == expectedChangeCount {
                restorePasteboard(pasteboard, items: savedSnapshot)
            }
        }

        return .pasted
    }

    private func waitUntilPhysicalModifiersReleased(maxWaitMs: UInt64) async {
        let watchedModifiers: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
        let stepMs: UInt64 = 20
        var elapsed: UInt64 = 0
        while elapsed < maxWaitMs {
            let current = CGEventSource.flagsState(.combinedSessionState)
            if current.intersection(watchedModifiers).isEmpty {
                return
            }
            try? await Task.sleep(nanoseconds: stepMs * 1_000_000)
            elapsed += stepMs
        }
    }

    private func synthesizeCommandV() {
        // Use .privateState so synthesized ⌘V does not inherit any lingering physical modifier flags.
        guard let source = CGEventSource(stateID: .privateState) else { return }
        let vKeyCode = CGKeyCode(kVK_ANSI_V)
        let cmdKeyCode = CGKeyCode(kVK_Command)

        guard let cmdDown = CGEvent(keyboardEventSource: source, virtualKey: cmdKeyCode, keyDown: true),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: vKeyCode, keyDown: false),
              let cmdUp = CGEvent(keyboardEventSource: source, virtualKey: cmdKeyCode, keyDown: false) else {
            return
        }

        cmdDown.flags = .maskCommand
        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        cmdUp.flags = []

        cmdDown.post(tap: .cgAnnotatedSessionEventTap)
        keyDown.post(tap: .cgAnnotatedSessionEventTap)
        keyUp.post(tap: .cgAnnotatedSessionEventTap)
        cmdUp.post(tap: .cgAnnotatedSessionEventTap)
    }

    private func snapshotPasteboard(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        guard let items = pasteboard.pasteboardItems, !items.isEmpty else { return [] }
        var result: [[NSPasteboard.PasteboardType: Data]] = []
        for item in items {
            var dict: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                if let data = item.data(forType: type) {
                    dict[type] = data
                }
            }
            if !dict.isEmpty {
                result.append(dict)
            }
        }
        return result
    }

    private func restorePasteboard(
        _ pasteboard: NSPasteboard,
        items: [[NSPasteboard.PasteboardType: Data]]
    ) {
        pasteboard.clearContents()
        var pbItems: [NSPasteboardItem] = []
        for dict in items {
            let item = NSPasteboardItem()
            for (type, data) in dict {
                item.setData(data, forType: type)
            }
            pbItems.append(item)
        }
        pasteboard.writeObjects(pbItems)
    }
}
