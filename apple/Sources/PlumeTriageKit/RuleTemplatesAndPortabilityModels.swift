import Foundation
import PlumeModels

// MARK: - Curated Rule Templates

/// Semantic accent tone for curated rule template cards.
public enum RuleTemplateAccent: String, Codable, Sendable, Equatable, Hashable {
    case star
    case ai
    case otp
    case warning
    case primary
    case success
}

/// Deterministic, non-destructive starter rule template surfaced in Settings -> Rules.
public struct MailRuleTemplate: Identifiable, Sendable, Equatable {
    public let id: String
    public let icon: String
    public let accentStyle: RuleTemplateAccent
    public let titleKey: String
    public let subtitleKey: String
    public let matchMode: RuleMatchMode
    public let conditions: [RuleCondition]
    public let actions: [RuleAction]
    public let stopProcessing: Bool

    public init(
        id: String,
        icon: String,
        accentStyle: RuleTemplateAccent,
        titleKey: String,
        subtitleKey: String,
        matchMode: RuleMatchMode,
        conditions: [RuleCondition],
        actions: [RuleAction],
        stopProcessing: Bool = false
    ) {
        self.id = id
        self.icon = icon
        self.accentStyle = accentStyle
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.matchMode = matchMode
        self.conditions = conditions
        self.actions = actions
        self.stopProcessing = stopProcessing
    }

    /// Materializes a clean `MailRule` ready for persistence or editing.
    public func materializeRule(localeCode: String, priority: Int32 = 100) -> MailRule {
        MailRule(
            id: "",
            name: RuleTemplatesAndPortabilityL10n.string(titleKey, localeCode: localeCode),
            enabled: true,
            accountId: nil,
            matchMode: matchMode,
            conditions: conditions.map { RuleCondition(field: $0.field, op: $0.op, value: $0.value) },
            actions: actions.map { RuleAction(kind: $0.kind, value: $0.value) },
            stopProcessing: stopProcessing,
            priority: Int(priority),
            hitCount: 0,
            lastHitTs: nil,
            createdAtTs: 0,
            updatedAtTs: 0
        )
    }

    /// Six curated, deterministic, strictly non-destructive starter templates.
    public static func builtInTemplates() -> [MailRuleTemplate] {
        [
            MailRuleTemplate(
                id: "invoices-star",
                icon: "doc.text.fill",
                accentStyle: .star,
                titleKey: "rules.tpl.invoices.title",
                subtitleKey: "rules.tpl.invoices.subtitle",
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Invoice"),
                    RuleCondition(field: .subject, op: .contains, value: "Receipt"),
                    RuleCondition(field: .subject, op: .contains, value: "发票"),
                ],
                actions: [
                    RuleAction(kind: .star),
                    RuleAction(kind: .setCategory, value: MailCategory.primary.rawValue),
                ],
                stopProcessing: false
            ),
            MailRuleTemplate(
                id: "code-ci-archive",
                icon: "chevron.left.forwardslash.chevron.right",
                accentStyle: .ai,
                titleKey: "rules.tpl.code_ci.title",
                subtitleKey: "rules.tpl.code_ci.subtitle",
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .fromDomain, op: .equals, value: "github.com"),
                    RuleCondition(field: .fromDomain, op: .equals, value: "gitlab.com"),
                    RuleCondition(field: .subject, op: .contains, value: "[CI]"),
                ],
                actions: [
                    RuleAction(kind: .markRead),
                    RuleAction(kind: .archive),
                ],
                stopProcessing: false
            ),
            MailRuleTemplate(
                id: "shipping-travel-star",
                icon: "shippingbox.fill",
                accentStyle: .otp,
                titleKey: "rules.tpl.shipping.title",
                subtitleKey: "rules.tpl.shipping.subtitle",
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Tracking"),
                    RuleCondition(field: .subject, op: .contains, value: "Shipped"),
                    RuleCondition(field: .subject, op: .contains, value: "Flight"),
                    RuleCondition(field: .subject, op: .contains, value: "快递"),
                ],
                actions: [
                    RuleAction(kind: .star),
                    RuleAction(kind: .setCategory, value: MailCategory.updates.rawValue),
                ],
                stopProcessing: false
            ),
            MailRuleTemplate(
                id: "promotions-archive",
                icon: "megaphone.fill",
                accentStyle: .warning,
                titleKey: "rules.tpl.promotions.title",
                subtitleKey: "rules.tpl.promotions.subtitle",
                matchMode: .all,
                conditions: [
                    RuleCondition(field: .category, op: .isOp, value: MailCategory.promotions.rawValue),
                    RuleCondition(field: .hasUnsubscribe, op: .isOp, value: "true"),
                ],
                actions: [
                    RuleAction(kind: .markRead),
                    RuleAction(kind: .archive),
                ],
                stopProcessing: false
            ),
            MailRuleTemplate(
                id: "newsletters-organize",
                icon: "newspaper.fill",
                accentStyle: .primary,
                titleKey: "rules.tpl.newsletters.title",
                subtitleKey: "rules.tpl.newsletters.subtitle",
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Newsletter"),
                    RuleCondition(field: .subject, op: .contains, value: "Weekly Digest"),
                    RuleCondition(field: .subject, op: .contains, value: "周刊"),
                ],
                actions: [
                    RuleAction(kind: .setCategory, value: MailCategory.newsletters.rawValue),
                    RuleAction(kind: .markRead),
                ],
                stopProcessing: false
            ),
            MailRuleTemplate(
                id: "meeting-invites-star",
                icon: "calendar.badge.clock",
                accentStyle: .success,
                titleKey: "rules.tpl.meetings.title",
                subtitleKey: "rules.tpl.meetings.subtitle",
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Invitation:"),
                    RuleCondition(field: .subject, op: .contains, value: "Meeting"),
                    RuleCondition(field: .subject, op: .contains, value: "会议邀请"),
                ],
                actions: [
                    RuleAction(kind: .star),
                    RuleAction(kind: .markNeedsReply, value: "true"),
                ],
                stopProcessing: false
            ),
        ]
    }
}

