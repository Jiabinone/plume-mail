import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension DuplicateCleanerCardView {
    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var effectiveReportForAudit: DuplicateScanReport? {
        DuplicateCleanerAiEngine.effectiveDemoScanReport(from: report, isDemo: isDemoActive)
    }

    var aiAuditHeaderButton: some View {
        PlumeSubtlePillButton(
            title: DuplicateCleanerAiL10n.string(
                showAiDrawer ? "dup_ai.entry.pill_hide" : "dup_ai.entry.pill",
                localeCode: localeCode
            ),
            systemImage: "sparkles",
            prominentTint: palette.accentAi,
            horizontalPadding: 8,
            isLoading: isRunningAiAudit,
            isDisabled: isScanning || (effectiveReportForAudit?.isEmpty ?? true)
        ) {
            toggleAiAuditDrawer()
        }
        .help(DuplicateCleanerAiL10n.string("dup_ai.entry.pill_help", localeCode: localeCode))
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    var aiSummaryStrip: some View {
        if !showAiDrawer, let audit = aiAuditReport, !(effectiveReportForAudit?.isEmpty ?? true) {
            let safeStr = DuplicateScanReport.formattedBytes(audit.safeReclaimableBytes, localeCode: localeCode)
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(
                    DuplicateCleanerAiL10n.format(
                        "dup_ai.entry.summary_strip",
                        localeCode: localeCode,
                        Int64(audit.safeGroupCount),
                        safeStr,
                        Int64(audit.heldGroupCount)
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

                Spacer(minLength: 6)

                Button {
                    toggleAiAuditDrawer()
                } label: {
                    Text(DuplicateCleanerAiL10n.string("dup_ai.entry.pill", localeCode: localeCode))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)

                Button {
                    showAiStudio = true
                } label: {
                    Text(DuplicateCleanerAiL10n.string("dup_ai.drawer.cta_open_studio", localeCode: localeCode))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft.opacity(0.65))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1)
            )
        }
    }

    @ViewBuilder
    var aiAuditDrawerSlot: some View {
        if showAiDrawer {
            DuplicateCleanerAiDrawerView(
                report: effectiveReportForAudit,
                auditReport: aiAuditReport,
                isLoading: isRunningAiAudit,
                isCleaning: isCleaning,
                errorMessage: aiAuditError,
                isAiEnabled: store.settings.ai.enabled,
                isDemoActive: isDemoActive,
                localeCode: localeCode,
                onRefresh: {
                    scheduleAiAudit(forceRefresh: true)
                },
                onCleanSafeOnly: {
                    showSafeCleanConfirm = true
                },
                onOpenStudio: {
                    showAiStudio = true
                },
                onOpenAiSettings: {
                    store.selectedSettingsTab = .ai
                    openSettings()
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        showAiDrawer = false
                    }
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    @ViewBuilder
    var aiStudioSheetContent: some View {
        if let activeScan = effectiveReportForAudit {
            DuplicateCleanerAiStudioSheetView(
                store: store,
                scanReport: activeScan,
                auditReport: $aiAuditReport,
                isLoadingAudit: isRunningAiAudit,
                isCleaning: isCleaning,
                onRefreshAudit: {
                    scheduleAiAudit(forceRefresh: true)
                },
                onCleanMessageIds: { ids in
                    await cleanAuditMessageIds(ids)
                }
            )
        }
    }

    func toggleAiAuditDrawer() {
        let opening = !showAiDrawer
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            showAiDrawer = opening
        }
        if opening && (aiAuditReport == nil || !aiAuditReportMatchesCurrentScan) {
            scheduleAiAudit(forceRefresh: false)
        }
    }

    private var aiAuditReportMatchesCurrentScan: Bool {
        guard let audit = aiAuditReport, let scan = effectiveReportForAudit else { return false }
        let auditKeys = Set(audit.findings.map(\.dedupKey))
        let scanKeys = Set(scan.groups.map(\.dedupKey))
        return auditKeys == scanKeys
    }

    func scheduleAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runAiDuplicateAudit(forceRefresh: forceRefresh)
        }
    }

    func runAiDuplicateAudit(forceRefresh: Bool) async {
        guard let activeScan = effectiveReportForAudit, !activeScan.isEmpty else {
            aiAuditReport = nil
            aiAuditError = nil
            return
        }

        isRunningAiAudit = true
        aiAuditError = nil
        defer { isRunningAiAudit = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint

        let baseline = isDemoActive
            ? DuplicateCleanerAiEngine.demoAuditReport(for: activeScan, localeCode: localeCode)
            : DuplicateCleanerAiEngine.analyzeLocally(report: activeScan, localeCode: localeCode, isDemo: false)

        let cacheKey = DuplicateCleanerAiEngine.cacheKey(
            report: activeScan,
            localeCode: localeCode,
            glossaryFingerprint: glossaryFp
        )

        let isAiLive = store.settings.ai.enabled
        if !forceRefresh,
           !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = DuplicateCleanerAiEngine.decodeCache(cachedJson),
           !(isAiLive && cached.isDemoFallback)
        {
            guard !Task.isCancelled else { return }
            aiAuditReport = cached
            return
        }

        if isDemoActive && !isAiLive {
            guard !Task.isCancelled else { return }
            aiAuditReport = baseline
            return
        }

        if isAiLive {
            do {
                let uiLang = TranslationTargetLanguage.from(code: localeCode)
                let prompt = DuplicateCleanerAiEngine.buildAuditPrompt(
                    report: activeScan,
                    localeCode: localeCode,
                    glossary: glossaryEntries
                )
                let res = try await store.client.aiCompleteText(
                    system: "Duplicate Message Safety Audit",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: uiLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = DuplicateCleanerAiEngine.parseAuditResponse(
                    res.text,
                    fallbackReport: baseline,
                    report: activeScan,
                    localeCode: localeCode
                )
                aiAuditReport = parsed
                if !isDemoActive, let encoded = DuplicateCleanerAiEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !isDemoActive {
                    aiAuditError = error.localizedDescription
                }
            }
        }

        guard !Task.isCancelled else { return }
        aiAuditReport = baseline
    }

    func cleanSafeVerifiedGroups() async {
        guard let ids = aiAuditReport?.safeRedundantMessageIds, !ids.isEmpty else { return }
        await cleanAuditMessageIds(ids)
    }

    func cleanAuditMessageIds(_ messageIds: [String]) async {
        guard !messageIds.isEmpty else { return }
        isCleaning = true
        defer { isCleaning = false }
        await performCleanup(messageIds: messageIds)
        await runAiDuplicateAudit(forceRefresh: false)
    }

    func applyDemoCleanupIfNeeded(messageIds: [String]) -> Bool {
        let demoIds = Set(messageIds.filter { $0.hasPrefix("demo-dup-") })
        guard isDemoActive && !demoIds.isEmpty, let current = report else {
            return false
        }

        var remainingGroups: [DuplicateMessageGroup] = []
        var removedCount = 0
        var reclaimedBytes: UInt64 = 0

        for group in current.groups {
            let keptRedundant = group.redundantCopies.filter { !demoIds.contains($0.messageId) }
            let removedHere = group.redundantCopies.filter { demoIds.contains($0.messageId) }
            removedCount += removedHere.count
            reclaimedBytes += removedHere.reduce(UInt64(0)) { $0 + $1.rawSize }
            if !keptRedundant.isEmpty {
                let bytes = keptRedundant.reduce(UInt64(0)) { $0 + $1.rawSize }
                remainingGroups.append(
                    DuplicateMessageGroup(
                        dedupKey: group.dedupKey,
                        subject: group.subject,
                        fromAddr: group.fromAddr,
                        dateTs: group.dateTs,
                        keepCopy: group.keepCopy,
                        redundantCopies: keptRedundant,
                        reclaimableBytes: bytes
                    )
                )
            }
        }

        let totalRedundant = remainingGroups.reduce(0) { $0 + $1.redundantCopies.count }
        let totalBytes = remainingGroups.reduce(UInt64(0)) { $0 + $1.reclaimableBytes }
        report = DuplicateScanReport(
            totalGroups: remainingGroups.count,
            totalRedundantCopies: totalRedundant,
            totalReclaimableBytes: totalBytes,
            groups: remainingGroups
        )
        let bytesStr = DuplicateScanReport.formattedBytes(reclaimedBytes, localeCode: localeCode)
        feedbackMessage = DuplicateCleanerAiL10n.format(
            "dup_ai.brief.toast_cleaned",
            localeCode: localeCode,
            Int64(removedCount),
            bytesStr
        )
        feedbackIsError = false
        return true
    }
}
