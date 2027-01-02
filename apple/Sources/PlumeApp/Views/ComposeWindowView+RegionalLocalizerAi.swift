import AppKit
import Observation
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

/// Self-contained coordinator for the Compose AI Regional Locale, Lexical Variant & Convention
/// Localizer Studio, keeping `ComposeWindowView.swift` untouched and preventing duplicate sheets
/// across `ViewThatFits` toolbar density tiers.
@MainActor
@Observable
final class ComposeRegionalLocalizerCoordinator {
    static let shared = ComposeRegionalLocalizerCoordinator()

    var isPresented: Bool = false
    var sourceLocale: ComposeRegionalLocale = .enUS
    var targetLocale: ComposeRegionalLocale = .enGB
    var recommendedLocale: ComposeRegionalLocale = .enGB
    var selectedCategory: RegionalAdaptationCategory? = nil
    var isGenerating: Bool = false
    var errorMessage: String? = nil
    var report: ComposeRegionalLocalizerReport? = nil
    var isCopied: Bool = false

    private var trackedSessionId: UUID? = nil
    private var activeHostIds: [UUID] = []
    private var analysisTask: Task<Void, Never>? = nil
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

    func openStudio(
        sessionId: UUID,
        toField: String,
        subject: String,
        body: String,
        activeSignature: String?,
        appLocaleCode: String
    ) {
        let editable = ComposeSignatureHelper.splitBodyAndSignature(body, signature: activeSignature).editableBody
        let detectedSource = ComposeRegionalLocalizerEngine.detectSourceLocale(
            subject: subject,
            body: editable,
            targetLocale: nil
        )
        let recommended = ComposeRegionalLocalizerEngine.detectRecommendedTargetLocale(
            toField: toField,
            subject: subject,
            body: editable,
            appLocaleCode: appLocaleCode
        )
        recommendedLocale = recommended
        if trackedSessionId != sessionId {
            trackedSessionId = sessionId
            sourceLocale = detectedSource
            targetLocale = recommended
            selectedCategory = nil
            report = nil
            errorMessage = nil
            isCopied = false
        }
        isPresented = true
    }

    func dismiss() {
        analysisTask?.cancel()
        analysisTask = nil
        activeRequestId += 1
        isGenerating = false
        isPresented = false
    }

    func resetForSessionChange(_ sessionId: UUID) {
        guard trackedSessionId != sessionId else { return }
        analysisTask?.cancel()
        analysisTask = nil
        activeRequestId += 1
        isGenerating = false
        selectedCategory = nil
        report = nil
        errorMessage = nil
        isCopied = false
        trackedSessionId = sessionId
        if isPresented {
            isPresented = false
        }
    }

    func toggleAdaptation(id: String) {
        guard var current = report,
              let idx = current.adaptations.firstIndex(where: { $0.id == id }) else { return }
        current.adaptations[idx].isEnabled.toggle()
        report = current
    }

    func setAllAdaptations(enabled: Bool) {
        guard var current = report else { return }
        for idx in current.adaptations.indices {
            current.adaptations[idx].isEnabled = enabled
        }
        report = current
    }

