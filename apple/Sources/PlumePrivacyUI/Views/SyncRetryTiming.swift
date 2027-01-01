import PlumeAppCore
import PlumeModels
import SwiftUI

@MainActor
package enum SyncRetryTiming {
    case account(state: SyncHealthState, isBusy: Bool, failures: UInt32, nextRetryTs: Int64?)
    case queue(status: OfflineMutationStatus, isBusy: Bool, attempts: UInt32, maxAttempts: UInt32, nextRetryTs: Int64?)

    package var deadline: Date? {
        let timestamp: Int64?
        switch self {
        case let .account(state, isBusy, _, nextRetryTs) where !isBusy && state != .syncing && state != .disabled:
            timestamp = nextRetryTs
        case let .queue(status, isBusy, _, _, nextRetryTs) where status == .pending && !isBusy:
            timestamp = nextRetryTs
        default:
            timestamp = nil
        }
        return timestamp.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    package func description(at now: Date, localeCode: String) -> String? {
        switch self {
        case let .account(_, _, failures, _):
            let count = Int(failures)
            if let deadline {
                if deadline <= now {
                    if count == 0 {
                        return L10n.string("diagnostics.sync_health.state.backoff", localeCode: localeCode)
                    }
                    return L10n.format("diagnostics.sync_health.error_waiting", localeCode: localeCode, count)
                }
                let relative = PlumeRelativeTimeFormatter.string(for: deadline, relativeTo: now, localeCode: localeCode)
                if count == 0 {
                    return L10n.format("diagnostics.sync_health.next_retry", localeCode: localeCode, relative)
                }
                return L10n.format("diagnostics.sync_health.error_meta", localeCode: localeCode, count, relative)
            }
            guard count > 0 else { return nil }
            return L10n.format("diagnostics.sync_health.error_count", localeCode: localeCode, count)
        case let .queue(status, isBusy, attempts, maxAttempts, _):
            let count = Int(attempts)
            let limit = Int(maxAttempts)
            if status == .failed {
                return L10n.format("offline_queue.meta.failed", localeCode: localeCode, count, limit)
            }
            if status == .retrying || isBusy {
                return L10n.format("offline_queue.meta.retrying", localeCode: localeCode, count, limit)
            }
            guard let deadline else {
                return L10n.format("offline_queue.meta.attempts", localeCode: localeCode, count, limit)
            }
            if deadline <= now {
                return L10n.format("offline_queue.meta.waiting", localeCode: localeCode, count, limit)
            }
            let relative = PlumeRelativeTimeFormatter.string(for: deadline, relativeTo: now, localeCode: localeCode)
            return L10n.format("offline_queue.meta.next_retry", localeCode: localeCode, count, limit, relative)
        }
    }
}

struct SyncRetryTimingLabel: View {
    let timing: SyncRetryTiming
    let localeCode: String
    @Environment(\.plumePalette) private var palette
    @State private var isVisible = false
    @State private var now = Date()

    var body: some View {
        if let description = timing.description(at: now, localeCode: localeCode) {
            let activeDeadline = isVisible ? timing.deadline : nil
            Text(description)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .onScrollVisibilityChange(threshold: 0.01) { isVisible = $0 }
                .task(id: activeDeadline) {
                    guard let activeDeadline else { return }
                    // 只刷新可见文案，到点更新一次后停止。
                    while !Task.isCancelled {
                        let currentTime = Date()
                        now = currentTime
                        let remaining = activeDeadline.timeIntervalSince(currentTime)
                        guard remaining > 0 else { return }
                        do {
                            try await Task.sleep(for: .seconds(min(remaining, 30)))
                        } catch {
                            return
                        }
                    }
                }
        }
    }
}
