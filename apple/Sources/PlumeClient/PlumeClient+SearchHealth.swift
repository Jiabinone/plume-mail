import Foundation
import PlumeModels

private struct SearchIndexHealthParams: Encodable, Sendable {
    let run_integrity_check: Bool
}

private struct SearchMaintainIndexParams: Encodable, Sendable {
    let action: SearchIndexAction
}

extension PlumeAPIClient {
    /// Inspects the health, drift, per-account coverage, and shadow-table footprint
    /// of the local SQLite FTS5 search index (`messages_fts`).
    public func getSearchIndexHealth(
        runIntegrityCheck: Bool = false
    ) async throws -> SearchIndexHealthReport {
        try await call(
            method: "search.index_health",
            params: SearchIndexHealthParams(run_integrity_check: runIntegrityCheck)
        )
    }

    /// Runs a safe maintenance operation (`integrity_check`, `rebuild`, or `optimize`)
    /// on the local SQLite FTS5 search index and returns before/after snapshots.
    public func maintainSearchIndex(
        action: SearchIndexAction
    ) async throws -> SearchIndexMaintenanceResult {
        try await call(
            method: "search.maintain_index",
            params: SearchMaintainIndexParams(action: action)
        )
    }
}
