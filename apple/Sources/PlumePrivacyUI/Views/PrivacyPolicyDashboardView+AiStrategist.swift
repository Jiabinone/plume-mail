import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension PrivacyPolicyDashboardView {

    var effectivePostureAuditReport: SecurityAuditReport? {
        SecurityPostureAiEngine.effectiveAuditReportForDemo(report: auditReport, isDemo: isDemoActive)
    }

    var effectivePosturePolicies: [DomainTrustPolicy] {
        SecurityPostureAiEngine.effectivePoliciesForDemo(policies: policies, isDemo: isDemoActive)
    }

    @ViewBuilder
    var aiSecurityPostureSection: some View {
        SecurityPostureAiDrawerView(
            report: aiPostureReport,
            policies: effectivePosturePolicies,
            busyDomains: busyDomains,
            isExpanded: $isAiPostureExpanded,
            showBilingualSecondary: $showAiBilingualSecondary,
            isLoading: isRunningAiPosture,
            isApplyingBatch: isApplyingBatchRemediation,
            errorMessage: aiPostureError,
            isAiEnabled: store.settings.ai.enabled,
            isDemoMode: isDemoActive,
            localeCode: store.effectiveLocaleCode,
            onAnalyzeOrRefresh: { force in
                scheduleAiPostureAudit(forceRefresh: force)
            },
            onApplyPolicy: { domain, level in
                Task { await applyRecommendedPolicy(domain: domain, level: level) }
            },
            onApplyAllBlocks: {
                Task { await applyAllRecommendedBlocks() }
            },
            onOpenComplianceStudio: { domain, intent in
                openComplianceStudio(domain: domain, intent: intent)
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
            }
        )
    }

    @ViewBuilder
    var aiComplianceSheetContent: some View {
        SecurityPostureAiComplianceSheetView(
            store: store,
            auditReport: effectivePostureAuditReport,
            stats: effectiveStats,
            policies: effectivePosturePolicies,
            initialDomain: complianceInitialDomain,
            initialIntent: complianceInitialIntent,
            onOpenInCompose: { recipient, subject, body, targetLang in
                openComplianceInCompose(
                    recipient: recipient,
                    subject: subject,
                    body: body,
                    targetLanguage: targetLang
                )
            }
        )
    }

    // MARK: - Orchestration & SQLite 24h Cache

    func initializeAiPostureIfNeeded() {
        if !hasInitializedAiPostureLang {
            hasInitializedAiPostureLang = true
            aiPostureLanguage = AppLanguage.from(code: store.effectiveLocaleCode) == .zhHans ? .zhHans : .en
        }
        scheduleAiPostureAudit(forceRefresh: false)
    }

    func scheduleAiPostureAudit(forceRefresh: Bool) {
        aiPostureTask?.cancel()
        aiPostureTask = Task {
            await runAiPostureAudit(forceRefresh: forceRefresh)
        }
    }

    func runAiPostureAudit(forceRefresh: Bool) async {
        let locale = store.effectiveLocaleCode
        let auditInput = effectivePostureAuditReport
        let policiesInput = effectivePosturePolicies
        let statsInput = effectiveStats
        let outLang = aiPostureLanguage

        isRunningAiPosture = true
        aiPostureError = nil
        defer { isRunningAiPosture = false }

        let cacheKey = SecurityPostureAiEngine.postureCacheKey(
            report: auditInput,
            stats: statsInput,
            policies: policiesInput,
            outputLanguage: outLang
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SecurityPostureAiEngine.decodePostureEnvelope(from: cachedJson),
           !(store.settings.ai.enabled && !isDemoActive && cached.isHeuristicFallback)
        {
            aiPostureReport = cached
            return
        }

        if isDemoActive && !store.settings.ai.enabled {
            aiPostureReport = SecurityPostureAiEngine.heuristicAudit(
                report: auditInput,
                stats: statsInput,
                policies: policiesInput,
                outputLanguage: outLang,
                localeCode: locale,
                isDemo: true
            )
            return
        }

        if !store.settings.ai.enabled {
            aiPostureReport = SecurityPostureAiEngine.heuristicAudit(
                report: auditInput,
                stats: statsInput,
                policies: policiesInput,
                outputLanguage: outLang,
                localeCode: locale,
                isDemo: false
            )
            return
        }

        let instruction = SecurityPostureAiEngine.buildAuditInstruction(
            report: auditInput,
            stats: statsInput,
            policies: policiesInput,
            outputLanguage: outLang,
            includeSecondaryBilingual: true
        )

        do {
            let rawText: String
            if let anchorId = resolvePostureAnchorMessageId(from: auditInput) {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: instruction,
                    outputLanguage: outLang.aiLanguageCode
                )
                rawText = res.body
            } else {
                let res = try await store.client.aiCompleteText(
                    system: "Mailbox Security Posture Analysis",
                    prompt: instruction,
                    scenario: "analysis",
                    outputLanguage: outLang.aiLanguageCode,
                    responseFormat: "json"
                )
                rawText = res.text
            }
            guard !Task.isCancelled else { return }

            let parsed = SecurityPostureAiEngine.parsePostureReport(
                rawText: rawText,
                report: auditInput,
                stats: statsInput,
                policies: policiesInput,
                outputLanguage: outLang,
                localeCode: locale
            )
            aiPostureReport = parsed
            if let encoded = SecurityPostureAiEngine.encodePostureEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                aiPostureReport = SecurityPostureAiEngine.heuristicAudit(
                    report: auditInput,
                    stats: statsInput,
                    policies: policiesInput,
                    outputLanguage: outLang,
                    localeCode: locale,
                    isDemo: true
                )
            } else {
                aiPostureError = error.localizedDescription
                aiPostureReport = SecurityPostureAiEngine.heuristicAudit(
                    report: auditInput,
                    stats: statsInput,
                    policies: policiesInput,
                    outputLanguage: outLang,
                    localeCode: locale,
                    isDemo: false
                )
            }
        }
    }

    // MARK: - Domain Remediation & Compose Handoff

    func applyRecommendedPolicy(domain: String, level: DomainTrustLevel) async {
        await applyAuditRemediation(domain: domain, level: level)
        scheduleAiPostureAudit(forceRefresh: false)
    }

    func applyAllRecommendedBlocks() async {
        guard !isApplyingBatchRemediation, let recs = aiPostureReport?.recommendations else { return }
        let pendingBlocks = recs.filter { rec in
            guard rec.recommendedLevel == .blocked else { return false }
            let existing = effectivePosturePolicies.first { $0.domain.caseInsensitiveCompare(rec.domain) == .orderedSame }
            return existing?.level != .blocked
        }
        guard !pendingBlocks.isEmpty else { return }
        isApplyingBatchRemediation = true
        defer { isApplyingBatchRemediation = false }

        for item in pendingBlocks {
            await applyAuditRemediation(domain: item.domain, level: .blocked)
        }
        scheduleAiPostureAudit(forceRefresh: false)
    }

    func openComplianceStudio(domain: String?, intent: SecurityComplianceIntent) {
        complianceInitialDomain = domain
        complianceInitialIntent = intent
        showAiComplianceSheet = true
    }

    func openComplianceInCompose(
        recipient: String,
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage
    ) {
        store.prepareNewCompose()
        let cleanRecipient = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanRecipient.isEmpty {
            store.composeState.to = cleanRecipient
        }
        store.composeState.subject = subject
        store.composeState.body = body + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
        store.composeState.suggestedTranslateLanguage = targetLanguage
        showAiComplianceSheet = false
        openWindow(id: "compose")
    }

    private func resolvePostureAnchorMessageId(from report: SecurityAuditReport?) -> String? {
        if let findings = report?.findings {
            for f in findings {
                if let msgId = f.messageId, store.messages.contains(where: { $0.id == msgId }) {
                    return msgId
                }
            }
        }
        return store.messages.first?.id
    }
}
