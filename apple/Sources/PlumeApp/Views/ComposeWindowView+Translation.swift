import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeComposeUI
import PlumeModels
import SwiftUI
import Translation

extension ComposeWindowView {
    // MARK: - Translate Menu

    func translateMenu(compact: Bool = false) -> some View {
        let isTranslateActive = isTranslating || previewResult != nil
        let isSubtleIdle = !isTranslateActive && !hasTranslatableContent
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Menu {
            Button {
                triggerTranslation(target: targetLanguage, engine: selectedEngine)
            } label: {
                Label(
                    "\(store.l("compose.translate.menu.translate_now")) → \(targetLanguage.nativeName)",
                    systemImage: "translate"
                )
            }

            Divider()

            Section(store.l("compose.translate.menu.target_section")) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    let labelText: String = {
                        if store.composeState.suggestedTranslateLanguage == lang {
                            return "\(lang.nativeName) · \(store.l("compose.translate.menu.suggested_badge"))"
                        }
                        return lang.nativeName
                    }()
                    Button {
                        targetLanguage = lang
                        triggerTranslation(target: lang, engine: selectedEngine)
                    } label: {
                        if targetLanguage == lang {
                            Label(labelText, systemImage: "checkmark")
                        } else {
                            Text(labelText)
                        }
                    }
                }
            }

            Section(ComposeCrossLangL10n.string("compose.crosslang.register.section", localeCode: store.effectiveLocaleCode)) {
                ForEach(ComposeCulturalRegister.allCases) { register in
                    Button {
                        selectCulturalRegister(register, openIfIdle: true)
                    } label: {
                        if selectedCulturalRegister == register {
                            Label(register.localizedTitle(localeCode: store.effectiveLocaleCode), systemImage: "checkmark")
                        } else {
                            Label(register.localizedTitle(localeCode: store.effectiveLocaleCode), systemImage: register.sfSymbol)
                        }
                    }
                }
            }

            Section(store.l("compose.translate.menu.engine_section")) {
                Button {
                    switchEngine(to: .system)
                } label: {
                    if selectedEngine == .system {
                        Label(store.l("compose.translate.menu.system_offline"), systemImage: "checkmark")
                    } else {
                        Text(store.l("compose.translate.menu.system_offline"))
                    }
                }

                Button {
                    switchEngine(to: .ai)
                } label: {
                    let aiLabel: String = {
                        if !isAiConfigured {
                            return store.l("compose.translate.menu.ai_disabled")
                        } else if isDemoOnlyAi {
                            return store.lf("compose.translate.menu.ai_local", "Demo")
                        } else if isLocalEndpoint {
                            return store.lf("compose.translate.menu.ai_local", endpointHost)
                        } else if isCloudBlockedByPrivacy {
                            return store.l("compose.translate.menu.ai_blocked_local_only")
                        } else {
                            return store.lf("compose.translate.menu.ai_cloud", endpointHost)
                        }
                    }()
                    if selectedEngine == .ai && canUseAiEngine {
                        Label(aiLabel, systemImage: "checkmark")
                    } else {
                        Text(aiLabel)
                    }
                }
                .disabled(!canUseAiEngine)
            }

            Divider()

