import Foundation

/// Logical combinator determining whether all or any conditions in a `MailRule` must match.
public enum RuleMatchMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all = "all"
    case any = "any"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("rules.match_mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Message attribute inspected by a `RuleCondition`.
public enum RuleConditionField: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case from = "from"
    case fromDomain = "from_domain"
    case to = "to"
    case subject = "subject"
    case body = "body"
    case hasAttachment = "has_attachment"
    case category = "category"
    case hasUnsubscribe = "has_unsubscribe"

    public var id: String { rawValue }

    /// Operators valid for this condition field in the visual editor.
    public var supportedOperators: [RuleConditionOp] {
        switch self {
        case .hasAttachment, .hasUnsubscribe, .category:
            [.isOp]
        case .fromDomain:
            [.equals, .endsWith, .contains, .notContains]
        case .from, .to, .subject, .body:
            [.contains, .notContains, .equals, .endsWith]
        }
    }

    /// Default operator selected when switching to this field.
    public var defaultOperator: RuleConditionOp {
        switch self {
        case .hasAttachment, .hasUnsubscribe, .category:
            .isOp
        case .fromDomain:
            .equals
        case .from, .to, .subject, .body:
            .contains
        }
    }

    /// Default comparison value populated when switching to this field.
    public var defaultValue: String {
        switch self {
        case .hasAttachment, .hasUnsubscribe:
            "true"
        case .category:
            MailCategory.promotions.rawValue
        case .from, .fromDomain, .to, .subject, .body:
            ""
        }
    }

    /// Whether this field compares a `"true"` / `"false"` boolean value.
    public var isBooleanField: Bool {
        self == .hasAttachment || self == .hasUnsubscribe
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("rules.field.\(rawValue)", localeCode: localeCode)
    }
}

/// Comparison operator applied by a `RuleCondition`.
public enum RuleConditionOp: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case contains = "contains"
    case notContains = "not_contains"
    case equals = "equals"
    case endsWith = "ends_with"
    case isOp = "is"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("rules.op.\(rawValue)", localeCode: localeCode)
    }
}

/// Single deterministic predicate evaluated against a message.
public struct RuleCondition: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: UUID
    public var field: RuleConditionField
    public var op: RuleConditionOp
    public var value: String

    enum CodingKeys: String, CodingKey {
        case field
        case op
        case value
    }

    public init(
        id: UUID = UUID(),
        field: RuleConditionField,
        op: RuleConditionOp,
        value: String
    ) {
        self.id = id
        self.field = field
        self.op = op
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.field = try c.decode(RuleConditionField.self, forKey: .field)
        self.op = try c.decode(RuleConditionOp.self, forKey: .op)
        self.value = try c.decode(String.self, forKey: .value)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(field, forKey: .field)
        try c.encode(op, forKey: .op)
        try c.encode(value, forKey: .value)
    }

    public static func == (lhs: RuleCondition, rhs: RuleCondition) -> Bool {
        lhs.field == rhs.field && lhs.op == rhs.op && lhs.value == rhs.value
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(field)
        hasher.combine(op)
        hasher.combine(value)
    }
}

/// Non-destructive action executed when a `MailRule` matches a message.
public enum RuleActionKind: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case markRead = "mark_read"
    case star = "star"
    case archive = "archive"
    case moveToFolder = "move_to_folder"
    case setCategory = "set_category"
    case markNeedsReply = "mark_needs_reply"

    public var id: String { rawValue }

    /// Whether this action kind requires a non-empty parameter `value`.
    public var requiresValue: Bool {
        switch self {
        case .markRead, .star, .archive:
            false
        case .moveToFolder, .setCategory, .markNeedsReply:
            true
        }
    }

    /// Default parameter value when switching to this action kind.
    public var defaultValue: String? {
        switch self {
        case .markRead, .star, .archive:
            nil
        case .moveToFolder:
            ""
        case .setCategory:
            MailCategory.primary.rawValue
        case .markNeedsReply:
            "true"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("rules.action.\(rawValue)", localeCode: localeCode)
    }
}

/// Configured action entry within a `MailRule`.
public struct RuleAction: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: UUID
    public var kind: RuleActionKind
    public var value: String?

    enum CodingKeys: String, CodingKey {
        case kind
        case value
    }

    public init(
        id: UUID = UUID(),
        kind: RuleActionKind,
        value: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = UUID()
        self.kind = try c.decode(RuleActionKind.self, forKey: .kind)
        self.value = try c.decodeIfPresent(String.self, forKey: .value)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encodeIfPresent(value, forKey: .value)
    }

    public static func == (lhs: RuleAction, rhs: RuleAction) -> Bool {
        lhs.kind == rhs.kind && lhs.value == rhs.value
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(kind)
        hasher.combine(value)
    }
}

