import Foundation
import PlumeModels

// MARK: - Rule Audit Types

public enum MailRuleAuditSeverity: String, Codable, Sendable, Equatable, Hashable, Comparable {
    case error, warning, info

    private var sortRank: Int {
        switch self { case .error: 0; case .warning: 1; case .info: 2 }
    }

    public static func < (lhs: MailRuleAuditSeverity, rhs: MailRuleAuditSeverity) -> Bool {
        lhs.sortRank < rhs.sortRank
    }
}

public enum MailRuleAuditKind: Equatable, Sendable, Hashable {
    case duplicateRule(primaryRuleId: String, duplicateRuleId: String)
    case shadowedByStopProcessing(blockerRuleId: String, shadowedRuleId: String)
    case conflictingActions(firstRuleId: String, secondRuleId: String, conflictDetailKey: String)
    case emptyOrNoopRule(ruleId: String)
}

public struct MailRuleAuditFinding: Identifiable, Equatable, Sendable {
    public let id: String
    public let severity: MailRuleAuditSeverity
    public let kind: MailRuleAuditKind
    public let editableRuleId: String
    public let primaryRuleName: String
    public let secondaryRuleName: String?

    public init(id: String, severity: MailRuleAuditSeverity, kind: MailRuleAuditKind, editableRuleId: String, primaryRuleName: String, secondaryRuleName: String? = nil) {
        self.id = id; self.severity = severity; self.kind = kind; self.editableRuleId = editableRuleId
        self.primaryRuleName = primaryRuleName; self.secondaryRuleName = secondaryRuleName
    }

    public func localizedTitle(localeCode: String) -> String {
        switch kind {
        case .duplicateRule: MailRuleAuditorL10n.string("rules.auditor.finding.duplicate.title", localeCode: localeCode)
        case .shadowedByStopProcessing: MailRuleAuditorL10n.string("rules.auditor.finding.shadowed.title", localeCode: localeCode)
        case .conflictingActions: MailRuleAuditorL10n.string("rules.auditor.finding.conflict.title", localeCode: localeCode)
        case .emptyOrNoopRule: MailRuleAuditorL10n.string("rules.auditor.finding.noop.title", localeCode: localeCode)
        }
    }

    public func localizedExplanation(localeCode: String) -> String {
        switch kind {
        case .duplicateRule:
            return MailRuleAuditorL10n.formatted(
                "rules.auditor.finding.duplicate.desc", localeCode: localeCode, secondaryRuleName ?? "", primaryRuleName
            )
        case .shadowedByStopProcessing:
            return MailRuleAuditorL10n.formatted(
                "rules.auditor.finding.shadowed.desc", localeCode: localeCode, primaryRuleName, secondaryRuleName ?? ""
            )
        case let .conflictingActions(firstRuleId, secondRuleId, conflictDetailKey):
            let detail = MailRuleAuditorL10n.string("rules.auditor.conflict.\(conflictDetailKey)", localeCode: localeCode)
            if firstRuleId == secondRuleId {
                return MailRuleAuditorL10n.formatted(
                    "rules.auditor.finding.conflict.self_desc", localeCode: localeCode, primaryRuleName, detail
                )
            }
            return MailRuleAuditorL10n.formatted(
                "rules.auditor.finding.conflict.pair_desc", localeCode: localeCode, primaryRuleName, secondaryRuleName ?? "", detail
            )
        case .emptyOrNoopRule:
            return MailRuleAuditorL10n.formatted(
                "rules.auditor.finding.noop.desc", localeCode: localeCode, primaryRuleName
            )
        }
    }
}

public struct MailRuleAuditReport: Equatable, Sendable {
    public let findings: [MailRuleAuditFinding]
    public let auditedRuleCount: Int
    public let disabledRuleCount: Int

    public init(findings: [MailRuleAuditFinding], auditedRuleCount: Int, disabledRuleCount: Int) {
        self.findings = findings
        self.auditedRuleCount = auditedRuleCount
        self.disabledRuleCount = disabledRuleCount
    }

    public var issueCount: Int { findings.count }
    public var isHealthy: Bool { findings.isEmpty }
    public var errorCount: Int { findings.filter { $0.severity == .error }.count }
    public var warningCount: Int { findings.filter { $0.severity == .warning }.count }
    public var infoCount: Int { findings.filter { $0.severity == .info }.count }
    public var highestSeverity: MailRuleAuditSeverity? { findings.map(\.severity).min() }
}

// MARK: - Rule Simulation Types

