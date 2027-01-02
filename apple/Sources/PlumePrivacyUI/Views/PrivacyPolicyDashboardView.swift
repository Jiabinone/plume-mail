#if canImport(AppKit)
import AppKit
#endif
import PlumeClient
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

package struct PrivacyPolicyDashboardView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) var openWindow
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    private enum PolicyFilter: String, CaseIterable, Identifiable {
        case all
        case trusted
        case suspicious
        case blocked

        var id: String { rawValue }

        var trustLevel: DomainTrustLevel? {
            switch self {
            case .all: return nil
            case .trusted: return .trusted
            case .suspicious: return .suspicious
            case .blocked: return .blocked
            }
        }
    }

    @State var auditReport: SecurityAuditReport? = nil
    @State private var auditError: String? = nil
    @State private var isAuditing: Bool = false
    @State var stats: PrivacyShieldStats = .empty
    @State var policies: [DomainTrustPolicy] = []
    @State private var selectedFilter: PolicyFilter = .all
    @State private var newDomain: String = ""
    @State private var newLevel: DomainTrustLevel = .trusted
    @State private var newNote: String = ""
    @State private var validationError: String? = nil
    @State private var loadError: String? = nil
    @State private var isLoading: Bool = false
    @State private var isSubmitting: Bool = false
    @State var busyDomains: Set<String> = []
    @State private var showTrackerRadarSheet: Bool = false

    // AI Mailbox Security & Domain Trust Posture Strategist
    @State var isAiPostureExpanded: Bool = true
    @State var isRunningAiPosture: Bool = false
    @State var aiPostureReport: SecurityPostureAiReport? = nil
    @State var aiPostureError: String? = nil
    @State var aiPostureLanguage: TranslationTargetLanguage = .en
    @State var hasInitializedAiPostureLang: Bool = false
    @State var showAiBilingualSecondary: Bool = true
    @State var isApplyingBatchRemediation: Bool = false
    @State var showAiComplianceSheet: Bool = false
    @State var complianceInitialDomain: String? = nil
    @State var complianceInitialIntent: SecurityComplianceIntent = .vendorAuthFixRequest
    @State var aiPostureTask: Task<Void, Never>? = nil

    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var isUsingDemoShowcase: Bool {
        isDemoActive && stats.topTrackerHosts.isEmpty
    }

    var effectiveStats: PrivacyShieldStats {
        isUsingDemoShowcase ? TrackerRadarEngine.demoShowcaseStats() : stats
    }

    private var effectivePolicyCount: Int {
        isUsingDemoShowcase ? max(stats.totalPolicyCount, policies.count) : stats.totalPolicyCount
    }

    private var filteredPolicies: [DomainTrustPolicy] {
        guard let target = selectedFilter.trustLevel else { return policies }
        return policies.filter { $0.level == target }
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
            SecurityAuditCardView(
                store: store,
                report: auditReport,
                isLoading: isLoading || isAuditing,
                errorMessage: auditError,
                busyDomains: busyDomains,
                onRescan: {
                    Task { await rescanAudit() }
                },
                onApplyDomainPolicy: { domain, level in
                    Task { await applyAuditRemediation(domain: domain, level: level) }
                },
                onOpenMessage: { messageId in
                    store.openMessageInInbox(id: messageId)
                    bringMainMailboxWindowForward()
                }
            )
            aiSecurityPostureSection
            privacyShieldOverviewCard
            domainPoliciesCard
        }
        .task {
            await reloadAll()
            initializeAiPostureIfNeeded()
        }
        .onDisappear {
            aiPostureTask?.cancel()
            aiPostureTask = nil
        }
        .sheet(isPresented: $showAiComplianceSheet) {
            aiComplianceSheetContent
        }
        .sheet(isPresented: $showTrackerRadarSheet) {
            TrackerRadarSheetView(
                store: store,
                stats: effectiveStats,
                policies: policies,
                busyDomains: busyDomains,
                isDemoSample: isUsingDemoShowcase,
                isRefreshing: isLoading,
                onApplyDomainPolicy: { domain, level in
                    await applyTrackerDomainPolicy(domain: domain, level: level)
                },
                onDeleteDomainPolicy: { domain in
                    await deletePolicy(domain)
                },
                onRefresh: {
                    await reloadAll()
                }
            )
        }
    }

    // MARK: - Privacy Shield Overview

    private var privacyShieldOverviewCard: some View {
        SettingsSectionCard(
            title: store.l("privacy.dashboard.shield_section"),
            footer: store.l("privacy.dashboard.shield_footer")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    kpiTile(
                        title: store.l("privacy.dashboard.kpi.trackers_blocked"),
                        value: "\(effectiveStats.totalTrackersBlocked)",
                        icon: "eye.slash.fill",
                        tint: palette.accentDanger
                    )
                    kpiTile(
                        title: store.l("privacy.dashboard.kpi.messages_scanned"),
                        value: "\(effectiveStats.messagesScanned)",
                        icon: "envelope.badge.shield.half.filled",
                        tint: palette.accentPrimary
                    )
                    kpiTile(
                        title: store.l("privacy.dashboard.kpi.active_policies"),
                        value: "\(effectivePolicyCount)",
                        icon: "checkmark.shield.fill",
                        tint: palette.accentSuccess
                    )
                }

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: 8) {
                        Text(store.l("privacy.dashboard.top_hosts_title"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Button {
                            showTrackerRadarSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(TrackerRadarL10n.string("tracker_radar.dashboard.inspect", localeCode: store.effectiveLocaleCode))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .help(TrackerRadarL10n.string("tracker_radar.dashboard.inspect_help", localeCode: store.effectiveLocaleCode))

                        Button {
                            Task { await reloadAll() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(store.l("privacy.dashboard.refresh"))
                                    .plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoading)
                    }

                    if let loadError {
                        HStack(spacing: 6) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                            Text(loadError)
                                .plumeFont(PlumeTypography.timestamp)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 8)
                        }
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.accentDangerSoft)
                        )
                    }

                    if effectiveStats.topTrackerHosts.isEmpty {
                        Text(store.l("privacy.dashboard.top_hosts_empty"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.vertical, PlumeMetrics.space1)
                    } else {
                        let previewHosts = Array(effectiveStats.topTrackerHosts.prefix(5))
                        let maxHits = previewHosts.map(\.blockedCount).max() ?? 1
                        VStack(spacing: 10) {
                            ForEach(previewHosts) { stat in
                                trackerHostRow(stat, maxCount: maxHits)
                            }
                        }
                        if isUsingDemoShowcase {
                            Text(TrackerRadarL10n.string("tracker_radar.dashboard.demo_hint", localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                        }
                    }
                }
            }
        }
    }

    private func kpiTile(title: String, value: String, icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 19, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.75))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func trackerHostRow(_ stat: TrackerHostStat, maxCount: Int) -> some View {
        let fraction = DomainTrustPolicyHelper.barWidthFraction(count: stat.blockedCount, maxCount: maxCount)
        let attribution = TrackerRadarEngine.attribute(host: stat.host)
        let badgeFg: Color = switch attribution.risk {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentPrimary
        }
        let badgeBg: Color = switch attribution.risk {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .low: palette.accentPrimarySoft
        }
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(stat.host)
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(attribution.displayVendorName(localeCode: store.effectiveLocaleCode))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(badgeFg)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(badgeBg))
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(store.lf("privacy.dashboard.host_hits", Int64(stat.blockedCount), Int64(stat.messageCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(palette.borderSubtle.opacity(palette.isDark ? 0.9 : 0.7))
                        .frame(height: 3.5)
                    Capsule()
                        .fill(palette.accentDanger.opacity(palette.isDark ? 0.68 : 0.54))
                        .frame(width: max(6, geo.size.width * fraction), height: 3.5)
                }
            }
            .frame(height: 3.5)
        }
    }

    // MARK: - Domain Trust Policies

    private var domainPoliciesCard: some View {
        SettingsSectionCard(
            title: store.lf("privacy.dashboard.policies_section", Int64(policies.count)),
            footer: store.l("privacy.dashboard.policies_footer")
        ) {
            VStack(alignment: .leading, spacing: 10) {
                addPolicyForm

                SettingsRowDivider()

                policyFilterBar

                if filteredPolicies.isEmpty {
                    VStack(spacing: PlumeMetrics.space2) {
                        ZStack {
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                                .fill(palette.surfaceSubtle)
                                .frame(width: 38, height: 38)
                            Image(systemName: "checkmark.shield")
                                .font(.system(size: 16, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Text(store.l("privacy.dashboard.policies_empty_title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(store.l("privacy.dashboard.policies_empty_desc"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 360)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, PlumeMetrics.space3)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(filteredPolicies.enumerated()), id: \.element.id) { idx, policy in
                            if idx > 0 {
                                SettingsRowDivider()
                                    .padding(.vertical, 4)
                            }
                            policyRow(policy)
                                .padding(.vertical, 3)
                        }
                    }
                    .padding(.bottom, 2)
                }
            }
        }
    }

    private var policyFilterBar: some View {
        HStack(spacing: 3) {
            ForEach(PolicyFilter.allCases) { filter in
                let isSelected = selectedFilter == filter
                let label: String = switch filter {
                case .all:
                    store.l("security.policy.filter.all")
                case .trusted:
                    DomainTrustLevel.trusted.localizedTitle(localeCode: store.effectiveLocaleCode)
                case .suspicious:
                    DomainTrustLevel.suspicious.localizedTitle(localeCode: store.effectiveLocaleCode)
                case .blocked:
                    DomainTrustLevel.blocked.localizedTitle(localeCode: store.effectiveLocaleCode)
                }
                Button {
                    selectedFilter = filter
                } label: {
                    Text(label)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
    }

    private var addPolicyForm: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                TextField(store.l("privacy.dashboard.domain_placeholder"), text: $newDomain)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5))
                    .onChange(of: newDomain) { _, _ in
                        if validationError != nil {
                            validationError = nil
                        }
                    }
                    .onSubmit {
                        Task { await submitNewPolicy() }
                    }

                Picker("", selection: $newLevel) {
                    ForEach(DomainTrustLevel.allCases) { level in
                        Text(level.localizedTitle(localeCode: store.effectiveLocaleCode))
                            .tag(level)
                    }
                }
                .labelsHidden()
                .frame(width: 112)

                Button(store.l("privacy.dashboard.add_policy")) {
                    Task { await submitNewPolicy() }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isSubmitting || newDomain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if !newDomain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !newNote.isEmpty {
                TextField(store.l("privacy.dashboard.note_placeholder"), text: $newNote)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                    .onSubmit {
                        Task { await submitNewPolicy() }
                    }
            }

            if let err = validationError {
                HStack(spacing: 5) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                    Text(err)
                        .plumeFont(PlumeTypography.timestamp)
                }
                .foregroundStyle(palette.accentDanger)
            }
        }
    }

    private func policyRow(_ policy: DomainTrustPolicy) -> some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: policy.level.symbolName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(color(for: policy.level))
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 2) {
                Text(policy.domain)
                    .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !policy.note.isEmpty {
                    Text(DomainTrustPolicyHelper.localizedNote(policy.note, localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Menu {
                ForEach(DomainTrustLevel.allCases) { level in
                    Button {
                        Task { await updatePolicyLevel(policy, to: level) }
                    } label: {
                        Label(
                            level.localizedTitle(localeCode: store.effectiveLocaleCode),
                            systemImage: level.symbolName
                        )
                    }
                }
            } label: {
                Text(policy.level.localizedTitle(localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(color(for: policy.level))
            }
            .menuStyle(.borderlessButton)
            .tint(color(for: policy.level))
            .fixedSize()
            .disabled(busyDomains.contains(policy.domain))

            Button(store.l("action.remove"), role: .destructive) {
                Task { await deletePolicy(policy.domain) }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
            .disabled(busyDomains.contains(policy.domain))
        }
    }

    // MARK: - Helpers & Actions

    private func color(for level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: return palette.accentSuccess
        case .suspicious: return palette.accentWarning
        case .blocked: return palette.accentDanger
        }
    }

    private func softBackground(for level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: return palette.accentSuccessSoft
        case .suspicious: return palette.accentWarningSoft
        case .blocked: return palette.accentDangerSoft
        }
    }

    private func bringMainMailboxWindowForward() {
        #if canImport(AppKit)
        guard !NSApp.windows.isEmpty else { return }
        if let mainWindow = NSApp.windows.first(where: { window in
            let rawId = window.identifier?.rawValue ?? ""
            return rawId == "main" || rawId.hasPrefix("main-")
        }) {
            mainWindow.makeKeyAndOrderFront(nil)
            return
        }
        if let fallback = NSApp.windows.first(where: { window in
            let rawId = window.identifier?.rawValue ?? ""
            return window.isVisible && !rawId.contains("settings") && window !== NSApp.keyWindow
        }) {
            fallback.makeKeyAndOrderFront(nil)
        }
        #endif
    }

    private func reloadAll() async {
        isLoading = true
        defer { isLoading = false }
        async let auditTask: Void = rescanAudit()
        do {
            async let fetchedStats = store.client.privacyShieldStats(topLimit: 24)
            async let fetchedPolicies = store.client.listDomainTrustPolicies(level: nil)
            let (s, p) = try await (fetchedStats, fetchedPolicies)
            stats = s
            policies = p
            loadError = nil
        } catch {
            loadError = error.localizedDescription
        }
        await auditTask
    }

    private func rescanAudit() async {
        guard !isAuditing else { return }
        isAuditing = true
        defer { isAuditing = false }
        do {
            auditReport = try await store.client.auditInboxSecurity(
                accountId: nil,
                limit: 200,
                maxFindings: 30
            )
            auditError = nil
        } catch {
            auditError = error.localizedDescription
        }
    }

    func applyAuditRemediation(domain: String, level: DomainTrustLevel) async {
        guard !busyDomains.contains(domain) else { return }
        busyDomains.insert(domain)
        defer { busyDomains.remove(domain) }
        do {
            _ = try await store.client.upsertDomainTrustPolicy(
                domain: domain,
                level: level,
                note: nil
            )
            auditError = nil
            await reloadAll()
        } catch {
            auditError = error.localizedDescription
        }
    }

    private func applyTrackerDomainPolicy(domain: String, level: DomainTrustLevel) async {
        guard !busyDomains.contains(domain) else { return }
        busyDomains.insert(domain)
        defer { busyDomains.remove(domain) }
        do {
            _ = try await store.client.upsertDomainTrustPolicy(
                domain: domain,
                level: level,
                note: nil
            )
            loadError = nil
            await reloadAll()
        } catch {
            loadError = error.localizedDescription
        }
    }

    private func submitNewPolicy() async {
        guard !isSubmitting else { return }
        guard let normalized = DomainTrustPolicyHelper.normalizeDomainInput(newDomain) else {
            validationError = store.l("privacy.dashboard.invalid_domain")
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            _ = try await store.client.upsertDomainTrustPolicy(
                domain: normalized,
                level: newLevel,
                note: newNote.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            newDomain = ""
            newNote = ""
            validationError = nil
            await reloadAll()
        } catch {
            validationError = error.localizedDescription
        }
    }

    private func updatePolicyLevel(_ policy: DomainTrustPolicy, to level: DomainTrustLevel) async {
        guard policy.level != level, !busyDomains.contains(policy.domain) else { return }
        busyDomains.insert(policy.domain)
        defer { busyDomains.remove(policy.domain) }
        do {
            _ = try await store.client.upsertDomainTrustPolicy(
                domain: policy.domain,
                level: level,
                note: policy.note
            )
            await reloadAll()
        } catch {
            validationError = error.localizedDescription
        }
    }

    private func deletePolicy(_ domain: String) async {
        guard !busyDomains.contains(domain) else { return }
        busyDomains.insert(domain)
        defer { busyDomains.remove(domain) }
        do {
            _ = try await store.client.deleteDomainTrustPolicy(domain: domain)
            await reloadAll()
        } catch {
            validationError = error.localizedDescription
        }
    }
}