/// Deterministic user-defined mail automation rule matching Rust `plume_core::MailRule`.
public struct MailRule: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var name: String
    public var enabled: Bool
    public var accountId: String?
    public var matchMode: RuleMatchMode
    public var conditions: [RuleCondition]
    public var actions: [RuleAction]
    public var stopProcessing: Bool
    public var priority: Int
    public var hitCount: UInt64
    public var lastHitTs: Int64?
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id
        case name
        case enabled
        case accountId = "account_id"
        case matchMode = "match_mode"
        case conditions
        case actions
        case stopProcessing = "stop_processing"
        case priority
        case hitCount = "hit_count"
        case lastHitTs = "last_hit_ts"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String = "",
        name: String,
        enabled: Bool = true,
        accountId: String? = nil,
        matchMode: RuleMatchMode = .all,
        conditions: [RuleCondition],
        actions: [RuleAction],
        stopProcessing: Bool = false,
        priority: Int = 100,
        hitCount: UInt64 = 0,
        lastHitTs: Int64? = nil,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.accountId = accountId
        self.matchMode = matchMode
        self.conditions = conditions
        self.actions = actions
        self.stopProcessing = stopProcessing
        self.priority = priority
        self.hitCount = hitCount
        self.lastHitTs = lastHitTs
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(String.self, forKey: .id)
        self.name = try c.decode(String.self, forKey: .name)
        self.enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        self.accountId = try c.decodeIfPresent(String.self, forKey: .accountId)
        self.matchMode = try c.decodeIfPresent(RuleMatchMode.self, forKey: .matchMode) ?? .all
        self.conditions = try c.decode([RuleCondition].self, forKey: .conditions)
        self.actions = try c.decode([RuleAction].self, forKey: .actions)
        self.stopProcessing = try c.decodeIfPresent(Bool.self, forKey: .stopProcessing) ?? false
        self.priority = try c.decodeIfPresent(Int.self, forKey: .priority) ?? 100
        self.hitCount = try c.decodeIfPresent(UInt64.self, forKey: .hitCount) ?? 0
        self.lastHitTs = try c.decodeIfPresent(Int64.self, forKey: .lastHitTs)
        self.createdAtTs = try c.decodeIfPresent(Int64.self, forKey: .createdAtTs) ?? 0
        self.updatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtTs) ?? 0
    }
}

/// Read-only dry-run preview of how a `MailRule` matches existing Inbox messages.
public struct RulePreviewResult: Codable, Sendable, Equatable {
    public var matchedCount: Int
    public var samples: [MessageSummary]

    enum CodingKeys: String, CodingKey {
        case matchedCount = "matched_count"
        case samples
    }

    public init(matchedCount: Int = 0, samples: [MessageSummary] = []) {
        self.matchedCount = matchedCount
        self.samples = samples
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.matchedCount = try c.decodeIfPresent(Int.self, forKey: .matchedCount) ?? 0
        self.samples = try c.decodeIfPresent([MessageSummary].self, forKey: .samples) ?? []
    }
}

/// Per-message outcome metadata emitted by retroactive rule execution.
public struct RuleAffectedMessage: Codable, Sendable, Equatable, Hashable {
    public var messageId: String
    public var accountId: String
    public var originalFolder: String
    public var uid: UInt32
    public var markedRead: Bool
    public var starred: Bool
    public var movedToFolder: String?
    public var categoryChanged: MailCategory?

    enum CodingKeys: String, CodingKey {
        case uid
        case starred
        case messageId = "message_id"
        case accountId = "account_id"
        case originalFolder = "original_folder"
        case markedRead = "marked_read"
        case movedToFolder = "moved_to_folder"
        case categoryChanged = "category_changed"
    }

    public init(
        messageId: String,
        accountId: String,
        originalFolder: String,
        uid: UInt32,
        markedRead: Bool = false,
        starred: Bool = false,
        movedToFolder: String? = nil,
        categoryChanged: MailCategory? = nil
    ) {
        self.messageId = messageId
        self.accountId = accountId
        self.originalFolder = originalFolder
        self.uid = uid
        self.markedRead = markedRead
        self.starred = starred
        self.movedToFolder = movedToFolder
        self.categoryChanged = categoryChanged
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.messageId = try c.decode(String.self, forKey: .messageId)
        self.accountId = try c.decode(String.self, forKey: .accountId)
        self.originalFolder = try c.decode(String.self, forKey: .originalFolder)
        self.uid = try c.decode(UInt32.self, forKey: .uid)
        self.markedRead = try c.decodeIfPresent(Bool.self, forKey: .markedRead) ?? false
        self.starred = try c.decodeIfPresent(Bool.self, forKey: .starred) ?? false
        self.movedToFolder = try c.decodeIfPresent(String.self, forKey: .movedToFolder)
        self.categoryChanged = try c.decodeIfPresent(MailCategory.self, forKey: .categoryChanged)
    }
}