public struct MailRuleSimulationSample: Equatable, Sendable {
    public var fromAddress: String
    public var fromName: String
    public var subject: String
    public var snippet: String
    public var hasAttachment: Bool
    public var accountId: String?
    public var isVip: Bool
    public var toAddress: String
    public var category: MailCategory
    public var hasUnsubscribe: Bool

    public init(fromAddress: String = "", fromName: String = "", subject: String = "", snippet: String = "", hasAttachment: Bool = false, accountId: String? = nil, isVip: Bool = false, toAddress: String = "", category: MailCategory = .primary, hasUnsubscribe: Bool = false) {
        self.fromAddress = fromAddress; self.fromName = fromName; self.subject = subject; self.snippet = snippet
        self.hasAttachment = hasAttachment; self.accountId = accountId; self.isVip = isVip
        self.toAddress = toAddress; self.category = category; self.hasUnsubscribe = hasUnsubscribe
    }

    public static func from(detail: MessageDetail) -> MailRuleSimulationSample {
        let bodyOrSnippet = trim(detail.textBody).isEmpty ? detail.summary.snippet : detail.textBody
        return MailRuleSimulationSample(
            fromAddress: detail.summary.from.address, fromName: detail.summary.from.name ?? "",
            subject: detail.summary.subject, snippet: bodyOrSnippet, hasAttachment: detail.summary.hasAttachments,
            accountId: detail.summary.accountId, isVip: detail.summary.isVip,
            toAddress: detail.summary.to.map(\.address).joined(separator: ", "),
            category: detail.summary.category, hasUnsubscribe: detail.summary.hasUnsubscribeAction
        )
    }
}

public enum MailRuleSimulationStepOutcome: String, Codable, Sendable, Equatable, Hashable {
    case matched, notMatched, skippedAfterStop, disabled
}

public struct MailRuleSimulationStep: Identifiable, Equatable, Sendable {
    public let id: String
    public let ruleId: String
    public let ruleName: String
    public let priority: Int
    public let outcome: MailRuleSimulationStepOutcome
    public let appliedActionSummaries: [String]
    public let stoppedProcessing: Bool

    public init(id: String? = nil, ruleId: String, ruleName: String, priority: Int = 100, outcome: MailRuleSimulationStepOutcome, appliedActionSummaries: [String], stoppedProcessing: Bool) {
        self.id = id ?? ruleId; self.ruleId = ruleId; self.ruleName = ruleName; self.priority = priority
        self.outcome = outcome; self.appliedActionSummaries = appliedActionSummaries; self.stoppedProcessing = stoppedProcessing
    }
}

public struct MailRuleSimulationOutcome: Equatable, Sendable {
    public let steps: [MailRuleSimulationStep]
    public let matchedCount: Int
    public let finalFolder: String?
    public let finalCategory: String?
    public let addedLabels: [String]
    public let markRead: Bool?
    public let star: Bool?
    public let archive: Bool
    public let delete: Bool
    public let markNeedsReply: Bool?
    public let stoppedByRuleName: String?

    public init(steps: [MailRuleSimulationStep], matchedCount: Int, finalFolder: String?, finalCategory: String?, addedLabels: [String], markRead: Bool?, star: Bool?, archive: Bool, delete: Bool, markNeedsReply: Bool? = nil, stoppedByRuleName: String?) {
        self.steps = steps; self.matchedCount = matchedCount; self.finalFolder = finalFolder; self.finalCategory = finalCategory
        self.addedLabels = addedLabels; self.markRead = markRead; self.star = star; self.archive = archive
        self.delete = delete; self.markNeedsReply = markNeedsReply; self.stoppedByRuleName = stoppedByRuleName
    }
}

// MARK: - Pure-Swift Auditor & Simulator Engine

