#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension CredentialLeakRadarSheetView {

    // MARK: - AI Audit Header, Drawer & Row Slots

    var aiAuditHeaderButton: some View {
        Button {
            let willShow = !showAiAuditDrawer
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiAuditDrawer = willShow
            }
            if willShow && (aiAuditReport == nil || aiAuditReport?.targetLanguage != aiTargetLanguage) {
                scheduleAiAudit(forceRefresh: false)
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("cred_ai.header.button"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(showAiAuditDrawer ? .semibold : .medium)
            }
            .foregroundStyle(showAiAuditDrawer ? palette.accentAi : palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(showAiAuditDrawer ? palette.accentAiSoft : palette.surfaceCard)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                showAiAuditDrawer ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                                lineWidth: 1
                            )
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .help(aiL("cred_ai.header.button_help"))
    }

    @ViewBuilder
    var aiAuditDrawerSlot: some View {
        if showAiAuditDrawer {
            CredentialLeakAiAuditDrawerView(
                report: aiAuditReport,
                findings: effectiveFindings,
                auditFilter: $aiAuditFilter,
                targetLanguage: $aiTargetLanguage,
                isLoading: isRunningAiAudit,
                errorMessage: aiAuditError,
                isAiEnabled: store.settings.ai.enabled,
                isDemoMode: isDemoActive,
                localeCode: localeCode,
                onChangeLanguage: { _ in scheduleAiAudit(forceRefresh: false) },
                onRefresh: { scheduleAiAudit(forceRefresh: true) },
                onCopyMarkdown: { copyAiAuditMarkdown() },
                onDismissPlaceholders: { dismissAiFlaggedPlaceholders() },
                onOpenAiSettings: {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAiAuditDrawer = false
                    }
                }
            )
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.top, 10)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    @ViewBuilder
    func aiAssessmentPills(for finding: CredentialLeakFinding) -> some View {
        if let assessment = aiAuditReport?.assessment(for: finding.fingerprint) {
            let classTone = classificationColors(assessment.classification)
            badgePill(
                text: assessment.classification.localizedTitle(localeCode: localeCode),
                fg: classTone.fg,
                bg: classTone.bg
            )
            let urgencyTone = urgencyColors(assessment.urgency)
            badgePill(
                text: assessment.urgency.localizedTitle(localeCode: localeCode),
                fg: urgencyTone.fg,
                bg: urgencyTone.bg
            )
        }
    }

    @ViewBuilder
    func aiBlastRadiusRow(for finding: CredentialLeakFinding) -> some View {
        if let assessment = aiAuditReport?.assessment(for: finding.fingerprint) {
            let note = assessment.blastRadius.trimmingCharacters(in: .whitespacesAndNewlines)
            if !note.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text("\(aiL("cred_ai.row.blast_prefix")) \(note)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    func aiRotationNoticeButton(for finding: CredentialLeakFinding) -> some View {
        Button {
            activeNoticeFinding = finding
        } label: {
            Label(aiL("cred_ai.row.studio_button"), systemImage: "sparkles")
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        .help(aiL("cred_ai.row.studio_help"))
    }

    func aiNoticeSheet(for finding: CredentialLeakFinding) -> some View {
        CredentialLeakAiNoticeSheetView(
            store: store,
            finding: finding,
            assessment: aiAuditReport?.assessment(for: finding.fingerprint),
            initialIsRotated: finding.status == .rotated,
            anchorMessageId: resolveAuditAnchorMessageId(for: [finding]),
            onMarkRotated: { markFindingRotated(finding) },
            onFeedback: { message, isError in showFeedback(message, isError: isError) }
        )
    }

    func applyAiAuditFilter(_ base: [CredentialLeakFinding]) -> [CredentialLeakFinding] {
        guard showAiAuditDrawer, aiAuditFilter != .all, let report = aiAuditReport else {
            return base
        }
        return base.filter { finding in
            guard let assessment = report.assessment(for: finding.fingerprint) else { return false }
            switch aiAuditFilter {
            case .all: return true
            case .p0Only: return assessment.urgency == .immediateP0
            case .placeholdersOnly: return assessment.classification == .likelyPlaceholder
            }
        }
    }

    // MARK: - Orchestration & Caching

    func initializeAiAuditIfNeeded() {
        if !hasInitializedAiLanguage {
            hasInitializedAiLanguage = true
            let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            aiTargetLanguage = pref.isEmpty
                ? TranslationTargetLanguage.from(code: localeCode)
                : TranslationTargetLanguage.from(code: pref)
        }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        Task { await hydrateCachedAiAuditIfPresent() }
    }

    func scheduleAiAudit(forceRefresh: Bool) {
        aiAuditTask?.cancel()
        aiAuditTask = Task {
            await runAiCredentialAudit(forceRefresh: forceRefresh)
        }
    }

    func hydrateCachedAiAuditIfPresent() async {
        let findings = effectiveFindings
        guard !findings.isEmpty else { return }

        let key = CredentialLeakAiEngine.auditCacheKey(
            findings: findings,
            targetLanguage: aiTargetLanguage,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )
        if let json = try? await store.client.getTranslationCache(key: key),
           let cached = CredentialLeakAiEngine.decodeAuditEnvelope(from: json),
           !(store.settings.ai.enabled && cached.isHeuristicFallback)
        {
            aiAuditReport = cached
        }
    }

    func runAiCredentialAudit(forceRefresh: Bool) async {
        let findings = effectiveFindings
        guard !findings.isEmpty else {
            aiAuditReport = CredentialLeakAiEngine.heuristicAuditReport(
                findings: [],
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            return
        }

        isRunningAiAudit = true
        aiAuditError = nil
        defer { isRunningAiAudit = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = CredentialLeakAiEngine.auditCacheKey(
            findings: findings,
            targetLanguage: aiTargetLanguage,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let json = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = CredentialLeakAiEngine.decodeAuditEnvelope(from: json),
           !(store.settings.ai.enabled && cached.isHeuristicFallback)
        {
            aiAuditReport = cached
            return
        }

        if isDemoActive && !store.settings.ai.enabled {
            aiAuditReport = CredentialLeakAiEngine.demoAuditReport(
                findings: findings,
                targetLanguage: aiTargetLanguage,
                localeCode: localeCode
            )
            return
        }

        if !store.settings.ai.enabled {
            let payload = CredentialLeakAiEngine.buildRedactedAuditPayload(findings: findings)
            aiAuditReport = CredentialLeakAiEngine.heuristicAuditReport(
                findings: findings,
                targetLanguage: aiTargetLanguage,
                redactedTokenCount: payload.redactedTokenCount,
                localeCode: localeCode
            )
            return
        }

        let (prompt, redactedCount) = CredentialLeakAiEngine.buildAuditPrompt(
            findings: findings,
            targetLanguage: aiTargetLanguage,
            glossaryEntries: glossaryEntries
        )

        do {
            let rawText: String
            if let anchorId = resolveAuditAnchorMessageId(for: findings) {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: aiTargetLanguage.aiLanguageCode
                )
                rawText = res.body
            } else {
                let res = try await store.client.aiCompleteText(
                    system: "Credential Blast-Radius Audit",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: aiTargetLanguage.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                rawText = res.text
            }

            guard !Task.isCancelled else { return }
            let parsed = CredentialLeakAiEngine.parseAuditReport(
                rawText: rawText,
                findings: findings,
                targetLanguage: aiTargetLanguage,
                redactedTokenCount: redactedCount,
                localeCode: localeCode
            )
            aiAuditReport = parsed
            if let encoded = CredentialLeakAiEngine.encodeAuditEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive {
                aiAuditReport = CredentialLeakAiEngine.demoAuditReport(
                    findings: findings,
                    targetLanguage: aiTargetLanguage,
                    localeCode: localeCode
                )
            } else {
                aiAuditError = error.localizedDescription
                aiAuditReport = CredentialLeakAiEngine.heuristicAuditReport(
                    findings: findings,
                    targetLanguage: aiTargetLanguage,
                    redactedTokenCount: redactedCount,
                    localeCode: localeCode
                )
            }
        }
    }

    func dismissAiFlaggedPlaceholders() {
        guard let report = aiAuditReport else { return }
        let placeholderFps = Set(report.placeholderFingerprints.map { $0.lowercased() })
        let targets = effectiveFindings.filter {
            $0.status == .active && placeholderFps.contains($0.fingerprint.lowercased())
        }
        guard !targets.isEmpty else {
            showFeedback(aiL("cred_ai.feedback.no_placeholders"), isError: false)
            return
        }
        for finding in targets {
            leakStore.setStatus(.dismissed, for: finding.fingerprint)
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            statusOverrides = leakStore.allStatuses()
        }
        showFeedback(aiLf("cred_ai.feedback.dismissed_placeholders", Int64(targets.count)), isError: false)
    }

    func markFindingRotated(_ finding: CredentialLeakFinding) {
        updateFindingStatus(.rotated, for: finding.fingerprint)
        showFeedback(
            aiLf("cred_ai.feedback.marked_rotated", String(finding.fingerprint.prefix(12))),
            isError: false
        )
    }

    func copyAiAuditMarkdown() {
        guard let report = aiAuditReport else { return }
        let md = CredentialLeakAiEngine.exportAuditMarkdown(
            report: report,
            findings: effectiveFindings,
            localeCode: localeCode
        )
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        showFeedback(aiLf("cred_ai.feedback.audit_copied", Int64(report.assessments.count)), isError: false)
    }

    func resolveAuditAnchorMessageId(for findings: [CredentialLeakFinding]) -> String? {
        for f in findings where !f.messageId.isEmpty {
            if store.messages.contains(where: { $0.id == f.messageId }) {
                return f.messageId
            }
        }
        return store.messages.first?.id
    }

    private func classificationColors(_ classification: CredentialLeakAiClassification) -> (fg: Color, bg: Color) {
        switch classification {
        case .likelyLiveCredential: (palette.accentDanger, palette.accentDangerSoft)
        case .needsVerification: (palette.accentWarning, palette.accentWarningSoft)
        case .likelyPlaceholder: (palette.inkSecondary, palette.surfaceSubtle)
        }
    }

    private func urgencyColors(_ urgency: CredentialLeakRotationUrgency) -> (fg: Color, bg: Color) {
        switch urgency {
        case .immediateP0: (palette.accentDanger, palette.accentDangerSoft)
        case .urgent24h: (palette.accentWarning, palette.accentWarningSoft)
        case .standardReview: (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    private func aiL(_ key: String) -> String {
        CredentialLeakAiL10n.string(key, localeCode: localeCode)
    }

    private func aiLf(_ key: String, _ args: CVarArg...) -> String {
        CredentialLeakAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
