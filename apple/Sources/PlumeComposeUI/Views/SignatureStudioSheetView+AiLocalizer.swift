import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact UI state container for the collapsible AI Multilingual Signature Localizer drawer.
struct SignatureAiDrawerState {
    var showDrawer: Bool = false
    var targetLanguage: TranslationTargetLanguage = .ja
    var hasInitializedLanguage: Bool = false
    var register: SignatureAiRegister = .executiveFormal
    var outputFormat: SignatureAiOutputFormat = .targetOnly
    var result: SignatureAiLocalizationResult? = nil
    var editedTitle: String = ""
    var editedBody: String = ""
    var isRunning: Bool = false
    var errorMessage: String? = nil
    var feedbackMessage: String? = nil
    var lastPreAiSnapshot: (profileId: String, title: String, body: String)? = nil
    var showDisclaimerSheet: Bool = false
    var suppressNextProfileReset: Bool = false
    var activeTask: Task<Void, Never>? = nil
    var feedbackTask: Task<Void, Never>? = nil
}

extension SignatureStudioSheetView {
    // MARK: - Header Controls & Drawer Mounts

    @ViewBuilder
    var aiLocalizerHeaderControls: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Button {
            toggleAiLocalizerDrawer()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(SignatureAiLocalizerL10n.string("sig_ai.header.toggle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(aiState.showDrawer ? palette.accentAi : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(pillShape.fill(aiState.showDrawer ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(
                pillShape.strokeBorder(
                    aiState.showDrawer ? palette.accentAi.opacity(0.45) : palette.borderStrong.opacity(0.7),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(SignatureAiLocalizerL10n.string("sig_ai.header.toggle_help", localeCode: localeCode))
    }

    var aiLocalizerDrawerPane: some View {
        SignatureAiLocalizerDrawerView(
            store: store,
            selectedProfile: selectedProfile,
            targetLanguage: $aiState.targetLanguage,
            register: $aiState.register,
            outputFormat: $aiState.outputFormat,
            editedTitle: $aiState.editedTitle,
            editedBody: $aiState.editedBody,
            result: aiState.result,
            isRunning: aiState.isRunning,
            errorMessage: aiState.errorMessage,
            feedbackMessage: aiState.feedbackMessage,
            canUndoLastApply: aiState.lastPreAiSnapshot != nil,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            renderPreview: { templateBody in renderAiPreviewBody(templateBody) },
            onLocalize: { forceRefresh in triggerAiLocalization(forceRefresh: forceRefresh) },
            onResyncMissingTokens: { missing in resyncMissingTokensIntoDraft(missing) },
            onSaveAsNewProfile: { saveLocalizedAsNewProfile() },
            onApplyToCurrentProfile: { applyLocalizedToCurrentProfile() },
            onUndoLastApply: { undoLastAiApply() },
            onOpenDisclaimerStudio: { aiState.showDisclaimerSheet = true },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                dismiss()
            }
        )
    }

    var aiDisclaimerSheetContent: some View {
        SignatureAiDisclaimerSheetView(
            store: store,
            activeProfileTitle: selectedProfile?.title,
            defaultEntityName: inferredDefaultEntityName,
            initialLanguage: aiState.targetLanguage,
            isDemoActive: isDemoActive,
            localeCode: localeCode,
            onAppendDisclaimer: { disclaimerText in
                appendDisclaimerToCurrentProfile(disclaimerText)
            },
            onOpenAiSettings: {
                aiState.showDisclaimerSheet = false
                store.selectedSettingsTab = .ai
                dismiss()
            }
        )
        .plumeThemeScope()
    }

    // MARK: - Lifecycle & Helpers

    func toggleAiLocalizerDrawer() {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        if !aiState.hasInitializedLanguage {
            aiState.hasInitializedLanguage = true
            if let body = selectedProfile?.body, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let uiDefault: TranslationTargetLanguage = localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en
                aiState.targetLanguage = EmailTranslationHelper.smartTargetLanguage(
                    for: body,
                    preferredDefault: uiDefault
                )
            } else {
                aiState.targetLanguage = localeCode.lowercased().hasPrefix("zh") ? .en : .ja
            }
        }
        let opening = !aiState.showDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiState.showDrawer = opening
        }
        if opening && isDemoActive && aiState.result == nil && selectedProfile != nil {
            triggerAiLocalization(forceRefresh: false)
        }
    }

