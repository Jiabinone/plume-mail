import Foundation
import PlumeModels

// MARK: - AI Rule Audit Log Bilingual Forensics & Safe-Tightening Engine

public enum RuleAuditAiEngine: Sendable {
    // MARK: - FNV-1a 6h SQLite KV Cache

    public static func cacheKey(
        entries: [RuleExecutionLogEntry],
        hitStats: [RuleHitStat],
        rules: [MailRule],
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let langTag = TranslationTargetLanguage.from(code: localeCode).rawValue
        let glossaryFp = TranslationGlossaryEntry.fingerprint(for: glossaryEntries)
        var parts: [String] = ["lang=\(langTag)", "glossary=\(glossaryFp)"]
        for entry in entries.prefix(40) {
            parts.append("E|\(entry.id)|\(entry.ruleId)|\(entry.fromAddr)|\(entry.messageSubject)|\(entry.actionsSummary)|\(entry.executedAtTs)")
        }
        for stat in hitStats.sorted(by: { $0.ruleId < $1.ruleId }) {
            parts.append("S|\(stat.ruleId)|\(stat.ruleName)|\(stat.hitCountLogged)|\(stat.lastHitTs)")
        }
        for rule in rules.sorted(by: { $0.id < $1.id }) {
            let conds = rule.conditions.map { "\($0.field.rawValue):\($0.op.rawValue):\($0.value)" }.joined(separator: ",")
            let acts = rule.actions.map { "\($0.kind.rawValue):\($0.value ?? "")" }.joined(separator: ",")
            parts.append("R|\(rule.id)|\(rule.name)|\(rule.enabled ? 1 : 0)|\(rule.priority)|\(rule.matchMode.rawValue)|[\(conds)]|[\(acts)]")
        }
        return "rule_audit_ai_forensics_v1_\(fnv1aHex(parts.joined(separator: "\n")))"
    }

