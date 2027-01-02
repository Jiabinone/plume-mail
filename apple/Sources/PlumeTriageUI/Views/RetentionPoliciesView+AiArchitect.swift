import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension RetentionPoliciesView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func aiText(_ key: String) -> String {
        RetentionAiArchitectL10n.string(key, localeCode: locale)
    }

    var retentionAiHeaderButtons: some View {
        HStack(spacing: 6) {
            Button {
                toggleAiAuditorDrawer()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiText("retention_ai.entry.auditor_toggle"))
                        .lineLimit(1)
                }
                .foregroundStyle(showAiAuditorDrawer ? palette.inkOnAccent : palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showAiAuditorDrawer ? .primary : .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiText("retention_ai.entry.auditor_help"))

            Button {
                aiSheetInitialTab = .compiler
                showAiArchitectSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiText("retention_ai.entry.studio_button"))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .help(aiText("retention_ai.entry.studio_help"))
        }
    }

    var retentionAiAuditorDrawerSection: some View {
        RetentionAiAuditorDrawerView(
            localeCode: locale,
            policiesCount: effectivePoliciesForAudit.count,
            isDemoActive: isDemoActive,
            isAiEnabled: store.settings.ai.enabled,
            report: aiAuditReport,
            isLoading: isRunningAiAudit,
            errorMessage: aiAuditError,
            patchingFindingId: patchingFindingId,
            onRefresh: { scheduleAiAudit(forceRefresh: true) },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    showAiAuditorDrawer = false
                }
            },
            onOpenStudio: {
                aiSheetInitialTab = (aiAuditReport?.findings.contains(where: { $0.severity != .safe }) == true)
                    ? .auditor
                    : .compiler
                showAiArchitectSheet = true
            },
            onApplyPatch: { finding, patch in
                Task { await applySafePatch(finding: finding, patch: patch) }
            },
            onOpenAiSettings: {
                openAiSettingsFromRetention()
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    var retentionAiArchitectSheetContent: some View {
        RetentionAiArchitectSheetView(
            store: store,
            controller: controller,
            localeCode: locale,
            isDemoActive: isDemoActive,
            initialTab: aiSheetInitialTab,
            initialAuditReport: aiAuditReport,
            onAuditUpdated: { updated in
                aiAuditReport = updated
            },
            onApplyPatch: { finding, patch in
                await applySafePatch(finding: finding, patch: patch)
            },
            onSaveCompiledPolicy: { policy in
                await saveCompiledPolicy(policy)
            },
            onOpenAiSettings: {
                openAiSettingsFromRetention()
            }
        )
    }

    var effectivePoliciesForAudit: [RetentionPolicy] {
        if controller.policies.isEmpty && isDemoActive {
            return RetentionAiArchitectEngine.demoSamplePolicies(localeCode: locale)
        }
        return controller.policies
    }

    func toggleAiAuditorDrawer() {
        let opening = !showAiAuditorDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiAuditorDrawer = opening
        }
        if opening {
            scheduleAiAudit(forceRefresh: false)
        }
    }

    func scheduleAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runRetentionAiAudit(forceRefresh: forceRefresh)
        }
    }

    func runRetentionAiAudit(forceRefresh: Bool) async {
        aiAuditError = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
        let policies = effectivePoliciesForAudit
        let local = RetentionAiArchitectEngine.auditLocally(
            policies: policies,
            localeCode: locale,
            isDemoFallback: isDemoActive
        )
        aiAuditReport = local

        guard !isDemoActive, store.settings.ai.enabled, !policies.isEmpty else {
            return
        }

        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let cacheKey = RetentionAiArchitectEngine.auditCacheKey(
            policies: policies,
            glossaryFingerprint: glossaryFp,
            outputLocale: locale
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = RetentionAiArchitectEngine.decodeCache(RetentionAiAuditReport.self, from: cachedJson) {
            cached.fromCache = true
            aiAuditReport = cached
            return
        }

        guard !Task.isCancelled else { return }
        isRunningAiAudit = true
        defer { isRunningAiAudit = false }

        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let prompt = RetentionAiArchitectEngine.buildAuditPrompt(
            policies: policies,
            localReport: local,
            glossary: glossaryParams,
            outputLocale: locale
        )
        let targetLang = RetentionAiArchitectL10n.isChineseLocale(locale) ? "zh-CN" : "en"

        do {
            let res = try await store.client.aiCompleteText(
                system: "Plume Retention Governance Audit",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: targetLang,
                responseFormat: "json",
                glossary: glossaryParams
            )
            guard !Task.isCancelled else { return }
            if let enhanced = RetentionAiArchitectEngine.parseAuditEnhancement(
                res.text,
                baseReport: local
            ) {
                aiAuditReport = enhanced
                if let encoded = RetentionAiArchitectEngine.encodeCache(enhanced) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiAuditError = error.localizedDescription
        }
    }

    func applySafePatch(finding: RetentionAiRiskFinding, patch: RetentionAiPatchAction) async -> Bool {
        guard patchingFindingId == nil else { return false }
        patchingFindingId = finding.id
        defer { patchingFindingId = nil }

        let sourceList = effectivePoliciesForAudit
        guard let target = sourceList.first(where: { $0.id == finding.policyId }) else {
            return false
        }
        let hardened = patch.apply(to: target)

        let ok: Bool
        if store.isConnected {
            ok = await controller.savePolicy(hardened, store: store)
        } else if isDemoActive {
            if controller.policies.isEmpty {
                controller.policies = sourceList
            }
            if let idx = controller.policies.firstIndex(where: { $0.id == hardened.id }) {
                controller.policies[idx] = hardened
            }
            controller.statusMessage = RetentionAiArchitectL10n.format(
                "retention_ai.drawer.patch_applied_toast",
                localeCode: locale,
                hardened.localizedDisplayName(localeCode: locale)
            )
            ok = true
        } else {
            ok = false
        }

        if ok {
            aiAuditReport = RetentionAiArchitectEngine.auditLocally(
                policies: effectivePoliciesForAudit,
                localeCode: locale,
                isDemoFallback: isDemoActive
            )
        }
        return ok
    }

    func saveCompiledPolicy(_ policy: RetentionPolicy) async -> Bool {
        if store.isConnected {
            let ok = await controller.savePolicy(policy, store: store)
            if ok {
                aiAuditReport = RetentionAiArchitectEngine.auditLocally(
                    policies: effectivePoliciesForAudit,
                    localeCode: locale,
                    isDemoFallback: isDemoActive
                )
            }
            return ok
        }
        if isDemoActive {
            var copy = policy
            if copy.id.isEmpty {
                copy.id = "demo-retention-\(UUID().uuidString.prefix(8))"
            }
            if controller.policies.isEmpty {
                controller.policies = effectivePoliciesForAudit
            }
            controller.policies.append(copy)
            controller.statusMessage = RetentionL10n.format(
                "retention.toast.saved",
                localeCode: locale,
                copy.localizedDisplayName(localeCode: locale)
            )
            aiAuditReport = RetentionAiArchitectEngine.auditLocally(
                policies: effectivePoliciesForAudit,
                localeCode: locale,
                isDemoFallback: isDemoActive
            )
            return true
        }
        return false
    }

    func openAiSettingsFromRetention() {
        showAiArchitectSheet = false
        store.selectedSettingsTab = .ai
        openSettings()
    }

    // MARK: - Extracted Shared Helpers (Keeps RetentionPoliciesView.swift < 770 lines)

    var emptyState: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "clock.arrow.trianglehead.counterclockwise.rotate.90")
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(palette.accentPrimary)
            Text(t("retention.empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(t("retention.empty.desc"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PlumeMetrics.space3)
    }

    func feedbackStrip(
        text: String,
        icon: String,
        tint: Color,
        background: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }
}
