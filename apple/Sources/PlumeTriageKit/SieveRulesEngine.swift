import Foundation
import PlumeModels

// MARK: - Sieve Diagnostics & Compile Result

/// Severity level for compiler and importer diagnostics.
public enum SieveDiagnosticSeverity: String, Codable, Sendable, Equatable, Hashable {
    case info
    case warning
    case error
}

/// Structured conversion note, lossy warning, or parse error attached to a Sieve operation.
public struct SieveDiagnostic: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: UUID
    public let severity: SieveDiagnosticSeverity
    public let ruleName: String?
    public let message: String

    public init(
        id: UUID = UUID(),
        severity: SieveDiagnosticSeverity,
        ruleName: String? = nil,
        message: String
    ) {
        self.id = id
        self.severity = severity
        self.ruleName = ruleName
        self.message = message
    }

    public static func == (lhs: SieveDiagnostic, rhs: SieveDiagnostic) -> Bool {
        lhs.severity == rhs.severity && lhs.ruleName == rhs.ruleName && lhs.message == rhs.message
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(severity)
        hasher.combine(ruleName)
        hasher.combine(message)
    }
}

/// Output produced by compiling Plume `MailRule` entries into an RFC 5228 Sieve script.
public struct SieveCompileResult: Sendable, Equatable {
    public let script: String
    public let requiredCapabilities: [String]
    public let exportedRuleCount: Int
    public let skippedRuleCount: Int
    public let warnings: [SieveDiagnostic]

    public init(
        script: String,
        requiredCapabilities: [String],
        exportedRuleCount: Int,
        skippedRuleCount: Int,
        warnings: [SieveDiagnostic]
    ) {
        self.script = script
        self.requiredCapabilities = requiredCapabilities
        self.exportedRuleCount = exportedRuleCount
        self.skippedRuleCount = skippedRuleCount
        self.warnings = warnings
    }
}

// MARK: - RFC 5228 Sieve Compiler

/// Pure-Swift RFC 5228 Sieve script compiler and sample script provider.
public enum SieveRulesEngine: Sendable {
    private static let canonicalCapabilityOrder: [String] = [
        "fileinto",
        "imap4flags",
        "copy",
        "relational",
        "comparator-i;ascii-casemap",
    ]