            Toggle(store.l("compose.translate.menu.include_subject"), isOn: $includeSubject)
        } label: {
            HStack(spacing: compact ? 3.5 : 5) {
                Image(systemName: "translate")
                    .font(.system(size: 12, weight: .medium))
                if !compact {
                    Text(store.l("compose.translate.button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: compact ? 8 : 8.5, weight: .semibold))
                    .foregroundStyle(isTranslateActive ? palette.accentPrimary.opacity(0.85) : palette.inkTertiary)
            }
            .foregroundStyle(
                isTranslateActive
                    ? palette.accentPrimary
                    : (isSubtleIdle ? palette.inkSecondary : palette.inkPrimary)
            )
            .padding(.horizontal, compact ? 7 : 8.5)
            .padding(.vertical, 6)
            .background(
                pillShape.fill(isTranslateActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                pillShape.strokeBorder(
                    isTranslateActive
                        ? palette.accentPrimary.opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .help(store.l("compose.translate.button_help"))
        .accessibilityLabel(store.l("compose.translate.button"))
    }

    // MARK: - Cross-Language Verify Studio Panel

    var translationPreviewPanel: some View {
        let resolvedBackTarget = ComposeCrossLangEngine.resolveBackTranslationTarget(
            from: previewResult?.originalBody ?? store.composeState.body,
            originalSubject: previewResult?.originalSubject ?? store.composeState.subject,
            excluding: previewResult?.targetLanguage ?? targetLanguage,
            fallbackLocale: store.effectiveLocaleCode
        )

        return ComposeCrossLangVerifyCardView(
            targetLanguage: targetLanguage,
            selectedEngine: selectedEngine,
            isLocalEndpoint: isDemoOnlyAi ? true : isLocalEndpoint,
            endpointHost: isDemoOnlyAi ? "Demo" : endpointHost,
            selectedRegister: selectedCulturalRegister,
            isTranslating: isTranslating,
            translationError: translationError,
            preview: previewResult,
            backTranslation: backTranslation,
            isBackTranslating: isBackTranslating,
            backTranslationError: backTranslationError,
            copiedPreview: copiedPreview,
            canUseAiRegisterCalibration: canUseAiEngine,
            backTargetLanguage: resolvedBackTarget,
            localeCode: store.effectiveLocaleCode,
            streamSnapshot: activeTranslationStreamSnapshot,
            onSelectRegister: { register in
                selectCulturalRegister(register, openIfIdle: false)
            },
            onVerifyMeaning: {
                if let preview = previewResult {
                    runBackTranslationVerification(for: preview)
                }
            },
            onClearBackTranslation: {
                cancelBackTranslation()
                backTranslation = nil
                backTranslationError = nil
            },
            onStopStream: {
                stopActiveTranslationStream()
            },
            onReenforceGlossary: {
                reenforceGlossaryTranslation()
            },
            onSaveGlossaryTerm: { source, target in
                saveTranslationGlossaryTerm(source: source, target: target)
            },
            onReplace: { preview in
                applyReplacement(preview)
            },
            onInsertBilingual: { preview in
                applyBilingual(preview)
            },
            onCopy: { preview in
                copyPreviewToPasteboard(preview)
            },
            onClose: {
                dismissTranslationPreview()
            }
        )
    }

    // MARK: - Translation & Cross-Language Verify Actions

    func convertReplyMismatchAndVerify(_ mismatch: ComposeReplyLanguageMismatch) {
        targetLanguage = mismatch.recipientLanguage
        let engineToUse: TranslationEngine = canUseAiEngine ? .ai : .system
        selectedEngine = engineToUse
        pendingAutoVerifyAfterTranslation = canUseAiEngine
        triggerTranslation(target: mismatch.recipientLanguage, engine: engineToUse)
    }

    private func selectCulturalRegister(_ register: ComposeCulturalRegister, openIfIdle: Bool) {
        selectedCulturalRegister = register
        cancelBackTranslation()
        backTranslation = nil
        backTranslationError = nil

        if canUseAiEngine {
            if isTranslating || previewResult != nil || openIfIdle {
                selectedEngine = .ai
                triggerTranslation(target: targetLanguage, engine: .ai)
            }
        } else if openIfIdle {
            triggerTranslation(target: targetLanguage, engine: selectedEngine)
        }
    }

    func handleSystemTranslation(_ session: TranslationSession) async {
        nonisolated(unsafe) let nonIsolatedSession = session
        guard let pending = pendingSystemRequest else { return }
        pendingSystemRequest = nil
        let requestId = pending.requestId
        guard requestId == translationRequestId else { return }

        let lines = pending.body.components(separatedBy: "\n")
        var requests: [TranslationSession.Request] = []
        let trimmedSubject = pending.originalSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldTranslateSubject = pending.includeSubject && !trimmedSubject.isEmpty
        if shouldTranslateSubject {
            requests.append(TranslationSession.Request(sourceText: pending.originalSubject, clientIdentifier: "subject"))
        }
        for (idx, line) in lines.enumerated() {
            if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                requests.append(TranslationSession.Request(sourceText: line, clientIdentifier: "l-\(idx)"))
            }
        }

        guard !requests.isEmpty else {
            guard requestId == translationRequestId else { return }
            isTranslating = false
            pendingAutoVerifyAfterTranslation = false
            translationError = store.l("compose.translate.error.empty")
            return
        }

        do {
            let responses = try await Self.performTranslations(nonIsolatedSession, requests: requests)
            guard !Task.isCancelled, requestId == translationRequestId else { return }
            var translatedSubject: String? = nil
            var translatedLines = lines

            for resp in responses {
                if resp.clientIdentifier == "subject" {
                    translatedSubject = resp.targetText
                } else if let cid = resp.clientIdentifier, cid.hasPrefix("l-"),
                          let idx = Int(cid.dropFirst(2)),
                          translatedLines.indices.contains(idx) {
                    translatedLines[idx] = resp.targetText
                }
            }

            let joinedBody = translatedLines.joined(separator: "\n")
            let builtPreview = ComposeCrossLangEngine.buildPreview(
                engine: .system,
                isLocalAI: false,
                endpointHost: "",
                targetLanguage: pending.target,
                culturalRegister: selectedCulturalRegister,
                originalSubject: pending.originalSubject,
                originalBody: pending.body,
                translatedSubject: shouldTranslateSubject ? translatedSubject : nil,
                translatedBody: joinedBody,
                isDemoTranslation: false
            )
            let shouldAutoVerify = pendingAutoVerifyAfterTranslation
            pendingAutoVerifyAfterTranslation = false

            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                translationError = nil
                copiedPreview = false
                backTranslation = nil
                backTranslationError = nil
                previewResult = builtPreview
            }
            if shouldAutoVerify && canUseAiEngine {
                runBackTranslationVerification(for: builtPreview)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, requestId == translationRequestId else { return }
            pendingAutoVerifyAfterTranslation = false
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                translationError = store.lf("compose.translate.error.failed", error.localizedDescription)
            }
        }
    }

    func cancelBackTranslation() {
        backTranslationTask?.cancel()
        backTranslationTask = nil
        if activeTranslationStreamSnapshot.phase == .streamingBackTranslation {
            ComposeStreamingTranslationController.shared.cancel(
                sessionId: store.composeState.sessionId,
                using: store.client
            )
        }
        isBackTranslating = false
    }

    func cancelInFlightTranslation() {
        translationRequestId += 1
        aiTranslationTask?.cancel()
        aiTranslationTask = nil
        cancelBackTranslation()
        if activeTranslationStreamSnapshot.isActive {
            ComposeStreamingTranslationController.shared.cancel(
                sessionId: store.composeState.sessionId,
                using: store.client
            )
        }
        pendingSystemRequest = nil
        translationConfiguration = nil
        isTranslating = false
    }

    func resetTranslationStateForNewSession() {
        cancelInFlightTranslation()
        resetStreamingTranslationSession()
        pendingCloudTarget = nil
        pendingCloudBackVerify = false
        pendingAutoVerifyAfterTranslation = false
        showCloudConfirmAlert = false
        previewResult = nil
        translationError = nil
        backTranslation = nil
        backTranslationError = nil
        dismissedReplyLanguageBanner = nil
        undoSnapshot = nil
        copiedPreview = false
        targetLanguage = defaultTargetLanguage
    }

    private func switchEngine(to newEngine: TranslationEngine) {
        let wasActive = isTranslating || previewResult != nil || translationError != nil
        if isTranslating {
            cancelInFlightTranslation()
        }
        selectedEngine = newEngine
        if wasActive {
            triggerTranslation(target: targetLanguage, engine: newEngine)
        }
    }

    private func triggerTranslation(target: TranslationTargetLanguage, engine: TranslationEngine) {
        if store.polishPreviewVisible {
            store.clearComposePolishState()
        }
        let originalSubject = store.composeState.subject
        let originalBody = store.composeState.body
        let hasBody = !originalBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasSubject = includeSubject && !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        guard hasBody || hasSubject else {
            cancelInFlightTranslation()
            pendingAutoVerifyAfterTranslation = false
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                previewResult = nil
                backTranslation = nil
                backTranslationError = nil
                translationError = store.l("compose.translate.error.empty")
            }
            return
        }

        switch engine {
        case .system:
            translationRequestId += 1
            let requestId = translationRequestId
            aiTranslationTask?.cancel()
            aiTranslationTask = nil
            cancelBackTranslation()
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = true
                translationError = nil
                backTranslation = nil
                backTranslationError = nil
                copiedPreview = false
            }
            pendingSystemRequest = PendingSystemComposeTranslation(
                requestId: requestId,
                originalSubject: originalSubject,
                body: originalBody,
                includeSubject: includeSubject,
                target: target
            )
            let localeLang = target.localeLanguage
            if translationConfiguration == nil || translationConfiguration?.target != localeLang {
                translationConfiguration = TranslationSession.Configuration(source: nil, target: localeLang)
            } else {
                translationConfiguration?.invalidate()
            }

        case .ai:
            if isCloudBlockedByPrivacy {
                cancelInFlightTranslation()
                pendingAutoVerifyAfterTranslation = false
                selectedEngine = .system
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    previewResult = nil
                    translationError = store.l("compose.translate.error.local_only_blocked")
                }
                return
            }
            if !isAiConfigured {
                cancelInFlightTranslation()
                pendingAutoVerifyAfterTranslation = false
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    previewResult = nil
                    translationError = store.l("compose.translate.error.ai_not_enabled")
                }
                return
            }
            if isRealCloudAi && !store.composeCloudTranslateConfirmed {
                cancelInFlightTranslation()
                pendingCloudTarget = target
                showCloudConfirmAlert = true
                return
            }
            runAiTranslation(target: target)
        }
    }

    func runAiTranslation(target: TranslationTargetLanguage) {
        runStreamingAiTranslation(
            target: target,
            register: selectedCulturalRegister,
            enforceGlossary: false
        )
    }

    func runBackTranslationVerification(for preview: ComposeCrossLangPreviewData) {
        runStreamingBackTranslationVerification(for: preview)
    }

    private func applyReplacement(_ preview: ComposeCrossLangPreviewData) {
        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .replace(preview.targetLanguage)
        )
        if let translatedSubject = preview.translatedSubject,
           !translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.composeState.subject = translatedSubject
        }
        store.composeState.body = preview.translatedBody
        cancelBackTranslation()
        resetStreamingTranslationSession()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            previewResult = nil
            translationError = nil
            backTranslation = nil
            backTranslationError = nil
        }
    }

    private func applyBilingual(_ preview: ComposeCrossLangPreviewData) {
        let snapshot = ComposeUndoSnapshot(
            subject: store.composeState.subject,
            body: store.composeState.body,
            mode: .bilingual(preview.targetLanguage)
        )
        if let translatedSubject = preview.translatedSubject,
           !translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let trimmedCurrentSubject = store.composeState.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedCurrentSubject.isEmpty {
                store.composeState.subject = translatedSubject
            } else if trimmedCurrentSubject != translatedSubject {
                store.composeState.subject = "\(trimmedCurrentSubject) / \(translatedSubject)"
            }
        }
        let trimmedOrig = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTrans = preview.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedOrig.isEmpty {
            store.composeState.body = trimmedTrans
        } else {
            store.composeState.body = "\(trimmedOrig)\n\n---\n\n\(trimmedTrans)"
        }
        cancelBackTranslation()
        resetStreamingTranslationSession()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            previewResult = nil
            translationError = nil
            backTranslation = nil
            backTranslationError = nil
        }
    }

    private func copyPreviewToPasteboard(_ preview: ComposeCrossLangPreviewData) {
        var pieces: [String] = []
        if let subj = preview.translatedSubject,
           !subj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(subj)
        }
        if !preview.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            pieces.append(preview.translatedBody)
        }
        let text = pieces.joined(separator: "\n\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedPreview = true
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedPreview = false
            }
        }
    }

    func dismissTranslationPreview() {
        cancelInFlightTranslation()
        resetStreamingTranslationSession()
        pendingAutoVerifyAfterTranslation = false
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isTranslating = false
            translationError = nil
            previewResult = nil
            backTranslation = nil
            backTranslationError = nil
            copiedPreview = false
        }
    }

    nonisolated private static func performTranslations(
        _ session: TranslationSession,
        requests: [TranslationSession.Request]
    ) async throws -> [TranslationSession.Response] {
        let box = SendableSessionBox(session: session)
        let chunkSize = 60
        if requests.count <= chunkSize {
            nonisolated(unsafe) let reqs = requests
            return try await box.session.translations(from: reqs)
        }
        var allResponses: [TranslationSession.Response] = []
        allResponses.reserveCapacity(requests.count)
        var start = 0
        while start < requests.count {
            let end = min(start + chunkSize, requests.count)
            nonisolated(unsafe) let batch = Array(requests[start..<end])
            let batchResponses = try await box.session.translations(from: batch)
            allResponses.append(contentsOf: batchResponses)
            start = end
        }
        return allResponses
    }
}
