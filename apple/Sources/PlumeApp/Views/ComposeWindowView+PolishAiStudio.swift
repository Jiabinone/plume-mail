import AppKit
import Observation
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

/// Self-contained coordinator for the Multi-Variant & Bilingual Polish Studio sheet,
/// keeping `ComposeWindowView.swift` untouched and preventing duplicate sheets across
/// `ViewThatFits` toolbar density tiers.
@MainActor
@Observable
final class ComposePolishAiStudioCoordinator {
    static let shared = ComposePolishAiStudioCoordinator()

    var isPresented: Bool = false
    var targetMode: ComposePolishTargetMode = .keepOriginal
    var selectedConstraints: Set<ComposePolishConstraint> = [.preserveExactNumbers]
    var customInstruction: String = ""
    var includeSubject: Bool = true
    var isGenerating: Bool = false
    var errorMessage: String? = nil
    var studioResult: ComposePolishStudioResult? = nil
    var inlinePreviewDiffMode: ComposePolishInlineDisplayMode = .clean
    var copiedVariantId: String? = nil

    private var trackedSessionId: UUID? = nil
    private var activeHostIds: [UUID] = []
    private var generationTask: Task<Void, Never>? = nil
    private var activeRequestId: Int = 0
    private var copyResetTask: Task<Void, Never>? = nil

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

    func openStudio(sessionId: UUID, includeSubjectDefault: Bool) {
        if trackedSessionId != sessionId {
            trackedSessionId = sessionId
            studioResult = nil
            errorMessage = nil
            copiedVariantId = nil
            includeSubject = includeSubjectDefault
        }
        isPresented = true
    }

    func dismiss() {
        generationTask?.cancel()
        generationTask = nil
        activeRequestId += 1
        isGenerating = false
        isPresented = false
    }

    func resetForSessionChange(_ sessionId: UUID) {
        guard trackedSessionId != sessionId else { return }
        generationTask?.cancel()
        generationTask = nil
        activeRequestId += 1
        isGenerating = false
        studioResult = nil
        errorMessage = nil
        copiedVariantId = nil
        inlinePreviewDiffMode = .clean
        trackedSessionId = sessionId
        if isPresented {
            isPresented = false
        }
    }

    func copyVariant(_ variant: ComposePolishVariant) {
        var pieces: [String] = []
        let trimmedSubj = variant.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedSubj.isEmpty {
            pieces.append(trimmedSubj)
        }
        let trimmedBody = variant.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedBody.isEmpty {
            pieces.append(trimmedBody)
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pieces.joined(separator: "\n\n"), forType: .string)
        copiedVariantId = variant.id

        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            if self.copiedVariantId == variant.id {
                self.copiedVariantId = nil
            }
        }
    }

    func generateVariants(
        store: AppStore,
        isCloudBlockedByPrivacy: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String
    ) {
        generationTask?.cancel()
        activeRequestId += 1
        let requestId = activeRequestId

        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let locale = store.effectiveLocaleCode
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: demoActive, localeCode: locale)

        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let originalSubject = store.composeState.subject
        let originalBody = split.editableBody

        let hasContent = !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !originalBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        guard hasContent || demoActive else {
            errorMessage = nil
            studioResult = nil
            isGenerating = false
            return
        }

        if isCloudBlockedByPrivacy || (!store.settings.ai.enabled && demoActive) || (!hasContent && demoActive) {
            isGenerating = false
            errorMessage = nil
            studioResult = ComposePolishAiEngine.makeDemoStudioResult(
                subject: originalSubject,
                body: originalBody,
                targetMode: targetMode,
                constraints: selectedConstraints,
                uiLocale: locale,
                customInstruction: customInstruction
            )
            return
        }

        guard store.settings.ai.enabled else {
            isGenerating = false
            errorMessage = store.l("compose.polish.error.ai_not_enabled")
            return
        }

        let promptPair = ComposePolishAiEngine.buildStudioPrompt(
            subject: originalSubject,
            body: originalBody,
            targetMode: targetMode,
            constraints: selectedConstraints,
            customInstruction: customInstruction,
            includeSubject: includeSubject,
            uiLocale: locale,
            glossary: glossaryEntries
        )
        let outputLanguageCode = targetMode.targetLanguage?.aiLanguageCode
        let capturedTargetMode = targetMode
        let capturedConstraints = selectedConstraints
        let capturedCustom = customInstruction
        let startTime = Date()

        isGenerating = true
        errorMessage = nil

        generationTask = Task { @MainActor in
            do {
                let res = try await store.client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.user,
                    scenario: "compose",
                    outputLanguage: outputLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard !Task.isCancelled, self.activeRequestId == requestId else { return }
                let elapsedMs = Int(Date().timeIntervalSince(startTime) * 1000.0)

                if let parsed = ComposePolishAiEngine.parseStudioResponse(
                    rawText: res.text,
                    originalSubject: originalSubject,
                    originalBody: originalBody,
                    targetMode: capturedTargetMode,
                    uiLocale: locale,
                    elapsedMs: elapsedMs,
                    usedLocalAi: isLocalEndpoint,
                    endpointHost: endpointHost
                ) {
                    self.studioResult = parsed
                    self.errorMessage = nil
                } else {
                    self.errorMessage = store.lf(
                        "compose.translate.error.failed",
                        "Invalid JSON structure returned by AI model."
                    )
                }
                self.isGenerating = false
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, self.activeRequestId == requestId else { return }
                if demoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                    self.studioResult = ComposePolishAiEngine.makeDemoStudioResult(
                        subject: originalSubject,
                        body: originalBody,
                        targetMode: capturedTargetMode,
                        constraints: capturedConstraints,
                        uiLocale: locale,
                        customInstruction: capturedCustom
                    )
                    self.errorMessage = nil
                } else {
                    self.errorMessage = error.localizedDescription
                }
                self.isGenerating = false
            }
        }
    }
}

