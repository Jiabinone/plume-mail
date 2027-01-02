import PlumeClient
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

private func oooStatusTint(_ status: OutOfOfficeScheduleStatus, palette: PlumePalette) -> Color {
    switch status {
    case .active: return palette.accentSuccess
    case .scheduled: return palette.accentPrimary
    case .expired: return palette.accentWarning
    case .off: return palette.inkSecondary
    }
}

// MARK: - Settings → Accounts Card

package struct OutOfOfficeSettingsCard: View {
    @Bindable package var store: AppStore
    @Binding package var showSheet: Bool
    @Environment(\.plumePalette) private var palette
    @State private var configsByAccount: [String: OutOfOfficeConfig] = [:]

    private var locale: String { store.effectiveLocaleCode }

    private var activeOrScheduledCount: Int {
        store.accounts.filter { acct in
            guard let cfg = configsByAccount[acct.id] else { return false }
            let status = cfg.scheduleStatus()
            return status == .active || status == .scheduled
        }.count
    }

    private var summaryText: String {
        switch activeOrScheduledCount {
        case 0: return OutOfOfficeL10n.string("ooo.settings.summary_none", localeCode: locale)
        case 1: return OutOfOfficeL10n.string("ooo.settings.summary_one", localeCode: locale)
        default: return OutOfOfficeL10n.format("ooo.settings.summary_many", localeCode: locale, Int64(activeOrScheduledCount))
        }
    }


    package init(
        store: AppStore,
        showSheet: Binding<Bool>
    ) {
        self.store = store
        self._showSheet = showSheet
    }
    package var body: some View {
        SettingsSectionCard(title: OutOfOfficeL10n.string("ooo.settings.card_title", localeCode: locale)) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "airplane.departure")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(summaryText)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(OutOfOfficeL10n.string("ooo.settings.card_subtitle", localeCode: locale))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button(OutOfOfficeL10n.string("ooo.settings.configure_button", localeCode: locale)) {
                    showSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(.vertical, 2)

            if !store.accounts.isEmpty {
                SettingsRowDivider()
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(store.accounts.prefix(3)) { account in
                        let cfg = configsByAccount[account.id] ?? OutOfOfficeConfig.defaultConfig(accountId: account.id)
                        let status = cfg.scheduleStatus()
                        let tint = oooStatusTint(status, palette: palette)
                        HStack(spacing: PlumeMetrics.space2) {
                            Circle().fill(account.color.swiftUIColor).frame(width: 8, height: 8)
                            Text(account.displayName)
                                .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary).lineLimit(1)
                            Spacer(minLength: PlumeMetrics.space2)
                            HStack(spacing: 4) {
                                Circle().fill(tint).frame(width: 6, height: 6)
                                Text(status.localizedLabel(localeCode: locale))
                                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                                    .foregroundStyle(tint)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.11)))
                            .overlay(Capsule().strokeBorder(tint.opacity(palette.isDark ? 0.30 : 0.20), lineWidth: 1))
                        }
                    }
                }
            }
        }
        .task(id: "\(store.accounts.count):\(showSheet)") {
            guard !store.accounts.isEmpty, let list = try? await store.client.listOutOfOffice() else { return }
            configsByAccount = Dictionary(uniqueKeysWithValues: list.map { ($0.accountId, $0) })
        }
    }
}

// MARK: - Out-of-Office Studio Sheet (820×620)