    /// Compiles an array of `MailRule` items into a deterministic, injection-safe RFC 5228 script.
    public static func compile(
        _ rules: [MailRule],
        localeCode: String = "en"
    ) -> SieveCompileResult {
        var usedCapabilities: Set<String> = []
        var diagnostics: [SieveDiagnostic] = []
        var ruleBlocks: [String] = []
        var exportedRuleCount = 0
        var skippedRuleCount = 0

        for rule in rules {
            let cleanName = sanitizeCommentText(rule.name)
            let displayName = cleanName.isEmpty ? "Untitled Rule" : cleanName
            var ruleWarnings: [SieveDiagnostic] = []
            var inlineNotes: [String] = []
            var ruleCapabilities: Set<String> = []

            if !rule.enabled {
                ruleWarnings.append(
                    SieveDiagnostic(
                        severity: .info,
                        ruleName: displayName,
                        message: SieveRulesL10n.string("sieve.diag.rule_disabled_note", localeCode: localeCode)
                    )
                )
            }

            var testClauses: [String] = []
            for cond in rule.conditions {
                switch compileCondition(cond, ruleName: displayName, localeCode: localeCode) {
                case .clause(let expr, let warning):
                    testClauses.append(expr)
                    if let warning {
                        ruleWarnings.append(warning)
                        inlineNotes.append("# Warning: \(sanitizeCommentText(warning.message))")
                    }
                case .omitted(let warning):
                    ruleWarnings.append(warning)
                    inlineNotes.append("# Warning: \(sanitizeCommentText(warning.message))")
                }
            }

            guard !testClauses.isEmpty else {
                let skipMsg = SieveRulesL10n.string("sieve.diag.rule_skipped_no_conditions", localeCode: localeCode)
                ruleWarnings.append(SieveDiagnostic(severity: .warning, ruleName: displayName, message: skipMsg))
                diagnostics.append(contentsOf: ruleWarnings)
                ruleBlocks.append("# Skipped: \(displayName) (\(sanitizeCommentText(skipMsg)))")
                skippedRuleCount += 1
                continue
            }

            var actionLines: [String] = []
            for action in rule.actions {
                switch compileAction(action, ruleName: displayName, localeCode: localeCode) {
                case .statement(let line, let capability):
                    actionLines.append(line)
                    if let capability {
                        ruleCapabilities.insert(capability)
                    }
                case .omitted(let warning):
                    ruleWarnings.append(warning)
                    inlineNotes.append("# Warning: \(sanitizeCommentText(warning.message))")
                }
            }

            if rule.stopProcessing {
                actionLines.append("stop;")
            }

            guard !actionLines.isEmpty else {
                let skipMsg = SieveRulesL10n.string("sieve.diag.rule_skipped_no_actions", localeCode: localeCode)
                ruleWarnings.append(SieveDiagnostic(severity: .warning, ruleName: displayName, message: skipMsg))
                diagnostics.append(contentsOf: ruleWarnings)
                ruleBlocks.append("# Skipped: \(displayName) (\(sanitizeCommentText(skipMsg)))")
                skippedRuleCount += 1
                continue
            }

            usedCapabilities.formUnion(ruleCapabilities)
            diagnostics.append(contentsOf: ruleWarnings)
            exportedRuleCount += 1

            var lines: [String] = []
            lines.append("# \(displayName)")
            if testClauses.count == 1 {
                lines.append("if \(testClauses[0]) {")
            } else {
                let combinator = rule.matchMode == .all ? "allof" : "anyof"
                lines.append("if \(combinator) (")
                for (idx, clause) in testClauses.enumerated() {
                    let suffix = idx < testClauses.count - 1 ? "," : ""
                    lines.append("  \(clause)\(suffix)")
                }
                lines.append(") {")
            }

            for note in inlineNotes {
                lines.append("  \(note)")
            }
            for stmt in actionLines {
                lines.append("  \(stmt)")
            }
            lines.append("}")
            ruleBlocks.append(lines.joined(separator: "\n"))
        }

        let sortedCapabilities = sortCapabilities(usedCapabilities)
        var scriptSections: [String] = [
            "# Plume Mail — RFC 5228 Sieve Filter Script",
        ]
        if !sortedCapabilities.isEmpty {
            let capList = sortedCapabilities.map { "\"\(escapeQuotedString($0))\"" }.joined(separator: ", ")
            scriptSections.append("require [\(capList)];")
        }
        if !ruleBlocks.isEmpty {
            scriptSections.append(ruleBlocks.joined(separator: "\n\n"))
        }

        let script = scriptSections.joined(separator: "\n\n") + "\n"
        return SieveCompileResult(
            script: script,
            requiredCapabilities: sortedCapabilities,
            exportedRuleCount: exportedRuleCount,
            skippedRuleCount: skippedRuleCount,
            warnings: diagnostics
        )
    }

    /// Rich realistic Fastmail/Dovecot sample Sieve script for `--demo` inspection and onboarding.
    public static func sampleImportScript(localeCode: String = "en") -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh {
            return """
            /*
             * Fastmail / Dovecot 示例 Sieve 脚本
             * 包含可直接无损导入的规则、部分兼容规则以及不安全的跳过示例
             */
            require ["fileinto", "imap4flags", "vacation"];

            # Stripe 发票与账单自动标星并归入财务文件夹
            if allof (
              address :domain :is "From" "stripe.com",
              anyof (
                header :contains "Subject" "Invoice",
                header :contains "Subject" "Receipt"
              )
            ) {
              addflag "\\\\Flagged";
              fileinto "Finance/Receipts";
              stop;
            }

            # GitHub 与 GitLab CI 通知静默已读并归档
            if anyof (
              address :domain :is "From" "github.com",
              address :domain :is "From" "gitlab.com"
            ) {
              addflag "\\\\Seen";
              fileinto "Archive";
            }

            # 营销订阅邮件自动已读归档（含退订头）
            if allof (
              exists "List-Unsubscribe",
              not header :contains "Subject" "Security"
            ) {
              addflag "\\\\Seen";
              fileinto "Archive";
            }

            # 外出自动回复（仅服务端支持，导入时标记为跳过）
            if header :contains "Subject" "Urgent" {
              vacation :days 7 "I am currently out of office.";
            }
            """
        }

