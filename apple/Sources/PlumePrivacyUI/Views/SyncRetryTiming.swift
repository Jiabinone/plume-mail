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

    package static func refreshDelay(remaining: TimeInterval) -> TimeInterval? {
        guard remaining > 0 else { return nil }
        // 分钟级文案不需要逐秒重绘，进入最后一分钟再跟随可见的秒数。
        return remaining > 60 ? min(30, remaining - 60) : min(1, remaining)
    }

    package func description(at now: Date, localeCode: String) -> String? {
        switch self {
        case let .account(state, _, failures, _):
            let count = failures == 0 ? nil : L10n.format(
                failures == 1 ? "diagnostics.sync_health.error_count.one" : "diagnostics.sync_health.error_count",
                localeCode: localeCode, Int(failures)
            )
            guard let deadline else { return count }
            let status: String
            if deadline <= now {
                // 退避账号已在名称旁显示等待状态。
                guard state != .backoff else { return count }
                status = L10n.string("diagnostics.sync_health.state.backoff", localeCode: localeCode)
            } else {
                let relative = PlumeRelativeTimeFormatter.string(for: deadline, relativeTo: now, localeCode: localeCode)
                status = L10n.format("diagnostics.sync_health.next_retry", localeCode: localeCode, relative)
            }
            guard let count else { return status }
            return L10n.format("diagnostics.sync_health.error_meta", localeCode: localeCode, count, status)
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
                        guard let delay = SyncRetryTiming.refreshDelay(remaining: remaining) else { return }
                        do {
                            try await Task.sleep(for: .seconds(delay))
                        } catch {
                            return
                        }
                    }
                }
        }
    }
}