    public static func encodeCache(
        _ report: RuleAuditAiReport,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard !report.isDemo else { return nil }
        let envelope = RuleAuditAiCacheEnvelope(cachedAtTs: nowTs, report: report)
        guard let data = try? JSONEncoder().encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache(
        _ json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> RuleAuditAiReport? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(RuleAuditAiCacheEnvelope.self, from: data),
              !envelope.report.isDemo,
              nowTs - envelope.cachedAtTs <= RuleAuditAiCacheEnvelope.ttlSeconds else {
            return nil
        }
        var report = envelope.report
        report.fromCache = true
        return report
    }

    // MARK: - Deterministic Local Anomaly Detection

    public static func analyzeLocally(
        entries: [RuleExecutionLogEntry],
        hitStats: [RuleHitStat],
        rules: [MailRule],
        vipAddresses: Set<String>,
        localeCode: String,
        isDemo: Bool = false
    ) -> RuleAuditAiReport {
        let isZh = isChinese(localeCode)
        let targetLang = TranslationTargetLanguage.from(code: localeCode)
        let normalizedVips = Set(vipAddresses.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty })
        let ruleById = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
        let hitsByRuleId = buildHitCountMap(entries: entries, hitStats: hitStats, rules: rules)
        let totalLoggedHits = max(1, entries.count)

        var findings: [RuleAuditAiFinding] = []
        var proposals: [RuleAuditAiPatchProposal] = []
        var seenFindingIds = Set<String>()
        var seenProposalRuleIds = Set<String>()

        // 1. Critical Misroute: archive/move-trash/mark_read hitting VIP or invoice/contract/OTP/security
        for entry in entries where containsSweepingOrDestructiveAction(entry.actionsSummary) {
            let senderNorm = entry.fromAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let isVipSender = normalizedVips.contains(senderNorm)
            let matchedKeyword = matchedCriticalKeyword(in: entry.messageSubject)
            guard isVipSender || matchedKeyword != nil else { continue }

            let findingId = "crit-\(entry.ruleId)-\(entry.id)"
            guard seenFindingIds.insert(findingId).inserted else { continue }
            let hits = hitsByRuleId[entry.ruleId] ?? 1
            let actText = localizedActions(entry.actionsSummary, localeCode)
            let reasonDetail = isVipSender
                ? (isZh ? "对 VIP 发件人「\(entry.fromAddr)」执行了静默处理（\(actText)），可能导致重要来信跳过收件箱。" : "Applies silent triage (\(actText)) to VIP sender \(entry.fromAddr), risking missed priority messages.")
                : (isZh ? "主题命中高敏词「\(matchedKeyword ?? "Alert")」却执行了「\(actText)」，存在发票/验证码/安全告警误伤风险。" : "Subject matches critical term \"\(matchedKeyword ?? "Alert")\" yet rule executed \(actText), risking silent loss of invoices, OTPs, or alerts.")

            findings.append(RuleAuditAiFinding(
                id: findingId, ruleId: entry.ruleId, ruleName: entry.ruleName, severity: .criticalMisroute,
                sampleSubject: entry.messageSubject, translatedSubject: localSubjectGloss(entry.messageSubject, localeCode: localeCode),
                fromAddr: entry.fromAddr, actionsSummary: entry.actionsSummary, hitCount: hits,
                explanation: reasonDetail,
                recommendedAction: isZh ? "添加主题排除条件（如不包含 Invoice / Security / OTP）并收紧为 ALL 匹配。" : "Add negative subject guards (exclude Invoice / Security / OTP) and tighten match mode to ALL."
            ))
            if let rule = ruleById[entry.ruleId], seenProposalRuleIds.insert(rule.id).inserted {
                proposals.append(makeTightenProposal(
                    idPrefix: "patch-safe", rule: rule,
                    title: isZh ? "为「\(rule.name)」添加误伤防线" : "Guard \"\(rule.name)\" Against Misroutes",
                    rationale: reasonDetail, addKeywords: [], excludeKeywords: ["Invoice", "請求書", "Security"],
                    requireAll: true, localeCode: localeCode
                ))
            }
        }

        // 2. Noisy Overmatch: high hit share or broad unguarded sweep rules
        for (ruleId, ruleEntries) in Dictionary(grouping: entries, by: \.ruleId).sorted(by: { $0.value.count > $1.value.count }) {
            let hits = hitsByRuleId[ruleId] ?? UInt64(ruleEntries.count)
            let share = Double(ruleEntries.count) / Double(totalLoggedHits)
            let matchedRule = ruleById[ruleId]
            let isBroad = matchedRule.map { isBroadSweepRule($0) } ?? false
            let hasSweep = ruleEntries.contains { containsSweepingOrDestructiveAction($0.actionsSummary) }
            guard (ruleEntries.count >= 2 && share >= 0.40 && hasSweep) || (ruleEntries.count >= 4 && share >= 0.30) || (isBroad && ruleEntries.count >= 2) else { continue }

            let sample = ruleEntries[0]
            guard seenFindingIds.insert("overmatch-\(ruleId)").inserted else { continue }
            let pct = Int((share * 100).rounded())
            let explanation = isZh
                ? "规则「\(sample.ruleName)」占近期日志约 \(pct)% 命中（共 \(hits) 次），条件过宽易在同步高峰误归档正常邮件。"
                : "\"\(sample.ruleName)\" accounts for ~\(pct)% of recent hits (\(hits) total) with broad conditions, risking noisy over-archiving."

            findings.append(RuleAuditAiFinding(
                id: "overmatch-\(ruleId)", ruleId: ruleId, ruleName: sample.ruleName, severity: .noisyOvermatch,
                sampleSubject: sample.messageSubject, translatedSubject: localSubjectGloss(sample.messageSubject, localeCode: localeCode),
                fromAddr: sample.fromAddr, actionsSummary: sample.actionsSummary, hitCount: hits,
                explanation: explanation,
                recommendedAction: isZh ? "收紧为全部条件匹配 (ALL)，并为高危关键词增加反向排除。" : "Tighten rule to match ALL conditions and exclude critical financial/security keywords."
            ))
            if let rule = matchedRule, seenProposalRuleIds.insert(rule.id).inserted {
                proposals.append(makeTightenProposal(
                    idPrefix: "patch-tighten", rule: rule,
                    title: isZh ? "收紧高频规则「\(rule.name)」" : "Tighten High-Volume Rule \"\(rule.name)\"",
                    rationale: isZh ? "收紧为 ALL 匹配并排除账单/验证码主题，降低批量归档误伤。" : "Tightens matching to ALL conditions and excludes invoice/OTP subjects.",
                    addKeywords: [], excludeKeywords: ["Invoice", "OTP"], requireAll: true, localeCode: localeCode
                ))
            }
        }

        // 3. Multilingual Gap: single-language keyword rules operating in multilingual logs
        let inboxHasNonAscii = entries.contains { containsNonAsciiLetters($0.messageSubject) || containsNonAsciiLetters($0.fromAddr) }
        for rule in rules where rule.enabled {
            let kws = rule.conditions.filter { ($0.field == .subject || $0.field == .body) && ($0.op == .contains || $0.op == .equals) }.map(\.value)
            let missing = suggestedMultilingualEquivalents(existingKeywords: kws)
            guard !kws.isEmpty, !missing.isEmpty, (kws.allSatisfy { !containsNonAsciiLetters($0) } || inboxHasNonAscii) else { continue }
            guard seenFindingIds.insert("ml-\(rule.id)").inserted else { continue }

            let sample = entries.first(where: { $0.ruleId == rule.id })
            let subject = sample?.messageSubject ?? kws.joined(separator: " / ")
            let joined = missing.joined(separator: " / ")
            findings.append(RuleAuditAiFinding(
                id: "ml-\(rule.id)", ruleId: rule.id, ruleName: rule.name, severity: .multilingualGap,
                sampleSubject: subject, translatedSubject: localSubjectGloss(subject, localeCode: localeCode),
                fromAddr: sample?.fromAddr ?? "", actionsSummary: sample?.actionsSummary ?? MailRuleHelper.actionSummary(for: rule, localeCode: localeCode),
                hitCount: hitsByRuleId[rule.id] ?? 0,
                explanation: isZh ? "仅匹配单一语种关键词（\(kws.joined(separator: ", "))），在多语种收件箱中会漏掉 \(joined)。" : "Watches single-language terms (\(kws.joined(separator: ", "))), missing multilingual equivalents like \(joined).",
                recommendedAction: isZh ? "一键补充多语种等价关键词（\(joined)）。" : "Add multilingual subject keywords (\(joined))."
            ))
            if seenProposalRuleIds.insert(rule.id).inserted {
                proposals.append(makeTightenProposal(
                    idPrefix: "patch-ml", rule: rule,
                    title: isZh ? "补齐「\(rule.name)」多语种关键词" : "Expand \"\(rule.name)\" Multilingual Keywords",
                    rationale: isZh ? "自动补充等价外语主题词（\(joined)），避免跨境邮件漏判。" : "Adds equivalent foreign subject keywords (\(joined)) for cross-border mail.",
                    addKeywords: missing, excludeKeywords: [], requireAll: false, localeCode: localeCode
                ))
            }
        }

        // 4. Dead / Zero-Hit Rules when audit logs exist
        if !entries.isEmpty {
            for rule in rules where rule.enabled && (hitsByRuleId[rule.id] ?? 0) == 0 {
                guard seenFindingIds.insert("dead-\(rule.id)").inserted else { continue }
                findings.append(RuleAuditAiFinding(
                    id: "dead-\(rule.id)", ruleId: rule.id, ruleName: rule.name, severity: .deadRule,
                    sampleSubject: MailRuleHelper.conditionSummary(for: rule, localeCode: localeCode),
                    translatedSubject: "", fromAddr: "", actionsSummary: MailRuleHelper.actionSummary(for: rule, localeCode: localeCode),
                    hitCount: 0,
                    explanation: isZh ? "已启用但在近期执行日志中零命中，可能条件过严或被前序 Stop Processing 规则截断。" : "Enabled with zero hits in recent logs; conditions may be too strict or shadowed by an earlier rule.",
                    recommendedAction: isZh ? "检查优先级或补充多语种同义词条件。" : "Review priority ordering or broaden condition aliases."
                ))
            }
        }

        findings.sort { $0.severity.sortRank != $1.severity.sortRank ? $0.severity.sortRank < $1.severity.sortRank : $0.hitCount > $1.hitCount }
        let rawReport = RuleAuditAiReport(
            generatedAtTs: Int64(Date().timeIntervalSince1970), localeCode: localeCode, targetLanguageCode: targetLang.rawValue,
            executiveSummary: buildExecutiveSummary(findings: findings, proposals: proposals, entryCount: entries.count, ruleCount: rules.count, isZh: isZh),
            findings: findings, proposals: proposals,
            factCheck: RuleAuditAiFactCheck(passed: true, verifiedRuleCount: 0, verifiedHitCount: 0, droppedHallucinatedCount: 0),
            fromCache: false, isHeuristicFallback: !isDemo, isDemo: isDemo
        )
        return verifyFacts(report: rawReport, entries: entries, hitStats: hitStats, rules: rules, localeCode: localeCode)
    }

