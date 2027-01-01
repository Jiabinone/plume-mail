import Foundation

/// Origin that triggered a mail rule execution, mirrored from Rust `RuleTriggerSource`.
public enum RuleTriggerSource: String, Codable, Sendable, CaseIterable, Equatable {
    case autoSync = "auto_sync"
    case manualRun = "manual_run"
    case unknown = "unknown"

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = (try? container.decode(String.self))?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        switch raw {
        case "auto_sync", "auto", "sync":
            self = .autoSync
        case "manual_run", "manual":
            self = .manualRun
        default:
            self = .unknown
        }
    }

    public func localizedLabel(localeCode: String) -> String {
        switch self {
        case .autoSync:
            RuleExecutionLogL10n.string("rule_audit.source.auto_sync", localeCode: localeCode)
        case .manualRun:
            RuleExecutionLogL10n.string("rule_audit.source.manual_run", localeCode: localeCode)
        case .unknown:
            RuleExecutionLogL10n.string("rule_audit.source.unknown", localeCode: localeCode)
        }
    }
}

/// Filter capsules displayed in `RuleExecutionLogView`.
public enum RuleAuditTriggerFilter: String, Sendable, CaseIterable, Identifiable {
    case all
    case autoSync
    case manualRun

    public var id: String { rawValue }

    public func localizedLabel(localeCode: String) -> String {
        switch self {
        case .all:
            RuleExecutionLogL10n.string("rule_audit.filter.source.all", localeCode: localeCode)
        case .autoSync:
            RuleExecutionLogL10n.string("rule_audit.filter.source.auto_sync", localeCode: localeCode)
        case .manualRun:
            RuleExecutionLogL10n.string("rule_audit.filter.source.manual_run", localeCode: localeCode)
        }
    }

    public func matches(_ source: RuleTriggerSource) -> Bool {
        switch self {
        case .all: true
        case .autoSync: source == .autoSync
        case .manualRun: source == .manualRun
        }
    }
}

/// Persisted rule execution audit log entry, mirrored from Rust `RuleExecutionLogEntry`.
public struct RuleExecutionLogEntry: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let ruleId: String
    public let ruleName: String
    public let messageId: String
    public let accountId: String
    public let messageSubject: String
    public let fromAddr: String
    public let actionsSummary: String
    public let triggerSource: RuleTriggerSource
    public let executedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case ruleId = "rule_id"
        case ruleName = "rule_name"
        case messageId = "message_id"
        case accountId = "account_id"
        case messageSubject = "message_subject"
        case fromAddr = "from_addr"
        case actionsSummary = "actions_summary"
        case triggerSource = "trigger_source"
        case executedAtTs = "executed_at_ts"
    }

    public init(
        id: String,
        ruleId: String,
        ruleName: String,
        messageId: String,
        accountId: String,
        messageSubject: String,
        fromAddr: String,
        actionsSummary: String,
        triggerSource: RuleTriggerSource,
        executedAtTs: Int64
    ) {
        self.id = id
        self.ruleId = ruleId
        self.ruleName = ruleName
        self.messageId = messageId
        self.accountId = accountId
        self.messageSubject = messageSubject
        self.fromAddr = fromAddr
        self.actionsSummary = actionsSummary
        self.triggerSource = triggerSource
        self.executedAtTs = executedAtTs
    }
}

/// Per-rule logged hit summary, mirrored from Rust `RuleHitStat`.
public struct RuleHitStat: Codable, Sendable, Identifiable, Equatable {
    public var id: String { ruleId }
    public let ruleId: String
    public let ruleName: String
    public let hitCountLogged: UInt64
    public let lastHitTs: Int64

    enum CodingKeys: String, CodingKey {
        case ruleId = "rule_id"
        case ruleName = "rule_name"
        case hitCountLogged = "hit_count_logged"
        case lastHitTs = "last_hit_ts"
    }

    public init(ruleId: String, ruleName: String, hitCountLogged: UInt64, lastHitTs: Int64) {
        self.ruleId = ruleId
        self.ruleName = ruleName
        self.hitCountLogged = hitCountLogged
        self.lastHitTs = lastHitTs
    }
}

/// Response payload from `rules.clear_audit_log`.
public struct RuleAuditLogClearResult: Codable, Sendable, Equatable {
    public let deletedCount: UInt64

    enum CodingKeys: String, CodingKey {
        case deletedCount = "deleted_count"
    }

    public init(deletedCount: UInt64) {
        self.deletedCount = deletedCount
    }
}

