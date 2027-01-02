import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Extension wiring the AI Privacy & Localization Guard drawer, 1-click rule hardening,
/// NL compiled rule creation/updating, and AI orchestration for `WebhookNotifierStudioSheetView`.
extension WebhookNotifierStudioSheetView {
    var aiArchitectHeaderButton: some View {
        Button {
            showAiArchitectSheet = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(WebhookAiArchitectL10n.string("webhook.ai.header_button", localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(palette.accentAiSoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.38 : 0.24),
                    lineWidth: 1
                )
            )
            .fixedSize(horizontal: true, vertical: false)
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    func webhookAiAuditorDrawer(rule: WebhookRule) -> some View {
        let sample = WebhookNotifierEngine.sampleEvent(for: previewEventKind)
        let report = WebhookAiArchitectEngine.auditRule(
            rule,
            sampleText: sample.snippet,
            localeCode: locale,
            isDemo: isDemoActive
        )
        return WebhookAiAuditorDrawerView(
            report: report,
            localeCode: locale,
            onAutoHarden: {
                applyHardenedRule(rule)
            },
            onOpenStudio: {
                showAiArchitectSheet = true
            }
        )
    }

    var webhookAiArchitectSheet: some View {
        WebhookAiArchitectSheetView(
            store: store,
            webhookStore: webhookStore,
            selectedRule: selectedRule,
            onApplyDraft: { draft, updateExisting in
                applyCompiledDraft(draft, updateExisting: updateExisting)
            },
            onHardenRule: { rule in
                applyHardenedRule(rule)
            },
            onOpenAiSettings: {
                showAiArchitectSheet = false
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        )
    }

    func applyHardenedRule(_ rule: WebhookRule) {
        let hardened = WebhookAiArchitectEngine.applyPrivacyHardening(to: rule)
        webhookStore.upsertRule(hardened)
        selectedRuleId = hardened.id
    }

    func applyCompiledDraft(_ draft: WebhookAiCompiledRuleDraft, updateExisting: Bool) {
        let target = updateExisting ? selectedRule : nil
        let compiled = WebhookAiArchitectEngine.applyCompiledDraft(draft, to: target)
        webhookStore.upsertRule(compiled)
        selectedRuleId = compiled.id
    }
}

/// Shared AI compilation and SQLite-cached bilingual alert localization orchestrator
/// used by `WebhookAiArchitectSheetView`.
enum WebhookAiArchitectCoordinator {
    @MainActor
    static func compileDraft(
        prompt: String,
        store: AppStore,
        locale: String,
        isDemo: Bool
    ) async -> WebhookAiCompiledRuleDraft {
        let localDraft = WebhookAiArchitectEngine.compileDraftLocally(
            prompt: prompt,
            localeCode: locale,
            isDemo: isDemo || !store.settings.ai.enabled
        )
        guard !isDemo && store.settings.ai.enabled else {
            return localDraft
        }
        let targetLang = WebhookAiAlertLanguage.from(localeCode: locale).translationTarget.aiLanguageCode
        do {
            let res = try await store.client.aiTranslateText(
                subject: localDraft.ruleName,
                body: localDraft.bilingualSummary,
                targetLanguage: targetLang,
                tone: "concise",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            return WebhookAiArchitectEngine.mergeAiCompiledDraft(
                localDraft,
                aiTranslatedSubject: res.translatedSubject,
                aiTranslatedBody: res.translatedBody,
                localeCode: locale
            )
        } catch {
            return localDraft
        }
    }

    @MainActor
    static func localizeAlert(
        sample: WebhookAiSampleEmail,
        ruleId: String,
        channel: WebhookChannelKind,
        language: WebhookAiAlertLanguage,
        format: WebhookAiAlertFormat,
        forceRefresh: Bool,
        store: AppStore,
        locale: String,
        isDemo: Bool
    ) async throws -> WebhookAiLocalizedAlertPreview {
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        if isDemo || !store.settings.ai.enabled {
            return WebhookAiArchitectEngine.demoLocalizedPreview(
                sample: sample,
                channel: channel,
                targetLanguage: language,
                format: format,
                glossaryCount: glossaryCount,
                localeCode: locale
            )
        }

        let (scrubbedSnippet, piiCount) = WebhookAiArchitectEngine.redactSensitivePii(in: sample.snippet)
        let cacheKey = WebhookAiArchitectEngine.cacheKey(
            ruleId: ruleId,
            sampleId: sample.id,
            sampleText: "\(sample.subject)\n\(scrubbedSnippet)",
            targetLanguage: language,
            format: format,
            channel: channel,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = WebhookAiArchitectEngine.decodePreview(from: cachedJson) {
            return cached
        }

        let tr = try await store.client.aiTranslateText(
            subject: sample.subject,
            body: scrubbedSnippet,
            targetLanguage: language.translationTarget.aiLanguageCode,
            tone: "professional",
            glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
        )
        let headline = tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? sample.subject
            : tr.translatedSubject
        let body = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? scrubbedSnippet
            : tr.translatedBody
        let sourceLang = WebhookAiArchitectEngine.detectedSourceLanguageLabel(
            for: "\(sample.subject)\n\(sample.snippet)",
            localeCode: locale
        )
        let senderLabel = "\(sample.senderName) <\(sample.senderAddress)>"
        let json = WebhookAiArchitectEngine.renderChannelPayloadJson(
            channel: channel,
            headline: headline,
            body: body,
            originalSubject: sample.subject,
            sender: senderLabel,
            redactedPiiCount: piiCount,
            format: format,
            targetLanguage: language
        )
        let preview = WebhookAiLocalizedAlertPreview(
            channel: channel,
            targetLanguage: language,
            format: format,
            sourceLanguage: sourceLang,
            localizedHeadline: headline,
            localizedBody: body,
            originalSubject: sample.subject,
            senderLabel: senderLabel,
            redactedPiiCount: piiCount,
            renderedPayloadJson: json,
            glossaryAppliedCount: glossaryCount,
            usedLiveAi: true,
            fromCache: false,
            isDemo: false
        )
        if let encoded = WebhookAiArchitectEngine.encodePreview(preview) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
        return preview
    }
}