// MARK: - Canonical Rule Signature

/// Deterministic structural fingerprint for deduplicating templates and imported rules.
public struct MailRuleSignature: Hashable, Sendable, Equatable {
    private struct ConditionKey: Hashable, Sendable, Comparable {
        let field: String
        let op: String
        let value: String

        static func < (lhs: ConditionKey, rhs: ConditionKey) -> Bool {
            if lhs.field != rhs.field { return lhs.field < rhs.field }
            if lhs.op != rhs.op { return lhs.op < rhs.op }
            return lhs.value < rhs.value
        }
    }

    private struct ActionKey: Hashable, Sendable, Comparable {
        let kind: String
        let value: String

        static func < (lhs: ActionKey, rhs: ActionKey) -> Bool {
            if lhs.kind != rhs.kind { return lhs.kind < rhs.kind }
            return lhs.value < rhs.value
        }
    }

    private let matchMode: RuleMatchMode
    private let conditions: [ConditionKey]
    private let actions: [ActionKey]

    public init(rule: MailRule) {
        let canonical = MailRuleHelper.normalizedForEditor(rule)
        self.matchMode = canonical.matchMode
        self.conditions = canonical.conditions.map { cond in
            ConditionKey(
                field: cond.field.rawValue,
                op: cond.op.rawValue,
                value: cond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            )
        }.sorted()
        self.actions = canonical.actions.map { act in
            ActionKey(
                kind: act.kind.rawValue,
                value: (act.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            )
        }.sorted()
    }

    public init(template: MailRuleTemplate) {
        self.init(rule: template.materializeRule(localeCode: "en"))
    }
}


// MARK: - JSON Portability Bundle & Codec

public enum MailRulePortabilityError: Error, Equatable, Sendable {
    case invalidJson
    case unsupportedSchemaVersion(Int)

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .invalidJson:
            return RuleTemplatesAndPortabilityL10n.string(
                "rules.portability.error.invalid_json",
                localeCode: localeCode
            )
        case .unsupportedSchemaVersion(let version):
            return RuleTemplatesAndPortabilityL10n.formatted(
                "rules.portability.error.unsupported_version",
                localeCode: localeCode,
                Int64(version)
            )
        }
    }
}

/// Versioned portable JSON bundle for exporting and sharing mail rules.
public struct MailRuleExportBundle: Codable, Sendable, Equatable {
    public static let currentSchemaVersion: Int = 1

    public var schemaVersion: Int
    public var exportedAtTs: Int64
    public var rules: [MailRule]

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case exportedAtTs = "exported_at_ts"
        case rules
    }

    public init(
        schemaVersion: Int = MailRuleExportBundle.currentSchemaVersion,
        exportedAtTs: Int64,
        rules: [MailRule]
    ) {
        self.schemaVersion = schemaVersion
        self.exportedAtTs = exportedAtTs
        self.rules = rules
    }
}

