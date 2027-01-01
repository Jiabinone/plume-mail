import Foundation
import PlumeModels

extension PlumeAPIClient {
    /// Atomically merges one or more source labels into `targetId` in a single daemon transaction.
    public func mergeLabels(
        sourceIds: [String],
        targetId: String,
        deleteSources: Bool = true
    ) async throws -> LabelMergeResult {
        struct Params: Encodable, Sendable {
            let source_label_ids: [String]
            let target_label_id: String
            let delete_sources: Bool
        }
        return try await call(
            method: "labels.merge",
            params: Params(
                source_label_ids: sourceIds,
                target_label_id: targetId,
                delete_sources: deleteSources
            )
        )
    }

    /// Rewrites custom label display order positions in a single daemon transaction.
    public func reorderLabels(ids: [String]) async throws -> [MailLabel] {
        struct Params: Encodable, Sendable {
            let label_ids: [String]
        }
        return try await call(method: "labels.reorder", params: Params(label_ids: ids))
    }
}
