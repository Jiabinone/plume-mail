import PlumeModels
import PlumeAppCore
import SwiftUI

struct OfflineQueueSectionView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette

    var body: some View {
        let snapshot = store.offlineQueue
        SettingsSectionCard(
            title: store.l("offline_queue.title"),
            headerAccessory: {
                HStack(spacing: PlumeMetrics.space2) {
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

                SettingsRowDivider()
                Text(store.l("offline_queue.note"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.top, 6)
            }
        }
    }

    @ViewBuilder
    private func mutationRow(for item: OfflineMutationItem) -> some View {
        let isRetrying = item.status == .retrying
            || store.retryingOfflineMutationIds.contains(item.id)
            || store.isRetryingAllOfflineMutations
        let isDiscarding = store.discardingOfflineMutationIds.contains(item.id)
        let accountLabel = item.accountDisplayName ?? item.accountId

        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                Circle()
                    .fill(statusColor(for: item.status))
                    .frame(width: 8, height: 8)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(actionDescription(for: item))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        statusPill(for: item.status)

                        Text(accountLabel)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule(style: .continuous)
                                    .fill(palette.surfaceSubtle)
                            )
                            .lineLimit(1)
                    }

                    Text(item.subject.isEmpty ? item.messageId : item.subject)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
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
                                Text(store.l("offline_queue.status.retrying"))
                            }
                        } else {
                            Text(store.l("offline_queue.retry_now"))
                        }
                    }
                    .buttonStyle(
                        SettingsActionButtonStyle(variant: item.status == .failed ? .primary : .secondary)
                    )
                    .disabled(isRetrying || isDiscarding)

                    Button {
                        Task { await store.discardOfflineMutation(id: item.id) }
                    } label: {
                        if isDiscarding {
                            ProgressView()
                                .controlSize(.mini)
                        } else {
                            Text(store.l("offline_queue.discard"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .disabled(isRetrying || isDiscarding)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(metaDescription(for: item))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)

                SyncErrorDisclosureView(
                    error: item.lastError,
                    title: store.l("diagnostics.error.details")
                )
                .id(item.accountId)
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

    private func actionDescription(for item: OfflineMutationItem) -> String {
        switch item.payload {
        case .setFlags(let read, let starred):
            if let read, starred == nil {
                return store.l(read ? "offline_queue.action.mark_read" : "offline_queue.action.mark_unread")
            }
            if let starred, read == nil {
                return store.l(starred ? "offline_queue.action.star" : "offline_queue.action.unstar")
            }
            return store.l("offline_queue.action.update_flags")
        case .moveMessage(let toFolder):
            return String(format: store.l("offline_queue.action.move_to"), toFolder)
        case .deleteMessage:
            return store.l("offline_queue.action.delete")
        case .setLabels:
            return store.l("offline_queue.action.set_labels")
        }
    }

    private func metaDescription(for item: OfflineMutationItem) -> String {
        switch item.status {
        case .failed:
            return String(
                format: store.l("offline_queue.meta.failed"),
                Int(item.attempts),
                Int(item.maxAttempts)
            )
        case .retrying:
            return String(
                format: store.l("offline_queue.meta.retrying"),
                Int(item.attempts),
                Int(item.maxAttempts)
            )
        case .pending:
            let nextText: String
            if let ts = item.nextRetryTs {
                let date = Date(timeIntervalSince1970: TimeInterval(ts))
                nextText = PlumeRelativeTimeFormatter.string(for: date, localeCode: store.effectiveLocaleCode)
            } else {
                nextText = "—"
            }
            return String(
                format: store.l("offline_queue.meta.next_retry"),
                Int(item.attempts),
                Int(item.maxAttempts),
                nextText
            )
        }
    }
}
