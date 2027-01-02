import AppKit
import Observation
import PlumeAppCore
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

/// Lightweight per-session presentation, live selection capture, and undo bridge for the
/// Compose Inline Selection & Span-Level AI Bilingual Rewrite Studio.
/// Prevents duplicate sheets across `ViewThatFits` toolbar tiers and keeps `ComposeWindowView.swift` untouched.
@MainActor
@Observable
final class ComposeSelectionRewritePresentationBridge {
    static let shared = ComposeSelectionRewritePresentationBridge()

    private var presentedSessions: Set<UUID> = []
    private var capturedSelectionBySession: [UUID: NSRange] = [:]
    private var lastUndoBodyBySession: [UUID: String] = [:]
    private var activeHostIds: [UUID] = []

    private init() {}

    func registerHost(_ hostId: UUID) {
        if !activeHostIds.contains(hostId) {
            activeHostIds.append(hostId)
        }
    }

    func unregisterHost(_ hostId: UUID) {
        activeHostIds.removeAll { $0 == hostId }
    }

    func resolvedActiveHostId(fallback: UUID) -> UUID {
        activeHostIds.last ?? fallback
    }

    func isPresented(for sessionId: UUID) -> Bool {
        presentedSessions.contains(sessionId)
    }

    func present(for sessionId: UUID, selectionRange: NSRange?) {
        if let selectionRange, selectionRange.length > 0 {
            capturedSelectionBySession[sessionId] = selectionRange
        } else {
            capturedSelectionBySession.removeValue(forKey: sessionId)
        }
        presentedSessions.insert(sessionId)
    }

    func dismiss(for sessionId: UUID) {
        presentedSessions.remove(sessionId)
    }

    func capturedSelection(for sessionId: UUID) -> NSRange? {
        capturedSelectionBySession[sessionId]
    }

    func updateCapturedSelection(_ range: NSRange?, for sessionId: UUID) {
        if let range, range.length > 0 {
            capturedSelectionBySession[sessionId] = range
        } else {
            capturedSelectionBySession.removeValue(forKey: sessionId)
        }
    }

    func hasUndoBody(for sessionId: UUID) -> Bool {
        lastUndoBodyBySession[sessionId] != nil
    }

    func recordUndoBody(_ body: String, for sessionId: UUID) {
        lastUndoBodyBySession[sessionId] = body
    }

    func popUndoBody(for sessionId: UUID) -> String? {
        lastUndoBodyBySession.removeValue(forKey: sessionId)
    }

    func resetForSessionChange(from oldSessionId: UUID, to newSessionId: UUID) {
        guard oldSessionId != newSessionId else { return }
        presentedSessions.remove(oldSessionId)
        capturedSelectionBySession.removeValue(forKey: oldSessionId)
        lastUndoBodyBySession.removeValue(forKey: oldSessionId)
    }
}

struct ComposeSelectionRewriteSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    let onRecaptureSelection: () -> NSRange?
    let onApplyReplacement: (ComposeDraftSpan, String) -> Bool
    let onUndoLastReplace: () -> Void
    let onLoadDemoScenario: ((ComposeSelectionDemoScenario) -> Void)?

    @State private var bridge = ComposeSelectionRewritePresentationBridge.shared
    @State private var hostId = UUID()

    private var isPresentedBinding: Binding<Bool> {
        let sessionId = store.composeState.sessionId
        return Binding(
            get: {
                bridge.isPresented(for: sessionId)
                    && bridge.resolvedActiveHostId(fallback: hostId) == hostId
            },
            set: { newValue in
                if !newValue {
                    bridge.dismiss(for: sessionId)
                }
            }
        )
    }

    func body(content: Content) -> some View {
        let sessionId = store.composeState.sessionId
        content
            .onAppear { bridge.registerHost(hostId) }
            .onDisappear { bridge.unregisterHost(hostId) }
            .onChange(of: store.composeState.sessionId) { oldValue, newValue in
                bridge.resetForSessionChange(from: oldValue, to: newValue)
            }
            .sheet(isPresented: isPresentedBinding) {
                ComposeSelectionRewriteStudioSheetView(
                    store: store,
                    capturedSelectionRange: bridge.capturedSelection(for: sessionId),
                    hasUndoSnapshot: bridge.hasUndoBody(for: sessionId),
                    onRecaptureSelection: {
                        let fresh = onRecaptureSelection()
                        bridge.updateCapturedSelection(fresh, for: sessionId)
                        return fresh
                    },
                    onApplyReplacement: onApplyReplacement,
                    onUndoLastReplace: onUndoLastReplace,
                    onLoadDemoScenario: onLoadDemoScenario
                )
                .plumeThemeScope()
            }
    }
}

