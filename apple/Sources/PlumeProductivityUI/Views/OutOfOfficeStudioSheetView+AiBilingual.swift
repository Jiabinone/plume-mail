import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension OutOfOfficeStudioSheetView {
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private func aiText(_ key: String) -> String {
        OutOfOfficeAiL10n.string(key, localeCode: locale)
    }

    private func aiFormat(_ key: String, _ args: CVarArg...) -> String {
        let isZh = locale.lowercased().hasPrefix("zh")
        return String(format: aiText(key), locale: Locale(identifier: isZh ? "zh_Hans" : "en"), arguments: args)
    }

    private var currentAiRequest: OutOfOfficeAiRequest {
        OutOfOfficeAiRequest(
            scenario: aiScenario,
            tone: aiTone,
            primaryLanguage: aiPrimaryLang,
            secondaryLanguage: aiSecondaryLang,
            layoutMode: aiLayoutMode,
            senderName: selectedAccount?.displayName ?? "",
            startDate: useStartDate ? startDate : nil,
            endDate: useEndDate ? endDate : nil,
            delegateName: aiDelegateName,
            delegateEmail: aiDelegateEmail,
            emergencyContact: aiEmergencyContact,
            extraNote: aiExtraNote
        )
    }

    var aiBilingualWorkspaceContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                if !isAiLive && !isDemoActive {
                    aiDisabledNoticeCard
                }

                scenarioAndToneCard
                languagesAndLayoutCard
                handoffAndContextCard
                aiActionToolbar

                if let aiError {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11.5))
                        Text(aiError)
                            .plumeFont(PlumeTypography.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, PlumeMetrics.space2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }

                if let aiResult {
                    OutOfOfficeAiPreviewCardView(
                        result: aiResult,
                        isFromCache: aiResultFromCache,
                        localeCode: locale,
                        onApplyBilingual: { applyBilingualResult(aiResult) },
                        onApplyPrimaryOnly: { applyPrimaryOnlyResult(aiResult) },
                        onCopyCombined: { copyCombinedResult(aiResult) }
                    )
                } else {
                    aiEmptyStateCard
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var aiDisabledNoticeCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 2) {
                    Text(aiText("ooo.ai.disabled.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(aiText("ooo.ai.disabled.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: PlumeMetrics.space2)
                Button(aiText("ooo.ai.disabled.open_settings")) {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
    }

    private var scenarioAndToneCard: some View {
        SettingsSectionCard(title: aiText("ooo.ai.section.studio")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(aiText("ooo.ai.scenario.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(OutOfOfficeAiScenario.allCases) { scenario in
                            let selected = aiScenario == scenario
                            chipButton(
                                title: scenario.title(localeCode: locale),
                                systemImage: scenario.systemImage,
                                isSelected: selected,
                                tint: palette.accentPrimary,
                                soft: palette.accentPrimarySoft
                            ) {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    aiScenario = scenario
                                }
                            }
                        }
                    }
                }
            }

            SettingsRowDivider()

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(aiText("ooo.ai.tone.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(OutOfOfficeAiTone.allCases) { tone in
                            let selected = aiTone == tone
                            chipButton(
                                title: tone.title(localeCode: locale),
                                systemImage: tone.systemImage,
                                isSelected: selected,
                                tint: palette.accentAi,
                                soft: palette.accentAiSoft
                            ) {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    aiTone = tone
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private var languagesAndLayoutCard: some View {
        SettingsSectionCard(title: aiText("ooo.ai.section.context")) {
            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(aiText("ooo.ai.lang.primary"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $aiPrimaryLang) {
                        ForEach(OutOfOfficeAiLanguage.allCases) { lang in
                            Text(lang.localizedName(localeCode: locale)).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .onChange(of: aiPrimaryLang) { _, newPrimary in
                        if aiSecondaryLang == newPrimary {
                            aiSecondaryLang = OutOfOfficeAiLanguage.defaultSecondary(for: newPrimary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text(aiText("ooo.ai.lang.secondary"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: Binding(
                        get: { aiSecondaryLang },
                        set: { newValue in
                            aiSecondaryLang = newValue
                            if newValue == nil {
                                aiLayoutMode = .primaryOnly
                            } else if aiLayoutMode == .primaryOnly {
                                aiLayoutMode = .stackedBilingual
                            }
                        }
                    )) {
                        Text(aiText("ooo.ai.lang.secondary_none")).tag(Optional<OutOfOfficeAiLanguage>.none)
                        ForEach(OutOfOfficeAiLanguage.allCases.filter { $0 != aiPrimaryLang }) { lang in
                            Text(lang.localizedName(localeCode: locale)).tag(Optional(lang))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space3) {
                Text(aiText("ooo.ai.layout.label"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: PlumeMetrics.space2)
                HStack(spacing: 6) {
                    ForEach(OutOfOfficeAiLayoutMode.allCases) { mode in
                        let selected = aiLayoutMode == mode
                        chipButton(
                            title: mode.title(localeCode: locale),
                            systemImage: mode == .stackedBilingual ? "rectangle.split.1x2" : "doc.plaintext",
                            isSelected: selected,
                            tint: palette.accentPrimary,
                            soft: palette.accentPrimarySoft
                        ) {
                            aiLayoutMode = mode
                            if mode == .stackedBilingual && (aiSecondaryLang == nil || aiSecondaryLang == aiPrimaryLang) {
                                aiSecondaryLang = OutOfOfficeAiLanguage.defaultSecondary(for: aiPrimaryLang)
                            }
                        }
                    }
                }
            }

            SettingsRowDivider()

            HStack(spacing: 6) {
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                if let summary = OutOfOfficeAiEngine.scheduleSummary(
                    startDate: useStartDate ? startDate : nil,
                    endDate: useEndDate ? endDate : nil,
                    localeCode: locale
                ) {
                    Text(aiFormat("ooo.ai.field.schedule_active", summary))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                } else {
                    Text(aiText("ooo.ai.field.schedule_none"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
        }
    }

    private var handoffAndContextCard: some View {
        SettingsSectionCard(title: aiText("ooo.ai.section.handoff")) {
            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(aiText("ooo.ai.field.delegate_name"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    SettingsInputField(
                        placeholder: aiText("ooo.ai.field.delegate_name_placeholder"),
                        text: $aiDelegateName,
                        commitOnBlur: false
                    )
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(aiText("ooo.ai.field.delegate_email"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    SettingsInputField(
                        placeholder: aiText("ooo.ai.field.delegate_email_placeholder"),
                        text: $aiDelegateEmail,
                        commitOnBlur: false
                    )
                }
            }

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(aiText("ooo.ai.field.emergency_contact"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    SettingsInputField(
                        placeholder: aiText("ooo.ai.field.emergency_contact_placeholder"),
                        text: $aiEmergencyContact,
                        commitOnBlur: false
                    )
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(aiText("ooo.ai.field.extra_note"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    SettingsInputField(
                        placeholder: aiText("ooo.ai.field.extra_note_placeholder"),
                        text: $aiExtraNote,
                        commitOnBlur: false
                    )
                }
            }
        }
    }

    private var aiActionToolbar: some View {
        let canExecuteAi = isAiLive || isDemoActive
        let hasDraftToTranslate = !draft.bodyTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                Task { await runGenerateBilingual(forceRefresh: aiResult != nil) }
            } label: {
                HStack(spacing: 6) {
                    if isGeneratingAi {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(isGeneratingAi
                        ? aiText("ooo.ai.action.generating")
                        : aiText(aiResult == nil ? "ooo.ai.action.generate" : "ooo.ai.action.regenerate"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .disabled(isGeneratingAi || !canExecuteAi || selectedAccount == nil)

            Button {
                Task { await runTranslateCurrentDraft() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "character.book.closed")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(aiText("ooo.ai.action.translate_draft"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .disabled(isGeneratingAi || !canExecuteAi || !hasDraftToTranslate || selectedAccount == nil)

            Spacer(minLength: 0)
        }
    }

    private var aiEmptyStateCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "globe.badge.chevron.backward")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 3) {
                    Text(aiText("ooo.ai.empty.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(aiText("ooo.ai.empty.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func chipButton(
        title: String,
        systemImage: String,
        isSelected: Bool,
        tint: Color,
        soft: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? tint : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(isSelected ? soft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isSelected ? tint.opacity(palette.isDark ? 0.36 : 0.24) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - AI Execution & Cache

    private func runGenerateBilingual(forceRefresh: Bool) async {
        guard let account = selectedAccount else { return }
        let request = currentAiRequest
        let cacheKey = OutOfOfficeAiEngine.cacheKey(accountId: account.id, request: request, mode: "generate")
        aiError = nil

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = OutOfOfficeAiEngine.decodeCache(cachedJson) {
            aiResult = cached
            aiResultFromCache = true
            return
        }

        isGeneratingAi = true
        defer { isGeneratingAi = false }

        if isAiLive {
            do {
                let generated: OutOfOfficeAiDraftResult
                if let anchorId = store.selectedMessageId ?? store.messages.first?.id {
                    let instruction = OutOfOfficeAiEngine.buildGenerateInstruction(request: request)
                    let reply = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: instruction,
                        outputLanguage: request.primaryLanguage.rawValue
                    )
                    generated = OutOfOfficeAiEngine.parseGenerateResponse(
                        reply.body,
                        request: request,
                        localeCode: locale
                    )
                } else {
                    generated = try await generateViaTranslationPipeline(request: request)
                }

                aiResult = generated
                aiResultFromCache = false
                if let encoded = OutOfOfficeAiEngine.encodeCache(generated) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                aiError = aiFormat("ooo.ai.error.generate_failed", error.localizedDescription)
            }
        } else if isDemoActive {
            let demo = OutOfOfficeAiEngine.demoGenerate(request: request, localeCode: locale)
            aiResult = demo
            aiResultFromCache = false
            if let encoded = OutOfOfficeAiEngine.encodeCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        }
    }

    private func generateViaTranslationPipeline(request: OutOfOfficeAiRequest) async throws -> OutOfOfficeAiDraftResult {
        let scaffold = OutOfOfficeAiEngine.buildScaffoldDraft(request: request, localeCode: locale)
        if let secondary = request.effectiveSecondaryLanguage {
            let translated = try await store.client.aiTranslateText(
                subject: scaffold.subjectPrefix,
                body: scaffold.body,
                targetLanguage: secondary.promptLanguageName
            )
            return OutOfOfficeAiEngine.buildResultFromTranslatedDraft(
                originalSubject: scaffold.subjectPrefix,
                originalBody: scaffold.body,
                translatedSubject: translated.translatedSubject,
                translatedBody: translated.translatedBody,
                primaryLang: request.primaryLanguage,
                secondaryLang: secondary,
                request: request,
                localeCode: locale,
                isDemoFallback: false
            )
        }

        let polished = try await store.client.aiTranslateText(
            subject: scaffold.subjectPrefix,
            body: scaffold.body,
            targetLanguage: request.primaryLanguage.promptLanguageName
        )
        return OutOfOfficeAiEngine.buildResultFromTranslatedDraft(
            originalSubject: polished.translatedSubject.isEmpty ? scaffold.subjectPrefix : polished.translatedSubject,
            originalBody: polished.translatedBody.isEmpty ? scaffold.body : polished.translatedBody,
            translatedSubject: "",
            translatedBody: "",
            primaryLang: request.primaryLanguage,
            secondaryLang: nil,
            request: request,
            localeCode: locale,
            isDemoFallback: false
        )
    }

    private func runTranslateCurrentDraft() async {
        guard let account = selectedAccount else { return }
        let body = draft.bodyTemplate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else {
            aiError = aiText("ooo.ai.error.empty_draft_to_translate")
            return
        }
        guard aiLayoutMode == .stackedBilingual,
              let targetLang = aiSecondaryLang,
              targetLang != aiPrimaryLang else {
            aiError = aiText("ooo.ai.error.no_secondary_language")
            return
        }

        let request = currentAiRequest
        let cacheKey = OutOfOfficeAiEngine.translateCacheKey(
            accountId: account.id,
            subject: draft.subjectPrefix,
            body: body,
            request: request
        )
        aiError = nil

        if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = OutOfOfficeAiEngine.decodeCache(cachedJson) {
            aiResult = cached
            aiResultFromCache = true
            return
        }

        isGeneratingAi = true
        defer { isGeneratingAi = false }

        if isAiLive {
            do {
                let translated = try await store.client.aiTranslateText(
                    subject: draft.subjectPrefix,
                    body: body,
                    targetLanguage: targetLang.promptLanguageName
                )
                let built = OutOfOfficeAiEngine.buildResultFromTranslatedDraft(
                    originalSubject: draft.subjectPrefix,
                    originalBody: body,
                    translatedSubject: translated.translatedSubject,
                    translatedBody: translated.translatedBody,
                    primaryLang: aiPrimaryLang,
                    secondaryLang: targetLang,
                    request: request,
                    localeCode: locale,
                    isDemoFallback: false
                )
                aiResult = built
                aiResultFromCache = false
                if let encoded = OutOfOfficeAiEngine.encodeCache(built) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                aiError = aiFormat("ooo.ai.error.generate_failed", error.localizedDescription)
            }
        } else if isDemoActive {
            let demo = OutOfOfficeAiEngine.demoTranslateCurrentDraft(
                originalSubject: draft.subjectPrefix,
                originalBody: body,
                primaryLang: aiPrimaryLang,
                secondaryLang: targetLang,
                request: request,
                localeCode: locale
            )
            aiResult = demo
            aiResultFromCache = false
        }
    }

    // MARK: - Apply & Copy Handlers

    private func applyBilingualResult(_ result: OutOfOfficeAiDraftResult) {
        draft.subjectPrefix = result.combinedSubjectPrefix
        draft.bodyTemplate = result.combinedBody
        store.showActionToast(aiText("ooo.ai.toast.applied_bilingual"))
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            activeTab = .settings
        }
    }

    private func applyPrimaryOnlyResult(_ result: OutOfOfficeAiDraftResult) {
        draft.subjectPrefix = result.primarySubjectPrefix
        draft.bodyTemplate = result.primaryBody
        store.showActionToast(aiText("ooo.ai.toast.applied_primary"))
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            activeTab = .settings
        }
    }

    private func copyCombinedResult(_ result: OutOfOfficeAiDraftResult) {
        let text = "\(result.combinedSubjectPrefix)\n\n\(result.combinedBody)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        store.showActionToast(aiText("ooo.ai.toast.copied"))
    }
}
