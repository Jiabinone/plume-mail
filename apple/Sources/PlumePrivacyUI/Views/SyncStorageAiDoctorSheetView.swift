#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

package enum SyncStorageAiDoctorTab: String, CaseIterable, Identifiable {
    case syncTranslator = "sync_translator"
    case storagePlan = "storage_plan"
    case itTicket = "it_ticket"
    package var id: String { rawValue }
    func localizedTitle(localeCode: String) -> String {
        SyncStorageAiDoctorL10n.string("sync_doctor_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// 860×620 Modal Studio with 3 tabs: Sync Error Translator, Storage Quota Plan, and Bilingual IT Ticket.
package struct SyncStorageAiDoctorSheetView: View {
    @Bindable package var store: AppStore
    package let initialTab: SyncStorageAiDoctorTab
    @Binding package var report: SyncStorageAiDiagnosticReport?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: SyncStorageAiDoctorTab
    @State private var isLoadingReport = false
    @State private var reportError: String? = nil
    @State private var showReasoning = false
    @State private var selectedAccountId = ""
    @State private var ticketLanguage: TranslationTargetLanguage = .en
    @State private var ticketAudience: SyncStorageAiTicketAudience = .itHelpdesk
    @State private var ticketNote = ""
    @State private var ticketSubject = ""
    @State private var ticketBody = ""
    @State private var backTranslationSubject = ""
    @State private var backTranslationBody = ""
    @State private var redactedCount = 0
    @State private var ticketIsDemo = false
    @State private var isGeneratingTicket = false
    @State private var isVerifyingBackTranslation = false
    @State private var ticketError: String? = nil
    @State private var didCopyTicket = false
    @State private var ticketTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isZh: Bool { AppLanguage.from(code: localeCode) == .zhHans }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private static let supportedTicketLanguages: [TranslationTargetLanguage] = [.en, .zhHans, .ja, .de, .fr]

    private var effectiveSyncReport: SyncHealthReport? {
        SyncStorageAiDoctorEngine.effectiveSyncReportForDemo(store.syncHealthReport, isDemo: isDemoActive)
    }
    private var effectiveStorage: StorageBreakdown? {
        SyncStorageAiDoctorEngine.effectiveStorageForDemo(store.storageBreakdown, isDemo: isDemoActive)
    }
    private var activeReport: SyncStorageAiDiagnosticReport {
        if let report { return report }
        if isDemoActive {
            return SyncStorageAiDoctorEngine.demoDiagnosticReport(
                syncReport: store.syncHealthReport, storage: store.storageBreakdown, localeCode: localeCode
            )
        }
        return SyncStorageAiDoctorEngine.diagnoseLocally(syncReport: effectiveSyncReport, storage: effectiveStorage, localeCode: localeCode)
    }
    private var selectedAccountDiagnosis: SyncStorageAiAccountDiagnosis? {
        activeReport.accountDiagnoses.first(where: { $0.accountId == selectedAccountId }) ?? activeReport.accountDiagnoses.first
    }
    private var ticketFactGuard: SyncStorageAiFactGuardReport {
        SyncStorageAiDoctorEngine.verifyFactGuard(syncReport: effectiveSyncReport, storage: effectiveStorage, generatedText: "\(ticketSubject)\n\(ticketBody)")
    }

    package init(store: AppStore, initialTab: SyncStorageAiDoctorTab = .syncTranslator, report: Binding<SyncStorageAiDiagnosticReport?>) {
        self.store = store
        self.initialTab = initialTab
        self._report = report
        self._activeTab = State(initialValue: initialTab)
        self._ticketLanguage = State(initialValue: AppLanguage.from(code: store.effectiveLocaleCode) == .zhHans ? .en : .zhHans)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            tabBar
            hairlineDivider
            if !isAiLive && !isDemoActive {
                aiOffBanner
                hairlineDivider
            }
            tabContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 860, height: 620)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if report == nil { await refreshDiagnosis(forceRefresh: false) }
            ensureSelectedAccount()
            if ticketSubject.isEmpty { triggerTicketGeneration(forceRefresh: false) }
        }
        .onDisappear {
            ticketTask?.cancel(); ticketTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "stethoscope").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("sync_doctor_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    pill("\(lf("sync_doctor_ai.drawer.score_badge", Int64(activeReport.healthScore))) · \(activeReport.grade.localizedTitle(localeCode: localeCode))",
                         fg: gradeColor(activeReport.grade), bg: gradeSoftBackground(activeReport.grade))
                    sourceBadge
                }
                Text(l("sync_doctor_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { dismiss() } label: {
                Text(l("sync_doctor_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            Picker("", selection: $activeTab) {
                ForEach(SyncStorageAiDoctorTab.allCases) { tab in Text(tab.localizedTitle(localeCode: localeCode)).tag(tab) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(maxWidth: 520)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                Task {
                    await store.refreshDiagnostics(force: true)
                    await refreshDiagnosis(forceRefresh: true)
                }
            } label: {
                HStack(spacing: 4) {
                    if isLoadingReport || store.isLoadingDiagnostics { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold)) }
                    Text(l("sync_doctor_ai.studio.refresh_diagnostics"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoadingReport || store.isLoadingDiagnostics)

            Button { copyMarkdownBrief() } label: {
                Label(l("sync_doctor_ai.studio.copy_markdown"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.42 : 0.65))
    }

    private var aiOffBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentPrimary)
            Text(l("sync_doctor_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 8)
            Button(l("sync_doctor_ai.studio.open_ai_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(palette.accentPrimarySoft.opacity(0.65))
    }

    @ViewBuilder
    private var tabContent: some View {
        switch activeTab {
        case .syncTranslator: syncTranslatorTab
        case .storagePlan: storagePlanTab
        case .itTicket: itTicketTab
        }
    }

    // MARK: - Tab 1: Sync Error Translator & Bilingual Runbook

    private var syncTranslatorTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let reportError, !reportError.isEmpty { errorBanner(reportError) }
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack {
                        Text(l("sync_doctor_ai.sync.summary_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        factGuardPill(activeReport.factGuard)
                    }
                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        bilingualBox(label: l("sync_doctor_ai.sync.zh_label"), text: activeReport.summaryZh)
                        bilingualBox(label: l("sync_doctor_ai.sync.en_label"), text: activeReport.summaryEn)
                    }
                    DisclosureGroup(isExpanded: $showReasoning) {
                        Text(activeReport.reasoningSummary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                    } label: {
                        Text(l("sync_doctor_ai.sync.reasoning_title")).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkSecondary)
                    }
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))

                if activeReport.accountDiagnoses.isEmpty {
                    Text(l("sync_doctor_ai.sync.no_accounts")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary)
                } else {
                    ForEach(activeReport.accountDiagnoses) { acct in accountDiagnosisCard(acct) }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func accountDiagnosisCard(_ acct: SyncStorageAiAccountDiagnosis) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Circle().fill(accountStateColor(acct.state)).frame(width: 8, height: 8)
                Text(acct.displayName).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(acct.email).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                pill(acct.displayProtocolName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                pill(acct.category.localizedTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
                if acct.consecutiveErrors > 0 {
                    pill(lf("sync_doctor_ai.sync.consecutive_errors", Int64(acct.consecutiveErrors)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                }
                if let backoff = acct.backoffSecs, backoff > 0 {
                    pill(lf("sync_doctor_ai.sync.backoff_secs", Int64(backoff)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                Spacer(minLength: 4)
                if acct.state == .error || acct.state == .backoff {
                    Button(l("sync_doctor_ai.studio.tab.it_ticket")) {
                        selectedAccountId = acct.accountId
                        activeTab = .itTicket
                        triggerTicketGeneration(forceRefresh: false)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            if let rawError = acct.rawError, !rawError.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(l("sync_doctor_ai.sync.raw_error")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        if acct.redactedTokenCount > 0 {
                            pill(lf("sync_doctor_ai.badge.redacted", Int64(acct.redactedTokenCount)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        }
                    }
                    Text(rawError).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(7)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                bilingualBox(label: l("sync_doctor_ai.sync.zh_label"), text: acct.rootCauseZh)
                bilingualBox(label: l("sync_doctor_ai.sync.en_label"), text: acct.rootCauseEn)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("sync_doctor_ai.sync.checklist_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                ForEach(Array(acct.remediationStepsZh.enumerated()), id: \.offset) { idx, stepZh in
                    let stepEn = idx < acct.remediationStepsEn.count ? acct.remediationStepsEn[idx] : ""
                    HStack(alignment: .top, spacing: 6) {
                        Text("\(idx + 1).").plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.accentAi).frame(width: 16, alignment: .leading)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(stepZh).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                            if !stepEn.isEmpty { Text(stepEn).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary) }
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Storage Optimization & Quota Plan

    private var storagePlanTab: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
        let totalReclaim = activeReport.storageRecommendations.reduce(UInt64(0)) { $0 &+ $1.estimatedReclaimBytes }
        HStack(spacing: PlumeMetrics.space3) {
            metricCard(title: l("sync_doctor_ai.storage.total_footprint"), value: PlumeByteFormatter.format(activeReport.totalDiskBytes, localeCode: localeCode), tint: palette.accentPrimary)
            metricCard(title: l("sync_doctor_ai.storage.wal_footprint"), value: PlumeByteFormatter.format(activeReport.walBytes, localeCode: localeCode), tint: palette.accentWarning)
            metricCard(title: l("sync_doctor_ai.storage.reclaimable_label"), value: PlumeByteFormatter.format(totalReclaim, localeCode: localeCode), tint: palette.accentSuccess)
        }

                if let storage = effectiveStorage {
                    VStack(alignment: .leading, spacing: 8) {
                        storageSegmentedBar(for: storage)
                        HStack(spacing: PlumeMetrics.space4) {
                            ForEach(storage.segments) { seg in
                                HStack(spacing: 5) {
                                    Circle().fill(segmentColor(seg.kind)).frame(width: 7, height: 7)
                                    Text(segmentLabel(seg.kind)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                                    Text(PlumeByteFormatter.format(seg.bytes, localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                                }
                            }
                        }
                    }
                    .padding(PlumeMetrics.space3)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                Text(l("sync_doctor_ai.storage.ranked_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)

                ForEach(Array(activeReport.storageRecommendations.enumerated()), id: \.element.id) { idx, rec in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Text("#\(idx + 1)").plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.accentPrimary)
                            Circle().fill(segmentColor(rec.segmentKind)).frame(width: 8, height: 8)
                            Text(isZh ? rec.titleZh : rec.titleEn).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                            Spacer(minLength: 4)
                            pill(PlumeByteFormatter.format(rec.bytes, localeCode: localeCode), fg: palette.inkPrimary, bg: palette.surfaceSubtle)
                            pill(lf("sync_doctor_ai.storage.share_percent", Int64(rec.sharePercent)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            pill(lf("sync_doctor_ai.storage.estimated_reclaim", PlumeByteFormatter.format(rec.estimatedReclaimBytes, localeCode: localeCode)),
                                 fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        }
                        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                            bilingualBox(label: l("sync_doctor_ai.sync.zh_label"), text: rec.actionHintZh)
                            bilingualBox(label: l("sync_doctor_ai.sync.en_label"), text: rec.actionHintEn)
                        }
                    }
                    .padding(PlumeMetrics.space3)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    // MARK: - Tab 3: Privacy-Safe Bilingual IT Escalation Ticket

    private var itTicketTab: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 11) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("sync_doctor_ai.ticket.account_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $selectedAccountId) {
                            ForEach(activeReport.accountDiagnoses) { acct in Text("\(acct.displayName) (\(acct.displayProtocolName))").tag(acct.accountId) }
                        }
                        .labelsHidden()
                        .onChange(of: selectedAccountId) { _, _ in triggerTicketGeneration(forceRefresh: false) }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("sync_doctor_ai.ticket.language_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $ticketLanguage) {
                            ForEach(Self.supportedTicketLanguages) { lang in Text(lang.nativeName).tag(lang) }
                        }
                        .labelsHidden()
                        .onChange(of: ticketLanguage) { _, _ in triggerTicketGeneration(forceRefresh: false) }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(l("sync_doctor_ai.ticket.audience_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        ForEach(SyncStorageAiTicketAudience.allCases) { aud in
                            let selected = ticketAudience == aud
                            Button {
                                guard ticketAudience != aud else { return }
                                ticketAudience = aud
                                triggerTicketGeneration(forceRefresh: false)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) {
                                        Image(systemName: aud.systemImage).font(.system(size: 11, weight: .semibold))
                                        Text(aud.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                    }
                                    Text(aud.localizedSubtitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                                }
                                .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(7)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : palette.surfaceCard)
                                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .strokeBorder(selected ? palette.accentAi.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("sync_doctor_ai.ticket.note_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        TextField(l("sync_doctor_ai.ticket.note_placeholder"), text: $ticketNote).textFieldStyle(.roundedBorder).font(.system(size: 11.5))
                    }

                    Button { triggerTicketGeneration(forceRefresh: true) } label: {
                        HStack(spacing: 5) {
                            if isGeneratingTicket { ProgressView().controlSize(.mini) }
                            else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                            Text(l(ticketSubject.isEmpty ? "sync_doctor_ai.ticket.generate" : "sync_doctor_ai.ticket.regenerate")).frame(maxWidth: .infinity)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isGeneratingTicket || selectedAccountDiagnosis == nil)
                }
                .padding(PlumeMetrics.space3)
            }
            .frame(width: 274)

            Rectangle().fill(palette.borderSubtle).frame(width: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if let ticketError, !ticketError.isEmpty { errorBanner(ticketError) }
                    if isGeneratingTicket {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(l("sync_doctor_ai.ticket.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                    }

                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                        Text(redactedCount > 0 ? lf("sync_doctor_ai.ticket.redaction_ok", Int64(redactedCount)) : l("sync_doctor_ai.ticket.redaction_clean"))
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
                        Spacer(minLength: 4)
                        factGuardPill(ticketFactGuard)
                    }
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("sync_doctor_ai.ticket.subject_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        TextField("", text: $ticketSubject).textFieldStyle(.roundedBorder).plumeFont(PlumeTypography.callout)
                    }

                    HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l("sync_doctor_ai.ticket.body_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                            TextEditor(text: $ticketBody).font(.system(size: 12)).scrollContentBackground(.hidden).padding(8)
                                .frame(minHeight: 215)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(lf("sync_doctor_ai.ticket.back_title", uiLanguage.nativeName)).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                                Spacer()
                                Button { Task { await verifyBackTranslation() } } label: {
                                    Label(isVerifyingBackTranslation ? l("sync_doctor_ai.ticket.back_verifying") : l("sync_doctor_ai.ticket.back_verify"),
                                          systemImage: "checkmark.bubble")
                                }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                                .disabled(isVerifyingBackTranslation || ticketBody.isEmpty)
                            }
                            ScrollView {
                                VStack(alignment: .leading, spacing: 6) {
                                    if !backTranslationSubject.isEmpty {
                                        Text(backTranslationSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                                    }
                                    Text(backTranslationBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                            }
                            .frame(minHeight: 215, maxHeight: 215)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Footer & Orchestration

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            factGuardPill(activeTab == .itTicket ? ticketFactGuard : activeReport.factGuard)
            Spacer(minLength: 8)
            if activeTab == .itTicket {
                Button { copyTicketToPasteboard() } label: {
                    Label(didCopyTicket ? l("sync_doctor_ai.ticket.copied_ticket") : l("sync_doctor_ai.ticket.copy_ticket"),
                          systemImage: didCopyTicket ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(ticketBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button { openTicketInCompose() } label: {
                    Label(l("sync_doctor_ai.ticket.open_compose"), systemImage: "paperplane.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(ticketBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.canvasList)
    }

    private func ensureSelectedAccount() {
        if selectedAccountId.isEmpty || !activeReport.accountDiagnoses.contains(where: { $0.accountId == selectedAccountId }) {
            selectedAccountId = activeReport.accountDiagnoses.first?.accountId ?? ""
        }
    }

    private func refreshDiagnosis(forceRefresh: Bool) async {
        isLoadingReport = true
        reportError = nil
        defer { isLoadingReport = false }
        let result = await StorageAndSyncHealthView.performAiDoctorDiagnosis(
            store: store,
            isDemoActive: isDemoActive,
            forceRefresh: forceRefresh
        )
        guard !Task.isCancelled else { return }
        report = result.report
        reportError = result.errorMessage
    }

    private func triggerTicketGeneration(forceRefresh: Bool) {
        ticketTask?.cancel()
        ticketTask = Task { await generateTicket(forceRefresh: forceRefresh) }
    }

    private func generateTicket(forceRefresh: Bool) async {
        guard let account = selectedAccountDiagnosis else { return }
        isGeneratingTicket = true; ticketError = nil; defer { isGeneratingTicket = false }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let localFallback = SyncStorageAiDoctorEngine.localItTicketDraft(
            account: account, storage: effectiveStorage, syncReport: effectiveSyncReport, targetLanguage: ticketLanguage,
            audience: ticketAudience, uiLocaleCode: localeCode, userNote: ticketNote, isDemoFallback: isDemoActive
        )
        let cacheKey = SyncStorageAiDoctorEngine.ticketCacheKey(
            accountId: account.accountId, rawError: account.rawError, targetLanguage: ticketLanguage,
            audience: ticketAudience, userNote: ticketNote, glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )
        if !forceRefresh, let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SyncStorageAiDoctorEngine.decodeTicketCache(cachedJson), !(isAiLive && cached.isDemoFallback) {
            applyTicket(cached); return
        }
        if isDemoActive && !isAiLive { applyTicket(localFallback); return }
        if isAiLive {
            do {
                let prompt = SyncStorageAiDoctorEngine.buildItTicketPrompt(
                    account: account, storage: effectiveStorage, targetLanguage: ticketLanguage, audience: ticketAudience,
                    uiLocaleCode: localeCode, userNote: ticketNote, glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
                )
                let res = try await store.client.aiCompleteText(
                    system: "Sync & Storage IT Escalation Ticket",
                    prompt: prompt,
                    scenario: "compose",
                    outputLanguage: ticketLanguage.aiLanguageCode,
                    responseFormat: "json",
                    glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = SyncStorageAiDoctorEngine.parseItTicketResponse(res.text, fallback: localFallback, syncReport: effectiveSyncReport, storage: effectiveStorage)
                applyTicket(parsed)
                if let encoded = SyncStorageAiDoctorEngine.encodeTicketCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !isDemoActive { ticketError = error.localizedDescription }
            }
        }
        applyTicket(localFallback)
    }

    private func applyTicket(_ draft: SyncStorageAiItTicketDraft) {
        ticketSubject = draft.subject; ticketBody = draft.body
        backTranslationSubject = draft.backTranslationSubject; backTranslationBody = draft.backTranslationBody
        redactedCount = draft.redactedSensitiveCount; ticketIsDemo = draft.isDemoFallback
    }

    private func verifyBackTranslation() async {
        guard !ticketBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if !isAiLive {
            if let acct = selectedAccountDiagnosis {
                let local = SyncStorageAiDoctorEngine.localItTicketDraft(
                    account: acct, storage: effectiveStorage, syncReport: effectiveSyncReport, targetLanguage: ticketLanguage,
                    audience: ticketAudience, uiLocaleCode: localeCode, userNote: ticketNote, isDemoFallback: isDemoActive
                )
                backTranslationSubject = local.backTranslationSubject; backTranslationBody = local.backTranslationBody
            }
            return
        }
        isVerifyingBackTranslation = true
        defer { isVerifyingBackTranslation = false }
        do {
            let res = try await store.client.aiTranslateText(
                subject: ticketSubject, body: ticketBody, targetLanguage: uiLanguage.aiLanguageCode,
                tone: "technical", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            backTranslationSubject = res.translatedSubject; backTranslationBody = res.translatedBody
        } catch {
            ticketError = error.localizedDescription
        }
    }

    private func copyMarkdownBrief() {
        let md = SyncStorageAiDoctorEngine.exportBilingualDiagnosticMarkdown(report: activeReport, localeCode: localeCode)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(md, forType: .string)
        store.showActionToast(l("sync_doctor_ai.studio.toast_copied_md"))
    }

    private func copyTicketToPasteboard() {
        let sub = SyncStorageAiDoctorEngine.redactSensitiveTokens(in: ticketSubject).sanitizedText
        let body = SyncStorageAiDoctorEngine.redactSensitiveTokens(in: ticketBody).sanitizedText
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("Subject: \(sub)\n\n\(body)\n\n---\n[\(uiLanguage.nativeName)] \(backTranslationSubject)\n\(backTranslationBody)", forType: .string)
        store.showActionToast(l("sync_doctor_ai.ticket.toast_copied"))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyTicket = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyTicket = false }
        }
    }

    private func openTicketInCompose() {
        let sub = SyncStorageAiDoctorEngine.redactSensitiveTokens(in: ticketSubject).sanitizedText
        let body = SyncStorageAiDoctorEngine.redactSensitiveTokens(in: ticketBody).sanitizedText
        store.prepareNewCompose()
        let acctId = store.accounts.contains(where: { $0.id == selectedAccountId }) ? selectedAccountId : store.preferredAccountId
        store.composeState.accountId = acctId
        store.composeState.subject = sub
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: body, signature: store.signatureForAccount(id: acctId, context: .newMessage))
        store.composeState.suggestedTranslateLanguage = ticketLanguage
        dismiss()
        openWindow(id: "compose")
        store.showActionToast(l("sync_doctor_ai.ticket.toast_compose_ready"))
    }

    // MARK: - Subviews & Helpers

    private var sourceBadge: some View {
        let (label, fg, bg): (String, Color, Color) = if activeReport.isFromCache {
            (l("sync_doctor_ai.badge.cached"), palette.accentPrimary, palette.accentPrimarySoft)
        } else if (isDemoActive && !isAiLive) || ticketIsDemo {
            (l("sync_doctor_ai.badge.demo"), palette.accentAi, palette.accentAiSoft)
        } else if !activeReport.isDemoFallback && isAiLive {
            (l("sync_doctor_ai.badge.live"), palette.accentSuccess, palette.accentSuccessSoft)
        } else {
            (l("sync_doctor_ai.badge.heuristic"), palette.inkSecondary, palette.surfaceSubtle)
        }
        return pill(label, fg: fg, bg: bg)
    }

    private func factGuardPill(_ fgReport: SyncStorageAiFactGuardReport) -> some View {
        let ok = fgReport.isAllClear
        let text = ok ? lf("sync_doctor_ai.sync.fact_guard_ok", Int64(fgReport.matchedCount), Int64(fgReport.checkedCount))
            : lf("sync_doctor_ai.sync.fact_guard_warn", Int64(fgReport.missingTokens.count), Int64(fgReport.leakedSecretCount))
        return HStack(spacing: 4) {
            Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill").font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp)
        }
        .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(ok ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    private func bilingualBox(label: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
    }

    private func metricCard(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Text(value).plumeFont(PlumeTypography.windowTitle).foregroundStyle(tint).monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func storageSegmentedBar(for breakdown: StorageBreakdown) -> some View {
        GeometryReader { geo in
            let totalWidth = max(geo.size.width, 1)
            let segs = breakdown.barWidths(totalWidth: Double(totalWidth), minWidth: 4, gap: 2)
            HStack(spacing: 2) {
                if segs.isEmpty {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(palette.surfaceSubtle).frame(width: totalWidth)
                } else {
                    ForEach(segs, id: \.kind) { seg in
                        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(segmentColor(seg.kind)).frame(width: CGFloat(seg.width))
                    }
                }
            }
        }
        .frame(height: 10).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(palette.surfaceSubtle))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func accountStateColor(_ state: SyncHealthState) -> Color {
        switch state {
        case .healthy, .idle: palette.accentSuccess
        case .syncing: palette.accentPrimary
        case .backoff: palette.accentWarning
        case .error: palette.accentDanger
        case .disabled: palette.inkTertiary
        }
    }
    private func gradeColor(_ grade: SyncStorageAiHealthGrade) -> Color {
        switch grade { case .healthy: palette.accentSuccess; case .degraded: palette.accentWarning; case .critical: palette.accentDanger }
    }
    private func gradeSoftBackground(_ grade: SyncStorageAiHealthGrade) -> Color {
        switch grade { case .healthy: palette.accentSuccessSoft; case .degraded: palette.accentWarningSoft; case .critical: palette.accentDangerSoft }
    }
    private func segmentColor(_ kind: StorageSegmentKind) -> Color {
        switch kind { case .bodies: palette.accentPrimary; case .attachments: palette.accentOtp; case .aiCache: palette.accentAi; case .metadata: palette.accentStar }
    }
    private func segmentLabel(_ kind: StorageSegmentKind) -> String {
        switch kind {
        case .bodies: l("sync_doctor_ai.storage.segment.bodies"); case .attachments: l("sync_doctor_ai.storage.segment.attachments")
        case .aiCache: l("sync_doctor_ai.storage.segment.ai_cache"); case .metadata: l("sync_doctor_ai.storage.segment.metadata")
        }
    }
    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }
    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.badgeCount).foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg)).fixedSize(horizontal: true, vertical: false)
    }
    private func l(_ key: String) -> String { SyncStorageAiDoctorL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { SyncStorageAiDoctorL10n.formatArgs(key, localeCode: localeCode, arguments: args) }
}
