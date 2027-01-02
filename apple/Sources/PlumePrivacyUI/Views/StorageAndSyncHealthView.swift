import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

package struct StorageAndSyncHealthView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showSearchIndexHealth = false
    @State private var searchIndexRefreshToken = 0
    @State var showAiDoctorSheet = false
    @State var isAiDoctorDrawerExpanded = false
    @State var aiDoctorReport: SyncStorageAiDiagnosticReport? = nil
    @State var isRunningAiDoctor = false
    @State var aiDoctorError: String? = nil
    @State var aiDoctorTask: Task<Void, Never>? = nil
    @State var aiDoctorInitialTab: SyncStorageAiDoctorTab = .syncTranslator


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
            aiDoctorDrawerSection
            syncHealthCard
            OfflineQueueSectionView(store: store)
            storageCard
            SearchIndexHealthEntryCardView(
                store: store,
                refreshToken: searchIndexRefreshToken,
                onOpenStudio: { showSearchIndexHealth = true }
            )
            StorageSpaceHogsCardView(store: store)
            DuplicateCleanerCardView(store: store)
        }
        .sheet(
            isPresented: $showSearchIndexHealth,
            onDismiss: { searchIndexRefreshToken &+= 1 }
        ) {
            SearchIndexHealthSheetView(store: store)
        }
        .sheet(isPresented: $showAiDoctorSheet) {
            aiDoctorSheetContent
        }
        .task {
            await store.refreshDiagnostics()
            await runAiDoctorDiagnosis(forceRefresh: false)
        }
        .onChange(of: store.isConnected) { _, connected in
            if connected, store.syncHealthReport == nil || store.storageBreakdown == nil {
                Task {
                    await store.refreshDiagnostics()
                    await runAiDoctorDiagnosis(forceRefresh: false)
                }
            }
        }
        .onDisappear {
            aiDoctorTask?.cancel()
            aiDoctorTask = nil
        }
    }

    // MARK: - Sync Health Diagnostics Card

    private var syncHealthCard: some View {
        SettingsSectionCard(
            title: store.l("diagnostics.sync_health.title"),
            headerAccessory: {
                Button {
                    Task {
                        await store.refreshDiagnostics()
                        await runAiDoctorDiagnosis(forceRefresh: false)
                    }
                } label: {
                    HStack(spacing: 4) {
                        if store.isLoadingDiagnostics {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(store.l("diagnostics.sync_health.refresh"))
                            .plumeFont(PlumeTypography.caption)
                    }
                    .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .disabled(store.isLoadingDiagnostics)
            }
        ) {
            let syncState = DiagnosticsStateResolver.resolveSyncHealth(
                report: store.syncHealthReport,
                isLoading: store.isLoadingDiagnostics,
                error: store.diagnosticsError
            )
            switch syncState {
            case .loading:
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.l("diagnostics.loading"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
            case .error(let err):
                diagnosticsErrorRow(message: err)
            case .empty:
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    Text(store.l("diagnostics.sync_health.empty"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 4)
                    if let err = store.diagnosticsError {
                        diagnosticsErrorRow(message: err)
                    }
                }
            case .loaded:
                let entries = store.syncHealthReport?.accounts ?? []
                VStack(spacing: 0) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            SettingsRowDivider()
                        }
                        syncHealthRow(for: item)
                    }
                    if let err = store.diagnosticsError {
                        SettingsRowDivider()
                        diagnosticsErrorRow(message: err)
                    }
                }
            }
        }
    }

    private func diagnosticsErrorRow(message: String?) -> some View {
        let summary = store.l("diagnostics.error.load_failed")
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentDanger)
                    .accessibilityHidden(true)
                Text(summary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                Spacer(minLength: PlumeMetrics.space2)
                Button {
                    Task { await store.refreshDiagnostics() }
                } label: {
                    Text(store.l("diagnostics.sync_health.retry"))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                .disabled(store.isLoadingDiagnostics)
            }
            SyncErrorDisclosureView(
                error: message == summary ? nil : message,
                title: store.l("diagnostics.error.details")
            )
            .padding(.leading, 16)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func syncHealthRow(for item: AccountSyncHealth) -> some View {
        let isRetrying = store.retryingAccountIds.contains(item.accountId)
            || store.syncingAccountIds.contains(item.accountId)
        let showRetryUrgent = item.state == .backoff || item.state == .error
        let account = SyncActionContext.Account(
            name: item.displayName,
            email: item.email,
            localeCode: store.effectiveLocaleCode
        )
        let actionTitle = account.syncTitle(state: item.state, isBusy: isRetrying)
        let lastSync = "\(item.email) · \(lastSyncDescription(for: item))"

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                Circle()
                    .fill(statusColor(for: item.state))
                    .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(account.name)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .help(account.fullName)

                        statusPill(for: item.state)
                    }

                    Text(lastSync)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(lastSync)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    Task { await store.retryAccountSync(item.accountId) }
                } label: {
                    if isRetrying {
                        HStack(spacing: 5) {
                            ProgressView()
                                .controlSize(.mini)
                            Text(actionTitle)
                        }
                    } else {
                        Text(actionTitle)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: showRetryUrgent ? .primary : .secondary))
                .disabled(isRetrying || item.state == .disabled)
                .accessibilityLabel(account.syncLabel(state: item.state, isBusy: isRetrying))
            }

            SyncRetryTimingLabel(
                timing: .account(
                    state: item.state,
                    isBusy: isRetrying,
                    failures: item.consecutiveErrors,
                    nextRetryTs: item.nextRetryTs
                ),
                localeCode: store.effectiveLocaleCode
            )
            .padding(.leading, 16)
            if let error = item.lastError, !error.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                SyncErrorDisclosureView(error: error, title: store.l("diagnostics.error.details"))
                    .padding(.leading, 16)
            }
        }
        .padding(.vertical, 6)
    }

    private func statusPill(for state: SyncHealthState) -> some View {
        Text(statusLabel(for: state))
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(statusColor(for: state))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(statusSoftBackground(for: state))
            )
    }

    private func statusColor(for state: SyncHealthState) -> Color {
        switch state {
        case .healthy, .idle:
            return palette.accentSuccess
        case .syncing:
            return palette.accentPrimary
        case .backoff:
            return palette.accentWarning
        case .error:
            return palette.accentDanger
        case .disabled:
            return palette.inkTertiary
        }
    }

    private func statusSoftBackground(for state: SyncHealthState) -> Color {
        switch state {
        case .healthy, .idle:
            return palette.accentSuccessSoft
        case .syncing:
            return palette.accentPrimarySoft
        case .backoff:
            return palette.accentWarningSoft
        case .error:
            return palette.accentDangerSoft
        case .disabled:
            return palette.surfaceSubtle
        }
    }

    private func statusLabel(for state: SyncHealthState) -> String {
        switch state {
        case .healthy: return store.l("diagnostics.sync_health.state.healthy")
        case .idle: return store.l("diagnostics.sync_health.state.idle")
        case .syncing: return store.l("diagnostics.sync_health.state.syncing")
        case .backoff: return store.l("diagnostics.sync_health.state.backoff")
        case .error: return store.l("diagnostics.sync_health.state.error")
        case .disabled: return store.l("diagnostics.sync_health.state.disabled")
        }
    }

    private func lastSyncDescription(for item: AccountSyncHealth) -> String {
        guard let ts = item.lastSyncTs else {
            return store.l("diagnostics.sync_health.never_synced")
        }
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let formatted = relativeTimeString(for: date)
        return String(format: store.l("diagnostics.sync_health.last_sync"), formatted)
    }

    private func relativeTimeString(for date: Date) -> String {
        PlumeRelativeTimeFormatter.string(for: date, localeCode: store.effectiveLocaleCode)
    }

    // MARK: - Local Storage & Cache Card

    private var storageCard: some View {
        let breakdown = store.storageBreakdown
        let totalText = breakdown.map {
            PlumeByteFormatter.format($0.effectiveTotalBytes, localeCode: store.effectiveLocaleCode)
        } ?? "—"

        return SettingsSectionCard(
            title: store.l("diagnostics.storage.title"),
            headerAccessory: {
                Text(String(format: store.l("diagnostics.storage.total_on_disk"), totalText))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .monospacedDigit()
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let breakdown {
                    segmentedBar(for: breakdown)
                    segmentLegend(for: breakdown)

                    if !breakdown.accounts.isEmpty {
                        SettingsRowDivider()
                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.l("diagnostics.storage.per_account"))
                                .plumeFont(PlumeTypography.sectionHeader)
                                .foregroundStyle(palette.inkSecondary)

                            ForEach(breakdown.accounts) { acct in
                                HStack(spacing: PlumeMetrics.space2) {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(acct.displayName)
                                            .plumeFont(PlumeTypography.callout)
                                            .foregroundStyle(palette.inkPrimary)
                                            .lineLimit(1)
                                        Text(
                                            PlumeStorageFormatter.accountMeta(
                                                messageCount: acct.messageCount,
                                                attachmentCount: acct.attachmentCount,
                                                localeCode: store.effectiveLocaleCode
                                            )
                                        )
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                    }

                                    Spacer(minLength: 8)

                                    Text(PlumeByteFormatter.format(acct.totalBytes, localeCode: store.effectiveLocaleCode))
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkSecondary)
                                        .monospacedDigit()
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                } else if DiagnosticsStateResolver.resolveStorage(
                    breakdown: breakdown,
                    isLoading: store.isLoadingDiagnostics,
                    error: store.diagnosticsError
                ) == .loading {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text(store.l("diagnostics.loading"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }
                } else {
                    diagnosticsErrorRow(message: store.diagnosticsError)
                }

                SettingsRowDivider()

                // Maintenance actions
                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        Task { await store.pruneAttachmentCache(olderThanDays: 30) }
                    } label: {
                        HStack(spacing: 5) {
                            if store.isPruningCache {
                                ProgressView()
                                    .controlSize(.mini)
                            }
                            Text(store.l("diagnostics.storage.action.prune_30d"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .disabled(store.isPruningCache || store.isVacuumingStorage)

                    Button {
                        Task { await store.clearAiCache() }
                    } label: {
                        HStack(spacing: 5) {
                            if store.isClearingAiCache {
                                ProgressView()
                                    .controlSize(.mini)
                            }
                            Text(store.l("diagnostics.storage.action.clear_ai"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .disabled(store.isClearingAiCache || store.isVacuumingStorage)

                    Button {
                        Task { await store.vacuumDatabase() }
                    } label: {
                        HStack(spacing: 5) {
                            if store.isVacuumingStorage {
                                ProgressView()
                                    .controlSize(.mini)
                            }
                            Text(store.l("diagnostics.storage.action.vacuum"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .disabled(store.isVacuumingStorage || store.isPruningCache || store.isClearingAiCache)

                    Spacer(minLength: 0)
                }

                if let feedback = store.storageActionFeedback {
                    HStack(spacing: 6) {
                        Image(systemName: store.storageActionIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(store.storageActionIsError ? palette.accentDanger : palette.accentSuccess)
                        Text(feedback)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(store.storageActionIsError ? palette.accentDanger : palette.inkPrimary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: PlumeMetrics.radiusSm, style: .continuous)
                            .fill(store.storageActionIsError ? palette.accentDangerSoft : palette.accentSuccessSoft)
                    )
                    .transition(.opacity)
                }

                Text(store.l("diagnostics.storage.note"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .animation(
                PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                value: store.storageActionFeedback
            )
        }
    }

    private func segmentedBar(for breakdown: StorageBreakdown) -> some View {
        GeometryReader { geo in
            let totalWidth = max(geo.size.width, 1)
            let layoutSegments = breakdown.barWidths(
                totalWidth: Double(totalWidth),
                minWidth: 4,
                gap: 2
            )
            HStack(spacing: 2) {
                if layoutSegments.isEmpty {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(palette.surfaceSubtle)
                        .frame(width: totalWidth)
                } else {
                    ForEach(layoutSegments, id: \.kind) { seg in
                        RoundedRectangle(cornerRadius: 3, style: .continuous)
                            .fill(segmentColor(for: seg.kind))
                            .frame(width: CGFloat(seg.width))
                    }
                }
            }
        }
        .frame(height: 10)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(palette.surfaceSubtle)
        )
    }

    private func segmentLegend(for breakdown: StorageBreakdown) -> some View {
        LazyVGrid(
            columns: [
                GridItem(.flexible(), spacing: PlumeMetrics.space6, alignment: .leading),
                GridItem(.flexible(), spacing: 0, alignment: .leading),
            ],
            spacing: PlumeMetrics.space2
        ) {
            ForEach(breakdown.segments) { seg in
                HStack(spacing: 6) {
                    Circle()
                        .fill(segmentColor(for: seg.kind))
                        .frame(width: 7, height: 7)
                    Text(segmentLabel(for: seg.kind))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer(minLength: PlumeMetrics.space2)
                    Text(PlumeByteFormatter.format(seg.bytes, localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func segmentColor(for kind: StorageSegmentKind) -> Color {
        switch kind {
        case .bodies: return palette.accentPrimary
        case .attachments: return palette.accentOtp
        case .aiCache: return palette.accentAi
        case .metadata: return palette.accentStar
        }
    }

    private func segmentLabel(for kind: StorageSegmentKind) -> String {
        switch kind {
        case .bodies: return store.l("diagnostics.storage.segment.bodies")
        case .attachments: return store.l("diagnostics.storage.segment.attachments")
        case .aiCache: return store.l("diagnostics.storage.segment.ai_cache")
        case .metadata: return store.l("diagnostics.storage.segment.metadata")
        }
    }
}
