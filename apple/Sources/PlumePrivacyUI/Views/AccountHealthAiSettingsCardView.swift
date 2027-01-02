import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package struct AccountHealthAiSettingsCardView: View {
    @Bindable package var store: AppStore

    @State private var auditReport: AccountHealthAuditReport? = nil
    @State private var isAuditing: Bool = false
    @State private var auditError: String? = nil
    @State private var showStudioSheet: Bool = false
    @State private var initialStudioTab: AccountHealthAiStudioTab = .audit

    private var localeCode: String { store.effectiveLocaleCode }

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var baselineReport: AccountHealthAuditReport {
        AccountHealthAiEngine.buildDeterministicAudit(
            accounts: store.accounts,
            presets: store.presets,
            localeCode: localeCode,
            isDemo: isDemoActive
        )
    }

    private var effectiveReport: AccountHealthAuditReport {
        auditReport ?? baselineReport
    }

    package init(store: AppStore) {
        self.store = store
    }

    package var body: some View {
        SettingsSectionCard(
            title: AccountHealthAiL10n.string("acct_health_ai.card.title", localeCode: localeCode),
            headerAccessory: {
                HStack(spacing: 6) {
                    PlumeSubtlePillButton(
                        title: AccountHealthAiL10n.string("acct_health_ai.drawer.run_audit", localeCode: localeCode),
                        systemImage: "arrow.clockwise",
                        horizontalPadding: 8,
                        isLoading: isAuditing
                    ) {
                        Task { await runAudit() }
                    }
                    .fixedSize(horizontal: true, vertical: false)

                    Button {
                        initialStudioTab = .audit
                        showStudioSheet = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(AccountHealthAiL10n.string("acct_health_ai.drawer.open_studio", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        ) {
            AccountHealthAiDrawerView(
                report: effectiveReport,
                isLoading: isAuditing,
                errorMessage: auditError,
                isDemoActive: isDemoActive,
                localeCode: localeCode
            ) { tab in
                initialStudioTab = tab
                showStudioSheet = true
            }
        }
        .onChange(of: store.accounts) { _, _ in
            auditReport = nil
            auditError = nil
        }
        .onChange(of: localeCode) { _, _ in
            auditReport = nil
        }
        .sheet(isPresented: $showStudioSheet) {
            AccountHealthAiStudioSheetView(
                store: store,
                initialTab: initialStudioTab,
                auditReport: $auditReport
            )
            .plumeThemeScope()
        }
    }

    private func runAudit() async {
        isAuditing = true
        auditError = nil
        defer { isAuditing = false }

        let baseline = baselineReport
        let effectiveAccounts = AccountHealthAiEngine.effectiveAccounts(
            store.accounts,
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        guard store.settings.ai.enabled, !effectiveAccounts.isEmpty else {
            auditReport = baseline
            return
        }

        do {
            let uiLang = TranslationTargetLanguage.from(code: localeCode)
            let prompt = AccountHealthAiEngine.buildAuditPrompt(
                accounts: effectiveAccounts,
                localeCode: localeCode
            )
            let res = try await store.client.aiCompleteText(
                system: "Multi-Provider Email Authentication & Posture Auditor",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: uiLang.aiLanguageCode,
                responseFormat: "json"
            )
            guard !Task.isCancelled else { return }
            auditReport = AccountHealthAiEngine.parseAuditResponse(rawText: res.text, fallback: baseline)
        } catch {
            guard !Task.isCancelled else { return }
            auditReport = baseline
            if !isDemoActive {
                auditError = error.localizedDescription
            }
        }
    }
}
