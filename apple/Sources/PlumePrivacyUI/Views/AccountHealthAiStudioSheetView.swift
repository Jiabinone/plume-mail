#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package enum AccountHealthAiStudioTab: String, CaseIterable, Identifiable {
    case audit = "audit"
    case errorDoctor = "error_doctor"
    case itTicket = "it_ticket"

    package var id: String { rawValue }

    func localizedTitle(localeCode: String) -> String {
        AccountHealthAiL10n.string("acct_health_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// 820×600 Atelier Studio sheet with 3 tabs:
/// 1) Auth & Posture Audit
/// 2) Error Code Bilingual Doctor
/// 3) IT Escalation Ticket (with Secret Leak Guard + Open in Compose)
package struct AccountHealthAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let initialTab: AccountHealthAiStudioTab
    @Binding package var auditReport: AccountHealthAuditReport?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: AccountHealthAiStudioTab
    @State private var isRunningAudit = false
    @State private var auditError: String? = nil

    @State private var selectedAccountId: String = ""
    @State private var rawErrorInput: String = ""
    @State private var errorDiagnosis: AccountErrorDiagnosis? = nil
    @State private var isDiagnosingError = false
    @State private var doctorError: String? = nil

    @State private var ticketLanguage: AccountItTicketLanguage
    @State private var ticketSubject: String = ""
    @State private var ticketBody: String = ""
    @State private var ticketTable: String = ""
    @State private var ticketSource: AccountHealthAiSource = .localFallback
    @State private var isGeneratingTicket = false
    @State private var ticketError: String? = nil
    @State private var didCopyTicket = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var effectiveAccounts: [AccountInfo] { AccountHealthAiEngine.effectiveAccounts(store.accounts, isDemo: isDemoActive, localeCode: localeCode) }
    private var baselineReport: AccountHealthAuditReport {
        AccountHealthAiEngine.buildDeterministicAudit(accounts: store.accounts, presets: store.presets, localeCode: localeCode, isDemo: isDemoActive)
    }
    private var activeReport: AccountHealthAuditReport { auditReport ?? baselineReport }
    private var selectedAccount: AccountInfo? { effectiveAccounts.first(where: { $0.id == selectedAccountId }) ?? effectiveAccounts.first }
    private var inputSecretGuard: AccountSecretLeakGuardResult { AccountHealthAiEngine.evaluateSecretGuard(in: rawErrorInput) }
    private var ticketSecretGuard: AccountSecretLeakGuardResult {
        AccountHealthAiEngine.evaluateSecretGuard(in: "\(ticketSubject)\n\(ticketBody)\n\(ticketTable)")
    }

    package init(store: AppStore, initialTab: AccountHealthAiStudioTab = .audit, auditReport: Binding<AccountHealthAuditReport?>) {
        self.store = store
        self.initialTab = initialTab
        self._auditReport = auditReport
        self._activeTab = State(initialValue: initialTab)
        self._ticketLanguage = State(initialValue: AppLanguage.from(code: store.effectiveLocaleCode) == .zhHans ? .en : .zhHans)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            tabBar
            hairlineDivider
            if !isAiLive && !isDemoActive { aiOffBanner; hairlineDivider }
            tabContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task { seedInitialState() }
        .onDisappear { copyResetTask?.cancel(); copyResetTask = nil }
    }

    // MARK: - Chrome

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "person.badge.shield.checkmark.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("acct_health_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    scoreBadge(activeReport.overallScore, attentionCount: activeReport.attentionCount)
                    sourceBadge(activeReport.source)
                }
                Text(l("acct_health_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { dismiss() } label: {
                Text(l("acct_health_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Picker("", selection: $activeTab) {
                ForEach(AccountHealthAiStudioTab.allCases) { tab in Text(tab.localizedTitle(localeCode: localeCode)).tag(tab) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 540)
            Spacer(minLength: PlumeMetrics.space2)
            if activeTab == .audit {
                Button { Task { await runLiveAudit() } } label: {
                    HStack(spacing: 5) {
                        if isRunningAudit { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                        Text(l(isRunningAudit ? "acct_health_ai.audit.running" : "acct_health_ai.audit.run_live"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isRunningAudit)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.42 : 0.65))
    }

    private var aiOffBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentPrimary)
            Text(l("acct_health_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 8)
            Button(l("acct_health_ai.studio.open_ai_settings")) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(palette.accentPrimarySoft.opacity(0.65))
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .audit: auditTab
        case .errorDoctor: errorDoctorTab
        case .itTicket: itTicketTab
        }
    }

    // MARK: - Tab 1: Auth & Posture Audit

    private var auditTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let auditError, !auditError.isEmpty { errorBanner(auditError) }
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 8) {
                        Text(l("acct_health_ai.audit.summary_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        pill(lf("acct_health_ai.drawer.healthy_count", Int64(activeReport.healthyCount)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        if activeReport.attentionCount > 0 {
                            pill(lf("acct_health_ai.drawer.attention_count", Int64(activeReport.attentionCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        }
                    }
                    Text(activeReport.executiveSummary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
                .studioCard(palette: palette)

                if activeReport.findings.isEmpty {
                    Text(l("acct_health_ai.audit.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary)
                } else {
                    ForEach(activeReport.findings) { finding in findingCard(finding) }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func findingCard(_ finding: AccountHealthFinding) -> some View {
        let tint = severityColor(finding.severity)
        let bg = severitySoftBackground(finding.severity)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: finding.severity.sfSymbol).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(tint)
                    Text(finding.severity.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.badgeCount).foregroundStyle(tint)
                }
                .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule(style: .continuous).fill(bg))
                Text(finding.accountDisplayName).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(finding.emailAddress).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                pill(finding.protocolBadge, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                pill(finding.providerLabel, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
            Text(finding.title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Text(finding.summary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            if !finding.recommendedSteps.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("acct_health_ai.audit.steps_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    ForEach(Array(finding.recommendedSteps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(idx + 1).").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                            Text(step).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 2)
            }
        }
        .studioCard(palette: palette)
    }

    // MARK: - Tab 2: Error Code Bilingual Doctor

    private var errorDoctorTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let doctorError, !doctorError.isEmpty { errorBanner(doctorError) }
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    HStack(spacing: PlumeMetrics.space3) {
                        Text(l("acct_health_ai.doctor.account_label")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $selectedAccountId) {
                            if effectiveAccounts.isEmpty { Text(l("acct_health_ai.doctor.no_account")).tag("") }
                            else { ForEach(effectiveAccounts) { acct in Text("\(acct.displayName) (\(acct.email.address))").tag(acct.id) } }
                        }
                        .labelsHidden().frame(maxWidth: 360)
                        Spacer()
                    }
                    Text(l("acct_health_ai.doctor.presets_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(AccountErrorPreset.allCases) { preset in
                            PlumeSubtlePillButton(title: preset.localizedTitle(localeCode: localeCode), systemImage: "bolt.horizontal.circle") {
                                rawErrorInput = preset.sampleErrorSnippet(for: selectedAccount)
                                Task { await runErrorDiagnosis() }
                            }
                        }
                    }
                    HStack {
                        Text(l("acct_health_ai.doctor.input_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        Spacer()
                        if !inputSecretGuard.isClean {
                            Button(l("acct_health_ai.doctor.scrub_btn")) { rawErrorInput = AccountHealthAiEngine.redactSecrets(in: rawErrorInput) }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                    }
                    ZStack(alignment: .topLeading) {
                        if rawErrorInput.isEmpty {
                            Text(l("acct_health_ai.doctor.input_placeholder")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, 10).padding(.vertical, 8).allowsHitTesting(false)
                        }
                        TextEditor(text: $rawErrorInput).font(.system(size: 12, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden).padding(6)
                    }
                    .frame(minHeight: 88, maxHeight: 116)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    HStack(spacing: PlumeMetrics.space2) {
                        secretRedactionIndicator(guardResult: inputSecretGuard)
                        Spacer()
                        Button { Task { await runErrorDiagnosis() } } label: {
                            HStack(spacing: 5) {
                                if isDiagnosingError { ProgressView().controlSize(.mini) }
                                else { Image(systemName: "stethoscope").font(.system(size: 11, weight: .semibold)) }
                                Text(l(isDiagnosingError ? "acct_health_ai.doctor.diagnosing" : "acct_health_ai.doctor.diagnose_btn"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(isDiagnosingError)
                    }
                }
                .studioCard(palette: palette)

                diagnosisResultCard(errorDiagnosis ?? AccountHealthAiEngine.buildDeterministicErrorDiagnosis(
                    rawError: rawErrorInput, account: selectedAccount, localeCode: localeCode
                ))
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func diagnosisResultCard(_ diag: AccountErrorDiagnosis) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 8) {
                Text(diag.errorCategory).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Spacer()
                sourceBadge(diag.source)
            }
            Text(diag.plainExplanation).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(l("acct_health_ai.doctor.ports_tls_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                Text(diag.recommendedPortsAndTls).font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary).textSelection(.enabled).padding(.horizontal, 8).padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft.opacity(0.6)))
            }
            if !diag.providerPortalSteps.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("acct_health_ai.doctor.portal_steps_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    ForEach(Array(diag.providerPortalSteps.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(idx + 1).").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentAi)
                            Text(step).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
            HStack {
                Text(diag.confidenceNote).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                Spacer()
                Button {
                    errorDiagnosis = diag; activeTab = .itTicket
                    Task { await generateItTicket() }
                } label: { Label(l("acct_health_ai.doctor.escalate_btn"), systemImage: "paperplane") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .studioCard(palette: palette)
    }

    // MARK: - Tab 3: IT Escalation Ticket

    private var itTicketTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let ticketError, !ticketError.isEmpty { errorBanner(ticketError) }
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack {
                        Text(l("acct_health_ai.ticket.language_label")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        sourceBadge(ticketSource)
                        Button { Task { await generateItTicket() } } label: {
                            HStack(spacing: 5) {
                                if isGeneratingTicket { ProgressView().controlSize(.mini) }
                                else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                                Text(l(isGeneratingTicket ? "acct_health_ai.ticket.generating" : "acct_health_ai.ticket.generate_btn"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(isGeneratingTicket)
                    }
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(AccountItTicketLanguage.allCases) { lang in
                            PlumeSubtlePillButton(
                                title: lang.localizedTitle(localeCode: localeCode),
                                prominentTint: ticketLanguage == lang ? palette.accentPrimary : nil
                            ) {
                                ticketLanguage = lang
                                Task { await generateItTicket() }
                            }
                        }
                    }
                    secretLeakGuardBar
                }
                .studioCard(palette: palette)

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    Text(l("acct_health_ai.ticket.subject_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    SettingsInputField(placeholder: l("acct_health_ai.ticket.subject_label"), text: $ticketSubject)
                    Text(l("acct_health_ai.ticket.body_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    TextEditor(text: $ticketBody).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden).padding(6).frame(minHeight: 165, maxHeight: 220)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    if !ticketTable.isEmpty {
                        Text(l("acct_health_ai.ticket.table_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        Text(ticketTable).font(.system(size: 11, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary).textSelection(.enabled).padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.7)))
                    }
                }
                .studioCard(palette: palette)
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var secretLeakGuardBar: some View {
        let guardResult = ticketSecretGuard
        let isClean = guardResult.isClean
        return HStack(spacing: 8) {
            Image(systemName: isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(isClean ? palette.accentSuccess : palette.accentDanger)
            Text(isClean ? l("acct_health_ai.ticket.guard_clean") : lf("acct_health_ai.ticket.guard_flagged", guardResult.detectedPatterns.joined(separator: ", ")))
                .plumeFont(PlumeTypography.caption).foregroundStyle(isClean ? palette.accentSuccess : palette.accentDanger).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 6)
            if !isClean {
                Button(l("acct_health_ai.ticket.scrub_now")) { scrubTicketDraft() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isClean ? palette.accentSuccessSoft : palette.accentDangerSoft))
    }

    // MARK: - Footer & Actions

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if activeTab == .audit {
                Button { copyAuditBrief() } label: { Label(l("acct_health_ai.audit.copy_brief"), systemImage: "doc.on.doc") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            Spacer()
            if activeTab == .itTicket {
                Button { copyTicket() } label: {
                    Label(l(didCopyTicket ? "acct_health_ai.ticket.copied_btn" : "acct_health_ai.ticket.copy_btn"), systemImage: didCopyTicket ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(ticketBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button { openTicketInCompose() } label: { Label(l("acct_health_ai.ticket.open_compose_btn"), systemImage: "paperplane.fill") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(ticketBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.canvasList)
    }

    private func seedInitialState() {
        if selectedAccountId.isEmpty { selectedAccountId = effectiveAccounts.first?.id ?? "" }
        if rawErrorInput.isEmpty {
            if let errored = effectiveAccounts.first(where: { !($0.lastError ?? "").isEmpty }), let errText = errored.lastError {
                selectedAccountId = errored.id
                rawErrorInput = AccountHealthAiEngine.redactSecrets(in: errText)
            } else {
                rawErrorInput = AccountErrorPreset.oauthTokenExpired.sampleErrorSnippet(for: selectedAccount)
            }
        }
        if errorDiagnosis == nil {
            errorDiagnosis = AccountHealthAiEngine.buildDeterministicErrorDiagnosis(rawError: rawErrorInput, account: selectedAccount, localeCode: localeCode)
        }
        if ticketSubject.isEmpty && ticketBody.isEmpty {
            applyTicketDraft(AccountHealthAiEngine.buildDeterministicItTicket(
                report: activeReport, diagnosis: errorDiagnosis, targetLanguage: ticketLanguage, localeCode: localeCode
            ))
        }
    }

    private func runLiveAudit() async {
        isRunningAudit = true; auditError = nil; defer { isRunningAudit = false }
        let baseline = baselineReport
        guard isAiLive, !effectiveAccounts.isEmpty else { auditReport = baseline; return }
        do {
            let uiLang = TranslationTargetLanguage.from(code: localeCode)
            let res = try await store.client.aiCompleteText(
                system: "Multi-Provider Email Authentication & Posture Auditor",
                prompt: AccountHealthAiEngine.buildAuditPrompt(accounts: effectiveAccounts, localeCode: localeCode),
                scenario: "analysis", outputLanguage: uiLang.aiLanguageCode, responseFormat: "json"
            )
            guard !Task.isCancelled else { return }
            auditReport = AccountHealthAiEngine.parseAuditResponse(rawText: res.text, fallback: baseline)
        } catch {
            guard !Task.isCancelled else { return }
            auditReport = baseline
            if !isDemoActive { auditError = error.localizedDescription }
        }
    }

    private func runErrorDiagnosis() async {
        isDiagnosingError = true; doctorError = nil; defer { isDiagnosingError = false }
        let fallback = AccountHealthAiEngine.buildDeterministicErrorDiagnosis(rawError: rawErrorInput, account: selectedAccount, localeCode: localeCode)
        guard isAiLive, !rawErrorInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { errorDiagnosis = fallback; return }
        do {
            let uiLang = TranslationTargetLanguage.from(code: localeCode)
            let res = try await store.client.aiCompleteText(
                system: "Multi-Provider Email Auth Error Bilingual Troubleshooter",
                prompt: AccountHealthAiEngine.buildErrorDiagnosisPrompt(rawError: rawErrorInput, account: selectedAccount, localeCode: localeCode),
                scenario: "analysis", outputLanguage: uiLang.aiLanguageCode, responseFormat: "json"
            )
            guard !Task.isCancelled else { return }
            errorDiagnosis = AccountHealthAiEngine.parseErrorDiagnosisResponse(rawText: res.text, fallback: fallback)
        } catch {
            guard !Task.isCancelled else { return }
            errorDiagnosis = fallback
            if !isDemoActive { doctorError = error.localizedDescription }
        }
    }

    private func generateItTicket() async {
        isGeneratingTicket = true; ticketError = nil; defer { isGeneratingTicket = false }
        let fallback = AccountHealthAiEngine.buildDeterministicItTicket(
            report: activeReport, diagnosis: errorDiagnosis, targetLanguage: ticketLanguage, localeCode: localeCode
        )
        guard isAiLive else { applyTicketDraft(fallback); return }
        do {
            let res = try await store.client.aiCompleteText(
                system: "Zero-Secret Bilingual IT Escalation Ticket Drafter",
                prompt: AccountHealthAiEngine.buildItTicketPrompt(report: activeReport, diagnosis: errorDiagnosis, targetLanguage: ticketLanguage, localeCode: localeCode),
                scenario: "analysis", outputLanguage: ticketLanguage.translationTargetLanguage.aiLanguageCode, responseFormat: "json"
            )
            guard !Task.isCancelled else { return }
            applyTicketDraft(AccountHealthAiEngine.parseItTicketResponse(rawText: res.text, fallback: fallback))
        } catch {
            guard !Task.isCancelled else { return }
            applyTicketDraft(fallback)
            if !isDemoActive { ticketError = error.localizedDescription }
        }
    }

    private func applyTicketDraft(_ draft: AccountItEscalationDraft) {
        ticketSubject = draft.subject; ticketBody = draft.body; ticketTable = draft.redactedSummaryTable; ticketSource = draft.source
    }

    private func scrubTicketDraft() {
        ticketSubject = AccountHealthAiEngine.redactSecrets(in: ticketSubject)
        ticketBody = AccountHealthAiEngine.redactSecrets(in: ticketBody)
        ticketTable = AccountHealthAiEngine.redactSecrets(in: ticketTable)
        store.showActionToast(l("acct_health_ai.ticket.toast_scrubbed"))
    }

    private func copyAuditBrief() {
        let lines = activeReport.findings.map { "- [\($0.severity.rawValue.uppercased())] \($0.accountDisplayName) <\($0.emailAddress)> (\($0.protocolBadge)): \($0.title) — \($0.summary)" }.joined(separator: "\n")
        copyToPasteboard(AccountHealthAiEngine.redactSecrets(in: "# \(l("acct_health_ai.studio.title")) (\(activeReport.overallScore)/100)\n\n\(activeReport.executiveSummary)\n\n\(lines)"))
        store.showActionToast(l("acct_health_ai.audit.toast_copied"))
    }

    private func copyTicket() {
        let sub = AccountHealthAiEngine.redactSecrets(in: ticketSubject); let body = AccountHealthAiEngine.redactSecrets(in: ticketBody)
        ticketSubject = sub; ticketBody = body
        copyToPasteboard("Subject: \(sub)\n\n\(body)")
        store.showActionToast(l("acct_health_ai.ticket.toast_copied"))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyTicket = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyTicket = false }
        }
    }

    private func openTicketInCompose() {
        let sub = AccountHealthAiEngine.redactSecrets(in: ticketSubject); let body = AccountHealthAiEngine.redactSecrets(in: ticketBody)
        store.prepareNewCompose()
        let acctId = store.accounts.contains(where: { $0.id == selectedAccountId }) ? selectedAccountId : store.preferredAccountId
        store.composeState.accountId = acctId
        store.composeState.subject = sub
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: body, signature: store.signatureForAccount(id: acctId, context: .newMessage))
        store.composeState.suggestedTranslateLanguage = ticketLanguage.translationTargetLanguage
        dismiss(); openWindow(id: "compose")
        store.showActionToast(l("acct_health_ai.ticket.toast_compose_ready"))
    }

    private func copyToPasteboard(_ text: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        #endif
    }

    // MARK: - Subviews & Styling Helpers

    private func secretRedactionIndicator(guardResult: AccountSecretLeakGuardResult) -> some View {
        let isClean = guardResult.isClean
        let text = isClean ? l("acct_health_ai.doctor.guard_clean")
            : lf("acct_health_ai.doctor.guard_detected", Int64(guardResult.detectedPatterns.count), guardResult.detectedPatterns.joined(separator: ", "))
        return HStack(spacing: 5) {
            Image(systemName: isClean ? "lock.shield.fill" : "exclamationmark.shield.fill").font(.system(size: 11, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.caption).lineLimit(1)
        }
        .foregroundStyle(isClean ? palette.accentSuccess : palette.accentWarning)
    }

    private func scoreBadge(_ score: Int, attentionCount: Int) -> some View {
        let ok = score >= 85 && attentionCount == 0
        let fg: Color = ok ? palette.accentSuccess : (score >= 65 ? palette.accentWarning : palette.accentDanger)
        let bg: Color = ok ? palette.accentSuccessSoft : (score >= 65 ? palette.accentWarningSoft : palette.accentDangerSoft)
        return pill(lf("acct_health_ai.drawer.score_pill", Int64(score)), fg: fg, bg: bg)
    }

    private func sourceBadge(_ source: AccountHealthAiSource) -> some View {
        let (fg, bg): (Color, Color) = source == .ai ? (palette.accentAi, palette.accentAiSoft) : (palette.inkSecondary, palette.surfaceSubtle)
        return pill(source.localizedTitle(localeCode: localeCode, isDemo: isDemoActive), fg: fg, bg: bg)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func severityColor(_ severity: AccountHealthRiskSeverity) -> Color {
        switch severity { case .healthy: palette.accentSuccess; case .advisory: palette.accentPrimary; case .warning: palette.accentWarning; case .critical: palette.accentDanger }
    }
    private func severitySoftBackground(_ severity: AccountHealthRiskSeverity) -> Color {
        switch severity { case .healthy: palette.accentSuccessSoft; case .advisory: palette.accentPrimarySoft; case .warning: palette.accentWarningSoft; case .critical: palette.accentDangerSoft }
    }
    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }
    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.badgeCount).foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(bg)).fixedSize(horizontal: true, vertical: false)
    }
    private func l(_ key: String) -> String { AccountHealthAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { String(format: l(key), locale: Locale(identifier: localeCode), arguments: args) }
}

private extension View {
    func studioCard(palette: PlumePalette) -> some View {
        self.padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}