    func copyLocalizedOutput(originalSubject: String, originalEditableBody: String) {
        guard let report else { return }
        let composed = ComposeRegionalLocalizerEngine.composeSelectedOutput(
            originalSubject: originalSubject,
            originalBody: originalEditableBody,
            report: report
        )
        let pieces = [composed.subject, composed.body]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(pieces.joined(separator: "\n\n"), forType: .string)
        isCopied = true

        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            self.isCopied = false
        }
    }

    func runLocalization(
        store: AppStore,
        isCloudBlockedByPrivacy: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String
    ) {
        analysisTask?.cancel()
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
            report = nil
            isGenerating = false
            return
        }

        let capturedSource = sourceLocale
        let capturedTarget = targetLocale

        let sample = ComposeRegionalLocalizerEngine.sampleDemoDraft(
            targetLocale: capturedTarget,
            localeCode: locale
        )
        let effectiveSubject = hasContent ? originalSubject : sample.subject
        let effectiveBody = hasContent ? originalBody : sample.body

        if isCloudBlockedByPrivacy || !store.settings.ai.enabled {
            isGenerating = false
            errorMessage = nil
            report = ComposeRegionalLocalizerEngine.buildDeterministicLocalize(
                subject: effectiveSubject,
                body: effectiveBody,
                sourceLocale: capturedSource,
                targetLocale: capturedTarget,
                glossaryTerms: glossaryEntries,
                uiLocale: locale,
                isDemoFallback: demoActive && !isCloudBlockedByPrivacy
            )
            return
        }

        let ambiguousDates = ComposeRegionalLocalizerEngine.detectAmbiguousDates(
            in: "\(effectiveSubject)\n\(effectiveBody)",
            targetLocale: capturedTarget,
            sourceLocale: capturedSource,
            uiLocale: locale
        )
        let promptPair = ComposeRegionalLocalizerEngine.buildPrompt(
            subject: effectiveSubject,
            body: effectiveBody,
            sourceLocale: capturedSource,
            targetLocale: capturedTarget,
            glossaryTerms: glossaryEntries,
            ambiguousDates: ambiguousDates,
            uiLocale: locale
        )
        let modelName = store.settings.ai.model.trimmingCharacters(in: .whitespacesAndNewlines)
        let startTime = Date()
        isGenerating = true
        errorMessage = nil

        analysisTask = Task { @MainActor in
            do {
                let res = try await store.client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "translation",
                    outputLanguage: capturedTarget.rawValue,
                    responseFormat: "json",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard !Task.isCancelled, self.activeRequestId == requestId else { return }
                let elapsedMs = Int(Date().timeIntervalSince(startTime) * 1000.0)

                if let parsed = ComposeRegionalLocalizerEngine.parseResponse(
                    res.text,
                    originalSubject: effectiveSubject,
                    originalBody: effectiveBody,
                    sourceLocale: capturedSource,
                    targetLocale: capturedTarget,
                    glossaryTerms: glossaryEntries,
                    usedAi: true,
                    usedLocalAi: isLocalEndpoint,
                    endpointHost: endpointHost,
                    modelName: modelName.isEmpty ? nil : modelName,
                    latencyMs: elapsedMs,
                    uiLocale: locale
                ) {
                    self.report = parsed
                    self.errorMessage = nil
                } else {
                    self.report = ComposeRegionalLocalizerEngine.buildDeterministicLocalize(
                        subject: effectiveSubject,
                        body: effectiveBody,
                        sourceLocale: capturedSource,
                        targetLocale: capturedTarget,
                        glossaryTerms: glossaryEntries,
                        uiLocale: locale,
                        isDemoFallback: demoActive
                    )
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
                    self.report = ComposeRegionalLocalizerEngine.buildDeterministicLocalize(
                        subject: effectiveSubject,
                        body: effectiveBody,
                        sourceLocale: capturedSource,
                        targetLocale: capturedTarget,
                        glossaryTerms: glossaryEntries,
                        uiLocale: locale,
                        isDemoFallback: true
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

struct ComposeRegionalLocalizerSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    let isCloudBlockedByPrivacy: Bool
    let isLocalEndpoint: Bool
    let endpointHost: String
    let onOpenAiSettings: () -> Void
    let onApplyLocalization: (ComposeRegionalLocalizerReport, Bool) -> Void

    @State private var coordinator = ComposeRegionalLocalizerCoordinator.shared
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
        let hasContent = !store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        content
            .onAppear { coordinator.registerHost(hostId) }
            .onDisappear { coordinator.unregisterHost(hostId) }
            .onChange(of: store.composeState.sessionId) { _, newSessionId in
                coordinator.resetForSessionChange(newSessionId)
            }
            .sheet(isPresented: isPresentedBinding) {
                ComposeRegionalLocalizerStudioSheetView(
                    localeCode: locale,
                    originalSubject: store.composeState.subject,
                    originalEditableBody: split.editableBody,
                    hasDraftContent: hasContent,
                    hasSignature: !split.trailingSignatureBlock.isEmpty,
                    isDemoMode: demoActive,
                    isAiEnabled: store.settings.ai.enabled,
                    isLocalEndpoint: isLocalEndpoint,
                    endpointHost: endpointHost,
                    isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                    glossaryCount: TranslationGlossaryStore.shared.enabledCount,
                    recommendedTargetLocale: coordinator.recommendedLocale,
                    sourceLocale: $coordinator.sourceLocale,
                    targetLocale: $coordinator.targetLocale,
                    selectedCategory: $coordinator.selectedCategory,
                    isGenerating: coordinator.isGenerating,
                    errorMessage: coordinator.errorMessage,
                    report: coordinator.report,
                    isCopied: coordinator.isCopied,
                    onAnalyze: {
                        coordinator.runLocalization(
                            store: store,
                            isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                            isLocalEndpoint: isLocalEndpoint,
                            endpointHost: endpointHost
                        )
                    },
                    onToggleAdaptation: { id in
                        coordinator.toggleAdaptation(id: id)
                    },
                    onSetAllAdaptations: { enabled in
                        coordinator.setAllAdaptations(enabled: enabled)
                    },
                    onApplyLocalization: { report, includeSubject in
                        onApplyLocalization(report, includeSubject)
                    },
                    onCopyLocalized: {
                        coordinator.copyLocalizedOutput(
                            originalSubject: store.composeState.subject,
                            originalEditableBody: split.editableBody
                        )
                    },
                    onLoadDemoSample: demoActive ? {
                        let sample = ComposeRegionalLocalizerEngine.sampleDemoDraft(
                            targetLocale: coordinator.targetLocale,
                            localeCode: locale
                        )
                        let currentSplit = ComposeSignatureHelper.splitBodyAndSignature(
                            store.composeState.body,
                            signature: store.activeComposeSignature
                        )
                        if store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            store.composeState.to = sample.to
                        }
                        store.composeState.subject = sample.subject
                        store.composeState.body = ComposeSignatureHelper.rejoin(
                            editableBody: sample.body,
                            trailingSignatureBlock: currentSplit.trailingSignatureBlock
                        )
                        coordinator.sourceLocale = ComposeRegionalLocalizerEngine.detectSourceLocale(
                            subject: sample.subject,
                            body: sample.body,
                            targetLocale: coordinator.targetLocale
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
    func composeRegionalLocalizerSheetHost(
        store: AppStore,
        isCloudBlockedByPrivacy: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String,
        onOpenAiSettings: @escaping () -> Void,
        onApplyLocalization: @escaping (ComposeRegionalLocalizerReport, Bool) -> Void
    ) -> some View {
        modifier(
            ComposeRegionalLocalizerSheetHostModifier(
                store: store,
                isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                isLocalEndpoint: isLocalEndpoint,
                endpointHost: endpointHost,
                onOpenAiSettings: onOpenAiSettings,
                onApplyLocalization: onApplyLocalization
            )
        )
    }
}

extension ComposeWindowView {
    func openRegionalLocalizerStudio() {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: demoActive,
            localeCode: store.effectiveLocaleCode
        )
        ComposeRegionalLocalizerCoordinator.shared.openStudio(
            sessionId: store.composeState.sessionId,
            toField: store.composeState.to,
            subject: store.composeState.subject,
            body: store.composeState.body,
            activeSignature: store.activeComposeSignature,
            appLocaleCode: store.effectiveLocaleCode
        )
    }

    func applyRegionalLocalization(_ report: ComposeRegionalLocalizerReport, includeSubject: Bool) {
        dismissTranslationPreview()
        store.clearComposePolishState()

        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .polish(.professional)
        )

        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let composed = ComposeRegionalLocalizerEngine.composeSelectedOutput(
            originalSubject: store.composeState.subject,
            originalBody: split.editableBody,
            report: report
        )

        if includeSubject {
            let trimmedSubject = composed.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSubject.isEmpty {
                store.composeState.subject = trimmedSubject
            }
        }

        let trimmedBody = composed.body.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedBody.isEmpty {
            store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
                trimmedBody,
                toCurrentBody: store.composeState.body,
                activeSignature: store.activeComposeSignature
            )
        }

        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeRegionalLocalizerL10n.formatArgs(
                includeSubject ? "regional.toast.applied_all" : "regional.toast.applied_body",
                localeCode: store.effectiveLocaleCode,
                arguments: [report.targetLocale.nativeDisplayName]
            )
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }
}