public enum MailRuleAuditor: Sendable {
    /// Audits an ordered list of mail rules for duplicates, `stopProcessing` shadowing,
    /// contradictory actions, and empty/no-op enabled rules while ignoring disabled rules.
    public static func audit(rules: [MailRule]) -> MailRuleAuditReport {
        let ordered = orderedRules(rules)
        let enabledRules = ordered.filter(\.enabled)
        let disabledCount = ordered.count - enabledRules.count

        var findings: [MailRuleAuditFinding] = []
        var noopRuleIds: Set<String> = []
        var duplicateRuleIds: Set<String> = []
        var seenSignatures: [(rule: MailRule, signature: MailRuleSignature)] = []

        for rule in enabledRules {
            if let noopSeverity = emptyOrNoopSeverity(for: rule) {
                noopRuleIds.insert(rule.id)
                findings.append(MailRuleAuditFinding(
                    id: "noop:\(rule.id)",
                    severity: noopSeverity,
                    kind: .emptyOrNoopRule(ruleId: rule.id),
                    editableRuleId: rule.id,
                    primaryRuleName: rule.name
                ))
            }

            for detailKey in detectActionConflicts(rule.actions) {
                findings.append(MailRuleAuditFinding(
                    id: "conflict:\(rule.id):\(rule.id):\(detailKey)",
                    severity: .error,
                    kind: .conflictingActions(firstRuleId: rule.id, secondRuleId: rule.id, conflictDetailKey: detailKey),
                    editableRuleId: rule.id,
                    primaryRuleName: rule.name
                ))
            }

            if !rule.conditions.isEmpty || !rule.actions.isEmpty {
                let sig = MailRuleSignature(rule: rule)
                if let primary = seenSignatures.first(where: {
                    $0.signature == sig && ($0.rule.accountId == nil || $0.rule.accountId == rule.accountId)
                }) {
                    duplicateRuleIds.insert(rule.id)
                    findings.append(MailRuleAuditFinding(
                        id: "dup:\(primary.rule.id):\(rule.id)",
                        severity: .warning,
                        kind: .duplicateRule(primaryRuleId: primary.rule.id, duplicateRuleId: rule.id),
                        editableRuleId: rule.id,
                        primaryRuleName: primary.rule.name,
                        secondaryRuleName: rule.name
                    ))
                } else {
                    seenSignatures.append((rule: rule, signature: sig))
                }
            }
        }

        for i in 0 ..< enabledRules.count {
            let first = enabledRules[i]
            if noopRuleIds.contains(first.id) { continue }

            for j in (i + 1) ..< enabledRules.count {
                let second = enabledRules[j]
                if noopRuleIds.contains(second.id) || duplicateRuleIds.contains(second.id) { continue }
                guard accountScopesOverlap(first.accountId, second.accountId) else { continue }

                if first.stopProcessing {
                    if (first.accountId == nil || first.accountId == second.accountId)
                        && canShadow(blocker: first, target: second)
                    {
                        findings.append(MailRuleAuditFinding(
                            id: "shadow:\(first.id):\(second.id)",
                            severity: .warning,
                            kind: .shadowedByStopProcessing(blockerRuleId: first.id, shadowedRuleId: second.id),
                            editableRuleId: second.id,
                            primaryRuleName: first.name,
                            secondaryRuleName: second.name
                        ))
                    }
                } else if canCoOccurAndOverlap(first, second) {
                    for detailKey in detectCrossRuleActionConflicts(firstActions: first.actions, secondActions: second.actions) {
                        findings.append(MailRuleAuditFinding(
                            id: "conflict:\(first.id):\(second.id):\(detailKey)",
                            severity: .error,
                            kind: .conflictingActions(firstRuleId: first.id, secondRuleId: second.id, conflictDetailKey: detailKey),
                            editableRuleId: second.id,
                            primaryRuleName: first.name,
                            secondaryRuleName: second.name
                        ))
                    }
                }
            }
        }

        let sortedFindings = findings.sorted {
            $0.severity != $1.severity ? $0.severity < $1.severity : $0.id < $1.id
        }
        return MailRuleAuditReport(
            findings: sortedFindings,
            auditedRuleCount: enabledRules.count,
            disabledRuleCount: disabledCount
        )
    }

    /// Simulates ordered rule execution against a sample email with zero backend calls.
    public static func simulate(rules: [MailRule], sample: MailRuleSimulationSample) -> MailRuleSimulationOutcome {
        simulate(rules: rules, sample: sample, localeCode: "en")
    }