extension View {
    func composeSelectionRewriteSheetHost(
        store: AppStore,
        onRecaptureSelection: @escaping () -> NSRange?,
        onApplyReplacement: @escaping (ComposeDraftSpan, String) -> Bool,
        onUndoLastReplace: @escaping () -> Void,
        onLoadDemoScenario: ((ComposeSelectionDemoScenario) -> Void)?
    ) -> some View {
        modifier(
            ComposeSelectionRewriteSheetHostModifier(
                store: store,
                onRecaptureSelection: onRecaptureSelection,
                onApplyReplacement: onApplyReplacement,
                onUndoLastReplace: onUndoLastReplace,
                onLoadDemoScenario: onLoadDemoScenario
            )
        )
    }
}

extension ComposeWindowView {
    /// Polish-menu entry launching the Inline Selection & Span Bilingual Rewrite Studio.
    func composeSelectionRewriteMenuButton() -> some View {
        Button {
            openSelectionRewriteStudio()
        } label: {
            Label(
                ComposeSelectionRewriteL10n.string(
                    "sel_rw.menu.open",
                    localeCode: store.effectiveLocaleCode
                ),
                systemImage: "text.cursor"
            )
        }
    }

    /// Captures any active editor selection and opens the Selection Rewrite Studio sheet.
    func openSelectionRewriteStudio() {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: demoActive,
            localeCode: store.effectiveLocaleCode
        )
        let selection = captureLiveComposeEditorSelection()
        ComposeSelectionRewritePresentationBridge.shared.present(
            for: store.composeState.sessionId,
            selectionRange: selection
        )
    }

    /// Reads the active `NSTextView.selectedRange()` and verifies it aligns with the editable body prefix.
    func captureLiveComposeEditorSelection() -> NSRange? {
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let editableNS = split.editableBody as NSString
        guard editableNS.length > 0 else { return nil }

        let candidateTextView: NSTextView? = {
            if let tv = NSApp.keyWindow?.firstResponder as? NSTextView {
                return tv
            }
            for window in NSApp.windows where window.isVisible {
                let rawId = window.identifier?.rawValue ?? ""
                if rawId == "compose" || rawId.hasPrefix("compose-"),
                   let tv = window.firstResponder as? NSTextView {
                    return tv
                }
            }
            return nil
        }()

        guard let tv = candidateTextView else { return nil }
        let rawSel = tv.selectedRange()
        guard rawSel.location != NSNotFound, rawSel.location >= 0, rawSel.length > 0 else {
            return nil
        }

        let tvNS = tv.string as NSString
        guard rawSel.location + rawSel.length <= tvNS.length,
              rawSel.location < editableNS.length else {
            return nil
        }

        let clampedLength = min(rawSel.length, editableNS.length - rawSel.location)
        guard clampedLength > 0 else { return nil }
        let clamped = NSRange(location: rawSel.location, length: clampedLength)

        guard tvNS.substring(with: clamped) == editableNS.substring(with: clamped) else {
            return nil
        }
        return clamped
    }

    /// Surgically replaces `span` inside the editable draft body while preserving the signature intact.
    func applySelectionRewriteReplacement(span: ComposeDraftSpan, rewrittenText: String) -> Bool {
        let previousBody = store.composeState.body
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            previousBody,
            signature: store.activeComposeSignature
        )
        guard let updatedEditable = ComposeSelectionRewriteEngine.applySurgicalReplacement(
            in: split.editableBody,
            span: span,
            replacement: rewrittenText
        ) else {
            return false
        }

        let sessionId = store.composeState.sessionId
        ComposeSelectionRewritePresentationBridge.shared.recordUndoBody(previousBody, for: sessionId)

        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: previousBody,
            mode: .polish(.clarity)
        )

        store.composeState.body = ComposeSignatureHelper.rejoin(
            editableBody: updatedEditable,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeSelectionRewriteL10n.string("sel_rw.toast.replaced", localeCode: store.effectiveLocaleCode)
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
        return true
    }

    /// Restores the compose body captured right before the last surgical span replacement.
    func undoLastSelectionRewriteReplacement() {
        let sessionId = store.composeState.sessionId
        guard let restored = ComposeSelectionRewritePresentationBridge.shared.popUndoBody(for: sessionId) else {
            return
        }
        store.composeState.body = restored
        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeSelectionRewriteL10n.string("sel_rw.toast.undone", localeCode: store.effectiveLocaleCode)
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = nil
        }
    }

    /// Loads a `--demo` bilingual draft scenario into the compose window while preserving any signature.
    func loadSelectionRewriteDemoScenario(_ scenario: ComposeSelectionDemoScenario) {
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        ComposeSelectionRewritePresentationBridge.shared.recordUndoBody(
            store.composeState.body,
            for: store.composeState.sessionId
        )
        store.composeState.to = scenario.to
        store.composeState.subject = scenario.subject
        store.composeState.suggestedTranslateLanguage = scenario.suggestedTargetLanguage
        store.composeState.body = ComposeSignatureHelper.rejoin(
            editableBody: scenario.body,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeSelectionRewriteL10n.string("sel_rw.toast.loaded_demo", localeCode: store.effectiveLocaleCode)
        )
    }
}
