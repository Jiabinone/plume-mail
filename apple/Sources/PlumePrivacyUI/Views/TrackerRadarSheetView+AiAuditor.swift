import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension TrackerRadarSheetView {
    // MARK: - Header Actions & Drawer Slot

    var aiHeaderButtons: some View {
        HStack(spacing: 6) {
            Button {
                toggleAiAuditorDrawer()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiL("tracker_ai.header.auditor_button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(showAiAuditorDrawer ? .semibold : .medium)
                        .lineLimit(1)
                }
                .foregroundStyle(showAiAuditorDrawer ? palette.accentAi : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(showAiAuditorDrawer ? palette.accentAiSoft : palette.surfaceCard)
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(
                                    showAiAuditorDrawer ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .fixedSize(horizontal: true, vertical: false)
            .help(aiL("tracker_ai.header.auditor_help"))

            Button {
                openOptOutStudio(for: nil)
            } label: {
                HStack(spacing: 4.5) {
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(aiL("tracker_ai.header.optout_button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report.hosts.isEmpty)
            .fixedSize(horizontal: true, vertical: false)
            .help(aiL("tracker_ai.header.optout_help"))
        }
    }

    @ViewBuilder
    var aiAuditorDrawerSlot: some View {
        if showAiAuditorDrawer {
            TrackerRadarAiAuditorDrawerView(
                auditReport: aiAuditReport,
                radarReport: report,
                busyDomains: busyDomains,
                isLoading: isRunningAiAudit,
                errorMessage: aiAuditError,
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                targetLanguage: $aiTargetLanguage,
                showBilingualSummary: $showBilingualSummary,
                onChangeLanguage: { _ in
                    scheduleAiAudit(forceRefresh: false)
                },
                onToggleBilingual: {
                    if isAiLive && !isDemoActive {
                        scheduleAiAudit(forceRefresh: true)
                    } else {
                        scheduleAiAudit(forceRefresh: false)
                    }
                },
                onRefresh: {
                    scheduleAiAudit(forceRefresh: true)
                },
                onCopyBrief: {
                    copyAiAuditBrief()
                },
                onApplyPolicy: { rec in
                    Task { await applyRecommendedPolicy(rec) }
                },
                onApplyAllHighRiskBlocks: {
                    Task { await applyAllHighRiskBlocks() }
                },
                onDraftOptOut: { rec in
                    openOptOutStudio(for: target(for: rec))
                },
                onOpenSettings: {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAiAuditorDrawer = false
                    }
                }
            )
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.top, PlumeMetrics.space3)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    func optOutSheetContent(for target: TrackerRadarOptOutTarget) -> some View {
        TrackerRadarAiOptOutSheetView(
            store: store,
            report: report,
            initialTarget: target,
            anchorMessageId: resolveAuditAnchorMessageId(),
            onOpenInCompose: { recipient, subject, body, lang in
                openOptOutInCompose(
                    recipient: recipient,
                    subject: subject,
                    body: body,
                    targetLanguage: lang
                )
            }
        )
    }

    // MARK: - Lifecycle & Orchestration

    var isDemoActive: Bool {
        report.isDemoSample || store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var isAiLive: Bool {
        store.settings.ai.enabled
    }

    func initializeAiAuditor() {
        if !hasInitializedAiAuditor {
            hasInitializedAiAuditor = true
            let preferred = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            if preferred.isEmpty {
                aiTargetLanguage = TrackerRadarAiEngine.defaultTargetLanguage(for: localeCode)
            } else {
                aiTargetLanguage = TranslationTargetLanguage.from(code: preferred)
            }
        }
        Task { await hydrateCachedAiAuditIfPresent() }
    }

    func toggleAiAuditorDrawer() {
        let opening = !showAiAuditorDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiAuditorDrawer = opening
        }
        if opening && (aiAuditReport == nil || aiAuditReport?.targetLanguage != aiTargetLanguage) {
            scheduleAiAudit(forceRefresh: false)
        }
    }

    func scheduleAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runAiAudit(forceRefresh: forceRefresh)
        }
    }

    func hydrateCachedAiAuditIfPresent() async {
        guard !report.hosts.isEmpty else {
            aiAuditReport = nil
            return
        }
        let cacheKey = TrackerRadarAiEngine.auditCacheKey(report: report, targetLanguage: aiTargetLanguage)
        if let json = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = TrackerRadarAiEngine.decodeAuditReport(from: json),
           !(isAiLive && !isDemoActive && cached.isHeuristicFallback)
        {
            aiAuditReport = cached
        }
    }

    func runAiAudit(forceRefresh: Bool) async {
        aiAuditError = nil
        let cacheKey = TrackerRadarAiEngine.auditCacheKey(report: report, targetLanguage: aiTargetLanguage)

        if !forceRefresh,
           let json = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = TrackerRadarAiEngine.decodeAuditReport(from: json),
           !(isAiLive && !isDemoActive && cached.isHeuristicFallback)
        {
            aiAuditReport = cached
            return
        }

        if isDemoActive || !isAiLive {
            let local = TrackerRadarAiEngine.heuristicAudit(
                report: report,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode,
                includeBilingualSummary: showBilingualSummary,
                isDemo: isDemoActive
            )
            aiAuditReport = local
            if let encoded = TrackerRadarAiEngine.encodeAuditReport(local) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        isRunningAiAudit = true
        defer { isRunningAiAudit = false }

        let prompt = TrackerRadarAiEngine.buildAuditPrompt(
            report: report,
            targetLanguage: aiTargetLanguage,
            includeBilingualSummary: showBilingualSummary
        )

        do {
            let rawText: String
            if let anchorId = resolveAuditAnchorMessageId() {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: aiTargetLanguage.aiLanguageCode
                )
                rawText = res.body
            } else {
                let res = try await store.client.aiCompleteText(
                    system: "Tracker Surveillance Audit",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: aiTargetLanguage.aiLanguageCode,
                    responseFormat: "json"
                )
                rawText = res.text
            }

            guard !Task.isCancelled else { return }
            let parsed = TrackerRadarAiEngine.parseAuditResponse(
                rawText,
                report: report,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            aiAuditReport = parsed
            if let encoded = TrackerRadarAiEngine.encodeAuditReport(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiAuditError = TrackerRadarAiL10n.format(
                "tracker_ai.drawer.error_prefix",
                localeCode: localeCode,
                error.localizedDescription
            )
            aiAuditReport = TrackerRadarAiEngine.heuristicAudit(
                report: report,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode,
                includeBilingualSummary: showBilingualSummary,
                isDemo: false
            )
        }
    }

    // MARK: - Policy & Opt-Out Actions

    func applyRecommendedPolicy(_ rec: TrackerAiPolicyRecommendation) async {
        await onApplyDomainPolicy(rec.domain, rec.recommendedLevel)
        let msg = TrackerRadarL10n.format(
            "tracker_radar.feedback.policy_updated",
            localeCode: localeCode,
            rec.recommendedLevel.localizedTitle(localeCode: localeCode),
            rec.domain
        )
        showFeedback(msg, isError: false)
    }

    func applyAllHighRiskBlocks() async {
        guard let audit = aiAuditReport else { return }
        let hostsByName = Dictionary(uniqueKeysWithValues: report.hosts.map { ($0.host.lowercased(), $0) })
        let pending = audit.policyRecommendations.filter { rec in
            rec.recommendedLevel == .blocked && hostsByName[rec.domain.lowercased()]?.currentPolicyLevel != .blocked
        }
        guard !pending.isEmpty else {
            showFeedback(aiL("tracker_ai.drawer.batch_none"), isError: false)
            return
        }
        for rec in pending {
            await onApplyDomainPolicy(rec.domain, .blocked)
        }
        showFeedback(aiLf("tracker_ai.drawer.batch_applied", Int64(pending.count)), isError: false)
    }

    func openOptOutStudio(for explicitTarget: TrackerRadarOptOutTarget?) {
        if let explicitTarget {
            activeOptOutTarget = explicitTarget
            return
        }
        if let preferredHost = filteredHosts.first ?? report.hosts.first {
            activeOptOutTarget = TrackerRadarOptOutTarget(hostItem: preferredHost)
        }
    }

    func openOptOutInCompose(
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
        activeOptOutTarget = nil
        dismiss()
        openWindow(id: "compose")
        store.showActionToast(aiL("tracker_ai.studio.toast_compose_ready"))
    }

    func copyAiAuditBrief() {
        guard let aiAuditReport else { return }
        let md = TrackerRadarAiEngine.buildMarkdownBrief(
            audit: aiAuditReport,
            report: report,
            localeCode: localeCode
        )
        store.copyWithToast(value: md, label: aiL("tracker_ai.drawer.toast_copied"))
        showFeedback(aiL("tracker_ai.drawer.toast_copied"), isError: false)
    }

    private func target(for rec: TrackerAiPolicyRecommendation) -> TrackerRadarOptOutTarget {
        if let matched = report.hosts.first(where: { $0.host.caseInsensitiveCompare(rec.domain) == .orderedSame }) {
            return TrackerRadarOptOutTarget(hostItem: matched)
        }
        return TrackerRadarOptOutTarget(
            host: rec.domain,
            vendorName: rec.vendorName,
            category: .unknown,
            risk: .high,
            blockedCount: rec.blockedCount,
            messageCount: 1
        )
    }

    private func resolveAuditAnchorMessageId() -> String? {
        store.selectedMessageId ?? store.messages.first?.id
    }

    private func aiL(_ key: String) -> String {
        TrackerRadarAiL10n.string(key, localeCode: localeCode)
    }

    private func aiLf(_ key: String, _ args: CVarArg...) -> String {
        TrackerRadarAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