/// Result returned after retroactively running a single rule across existing Inbox messages.
public struct RuleRunResult: Codable, Sendable, Equatable {
    public var matchedCount: Int
    public var affectedMessageIds: [String]
    public var affectedAccountIds: [String]
    public var affectedMessages: [RuleAffectedMessage]

    enum CodingKeys: String, CodingKey {
        case matchedCount = "matched_count"
        case affectedMessageIds = "affected_message_ids"
        case affectedAccountIds = "affected_account_ids"
        case affectedMessages = "affected_messages"
    }

    public init(
        matchedCount: Int = 0,
        affectedMessageIds: [String] = [],
        affectedAccountIds: [String] = [],
        affectedMessages: [RuleAffectedMessage] = []
    ) {
        self.matchedCount = matchedCount
        self.affectedMessageIds = affectedMessageIds
        self.affectedAccountIds = affectedAccountIds
        self.affectedMessages = affectedMessages
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.matchedCount = try c.decodeIfPresent(Int.self, forKey: .matchedCount) ?? 0
        self.affectedMessageIds = try c.decodeIfPresent([String].self, forKey: .affectedMessageIds) ?? []
        self.affectedAccountIds = try c.decodeIfPresent([String].self, forKey: .affectedAccountIds) ?? []
        self.affectedMessages = try c.decodeIfPresent([RuleAffectedMessage].self, forKey: .affectedMessages) ?? []
    }
}

/// Result returned by `ai.parse_rule` containing a validated rule draft, explanation, and dry-run preview.
public struct AiParseRuleResult: Codable, Sendable, Equatable {
    public var rule: MailRule
    public var explanation: String
    public var preview: RulePreviewResult

    public init(rule: MailRule, explanation: String, preview: RulePreviewResult) {
        self.rule = rule
        self.explanation = explanation
        self.preview = preview
    }
}

/// Pure deterministic helpers for creating, validating, and summarizing `MailRule` definitions.
public enum MailRuleHelper {
    private static let freemailDomains: Set<String> = [
        "gmail.com",
        "googlemail.com",
        "qq.com",
        "foxmail.com",
        "icloud.com",
        "me.com",
        "mac.com",
        "outlook.com",
        "hotmail.com",
        "live.com",
        "msn.com",
        "yahoo.com",
        "163.com",
        "126.com",
        "yeah.net",
        "sina.com",
        "proton.me",
        "protonmail.com",
    ]