    func handleProfileSwitchForAi() {
        if aiState.suppressNextProfileReset {
            aiState.suppressNextProfileReset = false
            return
        }
        aiState.activeTask?.cancel()
        aiState.isRunning = false
        aiState.errorMessage = nil
        aiState.result = nil
        aiState.editedTitle = ""
        aiState.editedBody = ""
    }

    func cancelAiLocalizerTasks() {
        aiState.activeTask?.cancel()
        aiState.feedbackTask?.cancel()
    }

    private func renderAiPreviewBody(_ templateBody: String) -> String {
        let acctName = previewAccount.map {
            let trimmed = $0.email.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? $0.displayName : trimmed
        } ?? "Alex Chen"
        let acctEmail = previewAccount?.email.address ?? "alex@studio.example.com"
        return SignatureStudioEngine.renderBody(
            templateBody,
            accountName: acctName,
            accountEmail: acctEmail
        )
    }

    private var inferredDefaultEntityName: String {
        if isDemoActive {
            return "Plume Studio Inc."
        }
        if let email = previewAccount?.email.address,
           let atIdx = email.firstIndex(of: "@") {
            let domain = String(email[email.index(after: atIdx)...])
            let stem = domain.split(separator: ".").first.map(String.init) ?? ""
            let genericDomains: Set<String> = ["gmail", "icloud", "outlook", "hotmail", "yahoo", "qq", "163", "126", "proton", "me"]
            if !stem.isEmpty && !genericDomains.contains(stem.lowercased()) {
                return stem.prefix(1).uppercased() + stem.dropFirst()
            }
        }
        return ""
    }

    // MARK: - AI Orchestration (Demo -> SQLite Cache -> Responses API)

    func triggerAiLocalization(forceRefresh: Bool) {
        aiState.activeTask?.cancel()
        aiState.activeTask = Task {
            await runAiLocalization(forceRefresh: forceRefresh)
        }
    }

