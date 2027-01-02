import Foundation
import Observation
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels

/// Per-session `@MainActor @Observable` controller orchestrating live Responses API streaming
/// forward translation, blind back-translation verification, collapsible reasoning traces,
/// SQLite glossary compliance auditing, quick-save, and deterministic `--demo` streaming.
///
/// Keyed by `store.composeState.sessionId` so `ComposeWindowView.swift` stays untouched.
@MainActor
@Observable
package final class ComposeStreamingTranslationController {
    package static let shared = ComposeStreamingTranslationController()

    package private(set) var snapshotsBySession: [UUID: ComposeStreamingSessionSnapshot] = [:]

    @ObservationIgnored private var activeTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var sessionGenerations: [UUID: UInt64] = [:]
    @ObservationIgnored private var ownedStreamIds: [UUID: String] = [:]
    @ObservationIgnored private var feedbackClearTasks: [UUID: Task<Void, Never>] = [:]
    @ObservationIgnored private var lastOriginalCombinedBySession: [UUID: String] = [:]
    @ObservationIgnored private var lastTranslatedCombinedBySession: [UUID: String] = [:]
    @ObservationIgnored private var lastGlossaryParamsBySession: [UUID: [TranslationGlossaryParam]] = [:]

    private enum HubStreamOutcome {
        case completed(text: String, reasoning: String, telemetry: ComposeStreamingTelemetry)
        case canceled
        case failed(String)
    }

    private init() {}

    package func snapshot(for sessionId: UUID) -> ComposeStreamingSessionSnapshot {
        snapshotsBySession[sessionId] ?? .empty
    }

    // MARK: - Live Forward Translation Stream

    package func startForwardStream(
        sessionId: UUID,
        subject: String,
        body: String,
        includeSubject: Bool,
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister,
        enforceGlossary: Bool,
        store: AppStore,
        onCompleted: @escaping @MainActor (String?, String, ComposeStreamingTelemetry) -> Void,
        onCanceled: @escaping @MainActor (String?, String) -> Void = { _, _ in },
        onError: @escaping @MainActor (String) -> Void
    ) {
        let generation = bumpGeneration(for: sessionId)
        cancelTaskAndHubIfOwned(sessionId: sessionId, using: store.client)

        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let expectsSubject = includeSubject && !trimmedSubject.isEmpty
        let originalCombined = expectsSubject ? "\(trimmedSubject)\n\(body)" : body
        lastOriginalCombinedBySession[sessionId] = originalCombined
        lastTranslatedCombinedBySession[sessionId] = ""

        let isDemoOnly = (store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo"))
            && !store.settings.ai.enabled
        let localeCode = store.effectiveLocaleCode

        var initial = ComposeStreamingSessionSnapshot.empty
        initial.phase = .streamingForward
        initial.telemetry = ComposeStreamingTelemetry(isDemo: isDemoOnly)
        snapshotsBySession[sessionId] = initial

        activeTasks[sessionId] = Task { @MainActor [weak self] in
            guard let self else { return }
            let glossary = await self.loadActiveGlossaryParams(
                store: store,
                isDemo: isDemoOnly || store.isDemoMode || store.launchDemoMode,
                localeCode: localeCode
            )
            guard !Task.isCancelled, self.isCurrent(sessionId: sessionId, generation: generation) else { return }
            self.lastGlossaryParamsBySession[sessionId] = glossary

            if isDemoOnly {
                await self.runDemoForwardStream(
                    sessionId: sessionId,
                    generation: generation,
                    subject: subject,
                    body: body,
                    includeSubject: includeSubject,
                    expectsSubject: expectsSubject,
                    originalCombined: originalCombined,
                    target: target,
                    register: register,
                    glossary: glossary,
                    enforceGlossary: enforceGlossary,
                    localeCode: localeCode,
                    onCompleted: onCompleted,
                    onCanceled: onCanceled
                )
                return
            }

            let prompts = ComposeStreamingTranslationEngine.buildForwardPrompts(
                subject: subject,
                body: body,
                includeSubject: includeSubject,
                target: target,
                register: register,
                glossary: glossary,
                enforceGlossary: enforceGlossary,
                localeCode: localeCode
            )

            let outcome = await self.runHubStream(
                sessionId: sessionId,
                generation: generation,
                client: store.client,
                prompts: prompts,
                outputLanguage: target.aiLanguageCode,
                glossary: glossary.isEmpty ? nil : glossary,
                injectStoredGlossary: true,
                fallbackError: "Unable to start AI streaming translation."
            ) { [weak self] hub in
                guard let self else { return }
                let parsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
                    raw: hub.streamedText,
                    expectsSubject: expectsSubject
                )
                var snap = self.snapshotsBySession[sessionId] ?? .empty
                snap.phase = .streamingForward
                snap.liveTranslatedSubject = parsed.subject
                snap.liveTranslatedBody = parsed.body
                snap.forwardReasoning = hub.reasoningText
                snap.isReasoningActive = hub.isReasoningActive
                snap.telemetry = ComposeStreamingTelemetry(
                    ttftMs: hub.ttftMs,
                    elapsedMs: hub.elapsedMs,
                    charsPerSecond: hub.charsPerSecond,
                    glossaryInjectedCount: max(hub.glossaryInjectedCount, glossary.count),
                    isDemo: hub.isDemoStream
                )
                self.snapshotsBySession[sessionId] = snap
            }

            guard !Task.isCancelled, self.isCurrent(sessionId: sessionId, generation: generation) else { return }

            switch outcome {
            case .completed(let text, let reasoning, var telemetry):
                let parsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
                    raw: text,
                    expectsSubject: expectsSubject
                )
                let translatedCombined = [parsed.subject ?? "", parsed.body]
                    .filter { !$0.isEmpty }
                    .joined(separator: "\n")
                self.lastTranslatedCombinedBySession[sessionId] = translatedCombined
                let compliance = ComposeStreamingTranslationEngine.auditGlossaryCompliance(
                    originalText: originalCombined,
                    translatedText: translatedCombined,
                    entries: glossary
                )
                telemetry.glossaryInjectedCount = max(telemetry.glossaryInjectedCount, glossary.count)

                var snap = self.snapshotsBySession[sessionId] ?? .empty
                snap.phase = .idle
                snap.isReasoningActive = false
                snap.liveTranslatedSubject = parsed.subject
                snap.liveTranslatedBody = parsed.body
                snap.forwardReasoning = reasoning
                snap.telemetry = telemetry
                snap.glossaryCompliance = compliance
                snap.wasCanceled = false
                self.snapshotsBySession[sessionId] = snap
                onCompleted(parsed.subject, parsed.body, telemetry)

            case .canceled:
                self.finishForwardCanceled(sessionId: sessionId, onCanceled: onCanceled)

            case .failed(let message):
                var snap = self.snapshotsBySession[sessionId] ?? .empty
                snap.phase = .idle
                snap.isReasoningActive = false
                self.snapshotsBySession[sessionId] = snap
                onError(message)
            }
        }
    }

    // MARK: - Live Blind Back-Translation Stream

    package func startBackTranslationStream(
        sessionId: UUID,
        preview: ComposeCrossLangPreviewData,
        backTarget: TranslationTargetLanguage,
        store: AppStore,
        onCompleted: @escaping @MainActor (String?, String, ComposeBackTranslationVerdict, Bool) -> Void,
        onCanceled: @escaping @MainActor () -> Void = {},
        onError: @escaping @MainActor (String) -> Void
    ) {
        let generation = bumpGeneration(for: sessionId)
        cancelTaskAndHubIfOwned(sessionId: sessionId, using: store.client)

        let expectsSubject = !(preview.translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let isDemoOnly = (store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo"))
            && !store.settings.ai.enabled
        let localeCode = store.effectiveLocaleCode

        var current = snapshotsBySession[sessionId] ?? .empty
        current.phase = .streamingBackTranslation
        current.liveBackTranslatedSubject = nil
        current.liveBackTranslatedBody = ""
        current.backReasoning = ""
        current.backVerdict = nil
        current.isReasoningActive = false
        current.wasCanceled = false
        snapshotsBySession[sessionId] = current

        activeTasks[sessionId] = Task { @MainActor [weak self] in
            guard let self else { return }
            if isDemoOnly {
                await self.runDemoBackStream(
                    sessionId: sessionId,
                    generation: generation,
                    preview: preview,
                    backTarget: backTarget,
                    expectsSubject: expectsSubject,
                    localeCode: localeCode,
                    onCompleted: onCompleted,
                    onCanceled: onCanceled
                )
                return
            }

            let prompts = ComposeStreamingTranslationEngine.buildBackTranslationPrompts(
                translatedSubject: preview.translatedSubject,
                translatedBody: preview.translatedBody,
                backTarget: backTarget,
                localeCode: localeCode
            )

            let outcome = await self.runHubStream(
                sessionId: sessionId,
                generation: generation,
                client: store.client,
                prompts: prompts,
                outputLanguage: backTarget.aiLanguageCode,
                glossary: nil,
                injectStoredGlossary: false,
                fallbackError: "Unable to start AI back-translation stream."
            ) { [weak self] hub in
                guard let self else { return }
                let parsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
                    raw: hub.streamedText,
                    expectsSubject: expectsSubject
                )
                var snap = self.snapshotsBySession[sessionId] ?? .empty
                snap.phase = .streamingBackTranslation
                snap.liveBackTranslatedSubject = parsed.subject
                snap.liveBackTranslatedBody = parsed.body
                snap.backReasoning = hub.reasoningText
                snap.isReasoningActive = hub.isReasoningActive
                self.snapshotsBySession[sessionId] = snap
            }

            guard !Task.isCancelled, self.isCurrent(sessionId: sessionId, generation: generation) else { return }

            switch outcome {
            case .completed(let text, let reasoning, let telemetry):
                let parsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
                    raw: text,
                    expectsSubject: expectsSubject
                )
                var snap = self.snapshotsBySession[sessionId] ?? .empty
                let verdict = ComposeStreamingTranslationEngine.evaluateBackTranslationVerdict(
                    originalBody: preview.originalBody,
                    backTranslatedBody: parsed.body,
                    factWarnings: preview.factCheckWarnings,
                    compliance: snap.glossaryCompliance
                )
                snap.phase = .idle
                snap.isReasoningActive = false
                snap.liveBackTranslatedSubject = parsed.subject
                snap.liveBackTranslatedBody = parsed.body
                snap.backReasoning = reasoning
                snap.backVerdict = verdict
                snap.wasCanceled = false
                self.snapshotsBySession[sessionId] = snap
                onCompleted(parsed.subject, parsed.body, verdict, telemetry.isDemo)

            case .canceled:
                self.finishBackCanceled(sessionId: sessionId, onCanceled: onCanceled)

            case .failed(let message):
                var snap = self.snapshotsBySession[sessionId] ?? .empty
                snap.phase = .idle
                snap.isReasoningActive = false
                self.snapshotsBySession[sessionId] = snap
                onError(message)
            }
        }
    }

    // MARK: - Cancel, Reset & Glossary Quick-Save

    package func cancel(sessionId: UUID, using client: PlumeAPIClient) {
        _ = bumpGeneration(for: sessionId)
        cancelTaskAndHubIfOwned(sessionId: sessionId, using: client)

        guard var snap = snapshotsBySession[sessionId] else { return }
        snap.phase = .idle
        snap.isReasoningActive = false
        snap.wasCanceled = true
        snapshotsBySession[sessionId] = snap
    }

    package func resetSession(_ sessionId: UUID, using client: PlumeAPIClient? = nil) {
        _ = bumpGeneration(for: sessionId)
        activeTasks[sessionId]?.cancel()
        activeTasks.removeValue(forKey: sessionId)
        feedbackClearTasks[sessionId]?.cancel()
        feedbackClearTasks.removeValue(forKey: sessionId)

        if let sid = ownedStreamIds.removeValue(forKey: sessionId),
           let client,
           AiCompleteStreamHub.shared.activeStreamId == sid {
            Task { @MainActor in
                await AiCompleteStreamHub.shared.cancel(using: client)
            }
        }

        snapshotsBySession.removeValue(forKey: sessionId)
        lastOriginalCombinedBySession.removeValue(forKey: sessionId)
        lastTranslatedCombinedBySession.removeValue(forKey: sessionId)
        lastGlossaryParamsBySession.removeValue(forKey: sessionId)
    }

    package func saveTermToGlossary(
        sessionId: UUID,
        sourceTerm: String,
        targetTerm: String,
        preserveOriginal: Bool,
        targetLanguage: TranslationTargetLanguage,
        store: AppStore
    ) {
        let trimmedSource = sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty else { return }

        let trimmedTarget = targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectivePreserve = preserveOriginal || trimmedTarget.isEmpty
        let note = "Compose (\(targetLanguage.aiLanguageCode))"
        let localeCode = store.effectiveLocaleCode
        let isDemo = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        TranslationGlossaryStore.shared.addEntry(
            source: trimmedSource,
            target: effectivePreserve ? "" : trimmedTarget,
            preserveOriginal: effectivePreserve,
            note: note
        )

        let newParam = TranslationGlossaryParam(
            source: trimmedSource,
            target: effectivePreserve ? nil : trimmedTarget,
            preserveOriginal: effectivePreserve,
            note: note
        )
        var params = lastGlossaryParamsBySession[sessionId] ?? TranslationGlossaryStore.shared.rpcGlossaryParams
        params.removeAll { $0.source.caseInsensitiveCompare(trimmedSource) == .orderedSame }
        params.insert(newParam, at: 0)
        lastGlossaryParamsBySession[sessionId] = params

        var snap = snapshotsBySession[sessionId] ?? .empty
        let origText = lastOriginalCombinedBySession[sessionId] ?? ""
        let transText = lastTranslatedCombinedBySession[sessionId] ?? snap.liveTranslatedBody
        if !origText.isEmpty && !transText.isEmpty {
            snap.glossaryCompliance = ComposeStreamingTranslationEngine.auditGlossaryCompliance(
                originalText: origText,
                translatedText: transText,
                entries: params
            )
        }
        snap.telemetry.glossaryInjectedCount = max(snap.telemetry.glossaryInjectedCount, params.count)
        snap.glossarySaveFeedback = ComposeStreamingTranslationL10n.format(
            "compose.stream_tr.glossary.saved_feedback",
            localeCode: localeCode,
            trimmedSource
        )
        snapshotsBySession[sessionId] = snap

        feedbackClearTasks[sessionId]?.cancel()
        feedbackClearTasks[sessionId] = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(2800))
            guard !Task.isCancelled, let self else { return }
            if var latest = self.snapshotsBySession[sessionId] {
                latest.glossarySaveFeedback = nil
                self.snapshotsBySession[sessionId] = latest
            }
        }

        if store.isConnected {
            let upsertItem = DaemonTranslationGlossaryUpsertItem(
                sourceTerm: trimmedSource,
                targetTerm: effectivePreserve ? "" : trimmedTarget,
                preserveOriginal: effectivePreserve,
                note: note,
                domain: "compose",
                isEnabled: true
            )
            let client = store.client
            Task {
                _ = try? await client.upsertTranslationGlossary(entries: [upsertItem])
            }
        }
    }

    // MARK: - Shared AiCompleteStreamHub Runner

    private func runHubStream(
        sessionId: UUID,
        generation: UInt64,
        client: PlumeAPIClient,
        prompts: ComposeStreamingTranslationEngine.PromptBundle,
        outputLanguage: String,
        glossary: [TranslationGlossaryParam]?,
        injectStoredGlossary: Bool,
        fallbackError: String,
        onTick: (AiCompleteStreamHub) -> Void
    ) async -> HubStreamOutcome {
        let hub = AiCompleteStreamHub.shared
        let started = await hub.start(
            client: client,
            prompt: prompts.prompt,
            system: prompts.system,
            scenario: .translation,
            outputLanguage: outputLanguage,
            responseFormat: nil,
            glossary: glossary,
            injectStoredGlossary: injectStoredGlossary
        )

        guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else {
            return .canceled
        }

        if !started {
            if let err = hub.errorMessage { return .failed(err) }
            if hub.wasCanceled { return .canceled }
            if !hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return .completed(
                    text: hub.streamedText,
                    reasoning: hub.reasoningText,
                    telemetry: hubTelemetry(from: hub)
                )
            }
            return .failed(fallbackError)
        }

        let ownedId = hub.activeStreamId
        if let ownedId {
            ownedStreamIds[sessionId] = ownedId
        }

        while !Task.isCancelled && isCurrent(sessionId: sessionId, generation: generation) {
            onTick(hub)
            if !hub.isStreaming { break }
            if let ownedId, let currentHubId = hub.activeStreamId, currentHubId != ownedId {
                ownedStreamIds.removeValue(forKey: sessionId)
                return .canceled
            }
            try? await Task.sleep(for: .milliseconds(55))
        }

        ownedStreamIds.removeValue(forKey: sessionId)
        guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else {
            return .canceled
        }
        if hub.wasCanceled { return .canceled }
        if let err = hub.errorMessage { return .failed(err) }

        return .completed(
            text: hub.streamedText,
            reasoning: hub.reasoningText,
            telemetry: hubTelemetry(from: hub)
        )
    }

    private func hubTelemetry(from hub: AiCompleteStreamHub) -> ComposeStreamingTelemetry {
        ComposeStreamingTelemetry(
            ttftMs: hub.ttftMs,
            elapsedMs: hub.elapsedMs,
            charsPerSecond: hub.charsPerSecond,
            glossaryInjectedCount: hub.glossaryInjectedCount,
            isDemo: hub.isDemoStream
        )
    }

    // MARK: - Deterministic `--demo` Chunked Streaming

    private func runDemoForwardStream(
        sessionId: UUID,
        generation: UInt64,
        subject: String,
        body: String,
        includeSubject: Bool,
        expectsSubject: Bool,
        originalCombined: String,
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister,
        glossary: [TranslationGlossaryParam],
        enforceGlossary: Bool,
        localeCode: String,
        onCompleted: @escaping @MainActor (String?, String, ComposeStreamingTelemetry) -> Void,
        onCanceled: @escaping @MainActor (String?, String) -> Void
    ) async {
        let plan = ComposeStreamingTranslationEngine.buildDemoForwardPlan(
            subject: subject,
            body: body,
            includeSubject: includeSubject,
            target: target,
            register: register,
            glossary: glossary,
            enforceGlossary: enforceGlossary,
            localeCode: localeCode
        )

        let startedAt = Date()
        var reasoningBuffer = ""
        var textBuffer = ""
        var ttftMs: Int? = nil

        for (index, step) in plan.reasoningChunks.enumerated() {
            try? await Task.sleep(for: .milliseconds(105))
            guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else {
                finishForwardCanceled(sessionId: sessionId, onCanceled: onCanceled)
                return
            }
            if ttftMs == nil {
                ttftMs = max(38, Int(Date().timeIntervalSince(startedAt) * 1000))
            }
            reasoningBuffer += (index == 0 ? "" : "\n") + step
            let elapsed = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
            var snap = snapshotsBySession[sessionId] ?? .empty
            snap.phase = .streamingForward
            snap.isReasoningActive = true
            snap.forwardReasoning = reasoningBuffer
            snap.telemetry = ComposeStreamingTelemetry(
                ttftMs: ttftMs,
                elapsedMs: elapsed,
                charsPerSecond: Double(reasoningBuffer.count) / max(0.08, Double(elapsed) / 1000.0),
                glossaryInjectedCount: glossary.count,
                isDemo: true
            )
            snapshotsBySession[sessionId] = snap
        }

        for chunk in plan.textChunks {
            try? await Task.sleep(for: .milliseconds(38))
            guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else {
                finishForwardCanceled(sessionId: sessionId, onCanceled: onCanceled)
                return
            }
            textBuffer.append(chunk)
            let parsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
                raw: textBuffer,
                expectsSubject: expectsSubject
            )
            let elapsed = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
            var snap = snapshotsBySession[sessionId] ?? .empty
            snap.phase = .streamingForward
            snap.isReasoningActive = false
            snap.liveTranslatedSubject = parsed.subject
            snap.liveTranslatedBody = parsed.body
            snap.telemetry = ComposeStreamingTelemetry(
                ttftMs: ttftMs ?? 65,
                elapsedMs: elapsed,
                charsPerSecond: Double(textBuffer.count) / max(0.08, Double(elapsed) / 1000.0),
                glossaryInjectedCount: glossary.count,
                isDemo: true
            )
            snapshotsBySession[sessionId] = snap
        }

        guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else { return }

        let finalParsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
            raw: plan.fullText,
            expectsSubject: expectsSubject
        )
        let translatedCombined = [finalParsed.subject ?? "", finalParsed.body]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        lastTranslatedCombinedBySession[sessionId] = translatedCombined

        let compliance = ComposeStreamingTranslationEngine.auditGlossaryCompliance(
            originalText: originalCombined,
            translatedText: translatedCombined,
            entries: glossary
        )
        let finalElapsed = max(1, Int(Date().timeIntervalSince(startedAt) * 1000))
        let finalTelemetry = ComposeStreamingTelemetry(
            ttftMs: ttftMs ?? 65,
            elapsedMs: finalElapsed,
            charsPerSecond: Double(plan.fullText.count) / max(0.08, Double(finalElapsed) / 1000.0),
            glossaryInjectedCount: glossary.count,
            isDemo: true
        )

        var snap = snapshotsBySession[sessionId] ?? .empty
        snap.phase = .idle
        snap.isReasoningActive = false
        snap.liveTranslatedSubject = finalParsed.subject
        snap.liveTranslatedBody = finalParsed.body
        snap.forwardReasoning = reasoningBuffer
        snap.telemetry = finalTelemetry
        snap.glossaryCompliance = compliance
        snap.wasCanceled = false
        snapshotsBySession[sessionId] = snap
        onCompleted(finalParsed.subject, finalParsed.body, finalTelemetry)
    }

    private func runDemoBackStream(
        sessionId: UUID,
        generation: UInt64,
        preview: ComposeCrossLangPreviewData,
        backTarget: TranslationTargetLanguage,
        expectsSubject: Bool,
        localeCode: String,
        onCompleted: @escaping @MainActor (String?, String, ComposeBackTranslationVerdict, Bool) -> Void,
        onCanceled: @escaping @MainActor () -> Void
    ) async {
        let plan = ComposeStreamingTranslationEngine.buildDemoBackPlan(
            translatedSubject: preview.translatedSubject,
            translatedBody: preview.translatedBody,
            originalSubject: preview.originalSubject,
            originalBody: preview.originalBody,
            backTarget: backTarget,
            register: preview.culturalRegister,
            localeCode: localeCode
        )

        var reasoningBuffer = ""
        var textBuffer = ""

        for (index, step) in plan.reasoningChunks.enumerated() {
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else {
                finishBackCanceled(sessionId: sessionId, onCanceled: onCanceled)
                return
            }
            reasoningBuffer += (index == 0 ? "" : "\n") + step
            var snap = snapshotsBySession[sessionId] ?? .empty
            snap.phase = .streamingBackTranslation
            snap.isReasoningActive = true
            snap.backReasoning = reasoningBuffer
            snapshotsBySession[sessionId] = snap
        }

        for chunk in plan.textChunks {
            try? await Task.sleep(for: .milliseconds(36))
            guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else {
                finishBackCanceled(sessionId: sessionId, onCanceled: onCanceled)
                return
            }
            textBuffer.append(chunk)
            let parsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
                raw: textBuffer,
                expectsSubject: expectsSubject
            )
            var snap = snapshotsBySession[sessionId] ?? .empty
            snap.phase = .streamingBackTranslation
            snap.isReasoningActive = false
            snap.liveBackTranslatedSubject = parsed.subject
            snap.liveBackTranslatedBody = parsed.body
            snapshotsBySession[sessionId] = snap
        }

        guard !Task.isCancelled, isCurrent(sessionId: sessionId, generation: generation) else { return }

        let finalParsed = ComposeStreamingTranslationEngine.parseStreamedDraft(
            raw: plan.fullText,
            expectsSubject: expectsSubject
        )
        var snap = snapshotsBySession[sessionId] ?? .empty
        let verdict = ComposeStreamingTranslationEngine.evaluateBackTranslationVerdict(
            originalBody: preview.originalBody,
            backTranslatedBody: finalParsed.body,
            factWarnings: preview.factCheckWarnings,
            compliance: snap.glossaryCompliance
        )
        snap.phase = .idle
        snap.isReasoningActive = false
        snap.liveBackTranslatedSubject = finalParsed.subject
        snap.liveBackTranslatedBody = finalParsed.body
        snap.backReasoning = reasoningBuffer
        snap.backVerdict = verdict
        snap.wasCanceled = false
        snapshotsBySession[sessionId] = snap
        onCompleted(finalParsed.subject, finalParsed.body, verdict, true)
    }

    // MARK: - Cancellation & Glossary Helpers

    private func finishForwardCanceled(
        sessionId: UUID,
        onCanceled: @escaping @MainActor (String?, String) -> Void
    ) {
        var snap = snapshotsBySession[sessionId] ?? .empty
        snap.phase = .idle
        snap.isReasoningActive = false
        snap.wasCanceled = true
        snapshotsBySession[sessionId] = snap
        onCanceled(snap.liveTranslatedSubject, snap.liveTranslatedBody)
    }

    private func finishBackCanceled(
        sessionId: UUID,
        onCanceled: @escaping @MainActor () -> Void
    ) {
        var snap = snapshotsBySession[sessionId] ?? .empty
        snap.phase = .idle
        snap.isReasoningActive = false
        snap.wasCanceled = true
        snapshotsBySession[sessionId] = snap
        onCanceled()
    }

    private func loadActiveGlossaryParams(
        store: AppStore,
        isDemo: Bool,
        localeCode: String
    ) async -> [TranslationGlossaryParam] {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        var merged = TranslationGlossaryStore.shared.rpcGlossaryParams
        var seen = Set(merged.map { $0.source.lowercased() })

        if store.isConnected,
           let sqliteResult = try? await store.client.listTranslationGlossary(enabledOnly: true) {
            for record in sqliteResult.entries where record.isEnabled {
                let src = record.sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !src.isEmpty else { continue }
                let key = src.lowercased()
                guard !seen.contains(key) else { continue }
                seen.insert(key)
                let tgt = record.targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
                let preserve = record.preserveOriginal || tgt.isEmpty
                merged.append(
                    TranslationGlossaryParam(
                        source: src,
                        target: preserve ? nil : tgt,
                        preserveOriginal: preserve,
                        note: record.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : record.note
                    )
                )
            }
        }
        return Array(merged.prefix(40))
    }

    private func bumpGeneration(for sessionId: UUID) -> UInt64 {
        let next = (sessionGenerations[sessionId] ?? 0) &+ 1
        sessionGenerations[sessionId] = next
        return next
    }

    private func isCurrent(sessionId: UUID, generation: UInt64) -> Bool {
        sessionGenerations[sessionId] == generation
    }

    private func cancelTaskAndHubIfOwned(sessionId: UUID, using client: PlumeAPIClient) {
        activeTasks[sessionId]?.cancel()
        activeTasks.removeValue(forKey: sessionId)

        if let sid = ownedStreamIds.removeValue(forKey: sessionId),
           AiCompleteStreamHub.shared.activeStreamId == sid {
            Task { @MainActor in
                await AiCompleteStreamHub.shared.cancel(using: client)
            }
        }
    }
}