    /// Simulates ordered rule execution against a sample email with localized action summaries.
    public static func simulate(
        rules: [MailRule],
        sample: MailRuleSimulationSample,
        localeCode: String
    ) -> MailRuleSimulationOutcome {
        let ordered = orderedRules(rules)
        var steps: [MailRuleSimulationStep] = []
        var matchedCount = 0; var currentCategory = sample.category
        var finalFolder: String? = nil; var finalCategory: String? = nil
        var markRead: Bool? = nil; var star: Bool? = nil; var archive = false; var delete = false
        var markNeedsReply: Bool? = nil; var stoppedByRuleName: String? = nil

        for (index, rule) in ordered.enumerated() {
            let stepId = rule.id.isEmpty ? "step-\(index)" : "\(index)-\(rule.id)"
            func appendStep(_ outcome: MailRuleSimulationStepOutcome, actions: [String] = [], stopped: Bool = false) {
                steps.append(MailRuleSimulationStep(
                    id: stepId, ruleId: rule.id, ruleName: rule.name, priority: rule.priority,
                    outcome: outcome, appliedActionSummaries: actions, stoppedProcessing: stopped
                ))
            }
            guard rule.enabled else { appendStep(.disabled); continue }
            if stoppedByRuleName != nil { appendStep(.skippedAfterStop); continue }
            guard evaluateRule(rule, against: sample, currentCategory: currentCategory) else { appendStep(.notMatched); continue }

            matchedCount += 1
            var actionSummaries: [String] = []
            for action in rule.actions {
                switch action.kind {
                case .markRead:
                    markRead = true
                    actionSummaries.append(action.kind.localizedTitle(localeCode: localeCode))
                case .star:
                    star = true
                    actionSummaries.append(action.kind.localizedTitle(localeCode: localeCode))
                case .archive:
                    archive = true; delete = false; finalFolder = "Archive"
                    actionSummaries.append(action.kind.localizedTitle(localeCode: localeCode))
                case .moveToFolder:
                    let folder = trim(action.value ?? "")
                    if !folder.isEmpty {
                        finalFolder = folder
                        let lower = folder.lowercased()
                        archive = (lower == "archive"); delete = isTrashFolderName(lower)
                        actionSummaries.append("\(action.kind.localizedTitle(localeCode: localeCode)) \(folder)")
                    }
                case .setCategory:
                    if let raw = action.value, let cat = parseCategoryLoose(raw) {
                        currentCategory = cat; finalCategory = cat.rawValue
                        actionSummaries.append("\(action.kind.localizedTitle(localeCode: localeCode)) \(cat.localizedTitle(localeCode: localeCode))")
                    }
                case .markNeedsReply:
                    if let raw = action.value, let flag = parseBool(raw) {
                        markNeedsReply = flag
                        let flagLabel = L10n.string(flag ? "rules.bool.yes" : "rules.bool.no", localeCode: localeCode)
                        actionSummaries.append("\(action.kind.localizedTitle(localeCode: localeCode)): \(flagLabel)")
                    }
                }
            }
            appendStep(.matched, actions: actionSummaries, stopped: rule.stopProcessing)
            if rule.stopProcessing { stoppedByRuleName = rule.name }
        }

        return MailRuleSimulationOutcome(
            steps: steps, matchedCount: matchedCount, finalFolder: finalFolder, finalCategory: finalCategory,
            addedLabels: [], markRead: markRead, star: star, archive: archive, delete: delete,
            markNeedsReply: markNeedsReply, stoppedByRuleName: stoppedByRuleName
        )
    }

    /// Built-in localized sample emails for instant one-click simulation.
    public static func demoPresets(localeCode: String) -> [(title: String, sample: MailRuleSimulationSample)] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return [
            (
                title: MailRuleAuditorL10n.string("rules.simulator.preset.github", localeCode: localeCode),
                sample: MailRuleSimulationSample(
                    fromAddress: "noreply@github.com",
                    fromName: "GitHub Security",
                    subject: "[GitHub] Critical security alert for plume-mail",
                    snippet: isZh
                        ? "Dependabot 在核心依赖中检测到高危安全漏洞，请尽快升级。"
                        : "Dependabot found a high-severity security vulnerability in a dependency.",
                    hasAttachment: false, accountId: nil, isVip: false,
                    toAddress: "jiabin@studio.example.com", category: .primary, hasUnsubscribe: false
                )
            ),
            (
                title: MailRuleAuditorL10n.string("rules.simulator.preset.stripe", localeCode: localeCode),
                sample: MailRuleSimulationSample(
                    fromAddress: "billing@stripe.com",
                    fromName: "Stripe Billing",
                    subject: isZh ? "您的 Stripe 发票与收据 #2026-1208" : "Your Stripe Invoice & Receipt #2026-1208",
                    snippet: isZh
                        ? "本月云服务账单已结算，附件中包含 PDF 发票。"
                        : "Attached is your monthly billing PDF invoice and payment receipt.",
                    hasAttachment: true, accountId: nil, isVip: false,
                    toAddress: "finance@studio.example.com", category: .updates, hasUnsubscribe: false
                )
            ),
            (
                title: MailRuleAuditorL10n.string("rules.simulator.preset.promo", localeCode: localeCode),
                sample: MailRuleSimulationSample(
                    fromAddress: "offers@ateliergoods.example",
                    fromName: "Atelier Goods",
                    subject: isZh ? "周末闪购 Weekly Digest — 全场 7 折" : "Weekend Flash Sale Weekly Digest — 30% Off",
                    snippet: isZh
                        ? "限时优惠即将结束，可随时点击链接退订。"
                        : "Limited-time studio desk accessories sale ends Sunday. Unsubscribe anytime.",
                    hasAttachment: false, accountId: nil, isVip: false,
                    toAddress: "jiabin@gmail.com", category: .promotions, hasUnsubscribe: true
                )
            ),
        ]
    }
}

