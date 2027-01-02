import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct ScreenerAiPoliteDeclineSheetView: View {
    @Bindable package var store: AppStore
    package let candidate: ScreenerCandidate
    package let verdict: ScreenerAiSenderVerdict?
    package let onCompletedAction: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPreset: ScreenerPoliteDeclinePreset = .notAFit
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var customNote: String = ""
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var draft: ScreenerPoliteDeclineDraft? = nil
    @State private var alsoScreenOut: Bool = true
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var toastText: String? = nil
    @State private var loadTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        candidate: ScreenerCandidate,
        verdict: ScreenerAiSenderVerdict?,
        onCompletedAction: @escaping () -> Void = {}
    ) {
        self.store = store
        self.candidate = candidate
        self.verdict = verdict
        self.onCompletedAction = onCompletedAction
        let initialLang = verdict?.detectedLanguage
            ?? ScreenerAiGatekeeperEngine.detectCandidateLanguage(candidate)
        _targetLanguage = State(initialValue: initialLang)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage {
        ScreenerAiGatekeeperEngine.targetLanguage(for: localeCode)
    }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private func l(_ key: String) -> String {
        ScreenerAiGatekeeperL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    controlsSection
                    if let errorMessage, !errorMessage.isEmpty {
                        aiDisabledOrErrorBanner(errorMessage)
                    }
                    draftEditorSection
                    backTranslationSection
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 580, height: 460)
        .background(palette.canvasDetail)
        .task {
            triggerGenerate(forceRefresh: false)
        }
        .onDisappear {
            loadTask?.cancel()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("screener_ai.decline.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(candidate.resolvedDisplayName) <\(candidate.senderAddress)> · \(lf("screener_ai.decline.subtitle", targetLanguage.nativeName))")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("screener_ai.decline.close"),
                accessibilityLabelText: l("screener_ai.decline.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Controls

    private var controlsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("screener_ai.decline.preset_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                languageMenu
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(ScreenerPoliteDeclinePreset.allCases) { preset in
                    let isSelected = selectedPreset == preset
                    Button {
                        guard selectedPreset != preset else { return }
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedPreset = preset
                        }
                        triggerGenerate(forceRefresh: false)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: preset.systemImage)
                                .font(.system(size: 10, weight: .semibold))
                            Text(preset.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                        }
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                isSelected ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("screener_ai.decline.note_placeholder"), text: $customNote)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                    .onSubmit {
                        triggerGenerate(forceRefresh: true)
                    }

                PlumeSubtlePillButton(
                    title: l("screener_ai.decline.regenerate"),
                    systemImage: "arrow.clockwise",
                    isLoading: isLoading
                ) {
                    triggerGenerate(forceRefresh: true)
                }
            }
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    guard targetLanguage != lang else { return }
                    targetLanguage = lang
                    triggerGenerate(forceRefresh: false)
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if targetLanguage == lang { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Editor & Back-Translation

    private var draftEditorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(lf("screener_ai.decline.body_label", targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if isLoading {
                    HStack(spacing: 5) {
                        ProgressView().controlSize(.mini).scaleEffect(0.72)
                        Text(l("screener_ai.decline.generating"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }

            HStack(spacing: 6) {
                Text(l("screener_ai.decline.subject_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: $editedSubject)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )

            TextEditor(text: $editedBody)
                .font(PlumeTypography.body.font)
                .scrollContentBackground(.hidden)
                .foregroundStyle(palette.inkPrimary)
                .padding(8)
                .frame(minHeight: 112, maxHeight: 140)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceCard)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
        }
    }

    @ViewBuilder
    private var backTranslationSection: some View {
        if let draft {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 9, leading: 11, bottom: 9, trailing: 11),
                elevation: .flat,
                accentBarColor: palette.accentAi,
                borderColor: palette.borderSubtle
            ) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.bubble.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(l("screener_ai.decline.back_translation_title"))
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Text("\(l("screener_ai.decline.tone_label")): \(draft.toneNote)")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }

                    Text(draft.backTranslation)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func aiDisabledOrErrorBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            Spacer()
            if !isAiLive {
                Button(l("screener_ai.strip.open_settings")) {
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
                .buttonStyle(.plain)
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.accentPrimary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentWarningSoft)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Toggle(isOn: $alsoScreenOut) {
                Text(l("screener_ai.decline.also_block"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .toggleStyle(.checkbox)

            Spacer()

            if let toastText {
                Text(toastText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            }

            PlumeSubtlePillButton(
                title: l("screener_ai.decline.copy"),
                systemImage: "doc.on.doc",
                isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
                copyReply()
            }

            PlumeSubtlePillButton(
                title: l(alsoScreenOut ? "screener_ai.decline.open_compose_block" : "screener_ai.decline.open_compose"),
                systemImage: "paperplane.fill",
                prominentTint: palette.accentPrimary,
                isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
                openInComposeAndOptionallyBlock()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions & Pipeline

    private func triggerGenerate(forceRefresh: Bool) {
        loadTask?.cancel()
        loadTask = Task {
            await loadOrGenerateDraft(forceRefresh: forceRefresh)
        }
    }

    private func loadOrGenerateDraft(forceRefresh: Bool) async {
        errorMessage = nil
        let cacheKey = ScreenerAiGatekeeperEngine.declineCacheKey(
            candidate: candidate,
            preset: selectedPreset,
            targetLanguage: targetLanguage,
            nativeLanguage: nativeLanguage,
            customNote: customNote
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = ScreenerAiGatekeeperEngine.decodeDeclineDraft(from: cachedJson) {
            applyDraft(cached.withCacheFlag(true))
            return
        }

        if isAiLive && !candidate.latestMessageId.isEmpty {
            isLoading = true
            defer { isLoading = false }
            let prompt = ScreenerAiGatekeeperEngine.buildPoliteDeclinePrompt(
                candidate: candidate,
                verdict: verdict,
                preset: selectedPreset,
                customNote: customNote,
                targetLanguage: targetLanguage,
                nativeLanguage: nativeLanguage
            )
            do {
                let result = try await store.client.aiDraftReply(
                    messageId: candidate.latestMessageId,
                    instruction: prompt,
                    outputLanguage: targetLanguage.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                let parsed = ScreenerAiGatekeeperEngine.parsePoliteDeclineResponse(
                    rawText: result.body,
                    candidate: candidate,
                    preset: selectedPreset,
                    targetLanguage: targetLanguage,
                    nativeLanguage: nativeLanguage,
                    localeCode: localeCode
                )
                applyDraft(parsed)
                if let encoded = ScreenerAiGatekeeperEngine.encodeDeclineDraft(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        } else if !isDemoActive {
            errorMessage = l("screener_ai.decline.ai_disabled")
        }

        let fallback = ScreenerAiGatekeeperEngine.demoPoliteDecline(
            for: candidate,
            preset: selectedPreset,
            customNote: customNote,
            targetLanguage: targetLanguage,
            localeCode: localeCode,
            markAsDemo: isDemoActive
        )
        applyDraft(fallback)
        if isDemoActive, let encoded = ScreenerAiGatekeeperEngine.encodeDeclineDraft(fallback) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
    }

    private func applyDraft(_ loaded: ScreenerPoliteDeclineDraft) {
        draft = loaded
        editedSubject = loaded.subject
        editedBody = loaded.body
    }

    private func copyReply() {
        let trimmed = editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed, forType: .string)
        toastText = l("screener_ai.decline.copied")
    }

    private func openInComposeAndOptionallyBlock() {
        let accountId = store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: editedBody,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: candidate.senderAddress,
            cc: "",
            bcc: "",
            subject: editedSubject,
            body: bodyWithSignature,
            suggestedTranslateLanguage: targetLanguage
        )
        store.lastComposeError = nil
        openWindow(id: "compose")

        if alsoScreenOut {
            Task {
                await store.applyScreenerDecision(
                    senderAddress: candidate.senderAddress,
                    displayName: candidate.resolvedDisplayName,
                    decision: .screenedOut
                )
            }
        }

        onCompletedAction()
        dismiss()
    }
}