struct ComposePolishAiStudioSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    let isCloudBlockedByPrivacy: Bool
    let isLocalEndpoint: Bool
    let endpointHost: String
    let onOpenAiSettings: () -> Void
    let onApplyVariant: (ComposePolishVariant, ComposePolishApplyScope) -> Void

    @State private var coordinator = ComposePolishAiStudioCoordinator.shared
    @State private var hostId = UUID()

    private var isPresentedBinding: Binding<Bool> {
        Binding(
            get: {
                coordinator.isPresented && coordinator.resolvedActiveHostId(fallback: hostId) == hostId
            },
            set: { newValue in
                if !newValue {
                    coordinator.dismiss()
                }
            }
        )
    }

    func body(content: Content) -> some View {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let locale = store.effectiveLocaleCode
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )

        content
            .onAppear {
                coordinator.registerHost(hostId)
            }
            .onDisappear {
                coordinator.unregisterHost(hostId)
            }
            .onChange(of: store.composeState.sessionId) { _, newSessionId in
                coordinator.resetForSessionChange(newSessionId)
            }
            .sheet(isPresented: isPresentedBinding) {
                ComposePolishAiStudioSheetView(
                    localeCode: locale,
                    originalSubject: store.composeState.subject,
                    originalEditableBody: split.editableBody,
                    hasSignature: !split.trailingSignatureBlock.isEmpty,
                    isDemoMode: demoActive,
                    isAiEnabled: store.settings.ai.enabled,
                    isLocalEndpoint: isLocalEndpoint,
                    endpointHost: endpointHost,
                    isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                    glossaryCount: TranslationGlossaryStore.shared.enabledCount,
                    targetMode: $coordinator.targetMode,
                    selectedConstraints: $coordinator.selectedConstraints,
                    customInstruction: $coordinator.customInstruction,
                    includeSubject: $coordinator.includeSubject,
                    isGenerating: coordinator.isGenerating,
                    errorMessage: coordinator.errorMessage,
                    result: coordinator.studioResult,
                    copiedVariantId: coordinator.copiedVariantId,
                    onGenerate: {
                        coordinator.generateVariants(
                            store: store,
                            isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                            isLocalEndpoint: isLocalEndpoint,
                            endpointHost: endpointHost
                        )
                    },
                    onApplyVariant: { variant, scope in
                        onApplyVariant(variant, scope)
                    },
                    onCopyVariant: { variant in
                        coordinator.copyVariant(variant)
                    },
                    onLoadDemoSample: demoActive ? {
                        let sample = ComposePolishAiEngine.sampleDemoDraft(localeCode: locale)
                        let currentSplit = ComposeSignatureHelper.splitBodyAndSignature(
                            store.composeState.body,
                            signature: store.activeComposeSignature
                        )
                        store.composeState.subject = sample.subject
                        store.composeState.body = ComposeSignatureHelper.rejoin(
                            editableBody: sample.body,
                            trailingSignatureBlock: currentSplit.trailingSignatureBlock
                        )
                    } : nil,
                    onOpenAiSettings: {
                        coordinator.dismiss()
                        onOpenAiSettings()
                    }
                )
                .plumeThemeScope()
            }
    }
}

extension View {
    func composePolishAiStudioSheetHost(
        store: AppStore,
        isCloudBlockedByPrivacy: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String,
        onOpenAiSettings: @escaping () -> Void,
        onApplyVariant: @escaping (ComposePolishVariant, ComposePolishApplyScope) -> Void
    ) -> some View {
        modifier(
            ComposePolishAiStudioSheetHostModifier(
                store: store,
                isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                isLocalEndpoint: isLocalEndpoint,
                endpointHost: endpointHost,
                onOpenAiSettings: onOpenAiSettings,
                onApplyVariant: onApplyVariant
            )
        )
    }
}

extension ComposeWindowView {
    func openPolishAiStudio() {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: demoActive,
            localeCode: store.effectiveLocaleCode
        )
        ComposePolishAiStudioCoordinator.shared.openStudio(
            sessionId: store.composeState.sessionId,
            includeSubjectDefault: polishIncludeSubject || !store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        )
    }

    func applyPolishStudioVariant(_ variant: ComposePolishVariant, scope: ComposePolishApplyScope) {
        dismissTranslationPreview()
        store.clearComposePolishState()

        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .polish(variant.kind.mappedPolishStyle)
        )

        switch scope {
        case .subjectAndBody:
            if !variant.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.subject = variant.subject
            }
            if !variant.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
                    variant.body,
                    toCurrentBody: store.composeState.body,
                    activeSignature: store.activeComposeSignature
                )
            }
        case .bodyOnly:
            if !variant.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
                    variant.body,
                    toCurrentBody: store.composeState.body,
                    activeSignature: store.activeComposeSignature
                )
            }
        case .subjectOnly:
            if !variant.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                store.composeState.subject = variant.subject
            }
        }

        draftSaved = false
        scheduleDraftAutosave()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }
}
