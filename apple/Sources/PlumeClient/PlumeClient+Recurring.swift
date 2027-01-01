import Foundation
import PlumeModels

private struct ListRecurringParams: Encodable, Sendable {
    let account_id: String?
}

private struct UpsertRecurringParams: Encodable, Sendable {
    let schedule: RecurringSchedule
}

private struct RecurringIdParams: Encodable, Sendable {
    let id: String
}

private struct SetRecurringPausedParams: Encodable, Sendable {
    let id: String
    let paused: Bool
}

private struct ListRecurringRunsParams: Encodable, Sendable {
    let schedule_id: String
    let limit: Int
}

private struct PreviewRecurringParams: Encodable, Sendable {
    let schedule: RecurringSchedule
    let count: Int
}

private struct ListRecurringResponse: Decodable, Sendable {
    let schedules: [RecurringSchedule]
}

private struct DeleteRecurringResponse: Decodable, Sendable {
    let deleted: Bool
}

private struct ListRecurringRunsResponse: Decodable, Sendable {
    let runs: [RecurringRunEntry]
}

private struct PreviewRecurringResponse: Decodable, Sendable {
    let timestamps: [Int64]
}

extension PlumeAPIClient {
    /// Lists all recurring scheduled email rules, optionally filtered by `accountId`.
    public func listRecurringSchedules(accountId: String? = nil) async throws -> [RecurringSchedule] {
        let response: ListRecurringResponse = try await call(
            method: "recurring.list",
            params: ListRecurringParams(account_id: accountId)
        )
        return response.schedules
    }

    /// Creates or updates a recurring schedule.
    public func upsertRecurringSchedule(_ schedule: RecurringSchedule) async throws -> RecurringSchedule {
        try await call(
            method: "recurring.upsert",
            params: UpsertRecurringParams(schedule: schedule)
        )
    }

    /// Deletes a recurring schedule and cascades its execution logs.
    @discardableResult
    public func deleteRecurringSchedule(id: String) async throws -> Bool {
        let response: DeleteRecurringResponse = try await call(
            method: "recurring.delete",
            params: RecurringIdParams(id: id)
        )
        return response.deleted
    }

    /// Pauses or resumes a recurring schedule.
    public func setRecurringPaused(id: String, paused: Bool) async throws -> RecurringSchedule {
        try await call(
            method: "recurring.set_paused",
            params: SetRecurringPausedParams(id: id, paused: paused)
        )
    }

    /// Lists delivery history entries for a recurring schedule.
    public func listRecurringRuns(scheduleId: String, limit: Int = 50) async throws -> [RecurringRunEntry] {
        let response: ListRecurringRunsResponse = try await call(
            method: "recurring.list_runs",
            params: ListRecurringRunsParams(schedule_id: scheduleId, limit: limit)
        )
        return response.runs
    }

    /// Computes upcoming UTC Unix timestamps for the supplied draft schedule.
    public func previewRecurringSchedule(
        _ schedule: RecurringSchedule,
        count: Int = 5
    ) async throws -> [Int64] {
        let response: PreviewRecurringResponse = try await call(
            method: "recurring.preview",
            params: PreviewRecurringParams(schedule: schedule, count: count)
        )
        return response.timestamps
    }

    /// Enqueues a single manual occurrence of the schedule into the Outbox immediately.
    public func runRecurringNow(id: String) async throws -> RecurringRunNowResult {
        try await call(
            method: "recurring.run_now",
            params: RecurringIdParams(id: id)
        )
    }
}