        return """
        /*
         * Fastmail / Dovecot Sample Sieve Script
         * Demonstrates exact rules, partial conversions, and safe skipping
         */
        require ["fileinto", "imap4flags", "vacation"];

        # Star Stripe Invoices & File to Finance
        if allof (
          address :domain :is "From" "stripe.com",
          anyof (
            header :contains "Subject" "Invoice",
            header :contains "Subject" "Receipt"
          )
        ) {
          addflag "\\\\Flagged";
          fileinto "Finance/Receipts";
          stop;
        }

        # Quiet GitHub & GitLab CI Alerts
        if anyof (
          address :domain :is "From" "github.com",
          address :domain :is "From" "gitlab.com"
        ) {
          addflag "\\\\Seen";
          fileinto "Archive";
        }

        # Auto-Archive Unsubscribable Newsletters (Excluding Security)
        if allof (
          exists "List-Unsubscribe",
          not header :contains "Subject" "Security"
        ) {
          addflag "\\\\Seen";
          fileinto "Archive";
        }

        # Server Vacation Responder (Unsupported in local rules — safely skipped)
        if header :contains "Subject" "Urgent" {
          vacation :days 7 "I am currently out of office.";
        }
        """
    }

    // MARK: - Internal Compilation Helpers

    private enum CompiledCondition {
        case clause(String, warning: SieveDiagnostic?)
        case omitted(SieveDiagnostic)
    }

    private enum CompiledAction {
        case statement(String, capability: String?)
        case omitted(SieveDiagnostic)
    }

    private static func compileCondition(
        _ cond: RuleCondition,
        ruleName: String,
        localeCode: String
    ) -> CompiledCondition {
        switch cond.field {
        case .from:
            return .clause(
                compileTextMatch(test: "address", extraTag: nil, headerName: "From", op: cond.op, value: cond.value),
                warning: nil
            )
        case .to:
            return .clause(
                compileTextMatch(test: "address", extraTag: nil, headerName: "To", op: cond.op, value: cond.value),
                warning: nil
            )
        case .fromDomain:
            return .clause(
                compileTextMatch(test: "address", extraTag: ":domain", headerName: "From", op: cond.op, value: cond.value),
                warning: nil
            )
        case .subject:
            return .clause(
                compileTextMatch(test: "header", extraTag: nil, headerName: "Subject", op: cond.op, value: cond.value),
                warning: nil
            )
        case .hasUnsubscribe:
            let flag = parseBool(cond.value) ?? true
            let expr = flag ? "exists \"List-Unsubscribe\"" : "not exists \"List-Unsubscribe\""
            return .clause(expr, warning: nil)
        case .hasAttachment:
            let flag = parseBool(cond.value) ?? true
            let base = "header :contains \"Content-Type\" \"multipart/mixed\""
            let expr = flag ? base : "not \(base)"
            let warning = SieveDiagnostic(
                severity: .warning,
                ruleName: ruleName,
                message: SieveRulesL10n.string("sieve.diag.cond_has_attachment_approx", localeCode: localeCode)
            )
            return .clause(expr, warning: warning)
        case .body:
            return .omitted(
                SieveDiagnostic(
                    severity: .warning,
                    ruleName: ruleName,
                    message: SieveRulesL10n.string("sieve.diag.cond_body_omitted", localeCode: localeCode)
                )
            )
        case .category:
            return .omitted(
                SieveDiagnostic(
                    severity: .warning,
                    ruleName: ruleName,
                    message: SieveRulesL10n.string("sieve.diag.cond_category_omitted", localeCode: localeCode)
                )
            )
        }
    }

    private static func compileTextMatch(
        test: String,
        extraTag: String?,
        headerName: String,
        op: RuleConditionOp,
        value: String
    ) -> String {
        let prefix = extraTag.map { "\(test) \($0)" } ?? test
        switch op {
        case .equals, .isOp:
            return "\(prefix) :is \"\(headerName)\" \"\(escapeQuotedString(value))\""
        case .contains:
            return "\(prefix) :contains \"\(headerName)\" \"\(escapeQuotedString(value))\""
        case .notContains:
            return "not \(prefix) :contains \"\(headerName)\" \"\(escapeQuotedString(value))\""
        case .endsWith:
            let glob = escapeGlobForEndsWith(value)
            return "\(prefix) :matches \"\(headerName)\" \"\(escapeQuotedString(glob))\""
        }
    }

    private static func compileAction(
        _ action: RuleAction,
        ruleName: String,
        localeCode: String
    ) -> CompiledAction {
        switch action.kind {
        case .markRead:
            return .statement("addflag \"\\\\Seen\";", capability: "imap4flags")
        case .star:
            return .statement("addflag \"\\\\Flagged\";", capability: "imap4flags")
        case .archive:
            return .statement("fileinto \"Archive\";", capability: "fileinto")
        case .moveToFolder:
            let cleanFolder = stripControlCharacters(action.value ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleanFolder.isEmpty else {
                return .omitted(
                    SieveDiagnostic(
                        severity: .warning,
                        ruleName: ruleName,
                        message: SieveRulesL10n.string("sieve.diag.rule_skipped_no_actions", localeCode: localeCode)
                    )
                )
            }
            return .statement("fileinto \"\(escapeQuotedString(cleanFolder))\";", capability: "fileinto")
        case .setCategory:
            return .omitted(
                SieveDiagnostic(
                    severity: .warning,
                    ruleName: ruleName,
                    message: SieveRulesL10n.string("sieve.diag.action_set_category_omitted", localeCode: localeCode)
                )
            )
        case .markNeedsReply:
            return .omitted(
                SieveDiagnostic(
                    severity: .warning,
                    ruleName: ruleName,
                    message: SieveRulesL10n.string("sieve.diag.action_mark_needs_reply_omitted", localeCode: localeCode)
                )
            )
        }
    }

    /// Escapes `\` and `"` inside RFC 5228 quoted strings and strips control characters to prevent injection.
    public static func escapeQuotedString(_ raw: String) -> String {
        let safe = stripControlCharacters(raw)
        var out = ""
        out.reserveCapacity(safe.count + 4)
        for ch in safe {
            if ch == "\\" {
                out.append("\\\\")
            } else if ch == "\"" {
                out.append("\\\"")
            } else {
                out.append(ch)
            }
        }
        return out
    }

    /// Escapes `:matches` glob metacharacters (`\`, `*`, `?`) and prepends `*` for suffix matching.
    public static func escapeGlobForEndsWith(_ raw: String) -> String {
        let safe = stripControlCharacters(raw)
        var out = "*"
        out.reserveCapacity(safe.count + 4)
        for ch in safe {
            if ch == "\\" || ch == "*" || ch == "?" {
                out.append("\\")
            }
            out.append(ch)
        }
        return out
    }

    private static func stripControlCharacters(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.count)
        for scalar in raw.unicodeScalars {
            if scalar.value == 0x09 {
                out.append(" ")
            } else if scalar.value < 0x20 || scalar.value == 0x7F {
                continue
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
    }

    private static func sanitizeCommentText(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.count)
        for scalar in raw.unicodeScalars {
            if scalar.value < 0x20 || scalar.value == 0x7F {
                out.append(" ")
            } else {
                out.unicodeScalars.append(scalar)
            }
        }
        return out
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseBool(_ raw: String) -> Bool? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    private static func sortCapabilities(_ caps: Set<String>) -> [String] {
        caps.sorted { lhs, rhs in
            let lIdx = canonicalCapabilityOrder.firstIndex(of: lhs) ?? Int.max
            let rIdx = canonicalCapabilityOrder.firstIndex(of: rhs) ?? Int.max
            if lIdx != rIdx { return lIdx < rIdx }
            return lhs < rhs
        }
    }
}
