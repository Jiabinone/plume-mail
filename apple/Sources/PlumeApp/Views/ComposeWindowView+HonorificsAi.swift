import AppKit
import Observation
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI

/// Self-contained coordinator for the Cross-Cultural Honorifics, Salutation & Closing Etiquette Studio,
/// keeping `ComposeWindowView.swift` untouched and preventing duplicate sheets across
/// `ViewThatFits` toolbar density tiers.
@MainActor
@Observable
final class ComposeHonorificsStudioCoordinator {
    static let shared = ComposeHonorificsStudioCoordinator()

    var isPresented: Bool = false
    var selectedCulture: ComposeEtiquetteCulture = .enUS
    var selectedHierarchy: ComposeRecipientHierarchy = .executiveClient
    var recipientContext: String = ""
    var isGenerating: Bool = false
    var errorMessage: String? = nil
    var report: ComposeHonorificsReport? = nil
    var copiedId: String? = nil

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
        suggestedLanguage: TranslationTargetLanguage?,
        activeSignature: String?
    ) {
        if trackedSessionId != sessionId {
            trackedSessionId = sessionId
            report = nil
            errorMessage = nil
            copiedId = nil
            let editable = ComposeSignatureHelper.splitBodyAndSignature(body, signature: activeSignature).editableBody
            selectedCulture = ComposeHonorificsEngine.detectRecommendedCulture(
                toField: toField,
                subject: subject,
                body: editable,
                suggestedLanguage: suggestedLanguage
            )
            recipientContext = ComposeHonorificsEngine.extractPrimaryRecipientName(from: toField)
        } else if recipientContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            recipientContext = ComposeHonorificsEngine.extractPrimaryRecipientName(from: toField)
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
        report = nil
        errorMessage = nil
        copiedId = nil
        recipientContext = ""
        trackedSessionId = sessionId
        if isPresented {
            isPresented = false
        }
    }

    func copyPackage(_ pkg: ComposeHonorificPackage) {
        let content = [pkg.salutation, pkg.culturalOpener, pkg.closingLine, pkg.signOff]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        copyString(content, itemId: pkg.id)
    }

    func copyFullDraft(_ report: ComposeHonorificsReport) {
        copyString(report.fullHarmonizedBody, itemId: "full_draft")
    }

    private func copyString(_ value: String, itemId: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copiedId = itemId

        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard !Task.isCancelled else { return }
            if self.copiedId == itemId {
                self.copiedId = nil
            }
        }
    }

    func analyzeAndGenerate(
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
        let toField = store.composeState.to
        let hasContent = !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !originalBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        guard hasContent || demoActive else {
            errorMessage = nil
            report = nil
            isGenerating = false
            return
        }

        let capturedCulture = selectedCulture
        let capturedHierarchy = selectedHierarchy
        let capturedRecipient = recipientContext

        if isCloudBlockedByPrivacy || (!store.settings.ai.enabled && demoActive) || (!hasContent && demoActive) {
            isGenerating = false
            errorMessage = nil
            report = ComposeHonorificsEngine.buildDemoReport(
                editableBody: originalBody,
                toField: toField,
                recipientContext: capturedRecipient,
                culture: capturedCulture,
                hierarchy: capturedHierarchy,
                activeSignature: store.activeComposeSignature,
                uiLocale: locale
            )
            return
        }

        guard store.settings.ai.enabled else {
            isGenerating = false
            errorMessage = nil
            report = ComposeHonorificsEngine.buildDemoReport(
                editableBody: originalBody,
                toField: toField,
                recipientContext: capturedRecipient,
                culture: capturedCulture,
                hierarchy: capturedHierarchy,
                activeSignature: store.activeComposeSignature,
                uiLocale: locale
            )
            return
        }

        let promptPair = ComposeHonorificsEngine.buildPrompt(
            subject: originalSubject,
            editableBody: originalBody,
            toField: toField,
            recipientContext: capturedRecipient,
            culture: capturedCulture,
            hierarchy: capturedHierarchy,
            uiLocale: locale,
            glossary: glossaryEntries
        )
        let startTime = Date()
        isGenerating = true
        errorMessage = nil

        analysisTask = Task { @MainActor in
            do {
                let res = try await store.client.aiCompleteText(
                    system: promptPair.system,
                    prompt: promptPair.prompt,
                    scenario: "compose",
                    outputLanguage: capturedCulture.targetLanguageCode,
                    responseFormat: "json",
                    glossary: glossaryParams.isEmpty ? nil : glossaryParams
                )
                guard !Task.isCancelled, self.activeRequestId == requestId else { return }
                let elapsedMs = Int(Date().timeIntervalSince(startTime) * 1000.0)

                if let parsed = ComposeHonorificsEngine.parseAiResponse(
                    rawText: res.text,
                    originalEditableBody: originalBody,
                    toField: toField,
                    culture: capturedCulture,
                    hierarchy: capturedHierarchy,
                    activeSignature: store.activeComposeSignature,
                    uiLocale: locale,
                    elapsedMs: elapsedMs,
                    usedLocalAi: isLocalEndpoint,
                    endpointHost: endpointHost
                ) {
                    self.report = parsed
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
                    self.report = ComposeHonorificsEngine.buildDemoReport(
                        editableBody: originalBody,
                        toField: toField,
                        recipientContext: capturedRecipient,
                        culture: capturedCulture,
                        hierarchy: capturedHierarchy,
                        activeSignature: store.activeComposeSignature,
                        uiLocale: locale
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

struct ComposeHonorificsAiStudioSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    let isCloudBlockedByPrivacy: Bool
    let isLocalEndpoint: Bool
    let endpointHost: String
    let onOpenAiSettings: () -> Void
    let onApplyPackage: (ComposeHonorificPackage, ComposeEtiquetteCulture) -> Void
    let onApplyFullDraft: (ComposeHonorificsReport) -> Void

    @State private var coordinator = ComposeHonorificsStudioCoordinator.shared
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
        let localDiag = ComposeHonorificsEngine.runLocalDiagnostic(
            body: store.composeState.body,
            toField: store.composeState.to,
            culture: coordinator.selectedCulture,
            hierarchy: coordinator.selectedHierarchy,
            activeSignature: store.activeComposeSignature,
            localeCode: locale
        )

        content
            .onAppear { coordinator.registerHost(hostId) }
            .onDisappear { coordinator.unregisterHost(hostId) }
            .onChange(of: store.composeState.sessionId) { _, newSessionId in
                coordinator.resetForSessionChange(newSessionId)
            }
            .sheet(isPresented: isPresentedBinding) {
                ComposeHonorificsStudioSheetView(
                    localeCode: locale,
                    hasDraftContent: hasContent,
                    hasSignature: !split.trailingSignatureBlock.isEmpty,
                    isDemoMode: demoActive,
                    isAiEnabled: store.settings.ai.enabled,
                    isLocalEndpoint: isLocalEndpoint,
                    endpointHost: endpointHost,
                    isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                    glossaryCount: TranslationGlossaryStore.shared.enabledCount,
                    selectedCulture: $coordinator.selectedCulture,
                    selectedHierarchy: $coordinator.selectedHierarchy,
                    recipientContext: $coordinator.recipientContext,
                    localDiagnostic: localDiag,
                    isGenerating: coordinator.isGenerating,
                    errorMessage: coordinator.errorMessage,
                    report: coordinator.report,
                    copiedId: coordinator.copiedId,
                    onAnalyze: {
                        coordinator.analyzeAndGenerate(
                            store: store,
                            isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                            isLocalEndpoint: isLocalEndpoint,
                            endpointHost: endpointHost
                        )
                    },
                    onApplyPackage: { pkg in
                        onApplyPackage(pkg, coordinator.selectedCulture)
                    },
                    onApplyFullDraft: { report in
                        onApplyFullDraft(report)
                    },
                    onCopyPackage: { pkg in
                        coordinator.copyPackage(pkg)
                    },
                    onCopyFullDraft: { report in
                        coordinator.copyFullDraft(report)
                    },
                    onLoadDemoSample: demoActive ? {
                        let sample = ComposeHonorificsEngine.sampleDemoDraft(
                            culture: coordinator.selectedCulture,
                            localeCode: locale
                        )
                        let currentSplit = ComposeSignatureHelper.splitBodyAndSignature(
                            store.composeState.body,
                            signature: store.activeComposeSignature
                        )
                        if store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            store.composeState.to = sample.to
                        }
                        coordinator.recipientContext = ComposeHonorificsEngine.extractPrimaryRecipientName(from: sample.to)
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
    func composeHonorificsAiStudioSheetHost(
        store: AppStore,
        isCloudBlockedByPrivacy: Bool,
        isLocalEndpoint: Bool,
        endpointHost: String,
        onOpenAiSettings: @escaping () -> Void,
        onApplyPackage: @escaping (ComposeHonorificPackage, ComposeEtiquetteCulture) -> Void,
        onApplyFullDraft: @escaping (ComposeHonorificsReport) -> Void
    ) -> some View {
        modifier(
            ComposeHonorificsAiStudioSheetHostModifier(
                store: store,
                isCloudBlockedByPrivacy: isCloudBlockedByPrivacy,
                isLocalEndpoint: isLocalEndpoint,
                endpointHost: endpointHost,
                onOpenAiSettings: onOpenAiSettings,
                onApplyPackage: onApplyPackage,
                onApplyFullDraft: onApplyFullDraft
            )
        )
    }
}

extension ComposeWindowView {
    func openHonorificsAiStudio() {
        let demoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(
            isDemo: demoActive,
            localeCode: store.effectiveLocaleCode
        )
        ComposeHonorificsStudioCoordinator.shared.openStudio(
            sessionId: store.composeState.sessionId,
            toField: store.composeState.to,
            subject: store.composeState.subject,
            body: store.composeState.body,
            suggestedLanguage: store.composeState.suggestedTranslateLanguage,
            activeSignature: store.activeComposeSignature
        )
    }

    func applyHonorificPackage(_ pkg: ComposeHonorificPackage, culture: ComposeEtiquetteCulture) {
        dismissTranslationPreview()
        store.clearComposePolishState()

        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .polish(.polite)
        )

        store.composeState.body = ComposeHonorificsEngine.applyGreetingAndClosing(
            to: store.composeState.body,
            salutation: pkg.salutation,
            opener: pkg.culturalOpener,
            closing: pkg.closingLine,
            signOff: pkg.signOff,
            activeSignature: store.activeComposeSignature
        )

        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeHonorificsL10n.formatArgs(
                "honorifics.toast.applied_wrapper",
                localeCode: store.effectiveLocaleCode,
                arguments: [culture.honorificSystemLabel]
            )
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }

    func applyHonorificFullDraft(_ report: ComposeHonorificsReport) {
        dismissTranslationPreview()
        store.clearComposePolishState()

        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .polish(.professional)
        )

        let trimmed = report.fullHarmonizedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
                trimmed,
                toCurrentBody: store.composeState.body,
                activeSignature: store.activeComposeSignature
            )
        }

        draftSaved = false
        scheduleDraftAutosave()
        store.showActionToast(
            ComposeHonorificsL10n.formatArgs(
                "honorifics.toast.applied_full",
                localeCode: store.effectiveLocaleCode,
                arguments: [report.culture.honorificSystemLabel]
            )
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            copiedPolishPreview = false
        }
    }
}
