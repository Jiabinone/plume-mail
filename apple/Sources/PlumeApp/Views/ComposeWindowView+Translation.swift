import AppKit
import PlumeModels
import PlumeAppCore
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

    // MARK: - Translation Preview Panel

    var translationPreviewPanel: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: privacyAccentColor
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "translate")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(store.lf(
                        "compose.translate.preview.title",
                        (previewResult?.targetLanguage ?? targetLanguage).nativeName
                    ))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                    privacyBadge

                    Spacer()

                    PlumeIconButton(
                        systemImage: "xmark",
                        size: 22,
                        iconSize: 10,
                        helpText: store.l("compose.translate.preview.close")
                    ) {
                        dismissTranslationPreview()
                    }
                }

                if isTranslating {
                    HStack(spacing: PlumeMetrics.space2) {
                        ProgressView()
                            .controlSize(.small)
                        Text(
                            selectedEngine == .system
                                ? store.l("compose.translate.loading_offline")
                                : store.lf("compose.translate.loading_ai", endpointHost)
                        )
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, PlumeMetrics.space1)
                } else if let err = translationError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentWarning)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(3)
                    }
                    .padding(.vertical, PlumeMetrics.space1)
                } else if let preview = previewResult {
                    if let translatedSubject = preview.translatedSubject,
                       !translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Text(store.lf("compose.translate.preview.subject_prefix", translatedSubject))
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .lineLimit(2)
                    }

                    ScrollView {
                        Text(preview.translatedBody)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 132)
                    .padding(PlumeMetrics.space2 + 2)
                    .background(palette.canvasDetail.opacity(palette.isDark ? 0.72 : 0.90))
                    .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )

                    HStack(spacing: PlumeMetrics.space2) {
                        Button {
                            applyReplacement(preview)
                        } label: {
                            Text(store.l("compose.translate.preview.replace"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkOnAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentPrimary)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())

                        Button {
                            applyBilingual(preview)
                        } label: {
                            Text(store.l("compose.translate.preview.insert_bilingual"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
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
                            copyPreviewToPasteboard(preview)
                        } label: {
                            HStack(spacing: 4) {
                                if copiedPreview {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .bold))
                                }
                                Text(
                                    copiedPreview
                                        ? store.l("compose.translate.preview.copied")
                                        : store.l("compose.translate.preview.copy")
                                )
                            }
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(copiedPreview ? palette.accentSuccess : palette.inkSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(copiedPreview ? palette.accentSuccessSoft : palette.surfaceSubtle)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(
                                        copiedPreview ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())

                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
        }
    }

    @ViewBuilder
    private var privacyBadge: some View {
        let activeEngine = previewResult?.engine ?? selectedEngine
        let activeIsLocal = previewResult?.isLocalAI ?? isLocalEndpoint
        let activeHost = previewResult?.endpointHost ?? endpointHost

        if activeEngine == .system {
            Label(store.l("compose.translate.badge.offline"), systemImage: "lock.shield.fill")
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentOtp)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.accentOtpSoft)
                .clipShape(Capsule())
        } else if activeIsLocal {
            Label(store.lf("compose.translate.badge.local_ai", activeHost), systemImage: "desktopcomputer")
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.accentSuccessSoft)
                .clipShape(Capsule())
        } else {
            Label(store.lf("compose.translate.badge.cloud_ai", activeHost), systemImage: "cloud")
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentWarning)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.accentWarningSoft)
                .clipShape(Capsule())
        }
    }

    // MARK: - Translation Actions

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
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                translationError = nil
                copiedPreview = false
                previewResult = ComposeTranslationPreview(
                    engine: .system,
                    isLocalAI: false,
                    endpointHost: "",
                    targetLanguage: pending.target,
                    originalSubject: pending.originalSubject,
                    originalBody: pending.body,
                    translatedSubject: shouldTranslateSubject ? translatedSubject : nil,
                    translatedBody: joinedBody
                )
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, requestId == translationRequestId else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                translationError = store.lf("compose.translate.error.failed", error.localizedDescription)
            }
        }
    }

    func cancelInFlightTranslation() {
        translationRequestId += 1
        aiTranslationTask?.cancel()
        aiTranslationTask = nil
        pendingSystemRequest = nil
        translationConfiguration = nil
        isTranslating = false
    }

    func resetTranslationStateForNewSession() {
        cancelInFlightTranslation()
        pendingCloudTarget = nil
        showCloudConfirmAlert = false
        previewResult = nil
        translationError = nil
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
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                previewResult = nil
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
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = true
                translationError = nil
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
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    previewResult = nil
                    translationError = store.l("compose.translate.error.ai_not_enabled")
                }
                return
            }
            if isCloudAi && !store.composeCloudTranslateConfirmed {
                cancelInFlightTranslation()
                pendingCloudTarget = target
                showCloudConfirmAlert = true
                return
            }
            runAiTranslation(target: target)
        }
    }

    func runAiTranslation(target: TranslationTargetLanguage) {
        if isCloudBlockedByPrivacy {
            cancelInFlightTranslation()
            selectedEngine = .system
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isTranslating = false
                previewResult = nil
                translationError = store.l("compose.translate.error.local_only_blocked")
            }
            return
        }

        translationRequestId += 1
        let requestId = translationRequestId
        aiTranslationTask?.cancel()
        pendingSystemRequest = nil
        translationConfiguration = nil

        let originalSubject = store.composeState.subject
        let originalBody = store.composeState.body
        let shouldTranslateSubject = includeSubject && !originalSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let subjectToSend = shouldTranslateSubject ? originalSubject : ""
        let localAI = isLocalEndpoint
        let host = endpointHost

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isTranslating = true
            translationError = nil
            copiedPreview = false
        }

        aiTranslationTask = Task {
            do {
                let res = try await store.client.aiTranslateText(
                    subject: subjectToSend,
                    body: originalBody,
                    targetLanguage: target.aiLanguageCode
                )
                guard !Task.isCancelled, requestId == translationRequestId else { return }
                let translatedSubj = shouldTranslateSubject && !res.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? res.translatedSubject
                    : nil
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = nil
                    copiedPreview = false
                    previewResult = ComposeTranslationPreview(
                        engine: .ai,
                        isLocalAI: localAI,
                        endpointHost: host,
                        targetLanguage: target,
                        originalSubject: originalSubject,
                        originalBody: originalBody,
                        translatedSubject: translatedSubj,
                        translatedBody: res.translatedBody
                    )
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, requestId == translationRequestId else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isTranslating = false
                    translationError = store.lf("compose.translate.error.failed", error.localizedDescription)
                }
            }
        }
    }

    private func applyReplacement(_ preview: ComposeTranslationPreview) {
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
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            previewResult = nil
            translationError = nil
        }
    }

    private func applyBilingual(_ preview: ComposeTranslationPreview) {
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
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoSnapshot = snapshot
            previewResult = nil
            translationError = nil
        }
    }

    private func copyPreviewToPasteboard(_ preview: ComposeTranslationPreview) {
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
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isTranslating = false
            translationError = nil
            previewResult = nil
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
