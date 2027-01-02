import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension SmartSnoozePaletteView {
    var smartWakeTargetKey: String {
        let ids = controller.targetMessages.map(\.id).joined(separator: ",")
        return "\(ids)|\(localeCode)|\(store.settings.ai.enabled)"
    }

    @ViewBuilder
    var aiSmartWakeChipSection: some View {
        let isDemoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        if !controller.targetMessages.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                if isLoadingSmartWakeHint && aiSmartWakeHint == nil {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(SnoozedAiReentryL10n.string("snoozed_ai.hint.loading", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        ProgressView().controlSize(.small).scaleEffect(0.75)
                    }
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, PlumeMetrics.space2)
                    .background(palette.accentAiSoft.opacity(palette.isDark ? 0.28 : 0.38))
                } else if let hint = aiSmartWakeHint {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: hint.isDeadlineDriven ? "exclamationmark.circle.fill" : "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(hint.isDeadlineDriven ? palette.accentWarning : palette.accentAi)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(SnoozedAiReentryL10n.string("snoozed_ai.hint.badge", localeCode: localeCode))
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(palette.accentAi)
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(palette.surfaceCardElevated))

                                Text(hint.suggestedLabel)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                    .monospacedDigit()
                                    .lineLimit(1)

                                Text(
                                    SnoozedAiReentryL10n.string(
                                        hint.isDeadlineDriven ? "snoozed_ai.hint.deadline_driven" : "snoozed_ai.hint.timezone_aligned",
                                        localeCode: localeCode
                                    )
                                )
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundStyle(hint.isDeadlineDriven ? palette.accentWarning : palette.inkSecondary)
                                .lineLimit(1)

                                if hint.isDemo || isDemoActive {
                                    Text(SnoozedAiReentryL10n.string("snoozed_ai.hint.demo_tag", localeCode: localeCode))
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(palette.accentAi)
                                }
                            }

                            Text(hint.rationaleBilingual)
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: PlumeMetrics.space1)

                        PlumeIconButton(
                            systemImage: "arrow.clockwise",
                            isDisabled: isLoadingSmartWakeHint,
                            size: 22,
                            iconSize: 10,
                            helpText: SnoozedAiReentryL10n.string("snoozed_ai.hint.refresh", localeCode: localeCode),
                            accessibilityLabelText: SnoozedAiReentryL10n.string("snoozed_ai.hint.refresh", localeCode: localeCode)
                        ) {
                            triggerSmartWakeHint(forceRefresh: true)
                        }

                        Button {
                            controller.applySnooze(until: hint.suggestedDate, store: store)
                        } label: {
                            Text(SnoozedAiReentryL10n.string("snoozed_ai.hint.apply", localeCode: localeCode))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.inkOnAccent)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(palette.accentAi))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, PlumeMetrics.space2)
                    .background(pillShape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.36 : 0.48)))
                    .overlay(
                        pillShape.strokeBorder(
                            palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22),
                            lineWidth: 1
                        )
                    )
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, PlumeMetrics.space2 - 1)
                }
            }
        }
    }

    func triggerSmartWakeHint(forceRefresh: Bool) {
        smartWakeHintTask?.cancel()
        smartWakeHintTask = Task { @MainActor in
            await loadSmartWakeHint(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    private func loadSmartWakeHint(forceRefresh: Bool) async {
        let targets = controller.targetMessages
        guard !targets.isEmpty else {
            aiSmartWakeHint = nil
            return
        }

        isLoadingSmartWakeHint = true
        defer { isLoadingSmartWakeHint = false }

        let isDemoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let isAiLive = !isDemoActive && store.settings.ai.enabled

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = SnoozedAiReentryEngine.hintCacheKey(
            messages: targets,
            localeCode: localeCode,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SnoozedAiReentryEngine.decodeEnvelope(cachedJson, as: SnoozedAiSmartWakeHint.self) {
            guard !Task.isCancelled else { return }
            aiSmartWakeHint = cached
            return
        }

        var bodiesById: [String: String] = [:]
        if let selected = store.selectedDetail {
            bodiesById[selected.summary.id] = selected.textBody
        }
        if isAiLive, let first = targets.first, bodiesById[first.id] == nil {
            if let detail = try? await store.client.readMessage(id: first.id, allowRemote: false) {
                bodiesById[first.id] = detail.textBody
            }
            guard !Task.isCancelled else { return }
        }

        if isAiLive, let anchorId = targets.first?.id {
            let prompt = SnoozedAiReentryEngine.buildSmartWakeHintPrompt(
                messages: targets,
                bodiesById: bodiesById,
                uiLocale: localeCode,
                glossaryEntries: glossaryEntries
            )
            let targetLang = SnoozedAiReentryEngine.nativeUiLanguage(for: localeCode)
            let glossaryParams = SnoozedAiReentryEngine.glossaryParams(from: glossaryEntries)
            if let rawText = await fetchSmartWakeHintRaw(
                anchorId: anchorId,
                subject: targets.first?.subject ?? "Smart Wake Hint",
                prompt: prompt,
                targetLanguage: targetLang.aiLanguageCode,
                glossaryParams: glossaryParams
            ), !Task.isCancelled {
                let parsed = SnoozedAiReentryEngine.parseSmartWakeHintResponse(
                    rawText: rawText,
                    messages: targets,
                    bodiesById: bodiesById,
                    localeCode: localeCode
                )
                aiSmartWakeHint = parsed
                if let encoded = SnoozedAiReentryEngine.encodeEnvelope(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }
        }

        guard !Task.isCancelled else { return }
        aiSmartWakeHint = SnoozedAiReentryEngine.buildSmartWakeHintLocal(
            messages: targets,
            bodiesById: bodiesById,
            localeCode: localeCode,
            isDemo: isDemoActive
        )
    }

    private func fetchSmartWakeHintRaw(
        anchorId: String,
        subject: String,
        prompt: String,
        targetLanguage: String,
        glossaryParams: [TranslationGlossaryParam]
    ) async -> String? {
        if let res = try? await store.client.aiDraftReply(
            messageId: anchorId,
            instruction: prompt,
            outputLanguage: targetLanguage
        ) {
            return res.body
        }
        if let completed = try? await store.client.aiCompleteText(
            system: subject.isEmpty ? "Smart Wake Hint" : subject,
            prompt: prompt,
            scenario: "analysis",
            outputLanguage: targetLanguage,
            responseFormat: "json",
            glossary: glossaryParams
        ) {
            return completed.text
        }
        return nil
    }
}