    // MARK: - Prompt & Resilient JSON Parsing

    public static func buildForensicsPrompt(
        entries: [RuleExecutionLogEntry],
        hitStats: [RuleHitStat],
        rules: [MailRule],
        localBaseline: RuleAuditAiReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        var lines: [String] = ["RULES (\(rules.count)):"]
        for r in rules.prefix(20) {
            lines.append("- id=\(r.id) | name=\"\(r.name)\" | enabled=\(r.enabled) | mode=\(r.matchMode.rawValue) | priority=\(r.priority) | hits=\(r.hitCount) | IF: \(MailRuleHelper.conditionSummary(for: r, localeCode: localeCode)) | THEN: \(MailRuleHelper.actionSummary(for: r, localeCode: localeCode))")
        }
        lines.append("HIT_STATS (\(hitStats.count)):")
        for s in hitStats.prefix(20) { lines.append("- ruleId=\(s.ruleId) | name=\"\(s.ruleName)\" | loggedHits=\(s.hitCountLogged)") }
        lines.append("RECENT_AUDIT_ENTRIES (\(entries.count)):")
        for e in entries.prefix(30) {
            lines.append("- id=\(e.id) | ruleId=\(e.ruleId) | ruleName=\"\(e.ruleName)\" | from=\(e.fromAddr) | subject=\"\(e.messageSubject)\" | actions=\(e.actionsSummary)")
        }
        lines.append("LOCAL_SIGNALS (\(localBaseline.findings.count)):")
        for f in localBaseline.findings.prefix(8) {
            lines.append("- id=\(f.id) | ruleId=\(f.ruleId) | severity=\(f.severity.rawValue) | subject=\"\(f.sampleSubject)\"")
        }
        return """
        You are Plume Mail's AI Rule Audit Log Bilingual Forensics Officer.
        Write ALL human-facing text (`executiveSummary`, `translatedSubject`, `explanation`, `recommendedAction`, `title`, `rationale`) in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)), preserving glossary terms verbatim.
        CRITICAL FACT GUARD: Every `ruleId` and `hitCount` MUST match the exact `RULES`, `HIT_STATS`, or `RECENT_AUDIT_ENTRIES` below. Never invent rule IDs or inflate hit counts.
        Return STRICT JSON ONLY (no markdown fences):
        {
          "executiveSummary": "2 concise sentences summarizing misroute risks, multilingual blind spots, and tightening actions.",
          "findings": [{ "id": "id", "ruleId": "exact ruleId", "ruleName": "exact ruleName", "severity": "critical_misroute | noisy_overmatch | multilingual_gap | dead_rule", "sampleSubject": "exact subject", "translatedSubject": "concise gloss in \(targetLanguage.nativeName)", "fromAddr": "sender", "actionsSummary": "actions", "hitCount": 1, "explanation": "risk rationale", "recommendedAction": "tightening step" }],
          "proposals": [{ "id": "patch-1", "ruleId": "exact ruleId", "title": "short title", "rationale": "why safe", "addSubjectKeywords": ["請求書"], "excludeSubjectKeywords": ["Invoice", "Security"], "disableDeleteToArchive": false, "requireMatchAll": true }]
        }
        Data:
        \(lines.joined(separator: "\n"))
        """
    }

