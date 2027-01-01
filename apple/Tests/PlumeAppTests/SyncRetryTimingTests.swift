import Foundation
import PlumeModels
import PlumePrivacyUI
import Testing

@MainActor
@Suite struct SyncRetryTimingTests {
    private let now = Date(timeIntervalSince1970: 1_767_000_000)

    @Test(arguments: ["en", "zh-Hans"])
    func accountAvoidsRepeatingTheWaitingBadgeAfterTheDeadline(localeCode: String) {
        let deadline = now.addingTimeInterval(180)
        let timing = SyncRetryTiming.account(
            state: .backoff, isBusy: false, failures: 2,
            nextRetryTs: Int64(deadline.timeIntervalSince1970)
        )
        let relative = PlumeRelativeTimeFormatter.string(for: deadline, relativeTo: now, localeCode: localeCode)
        let future = localeCode == "en"
            ? "2 consecutive failures · Next retry \(relative)"
            : "连续失败 2 次 · 下次重试 \(relative)"
        let waiting = localeCode == "en" ? "2 consecutive failures" : "连续失败 2 次"

        #expect(timing.description(at: now, localeCode: localeCode) == future)
        #expect(timing.description(at: deadline, localeCode: localeCode) == waiting)
        #expect(timing.description(at: deadline.addingTimeInterval(180), localeCode: localeCode) == waiting)
    }

    @Test func accountKeepsNoPlanAndInProgressStates() {
        let timestamp = Int64(now.timeIntervalSince1970)
        let waiting = SyncRetryTiming.account(state: .backoff, isBusy: false, failures: 0, nextRetryTs: timestamp)
        let healthy = SyncRetryTiming.account(state: .healthy, isBusy: false, failures: 0, nextRetryTs: nil)
        let failed = SyncRetryTiming.account(state: .error, isBusy: false, failures: 3, nextRetryTs: nil)
        let syncing = SyncRetryTiming.account(state: .syncing, isBusy: false, failures: 3, nextRetryTs: timestamp)
        let retrying = SyncRetryTiming.account(state: .backoff, isBusy: true, failures: 3, nextRetryTs: timestamp)

        #expect(waiting.description(at: now, localeCode: "en") == nil)
        #expect(healthy.description(at: now, localeCode: "en") == nil)
        #expect(failed.description(at: now, localeCode: "en") == "3 consecutive failures")
        #expect(syncing.description(at: now, localeCode: "en") == "3 consecutive failures")
        #expect(retrying.description(at: now, localeCode: "en") == "3 consecutive failures")
        #expect(syncing.deadline == nil)
        #expect(retrying.deadline == nil)
    }

    @Test func waitingForAnAccountWithoutABackoffBadgeKeepsTheExplanation() {
        let timing = SyncRetryTiming.account(
            state: .error, isBusy: false, failures: 1, nextRetryTs: Int64(now.timeIntervalSince1970)
        )
        #expect(timing.description(at: now, localeCode: "en") == "1 failure · Waiting to retry")
        #expect(timing.description(at: now, localeCode: "zh-Hans") == "失败 1 次 · 等待重试")
    }

    @Test func refreshesCountdownOnlyAsLongAsNeeded() {
        #expect(SyncRetryTiming.refreshDelay(remaining: 180) == 30)
        #expect(SyncRetryTiming.refreshDelay(remaining: 65) == 5)
        #expect(SyncRetryTiming.refreshDelay(remaining: 59) == 1)
        #expect(SyncRetryTiming.refreshDelay(remaining: 0.25) == 0.25)
        #expect(SyncRetryTiming.refreshDelay(remaining: 0) == nil)
        #expect(SyncRetryTiming.refreshDelay(remaining: -10) == nil)
    }

    @Test(arguments: ["en", "zh-Hans"])
    func queueKeepsAttemptCountBeforeAtAndAfterDeadline(localeCode: String) {
        let deadline = now.addingTimeInterval(60)
        let timing = SyncRetryTiming.queue(
            status: .pending, isBusy: false, attempts: 2, maxAttempts: 5,
            nextRetryTs: Int64(deadline.timeIntervalSince1970)
        )
        let relative = PlumeRelativeTimeFormatter.string(for: deadline, relativeTo: now, localeCode: localeCode)
        let future = localeCode == "en"
            ? "Attempt 2/5 · Next retry \(relative)"
            : "第 2/5 次尝试 · 下次重试 \(relative)"
        let waiting = localeCode == "en" ? "Attempt 2/5 · Waiting to retry" : "第 2/5 次尝试 · 等待重试"

        #expect(timing.description(at: now, localeCode: localeCode) == future)
        #expect(timing.description(at: deadline, localeCode: localeCode) == waiting)
        #expect(timing.description(at: deadline.addingTimeInterval(60), localeCode: localeCode) == waiting)
    }

    @Test func queueKeepsNoPlanFailureAndInProgressStates() {
        let past = Int64(now.addingTimeInterval(-30).timeIntervalSince1970)
        let noPlan = SyncRetryTiming.queue(status: .pending, isBusy: false, attempts: 0, maxAttempts: 5, nextRetryTs: nil)
        let failed = SyncRetryTiming.queue(status: .failed, isBusy: true, attempts: 5, maxAttempts: 5, nextRetryTs: past)
        let retrying = SyncRetryTiming.queue(status: .retrying, isBusy: false, attempts: 2, maxAttempts: 5, nextRetryTs: past)
        let requested = SyncRetryTiming.queue(status: .pending, isBusy: true, attempts: 2, maxAttempts: 5, nextRetryTs: past)

        #expect(noPlan.description(at: now, localeCode: "en") == "Attempt 0/5")
        #expect(failed.description(at: now, localeCode: "en") == "Failed after 5/5 attempts")
        #expect(retrying.description(at: now, localeCode: "en") == "Attempt 2/5 · Retrying now…")
        #expect(requested.description(at: now, localeCode: "en") == "Attempt 2/5 · Retrying now…")
        #expect(noPlan.deadline == nil)
        #expect(failed.deadline == nil)
        #expect(retrying.deadline == nil)
        #expect(requested.deadline == nil)
    }
}