/// Result of parsing and validating an imported rules JSON file prior to confirmation.
public struct MailRuleImportPreview: Equatable, Sendable, Identifiable {
    public let id: UUID
    public var rulesToImport: [MailRule]
    public var duplicateSkippedCount: Int
    public var invalidSkippedCount: Int
    public var schemaVersion: Int

    public init(
        id: UUID = UUID(),
        rulesToImport: [MailRule],
        duplicateSkippedCount: Int,
        invalidSkippedCount: Int,
        schemaVersion: Int
    ) {
        self.id = id
        self.rulesToImport = rulesToImport
        self.duplicateSkippedCount = duplicateSkippedCount
        self.invalidSkippedCount = invalidSkippedCount
        self.schemaVersion = schemaVersion
    }

    public static func == (lhs: MailRuleImportPreview, rhs: MailRuleImportPreview) -> Bool {
        lhs.rulesToImport == rhs.rulesToImport
            && lhs.duplicateSkippedCount == rhs.duplicateSkippedCount
            && lhs.invalidSkippedCount == rhs.invalidSkippedCount
            && lhs.schemaVersion == rhs.schemaVersion
    }
}

/// Codec for exporting sanitized rule bundles and preflighting JSON imports.
public enum MailRulePortabilityCodec: Sendable {
    private struct RawImportEnvelope: Decodable {
        let schemaVersion: Int
        let exportedAtTs: Int64?
        let rules: [FailableRule]

        enum CodingKeys: String, CodingKey {
            case schemaVersion = "schema_version"
            case exportedAtTs = "exported_at_ts"
            case rules
        }
    }

    private struct FailableRule: Decodable {
        let rule: MailRule?

        init(from decoder: Decoder) throws {
            self.rule = try? MailRule(from: decoder)
        }
    }

    /// Encodes rules as pretty-printed, key-sorted JSON after stripping runtime stats and local account bindings.
    public static func encodeBundle(
        rules: [MailRule],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) throws -> Data {
        let sanitized = rules.map { rule -> MailRule in
            var copy = MailRuleHelper.normalizedForEditor(rule)
            copy.id = ""
            copy.accountId = nil
            copy.hitCount = 0
            copy.lastHitTs = nil
            copy.createdAtTs = 0
            copy.updatedAtTs = 0
            return copy
        }

        let bundle = MailRuleExportBundle(
            schemaVersion: MailRuleExportBundle.currentSchemaVersion,
            exportedAtTs: nowTs,
            rules: sanitized
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(bundle)
    }

    /// Parses and validates an external rules bundle against existing local rules.
    public static func previewImport(
        from data: Data,
        existingRules: [MailRule]
    ) throws -> MailRuleImportPreview {
        let envelope: RawImportEnvelope
        do {
            envelope = try JSONDecoder().decode(RawImportEnvelope.self, from: data)
        } catch {
            throw MailRulePortabilityError.invalidJson
        }

        guard envelope.schemaVersion == MailRuleExportBundle.currentSchemaVersion else {
            throw MailRulePortabilityError.unsupportedSchemaVersion(envelope.schemaVersion)
        }

        var seenSignatures = Set(existingRules.map(MailRuleSignature.init(rule:)))
        var rulesToImport: [MailRule] = []
        var duplicateSkippedCount = 0
        var invalidSkippedCount = 0

        for entry in envelope.rules {
            guard let rawRule = entry.rule else {
                invalidSkippedCount += 1
                continue
            }

            var candidate = MailRuleHelper.normalizedForEditor(rawRule)
            candidate.id = ""
            candidate.accountId = nil
            candidate.hitCount = 0
            candidate.lastHitTs = nil
            candidate.createdAtTs = 0
            candidate.updatedAtTs = 0

            guard MailRuleHelper.clientValidationError(for: candidate, localeCode: "en") == nil else {
                invalidSkippedCount += 1
                continue
            }

            let signature = MailRuleSignature(rule: candidate)
            guard seenSignatures.insert(signature).inserted else {
                duplicateSkippedCount += 1
                continue
            }

            rulesToImport.append(candidate)
        }

        return MailRuleImportPreview(
            rulesToImport: rulesToImport,
            duplicateSkippedCount: duplicateSkippedCount,
            invalidSkippedCount: invalidSkippedCount,
            schemaVersion: envelope.schemaVersion
        )
    }
}