    public static func parseForensicsResponse(
        _ rawText: String,
        entries: [RuleExecutionLogEntry],
        hitStats: [RuleHitStat],
        rules: [MailRule],
        localBaseline: RuleAuditAiReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> RuleAuditAiReport? {
        let cleaned = extractJsonObjectString(from: rawText)
        guard let data = cleaned.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        let ruleById = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
        let summary = str(json, ["executiveSummary", "executive_summary", "summary"]) ?? localBaseline.executiveSummary

        var parsedFindings: [RuleAuditAiFinding] = []
        for (idx, item) in (arr(json, ["findings"]) ?? []).enumerated() {
            guard let rid = str(item, ["ruleId", "rule_id"]),
                  let sevRaw = str(item, ["severity"]),
                  let severity = parseSeverity(sevRaw) else { continue }
            let subj = str(item, ["sampleSubject", "sample_subject"]) ?? ""
            parsedFindings.append(RuleAuditAiFinding(
                id: str(item, ["id"]) ?? "ai-finding-\(idx)-\(rid)",
                ruleId: rid,
                ruleName: str(item, ["ruleName", "rule_name"]) ?? ruleById[rid]?.name ?? rid,
                severity: severity,
                sampleSubject: subj,
                translatedSubject: str(item, ["translatedSubject", "translated_subject"]) ?? localSubjectGloss(subj, localeCode: targetLanguage.rawValue),
                fromAddr: str(item, ["fromAddr", "from_addr"]) ?? "",
                actionsSummary: str(item, ["actionsSummary", "actions_summary"]) ?? "",
                hitCount: UInt64(max(0, intVal(item, ["hitCount", "hit_count"]) ?? 0)),
                explanation: str(item, ["explanation"]) ?? "",
                recommendedAction: str(item, ["recommendedAction", "recommended_action"]) ?? ""
            ))
        }
        let coveredKeys = Set(parsedFindings.map { "\($0.ruleId)|\($0.severity.rawValue)" })
        let mergedFindings = parsedFindings + localBaseline.findings.filter { !coveredKeys.contains("\($0.ruleId)|\($0.severity.rawValue)") }

        var parsedProposals: [RuleAuditAiPatchProposal] = []
        for (idx, item) in (arr(json, ["proposals"]) ?? []).enumerated() {
            guard let rid = str(item, ["ruleId", "rule_id"]), let rule = ruleById[rid] else { continue }
            let draft = RuleAuditAiPatchProposal(
                id: str(item, ["id"]) ?? "ai-patch-\(idx)-\(rid)",
                ruleId: rule.id, ruleName: rule.name,
                title: str(item, ["title"]) ?? rule.name,
                rationale: str(item, ["rationale"]) ?? "",
                beforeSummary: formatRuleSummary(rule, localeCode: localeCode), afterSummary: "",
                addSubjectKeywords: strArray(item, ["addSubjectKeywords", "add_subject_keywords"]),
                excludeSubjectKeywords: strArray(item, ["excludeSubjectKeywords", "exclude_subject_keywords"]),
                disableDeleteToArchive: boolVal(item, ["disableDeleteToArchive", "disable_delete_to_archive"]) ?? false,
                requireMatchAll: boolVal(item, ["requireMatchAll", "require_match_all"]) ?? false,
                applied: false
            )
            parsedProposals.append(withComputedAfterSummary(draft, rule: rule, localeCode: localeCode))
        }
        if parsedProposals.isEmpty {
            parsedProposals = localBaseline.proposals
        } else {
            let coveredIds = Set(parsedProposals.map(\.ruleId))
            parsedProposals.append(contentsOf: localBaseline.proposals.filter { !coveredIds.contains($0.ruleId) })
        }

        let report = RuleAuditAiReport(
            generatedAtTs: Int64(Date().timeIntervalSince1970), localeCode: localeCode, targetLanguageCode: targetLanguage.rawValue,
            executiveSummary: summary, findings: mergedFindings, proposals: parsedProposals,
            factCheck: RuleAuditAiFactCheck(passed: true, verifiedRuleCount: 0, verifiedHitCount: 0, droppedHallucinatedCount: 0),
            fromCache: false, isHeuristicFallback: false, isDemo: false
        )
        return verifyFacts(report: report, entries: entries, hitStats: hitStats, rules: rules, localeCode: localeCode)
    }

    // MARK: - Fact Guard

    public static func verifyFacts(
        report: RuleAuditAiReport,
        entries: [RuleExecutionLogEntry],
        hitStats: [RuleHitStat],
        rules: [MailRule],
        localeCode: String
    ) -> RuleAuditAiReport {
        let isZh = isChinese(localeCode)
        let ruleById = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0) })
        let statById = Dictionary(uniqueKeysWithValues: hitStats.map { ($0.ruleId, $0) })
        let entryByRuleId = Dictionary(grouping: entries, by: \.ruleId)
        let hitsByRuleId = buildHitCountMap(entries: entries, hitStats: hitStats, rules: rules)
        let validRuleIds = Set(rules.map(\.id)).union(hitStats.map(\.ruleId)).union(entries.map(\.ruleId))

        var dropped = 0
        var verifiedFindings: [RuleAuditAiFinding] = []
        var verifiedRules = Set<String>()
        var verifiedHits: UInt64 = 0
        var notes: [String] = []

        for f in report.findings {
            guard validRuleIds.contains(f.ruleId) else {
                dropped += 1
                notes.append(isZh ? "已拦截虚构规则 ID: \(f.ruleId)" : "Filtered unverified ruleId: \(f.ruleId)")
                continue
            }
            let name = ruleById[f.ruleId]?.name ?? statById[f.ruleId]?.ruleName ?? entryByRuleId[f.ruleId]?.first?.ruleName ?? f.ruleName
            let actual = hitsByRuleId[f.ruleId] ?? 0
            let clamped = f.severity == .deadRule ? 0 : (actual > 0 ? actual : f.hitCount)
            if verifiedRules.insert(f.ruleId).inserted { verifiedHits += clamped }
            verifiedFindings.append(RuleAuditAiFinding(
                id: f.id, ruleId: f.ruleId, ruleName: name, severity: f.severity,
                sampleSubject: f.sampleSubject, translatedSubject: f.translatedSubject,
                fromAddr: f.fromAddr, actionsSummary: f.actionsSummary, hitCount: clamped,
                explanation: f.explanation, recommendedAction: f.recommendedAction
            ))
        }

        var verifiedProposals: [RuleAuditAiPatchProposal] = []
        for p in report.proposals {
            guard let realRule = ruleById[p.ruleId] else {
                dropped += 1
                notes.append(isZh ? "已过滤不可落盘补丁: \(p.ruleId)" : "Filtered patch for non-existent ruleId: \(p.ruleId)")
                continue
            }
            verifiedProposals.append(withComputedAfterSummary(p, rule: realRule, localeCode: localeCode))
        }

        return RuleAuditAiReport(
            generatedAtTs: report.generatedAtTs, localeCode: report.localeCode, targetLanguageCode: report.targetLanguageCode,
            executiveSummary: report.executiveSummary, findings: verifiedFindings, proposals: verifiedProposals,
            factCheck: RuleAuditAiFactCheck(passed: dropped == 0, verifiedRuleCount: verifiedRules.count, verifiedHitCount: verifiedHits, droppedHallucinatedCount: dropped, notes: notes),
            fromCache: report.fromCache, isHeuristicFallback: report.isHeuristicFallback, isDemo: report.isDemo
        )
    }

    // MARK: - Pure Safe Rule Tightener

    public static func applyProposal(_ proposal: RuleAuditAiPatchProposal, to rule: MailRule) -> MailRule {
        var updated = rule
        updated.updatedAtTs = Int64(Date().timeIntervalSince1970)
        if proposal.requireMatchAll { updated.matchMode = .all }

        if proposal.disableDeleteToArchive {
            var newActions: [RuleAction] = []
            var hasArchive = updated.actions.contains { $0.kind == .archive }
            for action in updated.actions {
                if action.kind == .moveToFolder, isDestructiveFolder(action.value) {
                    if !hasArchive { newActions.append(RuleAction(kind: .archive)); hasArchive = true }
                } else {
                    newActions.append(action)
                }
            }
            updated.actions = Array((newActions.isEmpty ? [RuleAction(kind: .archive)] : newActions).prefix(6))
        }

        for rawExcl in proposal.excludeSubjectKeywords where updated.conditions.count < 10 {
            let clean = rawExcl.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, !updated.conditions.contains(where: { $0.field == .subject && $0.op == .notContains && $0.value.caseInsensitiveCompare(clean) == .orderedSame }) else { continue }
            updated.conditions.append(RuleCondition(field: .subject, op: .notContains, value: clean))
        }
        for rawKw in proposal.addSubjectKeywords where updated.conditions.count < 10 {
            let clean = rawKw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, !updated.conditions.contains(where: { $0.field == .subject && $0.value.caseInsensitiveCompare(clean) == .orderedSame }) else { continue }
            if !proposal.requireMatchAll && updated.conditions.allSatisfy({ $0.field == .subject && $0.op == .contains }) {
                updated.matchMode = .any
            }
            updated.conditions.append(RuleCondition(field: .subject, op: .contains, value: clean))
        }
        return MailRuleHelper.normalizedForEditor(updated)
    }

    // MARK: - 7-Language Governance Markdown Report

    public static func buildMarkdownReport(
        report: RuleAuditAiReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let h = markdownHeadings(for: targetLanguage)
        var lines: [String] = [
            "# \(h[0])", "",
            "- **\(h[1])**: \(report.factCheck.verifiedRuleCount) rules / \(report.factCheck.verifiedHitCount) hits (\(report.factCheck.passed ? "PASS" : "FILTERED"))",
            "- **\(h[2])**: Critical=\(report.criticalCount), Overmatch=\(report.overmatchCount), Multilingual=\(report.multilingualCount), Zero-Hit=\(report.deadRuleCount)",
            "", "## \(h[3])", report.executiveSummary, "", "## \(h[4])"
        ]
        if report.findings.isEmpty {
            lines.append("- \(h[5])")
        } else {
            for f in report.findings {
                lines.append("### [\(severityName(f.severity, targetLanguage: targetLanguage))] \(f.ruleName) (`\(f.ruleId)` · \(f.hitCount) hits)")
                if !f.sampleSubject.isEmpty { lines.append("- **\(h[6])**: \(f.sampleSubject)") }
                if !f.translatedSubject.isEmpty && f.translatedSubject != f.sampleSubject { lines.append("- **\(h[7])**: \(f.translatedSubject)") }
                if !f.actionsSummary.isEmpty { lines.append("- **\(h[8])**: `\(f.actionsSummary)`") }
                lines.append("- **\(h[9])**: \(f.explanation)")
                lines.append("- **\(h[10])**: \(f.recommendedAction)")
                lines.append("")
            }
        }
        lines.append("## \(h[11])")
        if report.proposals.isEmpty {
            lines.append("- \(h[12])")
        } else {
            for p in report.proposals {
                lines.append("- **\(p.title)** (`\(p.ruleName)`) — \(p.rationale)")
                lines.append("  - Before: `\(p.beforeSummary)`")
                lines.append("  - After: `\(p.afterSummary)`")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Dataset (--demo)

    public static func demoReport(
        entries: [RuleExecutionLogEntry],
        hitStats: [RuleHitStat],
        rules: [MailRule],
        localeCode: String
    ) -> RuleAuditAiReport {
        let isZh = isChinese(localeCode)
        let targetLang = TranslationTargetLanguage.from(code: localeCode)
        let baseline = analyzeLocally(
            entries: entries, hitStats: hitStats, rules: rules,
            vipAddresses: ["zhiyao.lin@studio.example.com"], localeCode: localeCode, isDemo: true
        )
        var findings = baseline.findings
        var proposals = baseline.proposals

        if let promo = rules.first(where: { $0.id == "demo-rule-promo-archive" || $0.actions.contains { $0.kind == .archive } }) {
            if !findings.contains(where: { $0.ruleId == promo.id && $0.severity == .criticalMisroute }) {
                let hits = hitStats.first(where: { $0.ruleId == promo.id })?.hitCountLogged ?? max(2, promo.hitCount)
                findings.insert(RuleAuditAiFinding(
                    id: "demo-crit-promo", ruleId: promo.id, ruleName: promo.name, severity: .criticalMisroute,
                    sampleSubject: "【請求書】AWS Tokyo 12月利用明細 · #INV-JP-2048",
                    translatedSubject: isZh ? "【账单请求书】AWS 东京 12 月消费明细 · #INV-JP-2048" : "Invoice Notice: AWS Tokyo December Usage Statement · #INV-JP-2048",
                    fromAddr: "billing@aws-tokyo.example.jp", actionsSummary: "mark_read, archive", hitCount: hits,
                    explanation: isZh ? "促销自动归档规则在未排除财务词汇的情况下命中日文账单，直接标为已读并归档。" : "Promo auto-archive rule swept a Japanese vendor invoice without negative guards, archiving silently.",
                    recommendedAction: isZh ? "增加「不包含 請求書 / Invoice / Security」并收紧为 ALL 匹配。" : "Exclude 請求書, Invoice, and Security terms and require ALL conditions."
                ), at: 0)
            }
            if !proposals.contains(where: { $0.ruleId == promo.id }) {
                proposals.insert(makeTightenProposal(
                    idPrefix: "patch-safe", rule: promo,
                    title: isZh ? "为「\(promo.name)」添加误伤防线" : "Guard \"\(promo.name)\" Against Misroutes",
                    rationale: isZh ? "防止将日/英文账单与安全通知静默归档。" : "Prevent silent archiving of Japanese/English invoices and security notices.",
                    addKeywords: [], excludeKeywords: ["Invoice", "請求書", "Security"], requireAll: true, localeCode: localeCode
                ), at: 0)
            }
        }

        if let inv = rules.first(where: { $0.id == "demo-rule-stripe-finance" || $0.name.lowercased().contains("stripe") || $0.name.contains("发票") }) {
            if !findings.contains(where: { $0.ruleId == inv.id && $0.severity == .multilingualGap }) {
                let hits = hitStats.first(where: { $0.ruleId == inv.id })?.hitCountLogged ?? max(1, inv.hitCount)
                findings.append(RuleAuditAiFinding(
                    id: "demo-ml-invoice", ruleId: inv.id, ruleName: inv.name, severity: .multilingualGap,
                    sampleSubject: "Your invoice #INV-2026-1208 from Stripe",
                    translatedSubject: isZh ? "来自 Stripe 的发票账单 #INV-2026-1208" : "Stripe Invoice #INV-2026-1208 (EN/JA/ZH gap)",
                    fromAddr: "billing@stripe.com", actionsSummary: "star, category:updates", hitCount: hits,
                    explanation: isZh ? "当前财务规则仅匹配英文关键词，日/德/中「請求書 / Rechnung / 发票」将漏匹配。" : "Finance rule watches English terms only; vendor invoices titled 請求書, Rechnung, or 发票 are skipped.",
                    recommendedAction: isZh ? "一键补充多语种发票关键词：請求書、发票、Rechnung。" : "Add multilingual invoice keywords: 請求書, 发票, Rechnung."
                ))
            }
            if !proposals.contains(where: { $0.ruleId == inv.id }) {
                proposals.append(makeTightenProposal(
                    idPrefix: "patch-ml", rule: inv,
                    title: isZh ? "补齐「\(inv.name)」多语种关键词" : "Expand \"\(inv.name)\" Multilingual Keywords",
                    rationale: isZh ? "补充 請求書 / 发票 / Rechnung，确保跨语种账单自动入账。" : "Adds 請求書 / 发票 / Rechnung so cross-border invoices match cleanly.",
                    addKeywords: ["請求書", "发票", "Rechnung"], excludeKeywords: [], requireAll: false, localeCode: localeCode
                ))
            }
        }

        let summary = isZh
            ? "已扫描 \(entries.count) 条规则执行记录与 \(rules.count) 条活跃规则：识别到促销归档规则存在跨语种账单误伤风险，且财务规则缺少日/德/中发票关键词，下方补丁支持一键安全收敛。"
            : "Scanned \(entries.count) logged executions across \(rules.count) rules: flagged silent invoice misroute risk in promo auto-archiving and a multilingual gap in finance triage, with 1-click safe patches ready."

        let report = RuleAuditAiReport(
            generatedAtTs: Int64(Date().timeIntervalSince1970), localeCode: localeCode, targetLanguageCode: targetLang.rawValue,
            executiveSummary: summary, findings: findings, proposals: proposals,
            factCheck: RuleAuditAiFactCheck(passed: true, verifiedRuleCount: 0, verifiedHitCount: 0, droppedHallucinatedCount: 0),
            fromCache: false, isHeuristicFallback: false, isDemo: true
        )
        return verifyFacts(report: report, entries: entries, hitStats: hitStats, rules: rules, localeCode: localeCode)
    }
}

// MARK: - Private Pure Helpers

private extension RuleAuditAiEngine {
    static func isChinese(_ localeCode: String) -> Bool { localeCode.lowercased().hasPrefix("zh") }

    static func fnv1aHex(_ input: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in input.utf8 { hash ^= UInt64(byte); hash &*= 1_099_511_628_211 }
        return String(format: "%016llx", hash)
    }

    static func buildHitCountMap(entries: [RuleExecutionLogEntry], hitStats: [RuleHitStat], rules: [MailRule]) -> [String: UInt64] {
        var map = Dictionary(uniqueKeysWithValues: rules.map { ($0.id, $0.hitCount) })
        for (rid, list) in Dictionary(grouping: entries, by: \.ruleId) { map[rid] = max(map[rid] ?? 0, UInt64(list.count)) }
        for stat in hitStats { map[stat.ruleId] = max(map[stat.ruleId] ?? 0, stat.hitCountLogged) }
        return map
    }

    static func containsSweepingOrDestructiveAction(_ summary: String) -> Bool {
        let lower = summary.lowercased()
        return ["archive", "mark_read", "trash", "delete", "junk", "spam"].contains { lower.contains($0) }
    }

    static func isDestructiveFolder(_ folder: String?) -> Bool {
        let lower = folder?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        return ["trash", "deleted", "deleted items", "junk", "spam", "bin"].contains(lower)
    }

    static func isBroadSweepRule(_ rule: MailRule) -> Bool {
        guard rule.enabled, rule.actions.contains(where: { $0.kind == .archive || $0.kind == .markRead || ($0.kind == .moveToFolder && isDestructiveFolder($0.value)) }) else { return false }
        return rule.matchMode == .any || rule.conditions.count <= 1
    }

    static func matchedCriticalKeyword(in subject: String) -> String? {
        let lower = subject.lowercased()
        let terms = [
            "invoice", "receipt", "contract", "sign-off", "agreement", "billing", "overdue",
            "security", "alert", "ssh", "otp", "verification", "password", "2fa", "mfa", "urgent", "action required",
            "发票", "账单", "合同", "签署", "告警", "安全", "验证码", "紧急",
            "請求書", "領収書", "契約", "セキュリティ", "認証コード", "至急", "rechnung", "vertrag", "sicherheit", "dringend"
        ]
        return terms.first { lower.contains($0) }
    }

    static func containsNonAsciiLetters(_ text: String) -> Bool { text.unicodeScalars.contains { !$0.isASCII } }

    static func suggestedMultilingualEquivalents(existingKeywords: [String]) -> [String] {
        let joined = existingKeywords.joined(separator: " ").lowercased()
        let candidates: [String]
        if joined.contains("invoice") || joined.contains("receipt") || joined.contains("billing") { candidates = ["請求書", "发票", "Rechnung"] }
        else if joined.contains("urgent") || joined.contains("action required") { candidates = ["紧急", "至急", "Dringend"] }
        else if joined.contains("security") || joined.contains("alert") { candidates = ["安全告警", "セキュリティ", "Sicherheit"] }
        else if joined.contains("shipping") || joined.contains("tracking") { candidates = ["物流", "配送", "Sendung"] }
        else { candidates = [] }
        let existing = Set(existingKeywords.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        return candidates.filter { !existing.contains($0.lowercased()) }
    }

    static func localizedActions(_ summary: String, _ localeCode: String) -> String {
        let text = RuleExecutionLogFormatter.localizedActionsText(from: summary, localeCode: localeCode)
        return text.isEmpty ? summary : text
    }

    static func localSubjectGloss(_ subject: String, localeCode: String) -> String {
        let lower = subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lower.isEmpty else { return "" }
        let isZh = isChinese(localeCode)
        if lower.contains("security alert") || lower.contains("ssh key") { return isZh ? "安全告警：检测到新的 SSH 密钥变更" : "Security Alert: New SSH Key Activity" }
        if lower.contains("invoice") || subject.contains("請求書") { return isZh ? "财务发票 / 账单明细通知" : "Billing Invoice / Payment Statement" }
        if lower.contains("design review") || lower.contains("sign-off") { return isZh ? "发布前设计评审签字确认" : "Pre-release Design Review Sign-off" }
        if lower.contains("special offer") || lower.contains("weekly design") { return isZh ? "营销折扣 / 周报订阅推送" : "Promotional Offer / Digest Dispatch" }
        return ""
    }

    static func formatRuleSummary(_ rule: MailRule, localeCode: String) -> String {
        "[\(rule.matchMode.localizedTitle(localeCode: localeCode))] \(MailRuleHelper.conditionSummary(for: rule, localeCode: localeCode)) → \(MailRuleHelper.actionSummary(for: rule, localeCode: localeCode))"
    }

    static func makeTightenProposal(
        idPrefix: String, rule: MailRule, title: String, rationale: String,
        addKeywords: [String], excludeKeywords: [String], requireAll: Bool, localeCode: String
    ) -> RuleAuditAiPatchProposal {
        let hasTrashMove = rule.actions.contains { $0.kind == .moveToFolder && isDestructiveFolder($0.value) }
        let draft = RuleAuditAiPatchProposal(
            id: "\(idPrefix)-\(rule.id)", ruleId: rule.id, ruleName: rule.name, title: title, rationale: rationale,
            beforeSummary: formatRuleSummary(rule, localeCode: localeCode), afterSummary: "",
            addSubjectKeywords: addKeywords, excludeSubjectKeywords: excludeKeywords,
            disableDeleteToArchive: hasTrashMove, requireMatchAll: requireAll, applied: false
        )
        return withComputedAfterSummary(draft, rule: rule, localeCode: localeCode)
    }

    static func withComputedAfterSummary(_ proposal: RuleAuditAiPatchProposal, rule: MailRule, localeCode: String) -> RuleAuditAiPatchProposal {
        let before = proposal.beforeSummary.isEmpty ? formatRuleSummary(rule, localeCode: localeCode) : proposal.beforeSummary
        let after = formatRuleSummary(applyProposal(proposal, to: rule), localeCode: localeCode)
        return RuleAuditAiPatchProposal(
            id: proposal.id, ruleId: rule.id, ruleName: rule.name, title: proposal.title, rationale: proposal.rationale,
            beforeSummary: before, afterSummary: after,
            addSubjectKeywords: proposal.addSubjectKeywords, excludeSubjectKeywords: proposal.excludeSubjectKeywords,
            disableDeleteToArchive: proposal.disableDeleteToArchive, requireMatchAll: proposal.requireMatchAll, applied: proposal.applied
        )
    }

    static func buildExecutiveSummary(findings: [RuleAuditAiFinding], proposals: [RuleAuditAiPatchProposal], entryCount: Int, ruleCount: Int, isZh: Bool) -> String {
        guard !findings.isEmpty else {
            return isZh ? "已核验 \(entryCount) 条执行日志与 \(ruleCount) 条规则，未发现高危误伤、噪点过宽或跨语种盲区。" : "Verified \(entryCount) log entries across \(ruleCount) rules with zero misroutes, overmatches, or language blind spots."
        }
        let crit = findings.filter { $0.severity == .criticalMisroute }.count
        let over = findings.filter { $0.severity == .noisyOvermatch }.count
        let ml = findings.filter { $0.severity == .multilingualGap }.count
        return isZh ? "已法证分析 \(entryCount) 条记录与 \(ruleCount) 条规则：发现 \(crit) 项高危误伤、\(over) 项过度宽泛、\(ml) 项跨语种盲区，生成 \(proposals.count) 个安全补丁。" : "Forensic scan of \(entryCount) logs and \(ruleCount) rules found \(crit) critical misroute(s), \(over) noisy overmatch(es), and \(ml) multilingual gap(s), with \(proposals.count) safe patch(es) ready."
    }

    static func parseSeverity(_ raw: String) -> RuleAuditAiSeverity? {
        let norm = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = RuleAuditAiSeverity(rawValue: norm) { return exact }
        switch norm.replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "") {
        case "criticalmisroute", "critical": return .criticalMisroute
        case "noisyovermatch", "overmatch": return .noisyOvermatch
        case "multilingualgap", "multilingual": return .multilingualGap
        case "deadrule", "deadorshadowedrule", "zerohit": return .deadRule
        case "healthy": return .healthy
        default: return nil
        }
    }

    static func extractJsonObjectString(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let endFence = text.range(of: "```", options: .backwards) { text = String(text[..<endFence.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return text }
        return String(text[first...last])
    }

    static func str(_ dict: [String: Any], _ keys: [String]) -> String? {
        for key in keys { if let v = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { return v } }
        return nil
    }

    static func strArray(_ dict: [String: Any], _ keys: [String]) -> [String] {
        for key in keys { if let items = dict[key] as? [String] { return items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty } } }
        return []
    }

    static func intVal(_ dict: [String: Any], _ keys: [String]) -> Int? {
        for key in keys {
            if let n = dict[key] as? Int { return n }
            if let n = dict[key] as? NSNumber { return n.intValue }
            if let s = dict[key] as? String, let p = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return p }
        }
        return nil
    }

    static func boolVal(_ dict: [String: Any], _ keys: [String]) -> Bool? {
        for key in keys {
            if let f = dict[key] as? Bool { return f }
            if let n = dict[key] as? NSNumber { return n.boolValue }
            if let s = (dict[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
                if s == "true" || s == "1" { return true }; if s == "false" || s == "0" { return false }
            }
        }
        return nil
    }

    static func arr(_ dict: [String: Any], _ keys: [String]) -> [[String: Any]]? {
        for key in keys { if let items = dict[key] as? [[String: Any]] { return items } }
        return nil
    }

    static func markdownHeadings(for lang: TranslationTargetLanguage) -> [String] {
        switch lang {
        case .zhHans: return ["Plume Mail — 规则执行日志 AI 法证与治理报告", "事实守卫", "风险统计", "法证总览", "异常命中与跨语种排查", "未检测到异常命中。", "原始主题", "双语译文", "执行动作", "风险说明", "安全收敛建议", "可执行安全收敛补丁", "暂无需要调整的规则。"]
        case .ja: return ["Plume Mail — ルール監査ログ AI フォレンジック報告書", "ファクト検証", "リスク指標", "全体サマリー", "異常ヒットと多言語診断", "異常なヒットは検出されませんでした。", "件名", "対訳メモ", "実行アクション", "リスク要因", "安全化アクション", "ワンクリック安全化パッチ", "追加パッチは不要です。"]
        case .ko: return ["Plume Mail — 규칙 감사 로그 AI 포렌식 보고서", "사실 검증", "위험 지표", "요약", "이상 탐지 및 다국어 분석", "탐지된 이상 항목이 없습니다.", "원문 제목", "번역 요약", "실행 작업", "위험 사유", "안전 강화 권장", "안전 강화 패치", "적용할 패치가 없습니다."]
        case .de: return ["Plume Mail — KI-Regelprotokoll Forensik- & Governance-Bericht", "Faktencheck", "Risikokennzahlen", "Zusammenfassung", "Fehlzuordnungen & Sprachlücken", "Keine Auffälligkeiten erkannt.", "Betreff", "Übersetzung", "Aktionen", "Bewertung", "Empfehlung", "Sichere Regel-Patches", "Keine Patches erforderlich."]
        case .fr: return ["Plume Mail — Rapport d'Audit IA et Gouvernance des Règles", "Contrôle Factuel", "Indicateurs", "Synthèse", "Anomalies & Couverture Multilingue", "Aucune anomalie détectée.", "Objet", "Traduction", "Actions", "Analyse", "Recommandation", "Correctifs de Resserrement Sûr", "Aucun correctif requis."]
        case .es: return ["Plume Mail — Informe Forense y de Gobernanza de Reglas IA", "Control Factual", "Métricas", "Resumen Ejecutivo", "Anomalías y Brechas Multilingües", "No se detectaron anomalías.", "Asunto", "Traducción", "Acciones", "Motivo", "Recomendación", "Parches Seguros Propuestos", "No se requieren parches."]
        case .en: return ["Plume Mail — Rule Audit Log AI Forensics & Governance Report", "Fact Guard", "Risk Metrics", "Executive Summary", "Anomalies & Multilingual Findings", "No anomalies detected.", "Subject", "Bilingual Gloss", "Actions", "Forensic Rationale", "Recommended Action", "Safe-Tightening Patches", "No rule tightening patches required."]
        }
    }

    static func severityName(_ sev: RuleAuditAiSeverity, targetLanguage: TranslationTargetLanguage) -> String {
        switch targetLanguage {
        case .zhHans: return sev.localizedLabel(localeCode: "zh-Hans")
        case .en: return sev.localizedLabel(localeCode: "en")
        case .ja: return [.criticalMisroute: "重大な誤処理", .noisyOvermatch: "過剰一致", .multilingualGap: "多言語ギャップ", .deadRule: "未発火ルール", .healthy: "正常"][sev] ?? sev.rawValue
        case .ko: return [.criticalMisroute: "치명적 오분류", .noisyOvermatch: "과다 일치", .multilingualGap: "다국어 누락", .deadRule: "미실행 규칙", .healthy: "정상"][sev] ?? sev.rawValue
        case .de: return [.criticalMisroute: "Kritische Fehlzuordnung", .noisyOvermatch: "Übermäßiger Treffer", .multilingualGap: "Sprachlücke", .deadRule: "Ohne Treffer", .healthy: "Stabil"][sev] ?? sev.rawValue
        case .fr: return [.criticalMisroute: "Erreur Critique", .noisyOvermatch: "Sur-correspondance", .multilingualGap: "Lacune Multilingue", .deadRule: "Sans Déclenchement", .healthy: "Sain"][sev] ?? sev.rawValue
        case .es: return [.criticalMisroute: "Desvío Crítico", .noisyOvermatch: "Coincidencia Excesiva", .multilingualGap: "Brecha Multilingüe", .deadRule: "Sin Coincidencias", .healthy: "Saludable"][sev] ?? sev.rawValue
        }
    }
}
