import Foundation
import PlumeModels

private struct SecurityListPoliciesParams: Encodable, Sendable {
    let level: DomainTrustLevel?
}

private struct SecurityUpsertPolicyParams: Encodable, Sendable {
    let domain: String
    let level: DomainTrustLevel
    let note: String?
}

private struct SecurityDeletePolicyParams: Encodable, Sendable {
    let domain: String
}

private struct SecurityDeletePolicyResult: Decodable, Sendable {
    let deleted: Bool
}

private struct SecurityPrivacyStatsParams: Encodable, Sendable {
    let top_limit: Int?
}

private struct SecurityAuditInboxParams: Encodable, Sendable {
    let account_id: String?
    let limit: Int?
    let max_findings: Int?
}

extension PlumeAPIClient {
    public func listDomainTrustPolicies(level: DomainTrustLevel? = nil) async throws -> [DomainTrustPolicy] {
        try await call(
            method: "security.list_policies",
            params: SecurityListPoliciesParams(level: level)
        )
    }

    public func upsertDomainTrustPolicy(
        domain: String,
        level: DomainTrustLevel,
        note: String? = nil
    ) async throws -> DomainTrustPolicy {
        try await call(
            method: "security.upsert_policy",
            params: SecurityUpsertPolicyParams(domain: domain, level: level, note: note)
        )
    }

    @discardableResult
    public func deleteDomainTrustPolicy(domain: String) async throws -> Bool {
        let res: SecurityDeletePolicyResult = try await call(
            method: "security.delete_policy",
            params: SecurityDeletePolicyParams(domain: domain)
        )
        return res.deleted
    }

    public func privacyShieldStats(topLimit: Int = 8) async throws -> PrivacyShieldStats {
        try await call(
            method: "security.privacy_stats",
            params: SecurityPrivacyStatsParams(top_limit: topLimit)
        )
    }

    public func auditInboxSecurity(
        accountId: String? = nil,
        limit: Int? = nil,
        maxFindings: Int? = nil
    ) async throws -> SecurityAuditReport {
        try await call(
            method: "security.audit_inbox",
            params: SecurityAuditInboxParams(
                account_id: accountId,
                limit: limit,
                max_findings: maxFindings
            )
        )
    }
}