private func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

// MARK: - Rule Evaluation (Mirrors Rust plume_core::rules)

private extension MailRuleAuditor {
    static func orderedRules(_ rules: [MailRule]) -> [MailRule] {
        rules.sorted {
            if $0.priority != $1.priority { return $0.priority < $1.priority }
            if $0.createdAtTs != $1.createdAtTs { return $0.createdAtTs < $1.createdAtTs }
            return false
        }
    }

    static func evaluateRule(_ rule: MailRule, against sample: MailRuleSimulationSample, currentCategory: MailCategory) -> Bool {
        guard !rule.conditions.isEmpty else { return false }
        if let ruleAccountId = rule.accountId?.trimmingCharacters(in: .whitespacesAndNewlines), !ruleAccountId.isEmpty {
            let sampleAccount = sample.accountId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if ruleAccountId != sampleAccount { return false }
        }
        switch rule.matchMode {
        case .all: return rule.conditions.allSatisfy { evaluateCondition($0, against: sample, currentCategory: currentCategory) }
        case .any: return rule.conditions.contains { evaluateCondition($0, against: sample, currentCategory: currentCategory) }
        }
    }

    static func evaluateCondition(_ cond: RuleCondition, against sample: MailRuleSimulationSample, currentCategory: MailCategory) -> Bool {
        switch cond.field {
        case .from:
            var haystacks = [sample.fromAddress]
            if !sample.fromName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { haystacks.append(sample.fromName) }
            return matchTextSlice(haystacks, op: cond.op, rawValue: cond.value)
        case .fromDomain:
            guard let target = normalizeDomainTarget(cond.value) else { return false }
            guard let senderDomain = extractSenderDomain(sample.fromAddress) else { return cond.op == .notContains }
            switch cond.op {
            case .equals, .isOp, .endsWith: return domainMatchesBoundary(senderDomain, target)
            case .contains: return senderDomain.contains(target)
            case .notContains: return !senderDomain.contains(target)
            }
        case .to:
            let recipients = sample.toAddress.split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return matchTextSlice(recipients.isEmpty ? [sample.toAddress] : recipients, op: cond.op, rawValue: cond.value)
        case .subject:
            return matchTextSlice([sample.subject], op: cond.op, rawValue: cond.value)
        case .body:
            return matchTextSlice([sample.snippet], op: cond.op, rawValue: cond.value)
        case .hasAttachment:
            return (cond.op == .isOp || cond.op == .equals) && parseBool(cond.value) == sample.hasAttachment
        case .hasUnsubscribe:
            return (cond.op == .isOp || cond.op == .equals) && parseBool(cond.value) == sample.hasUnsubscribe
        case .category:
            return (cond.op == .isOp || cond.op == .equals) && parseCategoryLoose(cond.value) == currentCategory
        }
    }

    static func matchTextSlice(_ haystacks: [String], op: RuleConditionOp, rawValue: String) -> Bool {
        let needle = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return false }
        switch op {
        case .contains: return haystacks.contains { $0.lowercased().contains(needle) }
        case .notContains: return haystacks.allSatisfy { !$0.lowercased().contains(needle) }
        case .equals, .isOp:
            return haystacks.contains {
                let t = $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                return !t.isEmpty && t == needle
            }
        case .endsWith:
            return haystacks.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasSuffix(needle) }
        }
    }

    static func extractSenderDomain(_ fromAddress: String) -> String? {
        let trimmed = fromAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let atIdx = trimmed.lastIndex(of: "@") else { return nil }
        let rawDomain = String(trimmed[trimmed.index(after: atIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let result = String(rawDomain.reversed().drop(while: { $0 == "." }).reversed()).lowercased()
        return result.isEmpty ? nil : result
    }

    static func domainMatchesBoundary(_ senderDomain: String, _ targetDomain: String) -> Bool {
        senderDomain == targetDomain || senderDomain.hasSuffix(".\(targetDomain)")
    }

    static func normalizeDomainTarget(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        let cleaned = String(trimmed.drop(while: { $0 == "@" || $0 == "." }).reversed().drop(while: { $0 == "." }).reversed())
        guard !cleaned.isEmpty, !cleaned.contains("@"),
              !cleaned.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            return nil
        }
        return cleaned.lowercased()
    }

    static func parseBool(_ raw: String) -> Bool? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    static func parseCategoryLoose(_ raw: String) -> MailCategory? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "primary": .primary
        case "promotions", "promotion", "promo", "ads", "ad": .promotions
        case "newsletters", "newsletter": .newsletters
        case "updates", "update": .updates
        default: nil
        }
    }

    static func isTrashFolderName(_ lower: String) -> Bool {
        lower == "trash" || lower == "deleted" || lower == "bin" || lower.contains("deleted items")
    }
}