    func runAiLocalization(forceRefresh: Bool) async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)

        guard let profile = selectedProfile else {
            aiState.errorMessage = SignatureAiLocalizerL10n.string("sig_ai.error.no_profile", localeCode: localeCode)
            return
        }
        let sourceBody = profile.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sourceBody.isEmpty else {
            aiState.errorMessage = SignatureAiLocalizerL10n.string("sig_ai.error.empty_body", localeCode: localeCode)
            return
        }

        let targetLang = aiState.targetLanguage
        let register = aiState.register
        let outputFormat = aiState.outputFormat
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let isAiLive = store.settings.ai.enabled

        aiState.errorMessage = nil
        aiState.isRunning = true
        defer { aiState.isRunning = false }

        let cacheKey = SignatureAiLocalizerEngine.localizationCacheKey(
            title: profile.title,
            body: sourceBody,
            targetLanguage: targetLang,
            register: register,
            outputFormat: outputFormat,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh && !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SignatureAiLocalizerEngine.decodeCachedLocalization(from: cachedJson),
           !(isAiLive && (cached.isDemo || cached.isHeuristicFallback)) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            applyResultToDrawer(cached)
            return
        }

        if isDemoActive && !isAiLive {
            let demo = SignatureAiLocalizerEngine.demoLocalize(
                sourceTitle: profile.title,
                sourceBody: sourceBody,
                targetLanguage: targetLang,
                register: register,
                outputFormat: outputFormat,
                glossaryEntries: glossaryEntries,
                uiLocaleCode: localeCode
            )
            guard !Task.isCancelled else { return }
            applyResultToDrawer(demo)
            return
        }

        if !isAiLive {
            let scaffold = SignatureAiLocalizerEngine.heuristicLocalize(
                sourceTitle: profile.title,
                sourceBody: sourceBody,
                targetLanguage: targetLang,
                register: register,
                outputFormat: outputFormat,
                glossaryEntries: glossaryEntries,
                uiLocaleCode: localeCode,
                isDemo: false
            )
            guard !Task.isCancelled else { return }
            applyResultToDrawer(scaffold)
            return
        }

        do {
            let liveResult = try await executeLiveSignatureLocalization(
                sourceTitle: profile.title,
                sourceBody: sourceBody,
                targetLanguage: targetLang,
                register: register,
                outputFormat: outputFormat,
                glossaryEntries: glossaryEntries
            )
            guard !Task.isCancelled else { return }
            applyResultToDrawer(liveResult)
            if !isDemoActive,
               let encoded = SignatureAiLocalizerEngine.encodeCachedLocalization(liveResult) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                let demo = SignatureAiLocalizerEngine.demoLocalize(
                    sourceTitle: profile.title,
                    sourceBody: sourceBody,
                    targetLanguage: targetLang,
                    register: register,
                    outputFormat: outputFormat,
                    glossaryEntries: glossaryEntries,
                    uiLocaleCode: localeCode
                )
                applyResultToDrawer(demo)
            } else {
                aiState.errorMessage = SignatureAiLocalizerL10n.format(
                    "sig_ai.error.request_fmt",
                    localeCode: localeCode,
                    error.localizedDescription
                )
            }
        }
    }

    private func executeLiveSignatureLocalization(
        sourceTitle: String,
        sourceBody: String,
        targetLanguage: TranslationTargetLanguage,
        register: SignatureAiRegister,
        outputFormat: SignatureAiOutputFormat,
        glossaryEntries: [TranslationGlossaryEntry]
    ) async throws -> SignatureAiLocalizationResult {
        if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
            let built = SignatureAiLocalizerEngine.buildLocalizationPrompt(
                title: sourceTitle,
                body: sourceBody,
                targetLanguage: targetLanguage,
                register: register,
                outputFormat: outputFormat,
                glossaryEntries: glossaryEntries,
                uiLocaleCode: localeCode
            )
            let drafted = try await store.client.aiDraftReply(
                messageId: anchorId,
                instruction: built.instruction,
                outputLanguage: targetLanguage.aiLanguageCode
            )
            return SignatureAiLocalizerEngine.parseLocalizationResponse(
                raw: drafted.body,
                sourceTitle: sourceTitle,
                sourceBody: sourceBody,
                mapping: built.mapping,
                targetLanguage: targetLanguage,
                register: register,
                outputFormat: outputFormat,
                glossaryEntries: glossaryEntries,
                uiLocaleCode: localeCode
            )
        }

        // Empty-mailbox fallback: shield tokens and translate via aiTranslateText
        let shielded = SignatureAiLocalizerEngine.shieldTokens(in: sourceBody)
        let translated = try await store.client.aiTranslateText(
            subject: sourceTitle,
            body: shielded.shielded,
            targetLanguage: targetLanguage.aiLanguageCode
        )
        let restoredTitle = SignatureAiLocalizerEngine.restoreTokens(
            in: translated.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines),
            mapping: shielded.mapping
        )
        let restoredBodyRaw = SignatureAiLocalizerEngine.restoreTokens(
            in: translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines),
            mapping: shielded.mapping
        )
        let fallback = SignatureAiLocalizerEngine.heuristicLocalize(
            sourceTitle: sourceTitle,
            sourceBody: sourceBody,
            targetLanguage: targetLanguage,
            register: register,
            outputFormat: outputFormat,
            glossaryEntries: glossaryEntries,
            uiLocaleCode: localeCode,
            isDemo: false
        )
        let coreBody = restoredBodyRaw.isEmpty ? fallback.localizedBody : restoredBodyRaw
        let finalBody = outputFormat == .bilingualStack
            ? SignatureAiLocalizerEngine.composeBilingualDualStack(
                original: sourceBody,
                localized: coreBody,
                isCompact: register.isCompactOutput
            )
            : coreBody
        let finalTitle = restoredTitle.isEmpty ? fallback.localizedTitle : restoredTitle
        let guardResult = SignatureAiLocalizerEngine.verifyIdentityFactGuard(
            sourceBody: sourceBody,
            localizedBody: finalBody
        )
        return SignatureAiLocalizationResult(
            targetLanguage: targetLanguage,
            register: register,
            outputFormat: outputFormat,
            localizedTitle: finalTitle,
            localizedBody: finalBody,
            backTranslationBody: fallback.backTranslationBody,
            culturalNotes: fallback.culturalNotes,
            glossaryTermsApplied: fallback.glossaryTermsApplied,
            factGuard: guardResult,
            generatedAt: Date(),
            fromCache: false,
            isDemo: false,
            isHeuristicFallback: false
        )
    }

    private func applyResultToDrawer(_ result: SignatureAiLocalizationResult) {
        aiState.result = result
        aiState.editedTitle = result.localizedTitle
        aiState.editedBody = result.localizedBody
    }

    // MARK: - Profile Persistence & Undo Actions

    func resyncMissingTokensIntoDraft(_ missingTokens: [String]) {
        guard !missingTokens.isEmpty else { return }
        aiState.editedBody = SignatureAiLocalizerEngine.reattachMissingTokens(
            missingTokens,
            to: aiState.editedBody
        )
        if var res = aiState.result, let sourceBody = selectedProfile?.body {
            res.localizedBody = aiState.editedBody
            res.factGuard = SignatureAiLocalizerEngine.verifyIdentityFactGuard(
                sourceBody: sourceBody,
                localizedBody: aiState.editedBody
            )
            aiState.result = res
        }
        showAiFeedback(SignatureAiLocalizerL10n.string("sig_ai.feedback.tokens_resynced", localeCode: localeCode))
    }

    func saveLocalizedAsNewProfile() {
        guard let result = aiState.result else { return }
        let titleCandidate = aiState.editedTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let bodyCandidate = aiState.editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = titleCandidate.isEmpty ? result.localizedTitle : titleCandidate
        let finalBody = bodyCandidate.isEmpty ? result.localizedBody : bodyCandidate

        aiState.suppressNextProfileReset = true
        let created = studioStore.addProfile(
            title: finalTitle,
            body: finalBody,
            isCompact: result.register.isCompactOutput
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            selectedProfileId = created.id
        }
        showAiFeedback(
            SignatureAiLocalizerL10n.format("sig_ai.feedback.saved_new_fmt", localeCode: localeCode, created.title)
        )
    }

    func applyLocalizedToCurrentProfile() {
        guard let profile = selectedProfile else {
            aiState.errorMessage = SignatureAiLocalizerL10n.string("sig_ai.error.no_profile", localeCode: localeCode)
            return
        }
        let bodyCandidate = aiState.editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bodyCandidate.isEmpty else { return }

        aiState.lastPreAiSnapshot = (profileId: profile.id, title: profile.title, body: profile.body)
        studioStore.updateProfile(id: profile.id, body: bodyCandidate)
        showAiFeedback(SignatureAiLocalizerL10n.string("sig_ai.feedback.applied", localeCode: localeCode))
    }

    func undoLastAiApply() {
        guard let snapshot = aiState.lastPreAiSnapshot else { return }
        aiState.suppressNextProfileReset = true
        studioStore.updateProfile(id: snapshot.profileId, title: snapshot.title, body: snapshot.body)
        if studioStore.state.profiles.contains(where: { $0.id == snapshot.profileId }) {
            selectedProfileId = snapshot.profileId
        }
        aiState.lastPreAiSnapshot = nil
        showAiFeedback(SignatureAiLocalizerL10n.string("sig_ai.feedback.undone", localeCode: localeCode))
    }

    func appendDisclaimerToCurrentProfile(_ disclaimerText: String) {
        guard let profile = selectedProfile else {
            aiState.errorMessage = SignatureAiLocalizerL10n.string("sig_ai.error.no_profile", localeCode: localeCode)
            return
        }
        let updated = SignatureAiLocalizerEngine.appendDisclaimer(
            to: profile.body,
            disclaimerText: disclaimerText
        )
        aiState.lastPreAiSnapshot = (profileId: profile.id, title: profile.title, body: profile.body)
        studioStore.updateProfile(id: profile.id, body: updated)
        showAiFeedback(SignatureAiLocalizerL10n.string("sig_ai.feedback.disclaimer_appended", localeCode: localeCode))
    }

    func showAiFeedback(_ message: String) {
        aiState.feedbackTask?.cancel()
        aiState.feedbackMessage = message
        aiState.feedbackTask = Task {
            try? await Task.sleep(for: .seconds(3.5))
            guard !Task.isCancelled else { return }
            aiState.feedbackMessage = nil
        }
    }
}