package struct OutOfOfficeStudioSheetView: View {
    enum WorkspaceTab { case settings, aiBilingual, preview }

    @Bindable package var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var selectedAccountId: String = ""
    @State var activeTab: WorkspaceTab = .settings
    @State private var savedConfigs: [String: OutOfOfficeConfig] = [:]
    @State var draft: OutOfOfficeConfig = OutOfOfficeConfig.defaultConfig(accountId: "")
    @State var useStartDate: Bool = false
    @State var useEndDate: Bool = false
    @State var startDate: Date = Date()
    @State var endDate: Date = Date().addingTimeInterval(86_400 * 5)
    @State private var domainInput: String = ""
    @State private var isLoading: Bool = false
    @State private var isSaving: Bool = false
    @State private var isLoadingPreview: Bool = false
    @State private var previewReport: OutOfOfficePreviewReport? = nil
    @State private var logEntries: [OutOfOfficeReplyLogEntry] = []
    @State private var isLoadingLog: Bool = false
    @State private var errorMessage: String? = nil

    // AI Bilingual Studio state (rendered in OutOfOfficeStudioSheetView+AiBilingual.swift)
    @State var aiScenario: OutOfOfficeAiScenario = .vacation
    @State var aiTone: OutOfOfficeAiTone = .clientProfessional
    @State var aiPrimaryLang: OutOfOfficeAiLanguage = .en
    @State var aiSecondaryLang: OutOfOfficeAiLanguage? = .zhCN
    @State var aiLayoutMode: OutOfOfficeAiLayoutMode = .stackedBilingual
    @State var aiDelegateName: String = ""
    @State var aiDelegateEmail: String = ""
    @State var aiEmergencyContact: String = ""
    @State var aiExtraNote: String = ""
    @State var aiResult: OutOfOfficeAiDraftResult? = nil
    @State var aiResultFromCache: Bool = false
    @State var isGeneratingAi: Bool = false
    @State var aiError: String? = nil
    @State private var didSeedAiLanguageDefaults: Bool = false

    var locale: String { store.effectiveLocaleCode }

    var selectedAccount: AccountInfo? {
        store.accounts.first(where: { $0.id == selectedAccountId }) ?? store.accounts.first
    }

    private var effectiveDraft: OutOfOfficeConfig {
        var cfg = draft
        cfg.accountId = selectedAccount?.id ?? draft.accountId
        cfg.startTs = useStartDate ? Int64(startDate.timeIntervalSince1970) : nil
        cfg.endTs = useEndDate ? Int64(endDate.timeIntervalSince1970) : nil
        return cfg
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if store.accounts.isEmpty {
                VStack(spacing: PlumeMetrics.space3) {
                    Spacer()
                    Image(systemName: "airplane.departure").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(l("ooo.sheet.no_accounts"))
                        .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 340)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(spacing: 0) {
                    accountSidebar.frame(width: 224).background(palette.canvasList.opacity(0.65))
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    workspaceColumn.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
                }
            }
        }
        .frame(width: 820, height: 620)
        .background(palette.canvasDetail)
        .task { await initialLoad() }
        .onChange(of: activeTab) { _, newTab in
            if newTab == .preview { Task { await runPreview() } }
        }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "airplane.departure").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("ooo.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("ooo.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("ooo.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
    }

    private var accountSidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(l("ooo.sheet.accounts_header"))
                .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, PlumeMetrics.space3 + 2).padding(.vertical, PlumeMetrics.space3)
            Divider().overlay(palette.borderSubtle)
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(store.accounts) { account in
                        let isSelected = selectedAccount?.id == account.id
                        let status = (savedConfigs[account.id] ?? OutOfOfficeConfig.defaultConfig(accountId: account.id)).scheduleStatus()
                        let tint = oooStatusTint(status, palette: palette)
                        Button { selectAccount(account.id) } label: {
                            HStack(spacing: PlumeMetrics.space2) {
                                Circle().fill(account.color.swiftUIColor).frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(account.displayName)
                                        .plumeFont(PlumeTypography.callout).fontWeight(isSelected ? .semibold : .medium)
                                        .foregroundStyle(palette.inkPrimary).lineLimit(1)
                                    Text(account.email.address)
                                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                        .lineLimit(1).truncationMode(.tail)
                                }
                                Spacer(minLength: 4)
                                Circle().fill(tint).frame(width: 7, height: 7).help(status.localizedLabel(localeCode: locale))
                            }
                            .padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, PlumeMetrics.space2)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft : Color.clear))
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24) : Color.clear, lineWidth: 1)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(PlumeMetrics.space2)
            }
        }
    }

    private var workspaceColumn: some View {
        VStack(spacing: 0) {
            workspaceTabBar
            Divider().overlay(palette.borderSubtle)
            if isLoading {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if activeTab == .settings {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        statusAndScheduleCard
                        presetsAndMessageCard
                        guardrailsCard
                        cooldownLogCard
                    }
                    .padding(PlumeMetrics.space4)
                }
            } else if activeTab == .aiBilingual {
                aiBilingualWorkspaceContent
            } else {
                dryRunPreviewContent
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
    }

    private var workspaceTabBar: some View {
        let status = effectiveDraft.scheduleStatus()
        let tint = oooStatusTint(status, palette: palette)
        return HStack(spacing: PlumeMetrics.space2) {
            tabPill(.settings, title: l("ooo.tab.settings"), icon: "slider.horizontal.3")
            tabPill(.aiBilingual, title: OutOfOfficeAiL10n.string("ooo.tab.ai_bilingual", localeCode: locale), icon: "sparkles")
            tabPill(.preview, title: l("ooo.tab.preview"), icon: "eye")
            Spacer(minLength: PlumeMetrics.space2)
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(status.localizedLabel(localeCode: locale))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.11)))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private func tabPill(_ tab: WorkspaceTab, title: String, icon: String) -> some View {
        let isSelected = activeTab == tab
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
            }
            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft : Color.clear))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(isSelected ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var statusAndScheduleCard: some View {
        SettingsSectionCard(title: l("ooo.section.status")) {
            SettingsToggleRow(label: l("ooo.field.enable"), isOn: $draft.enabled)
            SettingsRowDivider()
            HStack(spacing: PlumeMetrics.space3) {
                Toggle(l("ooo.field.enable_start"), isOn: $useStartDate)
                    .toggleStyle(.checkbox).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                Spacer()
                if useStartDate {
                    DatePicker("", selection: $startDate, displayedComponents: [.date, .hourAndMinute]).labelsHidden().controlSize(.small)
                }
            }
            SettingsRowDivider()
            HStack(spacing: PlumeMetrics.space3) {
                Toggle(l("ooo.field.enable_end"), isOn: $useEndDate)
                    .toggleStyle(.checkbox).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                Spacer()
                if useEndDate {
                    DatePicker("", selection: $endDate, displayedComponents: [.date, .hourAndMinute]).labelsHidden().controlSize(.small)
                }
            }
            if effectiveDraft.hasInvertedSchedule {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11))
                    Text(l("ooo.error.invalid_schedule")).plumeFont(PlumeTypography.caption)
                }
                .foregroundStyle(palette.accentDanger).padding(.top, 2)
            }
        }
    }

    private var presetsAndMessageCard: some View {
        SettingsSectionCard(title: l("ooo.section.message")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(l("ooo.section.presets")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                HStack(spacing: PlumeMetrics.space2) {
                    ForEach(OutOfOfficePresetKind.allCases) { preset in
                        Button {
                            draft.subjectPrefix = preset.subjectPrefix(localeCode: locale)
                            draft.bodyTemplate = preset.bodyTemplate(localeCode: locale)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: preset.systemImage).font(.system(size: 11, weight: .medium))
                                Text(preset.title(localeCode: locale)).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                            .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.32 : 0.20), lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            SettingsRowDivider()
            SettingsInputRow(label: l("ooo.field.subject_prefix"), placeholder: l("ooo.field.subject_prefix_placeholder"), text: $draft.subjectPrefix)
            SettingsRowDivider()
            ZStack(alignment: .topLeading) {
                if draft.bodyTemplate.isEmpty {
                    Text(l("ooo.field.body_placeholder"))
                        .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 10).padding(.vertical, 8).allowsHitTesting(false)
                }
                TextEditor(text: $draft.bodyTemplate)
                    .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden).padding(.horizontal, 5).padding(.vertical, 5)
            }
            .frame(minHeight: 92, maxHeight: 120)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var guardrailsCard: some View {
        SettingsSectionCard(title: l("ooo.section.guardrails")) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: "shield.checkered").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess).padding(.top, 1)
                Text(l("ooo.guardrails.info")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccess.opacity(palette.isDark ? 0.12 : 0.08)))

            SettingsRowDivider()
            HStack {
                Text(l("ooo.field.cooldown_label")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                Spacer()
                let daysText = draft.replyOncePerSenderDays == 1
                    ? l("ooo.field.cooldown_days_one")
                    : OutOfOfficeL10n.format("ooo.field.cooldown_days_many", localeCode: locale, Int64(draft.replyOncePerSenderDays))
                Stepper(daysText, value: $draft.replyOncePerSenderDays, in: OutOfOfficeConfig.minCooldownDays...OutOfOfficeConfig.maxCooldownDays)
                    .plumeFont(PlumeTypography.callout).fixedSize()
            }
            SettingsRowDivider()
            SettingsToggleRow(label: l("ooo.field.only_known_senders"), isOn: $draft.onlyKnownSenders)
            SettingsRowDivider()
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(l("ooo.field.excluded_domains")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                HStack(spacing: PlumeMetrics.space2) {
                    TextField(l("ooo.field.excluded_domains_placeholder"), text: $domainInput)
                        .textFieldStyle(.roundedBorder).onSubmit { addExcludedDomain() }
                    Button(l("ooo.field.add_domain")) { addExcludedDomain() }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(OutOfOfficeConfig.normalizeExcludedDomain(domainInput) == nil)
                }
                if draft.excludedDomains.isEmpty {
                    Text(l("ooo.field.no_excluded_domains")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(draft.excludedDomains, id: \.self) { domain in
                                HStack(spacing: 4) {
                                    Text(domain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                                    Button { draft.excludedDomains.removeAll { $0 == domain } } label: {
                                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(palette.inkSecondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                            }
                        }
                    }
                }
            }
        }
    }

    private var cooldownLogCard: some View {
        SettingsSectionCard(title: l("ooo.section.log")) {
            if isLoadingLog {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(l("ooo.log.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 4)
            } else if logEntries.isEmpty {
                Text(l("ooo.log.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    .padding(.vertical, 2)
            } else {
                HStack(spacing: PlumeMetrics.space2) {
                    countPill("\(logEntries.count)", tint: palette.inkSecondary)
                    Spacer(minLength: PlumeMetrics.space2)
                    Button(l("ooo.log.clear_all")) { Task { await clearLog(senderAddr: nil) } }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(selectedAccount == nil)
                }
                SettingsRowDivider()
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(logEntries) { entry in
                        HStack(spacing: PlumeMetrics.space2) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(entry.senderAddr).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1).truncationMode(.tail)
                                Text(OutOfOfficeL10n.format("ooo.log.replied_at", localeCode: locale, relativeTime(entry.lastRepliedTs)))
                                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            }
                            Spacer(minLength: PlumeMetrics.space2)
                            Button(l("ooo.log.reset_sender")) { Task { await clearLog(senderAddr: entry.senderAddr) } }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        .padding(.horizontal, PlumeMetrics.space2 + 2).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }
            }
        }
    }

    private func relativeTime(_ unixTs: Int64) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = Locale(identifier: locale)
        formatter.unitsStyle = .short
        return formatter.localizedString(for: Date(timeIntervalSince1970: TimeInterval(unixTs)), relativeTo: Date())
    }

    private var dryRunPreviewContent: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("ooo.preview.summary")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
                Spacer(minLength: PlumeMetrics.space2)
                if let report = previewReport {
                    countPill(OutOfOfficeL10n.format("ooo.preview.eligible_badge", localeCode: locale, Int64(report.eligibleCount)), tint: palette.accentSuccess)
                    countPill(OutOfOfficeL10n.format("ooo.preview.skipped_badge", localeCode: locale, Int64(report.skippedCount)), tint: palette.inkSecondary)
                }
                Button(l("ooo.preview.refresh")) { Task { await runPreview() } }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isLoadingPreview || effectiveDraft.hasInvertedSchedule)
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
            Divider().overlay(palette.borderSubtle)

            if isLoadingPreview {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    ProgressView().controlSize(.small)
                    Text(l("ooo.preview.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let report = previewReport, !report.items.isEmpty {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(report.items) { previewItemRow($0) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "tray").font(.system(size: 24)).foregroundStyle(palette.inkTertiary)
                    Text(l("ooo.preview.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func countPill(_ text: String, tint: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.11)))
    }

    private func previewItemRow(_ item: OutOfOfficePreviewItem) -> some View {
        let senderLabel = item.senderName.flatMap {
            let trimmed = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : "\(trimmed) <\(item.senderAddr)>"
        } ?? item.senderAddr
        let badgeText = item.eligible
            ? l("ooo.preview.item.eligible")
            : OutOfOfficeL10n.format("ooo.preview.item.skipped", localeCode: locale, (item.skipReason ?? .disabled).localizedLabel(localeCode: locale))
        let tint = item.eligible ? palette.accentSuccess : palette.inkSecondary

        return HStack(spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(senderLabel).plumeFont(PlumeTypography.callout).fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.tail)
                Text(item.subject).plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: PlumeMetrics.space2)
            HStack(spacing: 4) {
                Image(systemName: item.eligible ? "checkmark.circle.fill" : "shield.fill").font(.system(size: 10, weight: .semibold))
                Text(badgeText).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.10)))
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if isSaving {
                ProgressView().controlSize(.small)
                Text(l("ooo.action.saving")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            } else if let errorMessage {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(palette.accentDanger)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("ooo.action.save")) { Task { await saveDraft() } }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .disabled(isSaving || isLoading || selectedAccount == nil || effectiveDraft.hasInvertedSchedule)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
    }

    private func l(_ key: String) -> String { OutOfOfficeL10n.string(key, localeCode: locale) }

    private func initialLoad() async {
        if !didSeedAiLanguageDefaults {
            let primary = OutOfOfficeAiLanguage.defaultPrimary(localeCode: locale)
            aiPrimaryLang = primary
            aiSecondaryLang = OutOfOfficeAiLanguage.defaultSecondary(for: primary)
            didSeedAiLanguageDefaults = true
        }
        guard let first = store.accounts.first else { return }
        isLoading = true
        errorMessage = nil
        do {
            let list = try await store.client.listOutOfOffice()
            savedConfigs = Dictionary(uniqueKeysWithValues: list.map { ($0.accountId, $0) })
            selectAccount(selectedAccountId.isEmpty ? first.id : selectedAccountId)
        } catch {
            errorMessage = OutOfOfficeL10n.format("ooo.error.load_failed", localeCode: locale, error.localizedDescription)
            selectAccount(first.id)
        }
        isLoading = false
    }

    private func selectAccount(_ accountId: String) {
        selectedAccountId = accountId
        let cfg = savedConfigs[accountId] ?? OutOfOfficeConfig.defaultConfig(accountId: accountId)
        draft = cfg
        useStartDate = cfg.startTs != nil
        startDate = cfg.startTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date()
        useEndDate = cfg.endTs != nil
        endDate = cfg.endTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date().addingTimeInterval(86_400 * 5)
        domainInput = ""
        errorMessage = nil
        previewReport = nil
        logEntries = []
        aiResult = nil
        aiResultFromCache = false
        aiError = nil
        Task { await loadLog(accountId: accountId) }
        if activeTab == .preview { Task { await runPreview() } }
    }

    private func loadLog(accountId: String) async {
        isLoadingLog = true
        defer { isLoadingLog = false }
        do {
            logEntries = try await store.client.listOutOfOfficeLog(accountId: accountId, limit: 50)
        } catch {
            errorMessage = OutOfOfficeL10n.format("ooo.error.log_failed", localeCode: locale, error.localizedDescription)
        }
    }

    private func clearLog(senderAddr: String?) async {
        guard let account = selectedAccount else { return }
        do {
            _ = try await store.client.clearOutOfOfficeLog(accountId: account.id, senderAddr: senderAddr)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if let senderAddr {
                    logEntries.removeAll { $0.senderAddr.caseInsensitiveCompare(senderAddr) == .orderedSame }
                } else {
                    logEntries.removeAll()
                }
            }
            store.showActionToast(l(senderAddr == nil ? "ooo.toast.log_cleared_all" : "ooo.toast.log_cleared"))
            if activeTab == .preview { await runPreview() }
        } catch {
            errorMessage = OutOfOfficeL10n.format("ooo.error.log_failed", localeCode: locale, error.localizedDescription)
        }
    }

    private func addExcludedDomain() {
        guard let normalized = OutOfOfficeConfig.normalizeExcludedDomain(domainInput) else { return }
        if !draft.excludedDomains.contains(normalized) { draft.excludedDomains.append(normalized) }
        domainInput = ""
    }

    private func saveDraft() async {
        guard selectedAccount != nil else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            let saved = try await store.client.setOutOfOffice(effectiveDraft)
            savedConfigs[saved.accountId] = saved
            draft = saved
            store.showActionToast(l("ooo.toast.saved"))
            if activeTab == .preview { await runPreview() }
        } catch {
            errorMessage = OutOfOfficeL10n.format("ooo.error.save_failed", localeCode: locale, error.localizedDescription)
        }
    }

    private func runPreview() async {
        guard let account = selectedAccount else { return }
        isLoadingPreview = true
        errorMessage = nil
        defer { isLoadingPreview = false }
        do {
            previewReport = try await store.client.previewOutOfOffice(accountId: account.id, config: effectiveDraft, limit: 20)
        } catch {
            errorMessage = OutOfOfficeL10n.format("ooo.error.preview_failed", localeCode: locale, error.localizedDescription)
        }
    }
}