// MARK: - Static Audit Analysis Helpers

private extension MailRuleAuditor {
    static func emptyOrNoopSeverity(for rule: MailRule) -> MailRuleAuditSeverity? {
        if rule.conditions.isEmpty || rule.actions.isEmpty { return .error }
        let validCount = rule.conditions.filter(isConditionMatchable).count
        switch rule.matchMode {
        case .all:
            if validCount < rule.conditions.count || hasSelfContradictoryConditions(rule.conditions) { return .warning }
        case .any:
            if validCount == 0 { return .warning }
        }
        return rule.actions.contains(where: isActionEffective) ? nil : .warning
    }

    static func isConditionMatchable(_ cond: RuleCondition) -> Bool {
        switch cond.field {
        case .hasAttachment, .hasUnsubscribe:
            return (cond.op == .isOp || cond.op == .equals) && parseBool(cond.value) != nil
        case .category:
            return (cond.op == .isOp || cond.op == .equals) && parseCategoryLoose(cond.value) != nil
        case .fromDomain:
            return normalizeDomainTarget(cond.value) != nil
        case .from, .to, .subject, .body:
            return !cond.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    static func isActionEffective(_ action: RuleAction) -> Bool {
        switch action.kind {
        case .markRead, .star, .archive: return true
        case .moveToFolder:
            let folder = action.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return !folder.isEmpty && folder.count <= 255
        case .setCategory: return action.value.flatMap(parseCategoryLoose) != nil
        case .markNeedsReply: return action.value.flatMap(parseBool) != nil
        }
    }

    static func hasSelfContradictoryConditions(_ conditions: [RuleCondition]) -> Bool {
        for i in 0 ..< conditions.count {
            for j in (i + 1) ..< conditions.count where areConditionsMutuallyExclusive(conditions[i], conditions[j]) {
                return true
            }
        }
        return false
    }

    static func accountScopesOverlap(_ lhs: String?, _ rhs: String?) -> Bool {
        guard let l = lhs?.trimmingCharacters(in: .whitespacesAndNewlines), !l.isEmpty,
              let r = rhs?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty else { return true }
        return l == r
    }

    static func canShadow(blocker: MailRule, target: MailRule) -> Bool {
        !areProvablyDisjoint(blocker, target) && (subsumes(blocker: blocker, target: target) || sharesOverlappingCondition(blocker, target))
    }

    static func canCoOccurAndOverlap(_ first: MailRule, _ second: MailRule) -> Bool {
        !areProvablyDisjoint(first, second)
            && (subsumes(blocker: first, target: second) || subsumes(blocker: second, target: first) || sharesOverlappingCondition(first, second))
    }

    static func areProvablyDisjoint(_ lhs: MailRule, _ rhs: MailRule) -> Bool {
        switch (lhs.matchMode, rhs.matchMode) {
        case (.all, .all):
            return lhs.conditions.contains { lc in rhs.conditions.contains { areConditionsMutuallyExclusive(lc, $0) } }
        case (.all, .any):
            return rhs.conditions.allSatisfy { rc in lhs.conditions.contains { areConditionsMutuallyExclusive($0, rc) } }
        case (.any, .all):
            return lhs.conditions.allSatisfy { lc in rhs.conditions.contains { areConditionsMutuallyExclusive(lc, $0) } }
        case (.any, .any):
            return lhs.conditions.allSatisfy { lc in rhs.conditions.allSatisfy { areConditionsMutuallyExclusive(lc, $0) } }
        }
    }

    static func areConditionsMutuallyExclusive(_ lhs: RuleCondition, _ rhs: RuleCondition) -> Bool {
        guard lhs.field == rhs.field else { return false }
        switch lhs.field {
        case .hasAttachment, .hasUnsubscribe:
            guard let b1 = parseBool(lhs.value), let b2 = parseBool(rhs.value) else { return false }
            return b1 != b2
        case .category:
            guard let c1 = parseCategoryLoose(lhs.value), let c2 = parseCategoryLoose(rhs.value) else { return false }
            return c1 != c2
        case .fromDomain:
            guard let d1 = normalizeDomainTarget(lhs.value), let d2 = normalizeDomainTarget(rhs.value) else { return false }
            let lhsExact = lhs.op == .equals || lhs.op == .isOp || lhs.op == .endsWith
            let rhsExact = rhs.op == .equals || rhs.op == .isOp || rhs.op == .endsWith
            if lhsExact && rhsExact { return !domainMatchesBoundary(d1, d2) && !domainMatchesBoundary(d2, d1) }
            if lhs.op == .notContains && (rhsExact || rhs.op == .contains) { return d2.contains(d1) }
            if rhs.op == .notContains && (lhsExact || lhs.op == .contains) { return d1.contains(d2) }
            return false
        case .from, .to, .subject, .body:
            let v1 = lhs.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let v2 = rhs.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !v1.isEmpty, !v2.isEmpty else { return false }
            let lhsEq = lhs.op == .equals || lhs.op == .isOp
            let rhsEq = rhs.op == .equals || rhs.op == .isOp
            if lhsEq && rhsEq { return v1 != v2 }
            if lhs.op == .notContains && (rhsEq || rhs.op == .contains || rhs.op == .endsWith) { return v2.contains(v1) }
            if rhs.op == .notContains && (lhsEq || lhs.op == .contains || lhs.op == .endsWith) { return v1.contains(v2) }
            return false
        }
    }

    static func subsumes(blocker: MailRule, target: MailRule) -> Bool {
        guard blocker.accountId == nil || blocker.accountId == target.accountId else { return false }
        switch (blocker.matchMode, target.matchMode) {
        case (.all, .all): return blocker.conditions.allSatisfy { bc in target.conditions.contains { conditionImplies($0, implies: bc) } }
        case (.any, .all): return blocker.conditions.contains { bc in target.conditions.contains { conditionImplies($0, implies: bc) } }
        case (.all, .any): return target.conditions.allSatisfy { tc in blocker.conditions.allSatisfy { conditionImplies(tc, implies: $0) } }
        case (.any, .any): return target.conditions.allSatisfy { tc in blocker.conditions.contains { conditionImplies(tc, implies: $0) } }
        }
    }

    static func sharesOverlappingCondition(_ lhs: MailRule, _ rhs: MailRule) -> Bool {
        lhs.conditions.contains { lc in rhs.conditions.contains { conditionsOverlap(lc, $0) } }
    }

    static func conditionImplies(_ source: RuleCondition, implies target: RuleCondition) -> Bool {
        guard source.field == target.field else { return false }
        switch source.field {
        case .hasAttachment, .hasUnsubscribe:
            return parseBool(source.value) != nil && parseBool(source.value) == parseBool(target.value)
        case .category:
            return parseCategoryLoose(source.value) != nil && parseCategoryLoose(source.value) == parseCategoryLoose(target.value)
        case .fromDomain:
            guard let s = normalizeDomainTarget(source.value), let t = normalizeDomainTarget(target.value) else { return false }
            let sBoundary = source.op == .equals || source.op == .isOp || source.op == .endsWith
            let tBoundary = target.op == .equals || target.op == .isOp || target.op == .endsWith
            if sBoundary && tBoundary { return domainMatchesBoundary(s, t) }
            if (sBoundary || source.op == .contains) && target.op == .contains { return s.contains(t) }
            return source.op == .notContains && target.op == .notContains && s.contains(t)
        case .from, .to, .subject, .body:
            let s = source.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let t = target.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !s.isEmpty, !t.isEmpty else { return false }
            let sEq = source.op == .equals || source.op == .isOp
            let tEq = target.op == .equals || target.op == .isOp
            if sEq && tEq { return s == t }
            if (sEq || source.op == .contains) && target.op == .contains { return s.contains(t) }
            if (sEq || source.op == .endsWith) && target.op == .endsWith { return s.hasSuffix(t) }
            if source.op == .notContains && target.op == .notContains { return t.contains(s) }
            return false
        }
    }

    static func conditionsOverlap(_ lhs: RuleCondition, _ rhs: RuleCondition) -> Bool {
        if lhs.field == .fromDomain && rhs.field == .from { return crossFromOverlap(domainCond: lhs, fromCond: rhs) }
        if lhs.field == .from && rhs.field == .fromDomain { return crossFromOverlap(domainCond: rhs, fromCond: lhs) }
        guard lhs.field == rhs.field else { return false }
        switch lhs.field {
        case .hasAttachment, .hasUnsubscribe:
            return parseBool(lhs.value) != nil && parseBool(lhs.value) == parseBool(rhs.value)
        case .category:
            return parseCategoryLoose(lhs.value) != nil && parseCategoryLoose(lhs.value) == parseCategoryLoose(rhs.value)
        case .fromDomain:
            guard let d1 = normalizeDomainTarget(lhs.value), let d2 = normalizeDomainTarget(rhs.value),
                  lhs.op != .notContains, rhs.op != .notContains else { return false }
            return domainMatchesBoundary(d1, d2) || domainMatchesBoundary(d2, d1) || d1.contains(d2) || d2.contains(d1)
        case .from, .to, .subject, .body:
            guard lhs.op != .notContains, rhs.op != .notContains else { return false }
            let v1 = lhs.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let v2 = rhs.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !v1.isEmpty, !v2.isEmpty else { return false }
            if (lhs.op == .equals || lhs.op == .isOp) && (rhs.op == .equals || rhs.op == .isOp) { return v1 == v2 }
            return v1.contains(v2) || v2.contains(v1)
        }
    }

    static func crossFromOverlap(domainCond: RuleCondition, fromCond: RuleCondition) -> Bool {
        guard domainCond.op != .notContains, fromCond.op != .notContains,
              let domain = normalizeDomainTarget(domainCond.value) else { return false }
        let fromVal = fromCond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !fromVal.isEmpty else { return false }
        return fromVal.contains(domain) || domain.contains(fromVal.trimmingCharacters(in: CharacterSet(charactersIn: "@.")))
    }

    static func detectActionConflicts(_ actions: [RuleAction]) -> [String] {
        var conflicts: [String] = []
        let folders = destinationFolders(in: actions)
        let cats = categories(in: actions)
        let needs = needsReplyValues(in: actions)
        if folders.count > 1 { conflicts.append("folder") }
        if cats.count > 1 { conflicts.append("category") }
        if needs.count > 1 { conflicts.append("needs_reply") }
        if hasTrashMove(in: actions) && hasKeepIntent(in: actions) { conflicts.append("trash_vs_keep") }
        return conflicts
    }

    static func detectCrossRuleActionConflicts(firstActions: [RuleAction], secondActions: [RuleAction]) -> [String] {
        let firstFolders = destinationFolders(in: firstActions)
        let secondFolders = destinationFolders(in: secondActions)
        let firstCats = categories(in: firstActions)
        let secondCats = categories(in: secondActions)
        let firstNeeds = needsReplyValues(in: firstActions)
        let secondNeeds = needsReplyValues(in: secondActions)

        var conflicts: [String] = []
        if !firstFolders.isEmpty && !secondFolders.isEmpty && firstFolders != secondFolders { conflicts.append("folder") }
        if !firstCats.isEmpty && !secondCats.isEmpty && firstCats != secondCats { conflicts.append("category") }
        if !firstNeeds.isEmpty && !secondNeeds.isEmpty && firstNeeds != secondNeeds { conflicts.append("needs_reply") }
        if (hasTrashMove(in: firstActions) && hasKeepIntent(in: secondActions))
            || (hasTrashMove(in: secondActions) && hasKeepIntent(in: firstActions)) {
            conflicts.append("trash_vs_keep")
        }
        return conflicts
    }

    static func destinationFolders(in actions: [RuleAction]) -> Set<String> {
        Set(actions.compactMap { action in
            switch action.kind {
            case .archive: return "archive"
            case .moveToFolder:
                let raw = action.value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
                return raw.isEmpty ? nil : raw
            default: return nil
            }
        })
    }

    static func categories(in actions: [RuleAction]) -> Set<MailCategory> {
        Set(actions.compactMap { $0.kind == .setCategory ? $0.value.flatMap(parseCategoryLoose) : nil })
    }

    static func needsReplyValues(in actions: [RuleAction]) -> Set<Bool> {
        Set(actions.compactMap { $0.kind == .markNeedsReply ? $0.value.flatMap(parseBool) : nil })
    }

    static func hasTrashMove(in actions: [RuleAction]) -> Bool {
        actions.contains {
            $0.kind == .moveToFolder && isTrashFolderName($0.value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "")
        }
    }

    static func hasKeepIntent(in actions: [RuleAction]) -> Bool {
        actions.contains {
            switch $0.kind {
            case .star, .archive: true
            case .markNeedsReply: $0.value.flatMap(parseBool) == true
            default: false
            }
        }
    }
}