    /// Builds a clean starter draft targeting a specific sender's domain (for custom domains)
    /// or exact email address (for common freemail providers).
    public static func draftForSender(
        address: String,
        name: String?,
        accountId: String?,
        localeCode: String
    ) -> MailRule {
        let trimmedAddr = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let extractedDomain: String? = {
            guard let atIdx = trimmedAddr.lastIndex(of: "@") else { return nil }
            let raw = String(trimmedAddr[trimmedAddr.index(after: atIdx)...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .trimmingCharacters(in: CharacterSet(charactersIn: "."))
                .lowercased()
            guard !raw.isEmpty,
                  raw.contains("."),
                  !raw.contains(where: { $0.isWhitespace || $0.isNewline }) else {
                return nil
            }
            return raw
        }()

        let condition: RuleCondition
        let targetLabel: String
        if let domain = extractedDomain, !freemailDomains.contains(domain) {
            condition = RuleCondition(field: .fromDomain, op: .equals, value: domain)
            targetLabel = trimmedName.isEmpty ? domain : trimmedName
        } else {
            condition = RuleCondition(field: .from, op: .equals, value: trimmedAddr)
            targetLabel = trimmedName.isEmpty ? trimmedAddr : trimmedName
        }

        let ruleName = L10n.format("rules.draft.from_sender_name", localeCode: localeCode, targetLabel)
        return MailRule(
            id: "",
            name: ruleName,
            enabled: true,
            accountId: accountId,
            matchMode: .all,
            conditions: [condition],
            actions: [RuleAction(kind: .archive)],
            stopProcessing: false,
            priority: 100
        )
    }

    /// Formats a concise, localized single-line summary of a rule's conditions.
    public static func conditionSummary(for rule: MailRule, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let joiner: String
        switch rule.matchMode {
        case .all: joiner = isZh ? " 且 " : " & "
        case .any: joiner = isZh ? " 或 " : " | "
        }

        let parts = rule.conditions.map { cond -> String in
            let fieldLabel = cond.field.localizedTitle(localeCode: localeCode)
            switch cond.field {
            case .hasAttachment, .hasUnsubscribe:
                let boolVal = parseBool(cond.value) ?? true
                let valLabel = L10n.string(boolVal ? "rules.bool.yes" : "rules.bool.no", localeCode: localeCode)
                return "\(fieldLabel) \(cond.op.localizedTitle(localeCode: localeCode)) \(valLabel)"
            case .category:
                let catLabel = MailCategory(rawValue: cond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())?
                    .localizedTitle(localeCode: localeCode) ?? cond.value
                return "\(fieldLabel) \(cond.op.localizedTitle(localeCode: localeCode)) \(catLabel)"
            case .from, .fromDomain, .to, .subject, .body:
                return "\(fieldLabel) \(cond.op.localizedTitle(localeCode: localeCode)) \"\(cond.value)\""
            }
        }
        return parts.joined(separator: joiner)
    }

    /// Formats a concise, localized single-line summary of a rule's actions.
    public static func actionSummary(for rule: MailRule, localeCode: String) -> String {
        let joiner = localeCode.lowercased().hasPrefix("zh") ? "、" : ", "
        let parts = rule.actions.map { action -> String in
            let base = action.kind.localizedTitle(localeCode: localeCode)
            switch action.kind {
            case .markRead, .star, .archive:
                return base
            case .moveToFolder:
                let folder = action.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return folder.isEmpty ? base : "\(base) \(folder)"
            case .setCategory:
                let raw = action.value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
                let catLabel = MailCategory(rawValue: raw)?.localizedTitle(localeCode: localeCode) ?? raw
                return catLabel.isEmpty ? base : "\(base) \(catLabel)"
            case .markNeedsReply:
                let isYes = parseBool(action.value ?? "") ?? true
                let valLabel = L10n.string(isYes ? "rules.bool.yes" : "rules.bool.no", localeCode: localeCode)
                return "\(base): \(valLabel)"
            }
        }
        return parts.joined(separator: joiner)
    }

    /// Two ready-to-edit starter drafts surfaced in the empty Rules state.
    public static func starterTemplates(localeCode: String) -> [MailRule] {
        [
            MailRule(
                id: "",
                name: L10n.string("rules.template.invoices.name", localeCode: localeCode),
                enabled: true,
                accountId: nil,
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Invoice"),
                    RuleCondition(field: .subject, op: .contains, value: "Receipt"),
                ],
                actions: [
                    RuleAction(kind: .star),
                    RuleAction(kind: .setCategory, value: MailCategory.primary.rawValue),
                ],
                stopProcessing: false,
                priority: 10
            ),
            MailRule(
                id: "",
                name: L10n.string("rules.template.newsletters.name", localeCode: localeCode),
                enabled: true,
                accountId: nil,
                matchMode: .all,
                conditions: [
                    RuleCondition(field: .hasUnsubscribe, op: .isOp, value: "true"),
                    RuleCondition(field: .category, op: .isOp, value: MailCategory.promotions.rawValue),
                ],
                actions: [
                    RuleAction(kind: .markRead),
                    RuleAction(kind: .archive),
                ],
                stopProcessing: false,
                priority: 50
            ),
        ]
    }

    /// Defensively canonicalizes a `MailRule` before loading it into the visual editor so loose
    /// AI or external inputs always map to valid picker tags and pass strict validation.
    public static func normalizedForEditor(_ rule: MailRule) -> MailRule {
        var copy = rule
        copy.name = copy.name.trimmingCharacters(in: .whitespacesAndNewlines)

        copy.conditions = copy.conditions.map { cond in
            var c = cond
            switch c.field {
            case .hasAttachment, .hasUnsubscribe:
                if c.op == .equals {
                    c.op = .isOp
                }
                if let flag = parseBool(c.value) {
                    c.value = flag ? "true" : "false"
                } else {
                    c.value = c.value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            case .category:
                if c.op == .equals {
                    c.op = .isOp
                }
                if let cat = parseCategoryLoose(c.value) {
                    c.value = cat.rawValue
                } else {
                    c.value = c.value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            case .fromDomain:
                if c.op == .isOp {
                    c.op = .equals
                }
                if let norm = normalizedDomainTarget(c.value) {
                    c.value = norm
                } else {
                    c.value = c.value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            case .from, .to, .subject, .body:
                if c.op == .isOp {
                    c.op = .equals
                }
                c.value = c.value.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return c
        }

        copy.actions = copy.actions.map { action in
            var a = action
            switch a.kind {
            case .markRead, .star, .archive:
                a.value = nil
            case .setCategory:
                if let raw = a.value, let cat = parseCategoryLoose(raw) {
                    a.value = cat.rawValue
                } else if let raw = a.value {
                    a.value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            case .markNeedsReply:
                if let raw = a.value, let flag = parseBool(raw) {
                    a.value = flag ? "true" : "false"
                } else if let raw = a.value {
                    a.value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            case .moveToFolder:
                let trimmed = a.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                a.value = trimmed.isEmpty ? nil : trimmed
            }
            return a
        }

        return copy
    }

    /// Fast client-side validation mirroring Rust `plume_core::validate_rule`.
    public static func clientValidationError(for rule: MailRule, localeCode: String) -> String? {
        let trimmedName = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedName.isEmpty {
            return L10n.string("rules.validation.name_empty", localeCode: localeCode)
        }
        if trimmedName.count > 120 {
            return L10n.string("rules.validation.name_too_long", localeCode: localeCode)
        }
        if rule.conditions.isEmpty || rule.conditions.count > 10 {
            return L10n.string("rules.validation.conditions_count", localeCode: localeCode)
        }
        if rule.actions.isEmpty || rule.actions.count > 6 {
            return L10n.string("rules.validation.actions_count", localeCode: localeCode)
        }

        for cond in rule.conditions {
            switch cond.field {
            case .hasAttachment, .hasUnsubscribe:
                guard cond.op == .isOp || cond.op == .equals, parseBool(cond.value) != nil else {
                    return L10n.string("rules.validation.condition_invalid", localeCode: localeCode)
                }
            case .category:
                let raw = cond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard cond.op == .isOp || cond.op == .equals, MailCategory(rawValue: raw) != nil else {
                    return L10n.string("rules.validation.condition_invalid", localeCode: localeCode)
                }
            case .fromDomain:
                guard isValidDomainTarget(cond.value) else {
                    return L10n.string("rules.validation.domain_invalid", localeCode: localeCode)
                }
            case .from, .to, .subject, .body:
                if cond.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return L10n.string("rules.validation.condition_value_empty", localeCode: localeCode)
                }
            }
        }

        for action in rule.actions {
            switch action.kind {
            case .markRead, .star, .archive:
                continue
            case .moveToFolder:
                let raw = action.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !isValidFolderPath(raw) {
                    return L10n.string("rules.validation.folder_invalid", localeCode: localeCode)
                }
            case .setCategory:
                let raw = action.value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
                if MailCategory(rawValue: raw) == nil {
                    return L10n.string("rules.validation.category_invalid", localeCode: localeCode)
                }
            case .markNeedsReply:
                if parseBool(action.value ?? "") == nil {
                    return L10n.string("rules.validation.needs_reply_invalid", localeCode: localeCode)
                }
            }
        }

        return nil
    }

    private static func parseCategoryLoose(_ raw: String) -> MailCategory? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "primary": .primary
        case "promotions", "promotion", "promo", "ads", "ad": .promotions
        case "newsletters", "newsletter": .newsletters
        case "updates", "update": .updates
        default: nil
        }
    }

    private static func parseBool(_ raw: String) -> Bool? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    private static func normalizedDomainTarget(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace || $0.isNewline }) else {
            return nil
        }
        let stripped = trimmed
            .drop(while: { $0 == "@" || $0 == "." })
            .reversed()
            .drop(while: { $0 == "." })
            .reversed()
        let cleaned = String(stripped)
        guard !cleaned.isEmpty,
              !cleaned.contains("@"),
              !cleaned.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            return nil
        }
        return cleaned.lowercased()
    }

    private static func isValidDomainTarget(_ raw: String) -> Bool {
        normalizedDomainTarget(raw) != nil
    }

    private static func isValidFolderPath(_ raw: String) -> Bool {
        guard !raw.isEmpty, raw.count <= 255 else { return false }
        if raw.unicodeScalars.contains(where: { $0.value == 0 || CharacterSet.controlCharacters.contains($0) }) {
            return false
        }
        if raw.contains("\\") || raw.split(separator: "/").contains("..") {
            return false
        }
        return true
    }
}
