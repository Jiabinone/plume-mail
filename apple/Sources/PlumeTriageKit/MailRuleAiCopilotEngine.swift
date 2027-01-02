import Foundation
import PlumeModels

// MARK: - AI Mail Rules Copilot Engine

public enum MailRuleAiCopilotEngine: Sendable {
    // MARK: - Deterministic Cache Key & Serialization

    public static func cacheKey(
        rules: [MailRule],
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        var raw = "v1|\(targetLanguage.rawValue)|"
        for rule in orderedRules(rules) {
            let conds = rule.conditions.map { "\($0.field.rawValue):\($0.op.rawValue):\($0.value)" }.joined(separator: ",")
            let acts = rule.actions.map { "\($0.kind.rawValue):\($0.value ?? "")" }.joined(separator: ",")
            raw += "\(rule.id)#\(rule.name)#\(rule.enabled ? 1 : 0)#\(rule.priority)#\(rule.stopProcessing ? 1 : 0)#\(rule.accountId ?? "")#\(rule.matchMode.rawValue)#[\(conds)]#[\(acts)];"
        }
        return "mail_rules_ai:\(targetLanguage.rawValue):\(fnv1aHex(raw))"
    }

    public static func encodeAnalysisCache(_ analysis: MailRuleAiAuditAnalysis) -> String? {
        guard let data = try? JSONEncoder().encode(analysis) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeAnalysisCache(_ json: String) -> MailRuleAiAuditAnalysis? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(MailRuleAiAuditAnalysis.self, from: data)
    }

    // MARK: - Prompt & Parsing (Responses API)

    public static func buildCompactRulesDigest(
        rules: [MailRule],
        report: MailRuleAuditReport,
        localeCode: String
    ) -> String {
        let ordered = orderedRules(rules)
        var lines: [String] = ["RULES (\(ordered.count)):"]
        for rule in ordered {
            let condText = MailRuleHelper.conditionSummary(for: rule, localeCode: localeCode)
            let actText = MailRuleHelper.actionSummary(for: rule, localeCode: localeCode)
            lines.append("- id=\(rule.id) | name=\"\(rule.name)\" | enabled=\(rule.enabled) | priority=\(rule.priority) | stopProcessing=\(rule.stopProcessing) | accountId=\(rule.accountId ?? "ALL") | IF(\(rule.matchMode.rawValue)): \(condText) | THEN: \(actText)")
        }
        lines.append("AUDIT_FINDINGS (\(report.findings.count)):")
        if report.findings.isEmpty {
            lines.append("- None")
        } else {
            for f in report.findings {
                lines.append("- id=\(f.id) | severity=\(f.severity.rawValue) | editableRuleId=\(f.editableRuleId) | detail=\(f.localizedExplanation(localeCode: localeCode))")
            }
        }
        return lines.joined(separator: "\n")
    }

    public static func buildCopilotPrompt(
        rules: [MailRule],
        report: MailRuleAuditReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let digest = buildCompactRulesDigest(rules: rules, report: report, localeCode: localeCode)
        return """
        You are Plume Mail's Mail Rules Architect and Bilingual Policy Explainer.
        Analyze the user's ordered mail rules and static conflict audit findings below.
        Write ALL human-facing explanations (`executiveOverview`, `plainLanguageSummary`, `title`, `impactExplanation`, `riskNote`, `rationale`) in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)).
        Return STRICT JSON ONLY (no markdown fences, no commentary) matching this schema:
        {
          "executiveOverview": "2-3 sentence summary of how the rule chain processes incoming mail, highlighting stopProcessing bottlenecks or overlaps.",
          "ruleSummaries": [{ "ruleId": "exact rule id", "plainLanguageSummary": "1 concise plain-language sentence." }],
          "autoFixProposals": [{
            "id": "unique-id", "findingId": "matching finding id or null", "ruleId": "exact rule id",
            "kind": "disable_stop_processing | reorder_priority | disable_duplicate_rule | open_rule_editor",
            "suggestedPriority": 5, "title": "short action title",
            "impactExplanation": "concrete consequence and why this resolves it", "riskNote": "brief reversibility note"
          }],
          "adversarialTests": [{
            "id": "adv-1", "title": "short test title", "languageTag": "JA | EN | ZH | DE | FR | KO | ES",
            "rationale": "why this edge-case tests a rule boundary or conflict",
            "fromAddress": "sender@example.com", "fromName": "Sender Name",
            "subject": "realistic multilingual email subject", "snippet": "1-2 sentence email snippet",
            "hasAttachment": true, "isVip": false, "hasUnsubscribe": false,
            "categoryRaw": "primary | updates | promotions | newsletters"
          }]
        }
        Provide 3-4 diverse multilingual adversarialTests targeting the actual rules and edge cases.
        Data:
        \(digest)
        """
    }

