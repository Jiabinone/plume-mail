import Foundation
import PlumeModels

private struct RuleAuditLogEmptyParams: Encodable, Sendable {}

private struct RuleAuditLogListParams: Encodable, Sendable {
    let rule_id: String?
    let account_id: String?
    let limit: Int?
}

private struct RuleAuditLogClearParams: Encodable, Sendable {
    let rule_id: String?
    let older_than_days: UInt32?
}

extension PlumeAPIClient {
    public func listRuleAuditLog(
        ruleId: String? = nil,
        accountId: String? = nil,
        limit: Int? = 100
    ) async throws -> [RuleExecutionLogEntry] {
        try await call(
            method: "rules.audit_log",
            params: RuleAuditLogListParams(rule_id: ruleId, account_id: accountId, limit: limit)
        )
    }

    public func listRuleHitStats() async throws -> [RuleHitStat] {
        try await call(method: "rules.hit_stats", params: RuleAuditLogEmptyParams())
    }

    public func clearRuleAuditLog(
        ruleId: String? = nil,
        olderThanDays: UInt32? = nil
    ) async throws -> RuleAuditLogClearResult {
        try await call(
            method: "rules.clear_audit_log",
            params: RuleAuditLogClearParams(rule_id: ruleId, older_than_days: olderThanDays)
        )
    }
}
