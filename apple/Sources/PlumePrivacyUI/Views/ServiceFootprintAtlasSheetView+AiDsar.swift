#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI
import UniformTypeIdentifiers

extension ServiceFootprintAtlasSheetView {

    // MARK: - AI Risk Audit & DSAR UI Slots

    var aiAuditHeaderButton: some View {
        Button {
            let willShow = !showAiRiskCard
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiRiskCard = willShow
            }
            if willShow && aiAuditReport == nil {
                Task { await runAiPrivacyAudit(forceRefresh: false) }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("footprint_ai.header.audit_button"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(showAiRiskCard ? .semibold : .medium)
            }
            .foregroundStyle(showAiRiskCard ? palette.accentAi : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiRiskCard ? palette.accentAiSoft : palette.surfaceCard)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                showAiRiskCard ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .help(aiL("footprint_ai.header.audit_button_help"))
    }

    @ViewBuilder
    var aiRiskAuditCardSlot: some View {
        if showAiRiskCard {
            ServiceFootprintAiRiskCardView(
                report: aiAuditReport,
                records: effectiveRecords,
                riskFilter: $aiRiskFilter,
                isLoading: isRunningAiAudit,
                errorMessage: aiAuditError,
                isAiEnabled: store.settings.ai.enabled,
                isDemoMode: isDemoActive,
                localeCode: localeCode,
                onRefresh: {
                    Task { await runAiPrivacyAudit(forceRefresh: true) }
                },
                onCopyMarkdown: {
                    copyAiAuditMarkdown()
                },
                onApplyBatch: { closeDomains, migrateDomains in
                    applyAiBatchStatusPlan(closeDomains: closeDomains, migrateDomains: migrateDomains)
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAiRiskCard = false
                    }
                },
                onOpenAiSettings: {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
            )
        }
    }

    @ViewBuilder
    func aiAssessmentPills(for record: ServiceAccountRecord) -> some View {
        if let assessment = aiAuditReport?.assessment(for: record.serviceDomain) {
            let tone = riskColors(assessment.riskLevel)
            badgePill(text: assessment.riskLevel.localizedTitle(localeCode: localeCode), fg: tone.fg, bg: tone.bg)
            badgePill(text: assessment.jurisdiction.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    @ViewBuilder
    func aiAssessmentRationaleRow(for record: ServiceAccountRecord) -> some View {
        if let assessment = aiAuditReport?.assessment(for: record.serviceDomain),
           !assessment.rationale.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(assessment.rationale)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        }
    }

    func dsarRowButton(for record: ServiceAccountRecord) -> some View {
        Button {
            activeDsarRecord = record
        } label: {
            Label(aiL("footprint_ai.row.dsar_button"), systemImage: "sparkles")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .help(aiL("footprint_ai.row.dsar_help"))
    }

    // MARK: - AI Audit Execution & SQLite Caching

    func hydrateCachedAiAuditIfPresent() async {
        let records = effectiveRecords
        guard !records.isEmpty else { return }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let key = ServiceFootprintAiEngine.cacheKey(
            records: records,
            localeCode: localeCode,
            glossaryFingerprint: glossaryFp
        )

        if let json = try? await store.client.getTranslationCache(key: key),
           let cached = ServiceFootprintAiEngine.decodeAuditReport(from: json) {
            if store.settings.ai.enabled && (cached.isHeuristicFallback || cached.isDemo) {
                return
            }
            aiAuditReport = cached
        }
    }

    func runAiPrivacyAudit(forceRefresh: Bool) async {
        let records = effectiveRecords
        guard !isRunningAiAudit, !records.isEmpty else { return }

        isRunningAiAudit = true
        aiAuditError = nil
        defer { isRunningAiAudit = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = ServiceFootprintAiEngine.cacheKey(
            records: records,
            localeCode: localeCode,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let json = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = ServiceFootprintAiEngine.decodeAuditReport(from: json) {
            if !(store.settings.ai.enabled && (cached.isHeuristicFallback || cached.isDemo)) {
                aiAuditReport = cached
                return
            }
        }

        if store.settings.ai.enabled, let anchorId = resolveAuditAnchorMessageId(records: records) {
            let prompt = ServiceFootprintAiEngine.buildAuditPrompt(
                records: records,
                localeCode: localeCode,
                glossaryEntries: glossaryEntries
            )
            let targetLang = ServiceFootprintAiEngine.targetLanguage(for: localeCode)
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                let parsed = ServiceFootprintAiEngine.parseAuditResponse(
                    rawText: res.body,
                    records: records,
                    localeCode: localeCode
                )
                aiAuditReport = parsed
                if let encoded = ServiceFootprintAiEngine.encodeAuditReport(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                if isDemoActive {
                    let demo = ServiceFootprintAiEngine.demoAuditReport(records: records, localeCode: localeCode)
                    aiAuditReport = demo
                    if let encoded = ServiceFootprintAiEngine.encodeAuditReport(demo) {
                        try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                    }
                    return
                }
                aiAuditError = error.localizedDescription
                if aiAuditReport == nil {
                    aiAuditReport = ServiceFootprintAiEngine.heuristicAuditReport(records: records, localeCode: localeCode)
                }
                return
            }
        }

        if isDemoActive {
            let demo = ServiceFootprintAiEngine.demoAuditReport(records: records, localeCode: localeCode)
            aiAuditReport = demo
            if let encoded = ServiceFootprintAiEngine.encodeAuditReport(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } else {
            aiAuditReport = ServiceFootprintAiEngine.heuristicAuditReport(records: records, localeCode: localeCode)
        }
    }

    func applyAiBatchStatusPlan(closeDomains: [String], migrateDomains: [String]) {
        for domain in closeDomains {
            footprintStore.setStatus(.close, for: domain)
        }
        for domain in migrateDomains {
            footprintStore.setStatus(.migrate, for: domain)
        }
        let total = closeDomains.count + migrateDomains.count
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            statusOverrides = footprintStore.allStatuses()
        }
        showFeedback(aiLf("footprint_ai.feedback.batch_applied", Int64(total)), isError: false)
    }

    func resolveAuditAnchorMessageId(records: [ServiceAccountRecord]) -> String? {
        for rec in records {
            if store.messages.contains(where: { $0.id == rec.latestMessageId }) {
                return rec.latestMessageId
            }
        }
        return store.messages.first?.id
    }

    func resolveDsarAnchorMessageId(for record: ServiceAccountRecord) -> String? {
        if store.messages.contains(where: { $0.id == record.latestMessageId }) {
            return record.latestMessageId
        }
        return store.messages.first?.id
    }

    func copyAiAuditMarkdown() {
        guard let report = aiAuditReport else { return }
        let md = ServiceFootprintAiEngine.exportAuditMarkdown(
            report: report,
            records: effectiveRecords,
            localeCode: localeCode
        )
        copyText(
            md,
            tag: "ai_audit_md",
            feedback: aiLf("footprint_ai.feedback.audit_copied", Int64(effectiveRecords.count))
        )
    }

    // MARK: - Shared Sheet Actions & Formatting

    func updateStatus(_ status: ServiceMigrationStatus, for domain: String) {
        footprintStore.setStatus(status, for: domain)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { statusOverrides = footprintStore.allStatuses() }
    }

    func openMessage(id: String) {
        let targetId = store.messages.contains(where: { $0.id == id }) ? id : (store.messages.first?.id ?? id)
        store.openMessageInInbox(id: targetId)
        bringMainMailboxWindowForward()
    }

    func bringMainMailboxWindowForward() {
        #if canImport(AppKit)
        guard !NSApp.windows.isEmpty else { return }
        if let mainWindow = NSApp.windows.first(where: {
            let rawId = $0.identifier?.rawValue ?? ""
            return rawId == "main" || rawId.hasPrefix("main-")
        }) {
            mainWindow.makeKeyAndOrderFront(nil)
            return
        }
        if let fallback = NSApp.windows.first(where: {
            let rawId = $0.identifier?.rawValue ?? ""
            return $0.isVisible && !rawId.contains("settings") && $0 !== NSApp.keyWindow
        }) {
            fallback.makeKeyAndOrderFront(nil)
        }
        #endif
    }

    func copyText(_ text: String, tag: String, feedback: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        copiedTag = tag
        showFeedback(feedback, isError: false)
    }

    func copyMarkdownChecklist() {
        let target = filteredRecords
        guard !target.isEmpty else {
            showFeedback(l("footprint.feedback.empty_export"), isError: true)
            return
        }
        let md = ServiceFootprintEngine.exportMarkdownChecklist(target, localeCode: localeCode)
        copyText(md, tag: "markdown", feedback: lf("footprint.feedback.copied_markdown", Int64(target.count)))
    }

    func exportCSVReport() {
        let target = filteredRecords
        guard !target.isEmpty else {
            showFeedback(l("footprint.feedback.empty_export"), isError: true)
            return
        }
        #if canImport(AppKit)
        let panel = NSSavePanel()
        panel.title = l("footprint.export.csv_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = l("footprint.export.csv_filename")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            let csv = ServiceFootprintEngine.exportCSV(target, includeUTF8BOM: true)
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            showFeedback(lf("footprint.feedback.exported_csv", Int64(target.count), destURL.lastPathComponent), isError: false)
        } catch {
            showFeedback(lf("footprint.feedback.export_failed", error.localizedDescription), isError: true)
        }
        #endif
    }

    func showFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask?.cancel()
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
            copiedTag = nil
        }
    }

    func statusColors(_ status: ServiceMigrationStatus) -> (fg: Color, bg: Color) {
        switch status {
        case .unreviewed: (palette.inkSecondary, palette.surfaceSubtle)
        case .keep: (palette.accentSuccess, palette.accentSuccessSoft)
        case .migrate: (palette.accentWarning, palette.accentWarningSoft)
        case .close: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    func riskColors(_ risk: FootprintAiRiskLevel) -> (fg: Color, bg: Color) {
        switch risk {
        case .critical: (palette.accentDanger, palette.accentDangerSoft)
        case .high: (palette.accentWarning, palette.accentWarningSoft)
        case .moderate: (palette.accentPrimary, palette.accentPrimarySoft)
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    func relativeDate(ts: Int64) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = store.effectiveLocale
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: Date(timeIntervalSince1970: TimeInterval(ts)), relativeTo: Date())
    }

    func aiL(_ key: String) -> String { ServiceFootprintAiL10n.string(key, localeCode: localeCode) }
    func aiLf(_ key: String, _ args: CVarArg...) -> String {
        ServiceFootprintAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
