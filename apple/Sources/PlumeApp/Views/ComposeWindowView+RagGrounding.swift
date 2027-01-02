import AppKit
import Observation
import PlumeAppCore
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

/// Lightweight per-session presentation & undo bridge for the Compose Cross-Inbox RAG Grounding Studio.
/// Keeps `ComposeWindowView.swift` untouched and prevents duplicate sheets across `ViewThatFits` tiers.
@MainActor
@Observable
final class ComposeRagGroundingPresentationBridge {
    static let shared = ComposeRagGroundingPresentationBridge()

    private var presentedSessions: Set<UUID> = []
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

    func present(for sessionId: UUID) {
        presentedSessions.insert(sessionId)
    }

    func dismiss(for sessionId: UUID) {
        presentedSessions.remove(sessionId)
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
        lastUndoBodyBySession.removeValue(forKey: oldSessionId)
    }
}

struct ComposeRagGroundingSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    let onInsertAtEnd: (String) -> Void
    let onReplaceDraftBody: (String) -> Void
    let onUndoLastInsert: () -> Void
    let onLoadDemoDraft: (() -> Void)?

    @State private var bridge = ComposeRagGroundingPresentationBridge.shared
    @State private var hostId = UUID()

    private var isPresentedBinding: Binding<Bool> {
        let sessionId = store.composeState.sessionId
        return Binding(
            get: {
                bridge.isPresented(for: sessionId)
                    && bridge.resolvedActiveHostId(fallback: hostId) == hostId
            },
            set: { newValue in
                if newValue {
                    bridge.present(for: sessionId)
                } else {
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
                ComposeRagGroundingStudioSheetView(
                    store: store,
                    hasUndoSnapshot: bridge.hasUndoBody(for: sessionId),
                    onInsertAtEnd: onInsertAtEnd,
                    onReplaceDraftBody: onReplaceDraftBody,
                    onUndoLastInsert: onUndoLastInsert,
                    onLoadDemoDraft: onLoadDemoDraft
                )
                .plumeThemeScope()
            }
    }
}

extension View {
    func composeRagGroundingSheetHost(
        store: AppStore,
        onInsertAtEnd: @escaping (String) -> Void,
        onReplaceDraftBody: @escaping (String) -> Void,
        onUndoLastInsert: @escaping () -> Void,
        onLoadDemoDraft: (() -> Void)?
    ) -> some View {
        modifier(
            ComposeRagGroundingSheetHostModifier(
                store: store,
                onInsertAtEnd: onInsertAtEnd,
                onReplaceDraftBody: onReplaceDraftBody,
                onUndoLastInsert: onUndoLastInsert,
                onLoadDemoDraft: onLoadDemoDraft
            )
        )
    }
}

extension ComposeWindowView {
    /// Polish-menu entry launching the Cross-Inbox RAG Grounding & Bilingual Citation Copilot Studio.
    func composeRagGroundingMenuButton() -> some View {
        Button {
            openRagGroundingStudio()
        } label: {
            Label(
                ComposeRagGroundingL10n.string(
                    "rag.menu.open",
                    localeCode: store.effectiveLocaleCode
                ),
                systemImage: "text.magnifyingglass"
            )
        }
    }

    /// Presents the Cross-Inbox RAG Grounding Studio sheet for the current compose session.
    func openRagGroundingStudio() {
        let demoActive = store.isDemoMode || CommandLine.arguments.contains("--demo")
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: demoActive,
            localeCode: store.effectiveLocaleCode
        )
        ComposeRagGroundingPresentationBridge.shared.present(for: store.composeState.sessionId)
    }

    /// Appends grounded quote or drafted paragraph cleanly before the trailing email signature.
    func insertRagGroundingTextAtEnd(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let sessionId = store.composeState.sessionId
        let previousBody = store.composeState.body
        ComposeRagGroundingPresentationBridge.shared.recordUndoBody(previousBody, for: sessionId)

        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: previousBody,
            mode: .polish(.clarity)
        )

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            previousBody,
            signature: store.activeComposeSignature
        )
        let existingEditable = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let combinedEditable = existingEditable.isEmpty
            ? trimmed
            : "\(existingEditable)\n\n\(trimmed)"
        store.composeState.body = ComposeSignatureHelper.rejoin(
            editableBody: combinedEditable,
            trailingSignatureBlock: split.trailingSignatureBlock
        )

        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeRagGroundingL10n.string("rag.toast.inserted_end", localeCode: store.effectiveLocaleCode)
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }

    /// Replaces the editable draft body while preserving the active trailing signature intact.
    func replaceDraftBodyWithRagGroundingText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let sessionId = store.composeState.sessionId
        let previousBody = store.composeState.body
        ComposeRagGroundingPresentationBridge.shared.recordUndoBody(previousBody, for: sessionId)

        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: previousBody,
            mode: .polish(.clarity)
        )

        store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
            trimmed,
            toCurrentBody: previousBody,
            activeSignature: store.activeComposeSignature
        )

        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeRagGroundingL10n.string("rag.toast.replaced_body", localeCode: store.effectiveLocaleCode)
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }

    /// Restores the draft body recorded prior to the latest RAG Copilot insertion/replacement.
    func undoLastRagGroundingInsertion() {
        let sessionId = store.composeState.sessionId
        guard let restored = ComposeRagGroundingPresentationBridge.shared.popUndoBody(for: sessionId) else {
            return
        }
        store.composeState.body = restored
        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeRagGroundingL10n.string("rag.toast.undone", localeCode: store.effectiveLocaleCode)
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = nil
        }
    }

    /// Loads the `--demo` sample draft with an intentional quote/date conflict while keeping signatures intact.
    func loadRagGroundingDemoConflictDraft() {
        let sample = ComposeRagGroundingEngine.demoSampleDraft(localeCode: store.effectiveLocaleCode)
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        ComposeRagGroundingPresentationBridge.shared.recordUndoBody(
            store.composeState.body,
            for: store.composeState.sessionId
        )
        store.composeState.to = sample.to
        store.composeState.cc = sample.cc
        store.composeState.subject = sample.subject
        store.composeState.suggestedTranslateLanguage = sample.suggestedTargetLanguage
        store.composeState.body = ComposeSignatureHelper.rejoin(
            editableBody: sample.body,
            trailingSignatureBlock: split.trailingSignatureBlock
        )
        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeRagGroundingL10n.string("rag.toast.loaded_demo_draft", localeCode: store.effectiveLocaleCode)
        )
    }
}