/// Pure formatting and filtering helpers for rule execution audit log entries.
public enum RuleExecutionLogFormatter: Sendable {
    public static func actionTokens(from summary: String) -> [String] {
        summary
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public static func localizedActionToken(_ rawToken: String, localeCode: String) -> String {
        let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = token.lowercased()

        switch lower {
        case "mark_read":
            return RuleExecutionLogL10n.string("rule_audit.token.mark_read", localeCode: localeCode)
        case "star":
            return RuleExecutionLogL10n.string("rule_audit.token.star", localeCode: localeCode)
        case "archive":
            return RuleExecutionLogL10n.string("rule_audit.token.archive", localeCode: localeCode)
        case "move":
            return RuleExecutionLogL10n.string("rule_audit.token.move", localeCode: localeCode)
        case "category":
            return RuleExecutionLogL10n.string("rule_audit.token.category", localeCode: localeCode)
        case "label":
            return RuleExecutionLogL10n.string("rule_audit.token.label", localeCode: localeCode)
        case "needs_reply:true":
            return RuleExecutionLogL10n.string("rule_audit.token.needs_reply_true", localeCode: localeCode)
        case "needs_reply:false":
            return RuleExecutionLogL10n.string("rule_audit.token.needs_reply_false", localeCode: localeCode)
        default:
            break
        }

        if let colonIndex = token.firstIndex(of: ":") {
            let prefix = token[..<colonIndex].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let value = token[token.index(after: colonIndex)...].trimmingCharacters(in: .whitespacesAndNewlines)
            if value.isEmpty {
                return token
            }
            switch prefix {
            case "move":
                return RuleExecutionLogL10n.format("rule_audit.token.move_to", localeCode: localeCode, value)
            case "category":
                let localizedCategory = localizedCategoryName(value, localeCode: localeCode)
                return RuleExecutionLogL10n.format("rule_audit.token.category_value", localeCode: localeCode, localizedCategory)
            case "label":
                return RuleExecutionLogL10n.format("rule_audit.token.label_value", localeCode: localeCode, value)
            case "needs_reply":
                let boolKey = value.lowercased() == "false"
                    ? "rule_audit.token.needs_reply_false"
                    : "rule_audit.token.needs_reply_true"
                return RuleExecutionLogL10n.string(boolKey, localeCode: localeCode)
            default:
                return token
            }
        }

        return token
    }

    public static func localizedActionLabels(from summary: String, localeCode: String) -> [String] {
        actionTokens(from: summary).map { localizedActionToken($0, localeCode: localeCode) }
    }

    public static func localizedActionsText(from summary: String, localeCode: String) -> String {
        localizedActionLabels(from: summary, localeCode: localeCode).joined(separator: " · ")
    }

    public static func filterEntries(
        _ entries: [RuleExecutionLogEntry],
        ruleId: String?,
        triggerFilter: RuleAuditTriggerFilter,
        searchText: String
    ) -> [RuleExecutionLogEntry] {
        let normalizedRuleId = ruleId?.trimmingCharacters(in: .whitespacesAndNewlines)
        let needle = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return entries.filter { entry in
            if let rid = normalizedRuleId, !rid.isEmpty, entry.ruleId != rid {
                return false
            }
            if !triggerFilter.matches(entry.triggerSource) {
                return false
            }
            if !needle.isEmpty {
                let matches = entry.ruleName.lowercased().contains(needle)
                    || entry.messageSubject.lowercased().contains(needle)
                    || entry.fromAddr.lowercased().contains(needle)
                    || entry.actionsSummary.lowercased().contains(needle)
                    || entry.accountId.lowercased().contains(needle)
                if !matches {
                    return false
                }
            }
            return true
        }
    }

    public static func distinctRules(from entries: [RuleExecutionLogEntry]) -> [(id: String, name: String)] {
        var seen = Set<String>()
        var result: [(id: String, name: String)] = []
        for entry in entries where seen.insert(entry.ruleId).inserted {
            result.append((id: entry.ruleId, name: entry.ruleName))
        }
        return result
    }

    public static func relativeTimestamp(executedAtTs: Int64, nowTs: Int64, localeCode: String) -> String {
        let delta = max(0, nowTs - executedAtTs)
        if delta < 60 {
            return RuleExecutionLogL10n.string("rule_audit.time.just_now", localeCode: localeCode)
        }
        if delta < 3_600 {
            return RuleExecutionLogL10n.format("rule_audit.time.minutes_ago", localeCode: localeCode, delta / 60)
        }
        if delta < 86_400 {
            return RuleExecutionLogL10n.format("rule_audit.time.hours_ago", localeCode: localeCode, delta / 3_600)
        }
        return RuleExecutionLogL10n.format("rule_audit.time.days_ago", localeCode: localeCode, delta / 86_400)
    }

    public static func clipboardSummary(
        for entry: RuleExecutionLogEntry,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String
    ) -> String {
        let subject = entry.messageSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let displaySubject = subject.isEmpty
            ? RuleExecutionLogL10n.string("rule_audit.empty.no_subject", localeCode: localeCode)
            : subject
        let actions = localizedActionsText(from: entry.actionsSummary, localeCode: localeCode)
        let source = entry.triggerSource.localizedLabel(localeCode: localeCode)
        let when = relativeTimestamp(executedAtTs: entry.executedAtTs, nowTs: nowTs, localeCode: localeCode)
        return RuleExecutionLogL10n.format(
            "rule_audit.copy.template",
            localeCode: localeCode,
            when,
            entry.ruleName,
            source,
            displaySubject,
            entry.fromAddr,
            actions
        )
    }

    private static func localizedCategoryName(_ raw: String, localeCode: String) -> String {
        switch raw.lowercased() {
        case "primary":
            RuleExecutionLogL10n.string("rule_audit.category.primary", localeCode: localeCode)
        case "updates":
            RuleExecutionLogL10n.string("rule_audit.category.updates", localeCode: localeCode)
        case "newsletters":
            RuleExecutionLogL10n.string("rule_audit.category.newsletters", localeCode: localeCode)
        case "promotions":
            RuleExecutionLogL10n.string("rule_audit.category.promotions", localeCode: localeCode)
        default:
            raw
        }
    }
}
