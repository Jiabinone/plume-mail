import Foundation
import PlumeModels

private struct RetentionEmptyParams: Encodable, Sendable {}

private struct RetentionPolicyIdParams: Encodable, Sendable {
    let policy_id: String
}

private struct RetentionPolicyUpsertParams: Encodable, Sendable {
    let policy: RetentionPolicy
}

private struct RetentionPreviewParams: Encodable, Sendable {
    let policy_id: String
    let sample_limit: Int
}

extension PlumeAPIClient {
    public func listRetentionPolicies() async throws -> RetentionListResult {
        try await call(method: "retention.list", params: RetentionEmptyParams())
    }

    public func upsertRetentionPolicy(_ policy: RetentionPolicy) async throws -> RetentionPolicy {
        try await call(
            method: "retention.upsert",
            params: RetentionPolicyUpsertParams(policy: policy)
        )
    }

    public func deleteRetentionPolicy(policyId: String) async throws -> RetentionDeleteResult {
        try await call(
            method: "retention.delete",
            params: RetentionPolicyIdParams(policy_id: policyId)
        )
    }

    public func previewRetentionPolicy(
        policyId: String,
        sampleLimit: Int = 20
    ) async throws -> RetentionPreview {
        try await call(
            method: "retention.preview",
            params: RetentionPreviewParams(policy_id: policyId, sample_limit: sampleLimit)
        )
    }

    public func runRetentionPolicy(policyId: String) async throws -> RetentionRunResult {
        try await call(
            method: "retention.run",
            params: RetentionPolicyIdParams(policy_id: policyId)
        )
    }
}