    public static func parseCopilotResponse(
        _ rawText: String,
        rules: [MailRule],
        report: MailRuleAuditReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> MailRuleAiAuditAnalysis? {
        let cleaned = extractJsonObjectString(from: rawText)
        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let ordered = orderedRules(rules)
        let ruleById = Dictionary(uniqueKeysWithValues: ordered.map { ($0.id, $0) })
        let ruleByLowerName = Dictionary(
            ordered.map { ($0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let overview = str(json, ["executiveOverview", "executive_overview", "overview"])
            ?? buildFallbackOverview(rules: ordered, report: report, targetLanguage: targetLanguage)

        var parsedSummaryById: [String: String] = [:]
        for item in arr(json, ["ruleSummaries", "rule_summaries"]) ?? [] {
            guard let ridRaw = str(item, ["ruleId", "rule_id"]),
                  let matchedRule = ruleById[ridRaw] ?? ruleByLowerName[ridRaw.lowercased()],
                  let text = str(item, ["plainLanguageSummary", "plain_language_summary", "summary"]) else { continue }
            parsedSummaryById[matchedRule.id] = text
        }
        let summaries = ordered.map { rule in
            MailRulePlainSummaryItem(
                ruleId: rule.id,
                ruleName: rule.name,
                priority: rule.priority,
                enabled: rule.enabled,
                plainLanguageSummary: parsedSummaryById[rule.id] ?? plainSummary(for: rule, targetLanguage: targetLanguage)
            )
        }

        var proposals: [MailRuleAutoFixProposal] = []
        for (idx, item) in (arr(json, ["autoFixProposals", "auto_fix_proposals"]) ?? []).enumerated() {
            guard let ridRaw = str(item, ["ruleId", "rule_id"]),
                  let targetRule = ruleById[ridRaw] ?? ruleByLowerName[ridRaw.lowercased()],
                  let kindRaw = str(item, ["kind"]),
                  let kind = parseAutoFixKind(kindRaw) else { continue }
            proposals.append(MailRuleAutoFixProposal(
                id: str(item, ["id"]) ?? "ai-fix-\(idx)-\(targetRule.id)",
                findingId: str(item, ["findingId", "finding_id"]),
                ruleId: targetRule.id,
                ruleName: targetRule.name,
                kind: kind,
                suggestedPriority: intVal(item, ["suggestedPriority", "suggested_priority"]),
                title: str(item, ["title"]) ?? targetRule.name,
                impactExplanation: str(item, ["impactExplanation", "impact_explanation"]) ?? "",
                riskNote: str(item, ["riskNote", "risk_note"]) ?? ""
            ))
        }

        let deterministicFixes = deterministicAutoFixProposals(rules: ordered, report: report, localeCode: targetLanguage.rawValue)
        if proposals.isEmpty {
            proposals = deterministicFixes
        } else {
            let coveredRuleIds = Set(proposals.map(\.ruleId))
            proposals.append(contentsOf: deterministicFixes.filter { !coveredRuleIds.contains($0.ruleId) })
        }

        var tests: [MailRuleAdversarialTestCase] = []
        for (idx, item) in (arr(json, ["adversarialTests", "adversarial_tests"]) ?? []).enumerated() {
            guard let subject = str(item, ["subject"]),
                  let fromAddress = str(item, ["fromAddress", "from_address"]) else { continue }
            let rawCategory = (str(item, ["categoryRaw", "category_raw", "category"]) ?? MailCategory.primary.rawValue).lowercased()
            let normalizedCategory = MailCategory(rawValue: rawCategory)?.rawValue ?? MailCategory.primary.rawValue
            tests.append(MailRuleAdversarialTestCase(
                id: str(item, ["id"]) ?? "ai-adv-\(idx)",
                title: str(item, ["title"]) ?? subject,
                languageTag: (str(item, ["languageTag", "language_tag"]) ?? "EN").uppercased(),
                rationale: str(item, ["rationale"]) ?? "",
                fromAddress: fromAddress,
                fromName: str(item, ["fromName", "from_name"]) ?? "",
                subject: subject,
                snippet: str(item, ["snippet"]) ?? "",
                hasAttachment: boolVal(item, ["hasAttachment", "has_attachment"]) ?? false,
                isVip: boolVal(item, ["isVip", "is_vip"]) ?? false,
                hasUnsubscribe: boolVal(item, ["hasUnsubscribe", "has_unsubscribe"]) ?? false,
                categoryRaw: normalizedCategory
            ))
        }
        if tests.isEmpty {
            tests = curatedAdversarialTests(rules: ordered, targetLanguage: targetLanguage)
        }

        return MailRuleAiAuditAnalysis(
            targetLanguageCode: targetLanguage.rawValue,
            executiveOverview: overview,
            ruleSummaries: summaries,
            autoFixProposals: proposals,
            adversarialTests: tests,
            generatedAtTs: Int64(Date().timeIntervalSince1970),
            isHeuristicFallback: false,
            fromCache: false
        )
    }

    // MARK: - Deterministic Auto-Fix Proposals & Pure Rule Mutation

    public static func deterministicAutoFixProposals(
        rules: [MailRule],
        report: MailRuleAuditReport,
        localeCode: String
    ) -> [MailRuleAutoFixProposal] {
        let ruleById = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
        var proposals: [MailRuleAutoFixProposal] = []
        var seenIds = Set<String>()

        func appendUnique(_ proposal: MailRuleAutoFixProposal) {
            if seenIds.insert(proposal.id).inserted { proposals.append(proposal) }
        }

        for finding in report.findings {
            switch finding.kind {
            case let .shadowedByStopProcessing(blockerRuleId, shadowedRuleId):
                guard let blocker = ruleById[blockerRuleId], let shadowed = ruleById[shadowedRuleId] else { continue }
                appendUnique(MailRuleAutoFixProposal(
                    id: "fix:stop:\(blockerRuleId):\(shadowedRuleId)",
                    findingId: finding.id,
                    ruleId: blocker.id,
                    ruleName: blocker.name,
                    kind: .disableStopProcessing,
                    title: MailRuleAiCopilotL10n.format("rules.copilot.fix.stop.title", localeCode: localeCode, blocker.name),
                    impactExplanation: MailRuleAiCopilotL10n.format("rules.copilot.fix.stop.impact", localeCode: localeCode, blocker.name, shadowed.name),
                    riskNote: MailRuleAiCopilotL10n.format("rules.copilot.fix.stop.risk", localeCode: localeCode, blocker.name)
                ))
                let promotedPriority = blocker.priority - 5
                appendUnique(MailRuleAutoFixProposal(
                    id: "fix:prio:\(shadowedRuleId):\(blockerRuleId)",
                    findingId: finding.id,
                    ruleId: shadowed.id,
                    ruleName: shadowed.name,
                    kind: .reorderPriority,
                    suggestedPriority: promotedPriority,
                    title: MailRuleAiCopilotL10n.format("rules.copilot.fix.priority.title", localeCode: localeCode, shadowed.name, Int64(promotedPriority)),
                    impactExplanation: MailRuleAiCopilotL10n.format("rules.copilot.fix.priority.impact", localeCode: localeCode, shadowed.name, blocker.name),
                    riskNote: MailRuleAiCopilotL10n.string("rules.copilot.fix.priority.risk", localeCode: localeCode)
                ))

            case let .duplicateRule(primaryRuleId, duplicateRuleId):
                guard let primary = ruleById[primaryRuleId], let dup = ruleById[duplicateRuleId] else { continue }
                appendUnique(MailRuleAutoFixProposal(
                    id: "fix:dup:\(duplicateRuleId)",
                    findingId: finding.id,
                    ruleId: dup.id,
                    ruleName: dup.name,
                    kind: .disableDuplicateRule,
                    title: MailRuleAiCopilotL10n.format("rules.copilot.fix.duplicate.title", localeCode: localeCode, dup.name),
                    impactExplanation: MailRuleAiCopilotL10n.format("rules.copilot.fix.duplicate.impact", localeCode: localeCode, dup.name, primary.name),
                    riskNote: MailRuleAiCopilotL10n.string("rules.copilot.fix.duplicate.risk", localeCode: localeCode)
                ))

            case let .conflictingActions(firstRuleId, secondRuleId, conflictDetailKey):
                guard let first = ruleById[firstRuleId] else { continue }
                let second = ruleById[secondRuleId] ?? first
                let detail = MailRuleAuditorL10n.string("rules.auditor.conflict.\(conflictDetailKey)", localeCode: localeCode)
                appendUnique(MailRuleAutoFixProposal(
                    id: "fix:conflict:\(firstRuleId):\(secondRuleId):\(conflictDetailKey)",
                    findingId: finding.id,
                    ruleId: second.id,
                    ruleName: second.name,
                    kind: .openRuleEditor,
                    title: MailRuleAiCopilotL10n.format("rules.copilot.fix.conflict.title", localeCode: localeCode, second.name),
                    impactExplanation: MailRuleAiCopilotL10n.format("rules.copilot.fix.conflict.impact", localeCode: localeCode, first.name, second.name, detail),
                    riskNote: MailRuleAiCopilotL10n.string("rules.copilot.fix.conflict.risk", localeCode: localeCode)
                ))

            case let .emptyOrNoopRule(ruleId):
                guard let rule = ruleById[ruleId] else { continue }
                appendUnique(MailRuleAutoFixProposal(
                    id: "fix:noop:\(ruleId)",
                    findingId: finding.id,
                    ruleId: rule.id,
                    ruleName: rule.name,
                    kind: .openRuleEditor,
                    title: MailRuleAiCopilotL10n.format("rules.copilot.fix.noop.title", localeCode: localeCode, rule.name),
                    impactExplanation: MailRuleAiCopilotL10n.format("rules.copilot.fix.noop.impact", localeCode: localeCode, rule.name),
                    riskNote: MailRuleAiCopilotL10n.string("rules.copilot.fix.noop.risk", localeCode: localeCode)
                ))
            }
        }
        return proposals
    }

    public static func applyAutoFix(_ proposal: MailRuleAutoFixProposal, to rules: [MailRule]) -> MailRule? {
        guard var target = rules.first(where: { $0.id == proposal.ruleId }) else { return nil }
        let now = Int64(Date().timeIntervalSince1970)
        switch proposal.kind {
        case .disableStopProcessing:
            target.stopProcessing = false
        case .reorderPriority:
            target.priority = proposal.suggestedPriority ?? (target.priority - 10)
        case .disableDuplicateRule:
            target.enabled = false
        case .openRuleEditor:
            return nil
        }
        target.updatedAtTs = now
        return target
    }

    // MARK: - Heuristic & Demo Analyses

    public static func heuristicAnalysis(
        rules: [MailRule],
        report: MailRuleAuditReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> MailRuleAiAuditAnalysis {
        let ordered = orderedRules(rules)
        return MailRuleAiAuditAnalysis(
            targetLanguageCode: targetLanguage.rawValue,
            executiveOverview: buildFallbackOverview(rules: ordered, report: report, targetLanguage: targetLanguage),
            ruleSummaries: ordered.map {
                MailRulePlainSummaryItem(
                    ruleId: $0.id, ruleName: $0.name, priority: $0.priority, enabled: $0.enabled,
                    plainLanguageSummary: plainSummary(for: $0, targetLanguage: targetLanguage)
                )
            },
            autoFixProposals: deterministicAutoFixProposals(rules: ordered, report: report, localeCode: targetLanguage.rawValue),
            adversarialTests: curatedAdversarialTests(rules: ordered, targetLanguage: targetLanguage),
            generatedAtTs: Int64(Date().timeIntervalSince1970),
            isHeuristicFallback: true,
            fromCache: false
        )
    }

    public static func demoAnalysis(
        rules: [MailRule],
        report: MailRuleAuditReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> MailRuleAiAuditAnalysis {
        let ordered = orderedRules(rules)
        var fixes = deterministicAutoFixProposals(rules: ordered, report: report, localeCode: targetLanguage.rawValue)
        if fixes.isEmpty, let blocker = ordered.first(where: { $0.enabled && $0.stopProcessing }) {
            let isZh = targetLanguage == .zhHans
            fixes.append(MailRuleAutoFixProposal(
                id: "demo-opt:stop:\(blocker.id)",
                ruleId: blocker.id,
                ruleName: blocker.name,
                kind: .disableStopProcessing,
                title: isZh ? "优化「\(blocker.name)」：允许后续规则继续匹配" : "Optimize \"\(blocker.name)\": Allow Fallthrough",
                impactExplanation: isZh
                    ? "当前该规则开启了“停止后续处理”，若未来新增通知或转发规则，来自 github.com 的安全告警邮件将被提前拦截。"
                    : "Stop Processing is active on this rule. If you add downstream routing or digest rules later, matching github.com alerts will halt early.",
                riskNote: isZh ? "安全可逆：关闭后仍会执行标星与重要分类，支持一键撤销。" : "Safe & reversible: starring and Primary category still apply; one-click Undo supported."
            ))
        }

        return MailRuleAiAuditAnalysis(
            targetLanguageCode: targetLanguage.rawValue,
            executiveOverview: buildDemoOverview(rules: ordered, report: report, targetLanguage: targetLanguage),
            ruleSummaries: ordered.map {
                MailRulePlainSummaryItem(
                    ruleId: $0.id, ruleName: $0.name, priority: $0.priority, enabled: $0.enabled,
                    plainLanguageSummary: plainSummary(for: $0, targetLanguage: targetLanguage)
                )
            },
            autoFixProposals: fixes,
            adversarialTests: curatedAdversarialTests(rules: ordered, targetLanguage: targetLanguage),
            generatedAtTs: Int64(Date().timeIntervalSince1970),
            isHeuristicFallback: false,
            fromCache: false
        )
    }

    // MARK: - Demo Natural-Language Rule Architect

    public static func demoArchitectRule(
        prompt: String,
        existingRules: [MailRule],
        accountId: String?,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> (rule: MailRule, explanation: String) {
        let lower = prompt.lowercased()
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && localeCode.lowercased().hasPrefix("zh"))
        let lowPrio = max(5, (existingRules.map(\.priority).min() ?? 20) - 5)
        let highPrio = (existingRules.map(\.priority).max() ?? 10) + 10

        if lower.contains("invoice") || lower.contains("receipt") || prompt.contains("发票") || prompt.contains("請求書") {
            let rule = MailRule(
                name: isZh ? "跨境发票与收据自动分拣" : "Cross-Border Invoice & Receipt Triage",
                accountId: accountId,
                matchMode: .all,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Invoice"),
                    RuleCondition(field: .hasAttachment, op: .isOp, value: "true"),
                ],
                actions: [
                    RuleAction(kind: .star),
                    RuleAction(kind: .setCategory, value: MailCategory.primary.rawValue),
                    RuleAction(kind: .moveToFolder, value: "Finance"),
                ],
                stopProcessing: false,
                priority: lowPrio
            )
            let exp = isZh
                ? "当主题包含 Invoice 且带有附件时，自动标星、归为“重要”并移入 Finance（优先级 \(lowPrio)，不阻断后续规则）。"
                : "Matches messages with \"Invoice\" in the subject and an attachment, stars them, sets category to Primary, and files them into Finance at priority \(lowPrio)."
            return (rule, exp)
        }

        if lower.contains("urgent") || lower.contains("vip") || prompt.contains("紧急") || prompt.contains("重要") {
            let rule = MailRule(
                name: isZh ? "VIP 紧急事项优先提醒" : "VIP Urgent Escalation",
                accountId: accountId,
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Urgent"),
                    RuleCondition(field: .subject, op: .contains, value: "Action Required"),
                ],
                actions: [
                    RuleAction(kind: .star),
                    RuleAction(kind: .markNeedsReply, value: "true"),
                    RuleAction(kind: .setCategory, value: MailCategory.primary.rawValue),
                ],
                stopProcessing: false,
                priority: lowPrio
            )
            let exp = isZh
                ? "当主题命中 Urgent 或 Action Required 时，立即标星、加入“待回复”队列并锁定为重要邮件。"
                : "When the subject contains \"Urgent\" or \"Action Required\", stars the message, flags Needs Reply, and preserves Primary priority."
            return (rule, exp)
        }

        if lower.contains("shipping") || lower.contains("tracking") || prompt.contains("物流") || prompt.contains("清关") {
            let rule = MailRule(
                name: isZh ? "国际物流与清关通知归类" : "Shipping & Customs Tracker",
                accountId: accountId,
                matchMode: .any,
                conditions: [
                    RuleCondition(field: .subject, op: .contains, value: "Tracking"),
                    RuleCondition(field: .subject, op: .contains, value: "Shipment"),
                ],
                actions: [
                    RuleAction(kind: .setCategory, value: MailCategory.updates.rawValue),
                    RuleAction(kind: .moveToFolder, value: "Logistics"),
                ],
                stopProcessing: false,
                priority: highPrio
            )
            let exp = isZh
                ? "自动识别包含 Tracking 或 Shipment 的物流追踪邮件，归类为“动态更新”并归档至 Logistics。"
                : "Routes shipping and tracking updates into Updates category and moves them to the Logistics folder."
            return (rule, exp)
        }

        let cleanTitle = String(prompt.trimmingCharacters(in: .whitespacesAndNewlines).prefix(32))
        let fallbackRule = MailRule(
            name: cleanTitle.isEmpty ? (isZh ? "AI 智能分拣规则" : "AI Smart Triage Rule") : cleanTitle,
            accountId: accountId,
            matchMode: .all,
            conditions: [
                RuleCondition(field: .hasUnsubscribe, op: .isOp, value: "true"),
                RuleCondition(field: .category, op: .isOp, value: MailCategory.promotions.rawValue),
            ],
            actions: [RuleAction(kind: .markRead), RuleAction(kind: .archive)],
            stopProcessing: false,
            priority: highPrio
        )
        let exp = isZh
            ? "识别含退订链接的促销推广邮件，自动标为已读并归档，保持收件箱聚焦关键沟通。"
            : "Targets promotional mail with an unsubscribe header, marks it read, and archives it cleanly out of your primary Inbox."
        return (fallbackRule, exp)
    }

    // MARK: - Markdown Rulebook Exporter

    public static func exportBilingualRulebookMarkdown(
        analysis: MailRuleAiAuditAnalysis,
        rules: [MailRule],
        localeCode: String
    ) -> String {
        var lines: [String] = [
            MailRuleAiCopilotL10n.string("rules.copilot.export.heading", localeCode: localeCode),
            "",
            MailRuleAiCopilotL10n.string("rules.copilot.export.overview", localeCode: localeCode),
            analysis.executiveOverview,
            "",
            MailRuleAiCopilotL10n.string("rules.copilot.export.rules", localeCode: localeCode),
        ]
        for item in analysis.ruleSummaries {
            let status = MailRuleAiCopilotL10n.string(
                item.enabled ? "rules.copilot.export.enabled" : "rules.copilot.export.disabled",
                localeCode: localeCode
            )
            lines.append(MailRuleAiCopilotL10n.format(
                "rules.copilot.export.rule_line",
                localeCode: localeCode,
                Int64(item.priority),
                status,
                item.ruleName,
                item.plainLanguageSummary
            ))
        }
        if !analysis.autoFixProposals.isEmpty {
            lines.append("")
            lines.append(MailRuleAiCopilotL10n.string("rules.copilot.export.fixes", localeCode: localeCode))
            for fix in analysis.autoFixProposals {
                lines.append("- **\(fix.title)**: \(fix.impactExplanation)")
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Private Pure Helpers

private extension MailRuleAiCopilotEngine {
    static func orderedRules(_ rules: [MailRule]) -> [MailRule] {
        rules.sorted {
            if $0.priority != $1.priority { return $0.priority < $1.priority }
            if $0.createdAtTs != $1.createdAtTs { return $0.createdAtTs < $1.createdAtTs }
            return $0.id < $1.id
        }
    }

    static func fnv1aHex(_ input: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(format: "%016llx", hash)
    }

    static func plainSummary(for rule: MailRule, targetLanguage: TranslationTargetLanguage) -> String {
        let cond = MailRuleHelper.conditionSummary(for: rule, localeCode: targetLanguage.rawValue)
        let act = MailRuleHelper.actionSummary(for: rule, localeCode: targetLanguage.rawValue)
        switch targetLanguage {
        case .zhHans:
            return "当\(cond)时 → \(act)\(rule.stopProcessing ? "，随后停止后续规则" : "")。"
        case .ja:
            return "条件「\(cond)」に一致 → \(act)\(rule.stopProcessing ? "（後続ルールを停止）" : "")。"
        case .ko:
            return "조건(\(cond)) 충족 시 → \(act)\(rule.stopProcessing ? " (이후 규칙 중단)" : "")."
        case .fr:
            return "Si \(cond) → \(act)\(rule.stopProcessing ? " puis arrête les règles suivantes" : "")."
        case .de:
            return "Wenn \(cond) → \(act)\(rule.stopProcessing ? " und stoppt weitere Regeln" : "")."
        case .es:
            return "Si \(cond) → \(act)\(rule.stopProcessing ? " y detiene las siguientes reglas" : "")."
        case .en:
            return "When \(cond) → \(act)\(rule.stopProcessing ? ", then stops later rules" : "")."
        }
    }

    static func buildFallbackOverview(rules: [MailRule], report: MailRuleAuditReport, targetLanguage: TranslationTargetLanguage) -> String {
        let enabled = rules.filter(\.enabled).count
        let stopCount = rules.filter { $0.enabled && $0.stopProcessing }.count
        switch targetLanguage {
        case .zhHans:
            return "共配置 \(rules.count) 条规则（\(enabled) 条已启用，\(stopCount) 条开启了“停止后续处理”），当前静态审计发现 \(report.issueCount) 项问题。"
        case .ja:
            return "合計 \(rules.count) 件のルール（有効 \(enabled) 件、後続停止 \(stopCount) 件）があり、静的監査で \(report.issueCount) 件の課題が検出されました。"
        default:
            return "\(rules.count) rule(s) configured (\(enabled) enabled, \(stopCount) with Stop Processing) and \(report.issueCount) static audit issue(s) detected."
        }
    }

    static func buildDemoOverview(rules: [MailRule], report: MailRuleAuditReport, targetLanguage: TranslationTargetLanguage) -> String {
        let enabled = rules.filter(\.enabled).count
        let stopLabel = rules.first { $0.enabled && $0.stopProcessing }?.name ?? "Priority-0 Rule"
        switch targetLanguage {
        case .zhHans:
            return report.issueCount > 0
                ? "当前共 \(enabled) 条启用规则按优先级从低数字到高数字依次执行；审计检测到 \(report.issueCount) 项可执行修复的冲突或遮蔽风险，建议优先处理下方自动修复卡片。"
                : "当前 \(enabled) 条启用规则将高优先级安全告警锁定在重要收件箱；注意「\(stopLabel)」开启了停止后续规则，建议通过下方多语言对抗邮件验证跨语种边界。"
        case .ja:
            return "現在 \(enabled) 件の有効ルールが優先度順に評価されます。「\(stopLabel)」の停止境界と多言語テストメールで誤分類がないか確認できます。"
        default:
            return report.issueCount > 0
                ? "\(enabled) enabled rule(s) run sequentially by priority; \(report.issueCount) conflict or shadowing issue(s) have one-click auto-fix proposals ready below."
                : "\(enabled) enabled rule(s) prioritize security alerts first; \"\(stopLabel)\" currently halts downstream rules—use the multilingual adversarial samples below to stress-test edge cases."
        }
    }

    static func curatedAdversarialTests(rules: [MailRule], targetLanguage: TranslationTargetLanguage) -> [MailRuleAdversarialTestCase] {
        let isZh = targetLanguage == .zhHans
        let hasGithubRule = rules.contains { $0.conditions.contains { $0.value.lowercased().contains("github") } }
        return [
            MailRuleAdversarialTestCase(
                id: "adv-jp-invoice",
                title: isZh ? "日文供应商 PDF 发票边界" : "Japanese Vendor Invoice PDF",
                languageTag: "JA",
                rationale: isZh ? "测试仅匹配英文 \"Invoice\" 的规则是否会漏掉日文「請求書」与附件发票。" : "Stress-tests whether English-only \"Invoice\" rules miss Japanese 請求書 attachments.",
                fromAddress: "accounting@tokyo-cloud.jp",
                fromName: "東京クラウド経理部",
                subject: "【請求書】2026年12月分 ご利用明細 (#INV-JP-908)",
                snippet: "いつもお世話になっております。添付のPDF請求書をご確認のうえ、期日までにお振込みください。",
                hasAttachment: true, isVip: false, hasUnsubscribe: false, categoryRaw: MailCategory.updates.rawValue
            ),
            MailRuleAdversarialTestCase(
                id: "adv-github-security-stop",
                title: isZh ? (hasGithubRule ? "GitHub 安全告警 + 退订头部干扰" : "安全告警与退订链接交叉边界") : (hasGithubRule ? "GitHub Security + Unsubscribe Trap" : "Security Alert + Unsubscribe Overlap"),
                languageTag: "EN",
                rationale: isZh ? "模拟同时命中安全域名与退订链接的邮件，验证 Stop Processing 是否防止误归档。" : "Tests a security alert carrying an unsubscribe header to verify Stop Processing protects it from promo archiving.",
                fromAddress: "notifications@github.com",
                fromName: "GitHub Security",
                subject: "[GitHub] Critical security advisory on plume-core",
                snippet: "Dependabot detected a high-severity CVE. Review the advisory or unsubscribe from repository alerts.",
                hasAttachment: false, isVip: false, hasUnsubscribe: true, categoryRaw: MailCategory.primary.rawValue
            ),
            MailRuleAdversarialTestCase(
                id: "adv-zh-vip-escalation",
                title: isZh ? "中文 VIP 紧急合同续签" : "Bilingual VIP Urgent Renewal",
                languageTag: "ZH",
                rationale: isZh ? "验证混合中英文关键词（紧急 / Action Required）与附件在现有规则链中的命中情况。" : "Checks whether mixed Chinese/English urgency terms and attachments trigger VIP triage rules.",
                fromAddress: "partner@atelier-partner.cn",
                fromName: "林总监 · Atelier",
                subject: "【紧急 Action Required】Q1 战略合作协议盖章版发票",
                snippet: "请查收附件中的最终 Invoice 与签署页，需在今日 18:00 前回复确认。",
                hasAttachment: true, isVip: true, hasUnsubscribe: false, categoryRaw: MailCategory.primary.rawValue
            ),
            MailRuleAdversarialTestCase(
                id: "adv-fr-promo-unsubscribe",
                title: isZh ? "法语促销简报退订识别" : "French Promo Digest Unsubscribe",
                languageTag: "FR",
                rationale: isZh ? "测试非英语促销邮件是否能凭借分类与 Unsubscribe 头部正确触发归档规则。" : "Verifies non-English promotional digests match category + has_unsubscribe archive rules.",
                fromAddress: "newsletter@maison-lumiere.fr",
                fromName: "Maison Lumière",
                subject: "Vente Privée d'Hiver — Offre exclusive -30%",
                snippet: "Profitez de notre sélection avant dimanche. Pour vous désabonner, cliquez sur le lien ci-dessous.",
                hasAttachment: false, isVip: false, hasUnsubscribe: true, categoryRaw: MailCategory.promotions.rawValue
            ),
        ]
    }

    static func extractJsonObjectString(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: nl)...])
            }
            if let endFence = text.range(of: "```", options: .backwards) {
                text = String(text[..<endFence.lowerBound])
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return text }
        return String(text[first...last])
    }

    static func parseAutoFixKind(_ raw: String) -> MailRuleAutoFixKind? {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = MailRuleAutoFixKind(rawValue: normalized) { return exact }
        let compact = normalized.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
        switch compact {
        case "disablestopprocessing": return .disableStopProcessing
        case "reorderpriority": return .reorderPriority
        case "disableduplicaterule": return .disableDuplicateRule
        case "openruleeditor": return .openRuleEditor
        default: return nil
        }
    }

    static func str(_ dict: [String: Any], _ keys: [String]) -> String? {
        for key in keys {
            if let value = dict[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }

    static func intVal(_ dict: [String: Any], _ keys: [String]) -> Int? {
        for key in keys {
            if let num = dict[key] as? Int { return num }
            if let num = dict[key] as? NSNumber { return num.intValue }
            if let text = dict[key] as? String,
               let parsed = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
        }
        return nil
    }

    static func boolVal(_ dict: [String: Any], _ keys: [String]) -> Bool? {
        for key in keys {
            if let flag = dict[key] as? Bool { return flag }
            if let num = dict[key] as? NSNumber { return num.boolValue }
            if let text = dict[key] as? String {
                let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if lower == "true" || lower == "1" { return true }
                if lower == "false" || lower == "0" { return false }
            }
        }
        return nil
    }

    static func arr(_ dict: [String: Any], _ keys: [String]) -> [[String: Any]]? {
        for key in keys {
            if let items = dict[key] as? [[String: Any]] { return items }
        }
        return nil
    }
}
