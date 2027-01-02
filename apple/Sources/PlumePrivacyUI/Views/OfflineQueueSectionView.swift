import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

struct OfflineQueueSectionView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var aiAuditReport: OfflineQueueAiAuditReport? = nil
    @State var isRunningAiAudit: Bool = false
    @State var isReplayingSafeOnly: Bool = false
    @State var isAiDrawerExpanded: Bool = false
    @State var showOfflineQueueAiStudio: Bool = false
    @State var aiAuditError: String? = nil
    @State var aiFeedbackMessage: String? = nil
    @State var aiAuditTask: Task<Void, Never>? = nil

    var body: some View {
        let snapshot = store.offlineQueue
        SettingsSectionCard(
            title: store.l("offline_queue.title"),
            headerAccessory: {
                HStack(spacing: PlumeMetrics.space2) {
                    offlineQueueAiHeaderButton

                    if snapshot.totalCount > 0 {
                        summaryBadge(for: snapshot)

                        Button {
                            Task { await store.retryOfflineMutations(id: nil) }
                        } label: {
                            HStack(spacing: 4) {
                                if store.isRetryingAllOfflineMutations {
                                    ProgressView()
                                        .controlSize(.mini)
                                } else {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                Text(store.l("offline_queue.retry_all"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                        .disabled(store.isRetryingAllOfflineMutations)
                    }
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 0) {
                if snapshot.items.isEmpty {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.accentSuccess)
                        Text(store.l("offline_queue.empty"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 4)
                } else {
                    ForEach(Array(snapshot.items.enumerated()), id: \.element.id) { index, item in
                        if index > 0 {
                            SettingsRowDivider()
                        }
                        mutationRow(for: item)
                    }
                }

                if let err = store.offlineQueueError, !err.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    SettingsRowDivider()
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: PlumeMetrics.space2) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 11.5))
                                .foregroundStyle(palette.accentDanger)
                                .accessibilityHidden(true)
                            Text(store.l("offline_queue.error"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.accentDanger)
                        }
                        SyncErrorDisclosureView(
                            error: err,
                            title: store.l("diagnostics.error.details")
                        )
                        .padding(.leading, 16)
                    }
                    .padding(.top, 6)
                }

                offlineQueueAiDrawerSection

                SettingsRowDivider()
                Text(store.l("offline_queue.note"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.top, 6)
            }
        }
        .sheet(isPresented: $showOfflineQueueAiStudio) {
            offlineQueueAiStudioSheet
        }
        .task {
            await bootstrapOfflineQueueAiIfNeeded()
        }
        .onChange(of: store.offlineQueue) { _, _ in
            scheduleOfflineQueueAiAudit(forceRefresh: false)
        }
        .onDisappear {
            aiAuditTask?.cancel()
            aiAuditTask = nil
        }
    }

    @ViewBuilder
    private func mutationRow(for item: OfflineMutationItem) -> some View {
        let isRetrying = item.status == .retrying
            || store.retryingOfflineMutationIds.contains(item.id)
            || store.isRetryingAllOfflineMutations
        let isDiscarding = store.discardingOfflineMutationIds.contains(item.id)
        let account = store.accounts.first { $0.id == item.accountId }
        let context = SyncActionContext.QueuedMutation(
            item: item,
            accountName: account?.displayName,
            accountEmail: account?.email.address,
            localeCode: store.effectiveLocaleCode
        )

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                Circle()
                    .fill(statusColor(for: item.status))
                    .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(context.operation)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        statusPill(for: item.status)

                        Text(context.account.name)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.surfaceSubtle)
                            )
                            .lineLimit(1)
                            .help(context.account.fullName)
                    }

                    Text(context.subject)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(context.subject)
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    Button {
                        Task { await store.retryOfflineMutations(id: item.id) }
                    } label: {
                        if isRetrying {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .controlSize(.mini)
                                Text(context.retryTitle(isBusy: isRetrying))
                            }
                        } else {
                            Text(context.retryTitle(isBusy: isRetrying))
                        }
                    }
                    .buttonStyle(
                        SettingsActionButtonStyle(variant: item.status == .failed ? .primary : .secondary)
                    )
                    .disabled(isRetrying || isDiscarding)
                    .accessibilityLabel(context.retryLabel(isBusy: isRetrying))

                    Button {
                        Task { await store.discardOfflineMutation(id: item.id) }
                    } label: {
                        if isDiscarding {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Text(context.discardTitle)
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .disabled(isRetrying || isDiscarding)
                    .accessibilityLabel(context.discardLabel)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                SyncRetryTimingLabel(
                    timing: .queue(
                        status: item.status,
                        isBusy: isRetrying,
                        attempts: item.attempts,
                        maxAttempts: item.maxAttempts,
                        nextRetryTs: item.nextRetryTs
                    ),
                    localeCode: store.effectiveLocaleCode
                )

                SyncErrorDisclosureView(
                    error: item.lastError,
                    title: store.l("diagnostics.error.details")
                )
            }
            .padding(.leading, 16)
        }
        .padding(.vertical, 6)
    }

    private func summaryBadge(for snapshot: OfflineQueueSnapshot) -> some View {
        let text: String
        let fg: Color
        let bg: Color
        if snapshot.failedCount > 0 && snapshot.pendingCount > 0 {
            text = String(
                format: store.l("offline_queue.summary.mixed"),
                snapshot.pendingCount,
                snapshot.failedCount
            )
            fg = palette.accentDanger
            bg = palette.accentDangerSoft
        } else if snapshot.failedCount > 0 {
            text = String(format: store.l("offline_queue.summary.failed"), snapshot.failedCount)
            fg = palette.accentDanger
            bg = palette.accentDangerSoft
        } else {
            text = String(format: store.l("offline_queue.summary.pending"), snapshot.pendingCount)
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }

        return Text(text)
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .monospacedDigit()
    }

    private func statusPill(for status: OfflineMutationStatus) -> some View {
        Text(statusLabel(for: status))
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(statusColor(for: status))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule(style: .continuous)
                    .fill(statusSoftBackground(for: status))
            )
    }

    private func statusColor(for status: OfflineMutationStatus) -> Color {
        switch status {
        case .pending: return palette.accentWarning
        case .retrying: return palette.accentPrimary
        case .failed: return palette.accentDanger
        }
    }

    private func statusSoftBackground(for status: OfflineMutationStatus) -> Color {
        switch status {
        case .pending: return palette.accentWarningSoft
        case .retrying: return palette.accentPrimarySoft
        case .failed: return palette.accentDangerSoft
        }
    }

    private func statusLabel(for status: OfflineMutationStatus) -> String {
        switch status {
        case .pending: return store.l("offline_queue.status.pending")
        case .retrying: return store.l("offline_queue.status.retrying")
        case .failed: return store.l("offline_queue.status.failed")
        }
    }
}
