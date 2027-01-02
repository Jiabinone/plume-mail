import Foundation
import PlumeModels

// MARK: - AI Rule Templates Multilingual Keyword Expander & Dry-Run Engine

public enum RuleTemplatesAiEngine: Sendable {
    private typealias KeywordSpec = (lang: RuleTemplateAiLanguagePack, value: String, reasonEn: String, reasonZh: String)

    // MARK: - FNV-1a 64-bit 6h SQLite KV Cache

    public static func cacheKey(
        templateId: String,
        languages: [RuleTemplateAiLanguagePack],
        customPrompt: String,
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let sortedLangs = Array(Set(languages)).map(\.rawValue).sorted().joined(separator: ",")
        let normPrompt = customPrompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let uiLang = TranslationTargetLanguage.from(code: localeCode).rawValue
        let glossaryFp = TranslationGlossaryEntry.fingerprint(for: glossaryEntries)
        let payload = "tpl=\(templateId)|langs=\(sortedLangs)|prompt=\(normPrompt)|ui=\(uiLang)|glossary=\(glossaryFp)"
        return "rule_templates_ai_v1:\(fnv1aHex(payload))"
    }

    public static func encodeCache(_ plan: RuleTemplateAiLocalizedPlan, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> String? {
        guard !plan.isDemoData else { return nil }
        let envelope = RuleTemplateAiCacheEnvelope(cachedAtTs: nowTs, plan: plan)
        guard let data = try? JSONEncoder().encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache(_ json: String, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> RuleTemplateAiLocalizedPlan? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(RuleTemplateAiCacheEnvelope.self, from: data),
              !envelope.plan.isDemoData,
              nowTs - envelope.cachedAtTs <= RuleTemplateAiCacheEnvelope.ttlSeconds else {
            return nil
        }
        var plan = envelope.plan
        plan.fromCache = true
        return plan
    }

    // MARK: - Deterministic Local Multilingual Plan Compiler

    public static func buildLocalPlan(
        template: MailRuleTemplate,
        languages: [RuleTemplateAiLanguagePack],
        customPrompt: String,
        messages: [MessageSummary],
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> RuleTemplateAiLocalizedPlan {
        let isZh = isChinese(localeCode)
        let effectiveLangs = effectiveLanguagePacks(languages)
        let trimmedPrompt = customPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        var diffs: [RuleTemplateAiConditionDiff] = []
        var seenConditionKeys = Set<String>()

        for (index, cond) in template.conditions.enumerated() {
            let key = canonicalConditionKey(cond)
            seenConditionKeys.insert(key)
            diffs.append(RuleTemplateAiConditionDiff(
                id: "base-\(index)-\(fnv1aHex(key).prefix(6))",
                field: cond.field, op: cond.op, value: cond.value,
                languageCode: detectKeywordLanguageTag(cond.value),
                isFromBaseTemplate: true, isEnabledByDefault: true,
                bilingualReason: isZh ? "模板原生条件：保留基准匹配逻辑" : "Base template predicate preserved"
            ))
        }

        var enabledCounter = diffs.count
        for (index, spec) in expandedSpecs(for: template.id, languages: effectiveLangs).enumerated() {
            let cond = RuleCondition(field: .subject, op: .contains, value: spec.value)
            let key = canonicalConditionKey(cond)
            guard seenConditionKeys.insert(key).inserted else { continue }
            let enabledByDefault = enabledCounter < 10
            if enabledByDefault { enabledCounter += 1 }
            diffs.append(RuleTemplateAiConditionDiff(
                id: "exp-\(spec.lang.shortTag.lowercased())-\(index)",
                field: cond.field, op: cond.op, value: cond.value,
                languageCode: spec.lang.shortTag,
                isFromBaseTemplate: false, isEnabledByDefault: enabledByDefault,
                bilingualReason: isZh ? spec.reasonZh : spec.reasonEn
            ))
        }

        for (idx, entry) in glossaryEntries.prefix(3).enumerated() where entry.isEnabled {
            let trimmed = (entry.preserveOriginal ? entry.source : entry.target).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, trimmedPrompt.lowercased().contains(entry.source.lowercased()) else { continue }
            let cond = RuleCondition(field: .subject, op: .contains, value: trimmed)
            let key = canonicalConditionKey(cond)
            guard seenConditionKeys.insert(key).inserted else { continue }
            let enabledByDefault = enabledCounter < 10
            if enabledByDefault { enabledCounter += 1 }
            diffs.append(RuleTemplateAiConditionDiff(
                id: "glossary-\(idx)",
                field: .subject, op: .contains, value: trimmed,
                languageCode: detectKeywordLanguageTag(trimmed),
                isFromBaseTemplate: false, isEnabledByDefault: enabledByDefault,
                bilingualReason: isZh ? "命中术语表锁词「\(entry.source)」" : "Glossary-locked term \"\(entry.source)\""
            ))
        }

        var matchMode = template.matchMode
        var actions = template.actions
        var stopProcessing = template.stopProcessing
        applyNaturalLanguageCustomizations(
            prompt: trimmedPrompt, diffs: &diffs, seenConditionKeys: &seenConditionKeys,
            matchMode: &matchMode, actions: &actions, stopProcessing: &stopProcessing, isZh: isZh
        )

        let baseTitle = RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: localeCode)
        let langTags = effectiveLangs.map(\.shortTag).joined(separator: "/")
        let localizedName = isZh ? "\(baseTitle)（\(langTags) 多语种）" : "\(baseTitle) (\(langTags))"
        let activeConditions = Array(diffs.filter(\.isEnabledByDefault).prefix(10).map(\.asRuleCondition))
        let samples = simulateMatches(conditions: activeConditions, matchMode: matchMode, messages: messages, localeCode: localeCode)
        let riskAssessment = assessRisk(matchMode: matchMode, diffs: diffs, actions: actions, samples: samples, isZh: isZh)
        let summary = buildSummaryText(
            templateTitle: baseTitle, languages: effectiveLangs,
            addedCount: diffs.filter { !$0.isFromBaseTemplate }.count, customPrompt: trimmedPrompt, isZh: isZh
        )

        let draft = RuleTemplateAiLocalizedPlan(
            templateId: template.id, localizedRuleName: localizedName, ruleSummary: summary,
            selectedLanguages: effectiveLangs, customPrompt: trimmedPrompt, matchMode: matchMode,
            conditionDiffs: diffs, actions: actions, stopProcessing: stopProcessing,
            riskLevel: riskAssessment.level, safetyAdvice: riskAssessment.advice, matchSamples: samples,
            factCheck: RuleTemplateAiFactCheck(emptyWildcardBlockedCount: 0, validConditionCount: activeConditions.count, validActionCount: actions.count),
            usedLiveAi: false, fromCache: false, generatedAtTs: Int64(Date().timeIntervalSince1970), isDemoData: false
        )
        return verifyAndSanitize(plan: draft, baseTemplate: template, localeCode: localeCode)
    }

    // MARK: - AI Prompt Construction & Result Merging

    public static func buildLocalizationPrompt(
        template: MailRuleTemplate,
        languages: [RuleTemplateAiLanguagePack],
        customPrompt: String,
        localeCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let baseTitle = RuleTemplatesAndPortabilityL10n.string(template.titleKey, localeCode: "en")
        let targetLang = TranslationTargetLanguage.from(code: localeCode)
        let langList = effectiveLanguagePacks(languages).map { "\($0.shortTag) (\($0.nativeName))" }.joined(separator: ", ")
        let baseConds = template.conditions.map { "\($0.field.rawValue) \($0.op.rawValue) \"\($0.value)\"" }.joined(separator: "; ")
        let glossaryNote = glossaryEntries.filter(\.isEnabled).prefix(6).map {
            $0.preserveOriginal ? $0.source : "\($0.source)->\($0.target)"
        }.joined(separator: ", ")

        return """
        Expand the Plume Mail rule template "\(baseTitle)" (id=\(template.id)) across these languages: \(langList).
        Base conditions (\(template.matchMode.rawValue)): \(baseConds).
        User natural-language customization: \(customPrompt.isEmpty ? "None" : customPrompt)
        Glossary terms to preserve: \(glossaryNote.isEmpty ? "None" : glossaryNote)
        Write explanations in \(targetLang.nativeName) (\(targetLang.rawValue)).
        Return STRICT JSON ONLY:
        {
          "localizedRuleName": "concise rule name <= 80 chars",
          "ruleSummary": "1-2 sentence bilingual summary",
          "safetyAdvice": "concise false-positive warning or safe confirmation",
          "keywords": [{ "languageCode": "JA", "value": "請求書", "bilingualReason": "Japanese equivalent of Invoice" }]
        }
        Provide 3-6 high-precision, non-empty subject keywords across the requested languages.
        """
    }

    public static func mergeAiResult(
        basePlan: RuleTemplateAiLocalizedPlan,
        baseTemplate: MailRuleTemplate,
        parsedRule: AiParseRuleResult?,
        translatedSubject: String?,
        translatedBody: String?,
        messages: [MessageSummary],
        localeCode: String
    ) -> RuleTemplateAiLocalizedPlan {
        let isZh = isChinese(localeCode)
        var diffs = basePlan.conditionDiffs
        var seenKeys = Set(diffs.map { canonicalConditionKey($0.asRuleCondition) })
        var localizedName = basePlan.localizedRuleName
        var ruleSummary = basePlan.ruleSummary
        var safetyAdvice = basePlan.safetyAdvice
        var matchMode = basePlan.matchMode
        var actions = basePlan.actions
        var stopProcessing = basePlan.stopProcessing
        var usedLive = false

        if let rawBody = translatedBody, let json = parseJsonDictionary(from: rawBody) {
            usedLive = true
            localizedName = nonEmptyString(json["localizedRuleName"] ?? json["localized_rule_name"]) ?? localizedName
            ruleSummary = nonEmptyString(json["ruleSummary"] ?? json["rule_summary"]) ?? ruleSummary
            safetyAdvice = nonEmptyString(json["safetyAdvice"] ?? json["safety_advice"]) ?? safetyAdvice
            if let keywords = json["keywords"] as? [[String: Any]] {
                for (idx, item) in keywords.enumerated() {
                    guard let val = nonEmptyString(item["value"]) else { continue }
                    let cond = RuleCondition(field: .subject, op: .contains, value: val)
                    let key = canonicalConditionKey(cond)
                    guard seenKeys.insert(key).inserted else { continue }
                    let langCode = nonEmptyString(item["languageCode"] ?? item["language_code"])?.uppercased() ?? detectKeywordLanguageTag(val)
                    let reason = nonEmptyString(item["bilingualReason"] ?? item["bilingual_reason"]) ?? (isZh ? "AI 跨语种扩展关键词" : "AI-expanded multilingual keyword")
                    diffs.append(RuleTemplateAiConditionDiff(
                        id: "ai-kw-\(idx)-\(fnv1aHex(key).prefix(6))",
                        field: .subject, op: .contains, value: val, languageCode: langCode,
                        isFromBaseTemplate: false, isEnabledByDefault: diffs.filter(\.isEnabledByDefault).count < 10,
                        bilingualReason: reason
                    ))
                }
            }
        } else if let body = nonEmptyString(translatedBody), body.count <= 240, !body.contains("{") {
            usedLive = true
            ruleSummary = body
        }

        if let subj = nonEmptyString(translatedSubject), subj.count <= 80,
           !subj.hasPrefix("Expand the Plume"), !subj.localizedCaseInsensitiveContains("Plume Mail"),
           localizedName == basePlan.localizedRuleName {
            localizedName = subj
        }

        if let parsedRule {
            usedLive = true
            let normalized = MailRuleHelper.normalizedForEditor(parsedRule.rule)
            for (idx, cond) in normalized.conditions.enumerated() {
                let key = canonicalConditionKey(cond)
                guard seenKeys.insert(key).inserted else { continue }
                diffs.append(RuleTemplateAiConditionDiff(
                    id: "ai-nl-\(idx)-\(fnv1aHex(key).prefix(6))",
                    field: cond.field, op: cond.op, value: cond.value,
                    languageCode: cond.field == .fromDomain ? "DOMAIN" : detectKeywordLanguageTag(cond.value),
                    isFromBaseTemplate: false, isEnabledByDefault: diffs.filter(\.isEnabledByDefault).count < 10,
                    bilingualReason: isZh ? "自然语言定制条件（AI 编译）" : "NL customization predicate (AI compiled)"
                ))
            }
            if !normalized.actions.isEmpty && !basePlan.customPrompt.isEmpty { actions = normalized.actions }
            if normalized.stopProcessing { stopProcessing = true }
            if !basePlan.customPrompt.isEmpty && parsedRule.rule.matchMode != baseTemplate.matchMode { matchMode = parsedRule.rule.matchMode }
        }

        let activeConditions = Array(diffs.filter(\.isEnabledByDefault).prefix(10).map(\.asRuleCondition))
        let samples = simulateMatches(conditions: activeConditions, matchMode: matchMode, messages: messages, localeCode: localeCode)
        let risk = assessRisk(matchMode: matchMode, diffs: diffs, actions: actions, samples: samples, isZh: isZh)

        let merged = RuleTemplateAiLocalizedPlan(
            templateId: basePlan.templateId, localizedRuleName: localizedName, ruleSummary: ruleSummary,
            selectedLanguages: basePlan.selectedLanguages, customPrompt: basePlan.customPrompt, matchMode: matchMode,
            conditionDiffs: diffs, actions: actions, stopProcessing: stopProcessing,
            riskLevel: risk.level, safetyAdvice: safetyAdvice.isEmpty ? risk.advice : safetyAdvice,
            matchSamples: samples, factCheck: basePlan.factCheck, usedLiveAi: usedLive || basePlan.usedLiveAi,
            fromCache: false, generatedAtTs: Int64(Date().timeIntervalSince1970), isDemoData: basePlan.isDemoData
        )
        return verifyAndSanitize(plan: merged, baseTemplate: baseTemplate, localeCode: localeCode)
    }

    // MARK: - Fact Guard (Sanitize Unsafe Wildcards & Invalid Predicates)

    public static func verifyAndSanitize(
        plan: RuleTemplateAiLocalizedPlan,
        baseTemplate: MailRuleTemplate,
        localeCode: String
    ) -> RuleTemplateAiLocalizedPlan {
        let isZh = isChinese(localeCode)
        var blockedCount = 0
        var warnings: [String] = []
        var cleanDiffs: [RuleTemplateAiConditionDiff] = []
        var seen = Set<String>()

        for diff in plan.conditionDiffs {
            guard isSafeCondition(diff.asRuleCondition) else { blockedCount += 1; continue }
            let key = canonicalConditionKey(diff.asRuleCondition)
            guard seen.insert(key).inserted else { continue }
            cleanDiffs.append(diff)
        }

        if cleanDiffs.isEmpty {
            cleanDiffs = baseTemplate.conditions.enumerated().map { idx, cond in
                RuleTemplateAiConditionDiff(
                    id: "fallback-base-\(idx)", field: cond.field, op: cond.op, value: cond.value,
                    languageCode: detectKeywordLanguageTag(cond.value), isFromBaseTemplate: true, isEnabledByDefault: true,
                    bilingualReason: isZh ? "Fact Guard 兜底保留原生条件" : "Preserved by Fact Guard"
                )
            }
        }

        var enabledCount = 0
        cleanDiffs = cleanDiffs.map { diff in
            guard diff.isEnabledByDefault else { return diff }
            if enabledCount < 10 {
                enabledCount += 1
                return diff
            }
            return RuleTemplateAiConditionDiff(
                id: diff.id, field: diff.field, op: diff.op, value: diff.value,
                languageCode: diff.languageCode, isFromBaseTemplate: diff.isFromBaseTemplate,
                isEnabledByDefault: false, bilingualReason: diff.bilingualReason
            )
        }

        if blockedCount > 0 {
            warnings.append(isZh ? "已拦截 \(blockedCount) 条空值或通配条件，防止全箱误匹配。" : "Blocked \(blockedCount) empty or wildcard condition(s).")
        }
        var validActions = sanitizeActions(plan.actions)
        if validActions.isEmpty { validActions = sanitizeActions(baseTemplate.actions) }
        if validActions.isEmpty { validActions = [RuleAction(kind: .star)] }

        let trimmedName = String(plan.localizedRuleName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        let safeName = trimmedName.isEmpty ? RuleTemplatesAndPortabilityL10n.string(baseTemplate.titleKey, localeCode: localeCode) : trimmedName
        if cleanDiffs.count > 10 {
            warnings.append(isZh ? "已默认启用前 10 条高优先级条件以符合规则上限。" : "Enabled top 10 conditions by default to fit rule cap.")
        }

        return RuleTemplateAiLocalizedPlan(
            templateId: plan.templateId, localizedRuleName: safeName, ruleSummary: plan.ruleSummary,
            selectedLanguages: plan.selectedLanguages, customPrompt: plan.customPrompt, matchMode: plan.matchMode,
            conditionDiffs: cleanDiffs, actions: Array(validActions.prefix(6)), stopProcessing: plan.stopProcessing,
            riskLevel: plan.riskLevel, safetyAdvice: plan.safetyAdvice, matchSamples: plan.matchSamples,
            factCheck: RuleTemplateAiFactCheck(
                emptyWildcardBlockedCount: blockedCount,
                validConditionCount: cleanDiffs.filter(\.isEnabledByDefault).count,
                validActionCount: min(validActions.count, 6),
                warnings: warnings
            ),
            usedLiveAi: plan.usedLiveAi, fromCache: plan.fromCache, generatedAtTs: plan.generatedAtTs, isDemoData: plan.isDemoData
        )
    }

    // MARK: - Live Dry-Run Matcher

    public static func simulateMatches(
        conditions: [RuleCondition],
        matchMode: RuleMatchMode,
        messages: [MessageSummary],
        localeCode: String
    ) -> [RuleTemplateAiMatchSample] {
        let isZh = isChinese(localeCode)
        let active = conditions.filter(isSafeCondition)
        guard !active.isEmpty else { return [] }

        var samples: [RuleTemplateAiMatchSample] = []
        for msg in messages {
            var matchedValues: [String] = []
            var allMatched = true
            for cond in active {
                if evaluateCondition(cond, against: msg) {
                    if cond.op != .notContains { matchedValues.append(cond.value) }
                } else {
                    allMatched = false
                }
            }

            let ruleMatched = matchMode == .all ? allMatched : (!matchedValues.isEmpty || active.allSatisfy { evaluateCondition($0, against: msg) })
            guard ruleMatched else { continue }

            let detectedLang = detectKeywordLanguageTag("\(msg.subject) \(msg.snippet)")
            let fpReason = detectFalsePositiveReason(msg: msg, matchedValues: matchedValues, isZh: isZh)
            let explanation: String
            if let fpReason {
                explanation = fpReason
            } else if matchedValues.isEmpty {
                explanation = isZh ? "满足规则组合条件与排除守卫。" : "Matched composite rule guards."
            } else {
                let joined = matchedValues.prefix(3).joined(separator: ", ")
                explanation = isZh ? "命中 \(detectedLang) 关键词「\(joined)」，语义与模板目标一致。" : "Matched \(detectedLang) term(s) [\(joined)], aligned with template intent."
            }

            samples.append(RuleTemplateAiMatchSample(
                messageId: msg.id, subject: msg.subject, sender: msg.from.displayLabel,
                matchedConditionValues: Array(Set(matchedValues)).sorted(), detectedLanguage: detectedLang,
                potentialFalsePositive: fpReason != nil, explanation: explanation
            ))
            if samples.count >= 12 { break }
        }
        return samples
    }

    public static func enrichWithPreviewResult(
        _ preview: RulePreviewResult,
        plan: RuleTemplateAiLocalizedPlan,
        enabledConditionIds: Set<String>?,
        localeCode: String
    ) -> RuleTemplateAiLocalizedPlan {
        guard !preview.samples.isEmpty else { return plan }
        let conditions = selectedConditions(from: plan, enabledConditionIds: enabledConditionIds)
        let remoteSimulated = simulateMatches(conditions: conditions, matchMode: plan.matchMode, messages: preview.samples, localeCode: localeCode)
        var merged = plan.matchSamples
        var seenIds = Set(merged.map(\.messageId))
        for sample in remoteSimulated where seenIds.insert(sample.messageId).inserted { merged.append(sample) }
        var updated = plan
        updated.matchSamples = Array(merged.prefix(12))
        return updated
    }

    // MARK: - Materialize MailRule & Policy Markdown

    public static func selectedConditions(from plan: RuleTemplateAiLocalizedPlan, enabledConditionIds: Set<String>?) -> [RuleCondition] {
        let diffs = enabledConditionIds.map { ids in plan.conditionDiffs.filter { ids.contains($0.id) } }
            ?? plan.conditionDiffs.filter(\.isEnabledByDefault)
        let valid = diffs.map(\.asRuleCondition).filter(isSafeCondition)
        if !valid.isEmpty { return Array(valid.prefix(10)) }
        return Array(plan.conditionDiffs.map(\.asRuleCondition).filter(isSafeCondition).prefix(10))
    }

    public static func materializeMailRule(
        from plan: RuleTemplateAiLocalizedPlan,
        enabledConditionIds: Set<String>? = nil,
        priority: Int = 100
    ) -> MailRule {
        let conditions = selectedConditions(from: plan, enabledConditionIds: enabledConditionIds)
        let rawName = String(plan.localizedRuleName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(120))
        let safeActions = Array(sanitizeActions(plan.actions).prefix(6))
        let draft = MailRule(
            id: "", name: rawName.isEmpty ? "Localized Rule" : rawName, enabled: true, accountId: nil,
            matchMode: plan.matchMode, conditions: conditions,
            actions: safeActions.isEmpty ? [RuleAction(kind: .star)] : safeActions,
            stopProcessing: plan.stopProcessing, priority: priority
        )
        return MailRuleHelper.normalizedForEditor(draft)
    }

    public static func buildPolicyMarkdown(
        plan: RuleTemplateAiLocalizedPlan,
        enabledConditionIds: Set<String>?,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let rule = materializeMailRule(from: plan, enabledConditionIds: enabledConditionIds, priority: 100)
        let isZhDoc = targetLanguage == .zhHans || (targetLanguage != .en && isChinese(localeCode))
        let langNames = plan.selectedLanguages.map { "\($0.shortTag) (\($0.nativeName))" }.joined(separator: ", ")
        var lines: [String] = [
            isZhDoc ? "# Plume Mail 多语种自动化规则策略说明" : "# Plume Mail Multilingual Automation Rule Policy",
            "",
            "- **\(isZhDoc ? "规则名称" : "Rule Name")**: \(rule.name)",
            "- **\(isZhDoc ? "覆盖语种" : "Languages")**: \(langNames)",
            "- **\(isZhDoc ? "匹配模式" : "Match Mode")**: \(rule.matchMode.rawValue.uppercased())",
            "- **\(isZhDoc ? "命中动作" : "Actions")**: \(MailRuleHelper.actionSummary(for: rule, localeCode: targetLanguage.rawValue))",
            "- **\(isZhDoc ? "摘要" : "Summary")**: \(MailRuleHelper.conditionSummary(for: rule, localeCode: targetLanguage.rawValue))",
            "",
            "## \(isZhDoc ? "条件明细与跨语种释义" : "Condition Breakdown")",
        ]
        let activeDiffs = plan.conditionDiffs.filter { enabledConditionIds?.contains($0.id) ?? $0.isEnabledByDefault }
        for diff in activeDiffs.prefix(10) {
            let origin = diff.isFromBaseTemplate ? (isZhDoc ? "原生" : "Base") : (isZhDoc ? "AI扩展" : "Expanded")
            lines.append("- [\(origin) · \(diff.languageCode)] `\(diff.field.rawValue) \(diff.op.rawValue) \"\(diff.value)\"` — \(diff.bilingualReason)")
        }
        lines += [
            "",
            "## \(isZhDoc ? "安全守卫与 Dry-Run 演练结论" : "Safety Guard & Dry-Run Outcome")",
            "- **\(isZhDoc ? "风险等级" : "Risk Level")**: \(plan.riskLevel.localizedLabel(localeCode: targetLanguage.rawValue))",
            "- **\(isZhDoc ? "安全建议" : "Safety Advice")**: \(plan.safetyAdvice)",
            "- **\(isZhDoc ? "演练命中样本" : "Dry-Run Samples")**: \(plan.matchSamples.count)",
        ]
        for sample in plan.matchSamples.prefix(5) {
            let flag = sample.potentialFalsePositive ? (isZhDoc ? "⚠️ 留意误伤" : "⚠️ Watch") : "✅"
            lines.append("  - \(flag) **\(sample.subject)** (\(sample.sender)) — \(sample.explanation)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Sample Plan (--demo)

    public static func demoPlan(
        template: MailRuleTemplate,
        languages: [RuleTemplateAiLanguagePack],
        customPrompt: String,
        messages: [MessageSummary],
        localeCode: String
    ) -> RuleTemplateAiLocalizedPlan {
        let isZh = isChinese(localeCode)
        let base = buildLocalPlan(template: template, languages: languages, customPrompt: customPrompt, messages: messages, localeCode: localeCode, glossaryEntries: [])
        var samples = base.matchSamples
        if samples.count < 3 {
            var seen = Set(samples.map(\.messageId))
            for item in demoSamplesForTemplate(template.id, isZh: isZh) where seen.insert(item.messageId).inserted {
                samples.append(item)
            }
        }
        let advice = base.safetyAdvice.isEmpty
            ? (isZh ? "已为 1 封可能包含合同字样的邮件触发误伤预警，其余跨语种样本命中精准。" : "Flagged 1 sample for false-positive review; remaining multilingual hits are high precision.")
            : base.safetyAdvice
        return RuleTemplateAiLocalizedPlan(
            templateId: base.templateId, localizedRuleName: base.localizedRuleName, ruleSummary: base.ruleSummary,
            selectedLanguages: base.selectedLanguages, customPrompt: base.customPrompt, matchMode: base.matchMode,
            conditionDiffs: base.conditionDiffs, actions: base.actions, stopProcessing: base.stopProcessing,
            riskLevel: samples.contains(where: \.potentialFalsePositive) ? .moderate : .low,
            safetyAdvice: advice, matchSamples: samples, factCheck: base.factCheck,
            usedLiveAi: true, fromCache: false, generatedAtTs: Int64(Date().timeIntervalSince1970), isDemoData: true
        )
    }

    // MARK: - Private Helpers & Domain Dictionaries

    private static func effectiveLanguagePacks(_ languages: [RuleTemplateAiLanguagePack]) -> [RuleTemplateAiLanguagePack] {
        let unique = RuleTemplateAiLanguagePack.allCases.filter { languages.contains($0) }
        return unique.isEmpty ? RuleTemplateAiLanguagePack.defaultSelection : unique
    }

    private static func expandedSpecs(for templateId: String, languages: [RuleTemplateAiLanguagePack]) -> [KeywordSpec] {
        let selected = Set(languages)
        return catalog(for: templateId).filter { selected.contains($0.lang) }
    }

    private static func catalog(for templateId: String) -> [KeywordSpec] {
        switch templateId {
        case "invoices-star":
            return [
                (.en, "Billing Statement", "English monthly billing notice", "英文月度对账单关键词"),
                (.zhHans, "电子发票", "Chinese e-invoice keyword", "中文电子发票关键词"),
                (.zhHans, "报销", "Chinese expense reimbursement", "中文报销单据关键词"),
                (.ja, "請求書", "Japanese invoice (Seikyūsho)", "日文「請求書」（账单/发票）"),
                (.ja, "領収書", "Japanese payment receipt", "日文「領収書」（收据）"),
                (.ko, "청구서", "Korean invoice / billing", "韩文「청구서」（账单）"),
                (.de, "Rechnung", "German invoice (Rechnung)", "德文「Rechnung」（发票）"),
                (.fr, "Facture", "French invoice (Facture)", "法文「Facture」（发票）"),
                (.es, "Factura", "Spanish invoice (Factura)", "西班牙文「Factura」（发票）"),
            ]
        case "shipping-travel-star":
            return [
                (.en, "Itinerary", "English travel itinerary", "英文行程单关键词"),
                (.zhHans, "运单", "Chinese waybill & tracking", "中文物流运单关键词"),
                (.zhHans, "航班", "Chinese flight alert", "中文航班动态关键词"),
                (.ja, "配送", "Japanese delivery notice", "日文「配送」（物流配送）"),
                (.ja, "追跡番号", "Japanese tracking number", "日文「追跡番号」（快递单号）"),
                (.ko, "배송", "Korean shipping update", "韩文「배송」（快递发货）"),
                (.de, "Lieferung", "German shipment & delivery", "德文「Lieferung」（发货/派送）"),
                (.fr, "Expédition", "French dispatch notice", "法文「Expédition」（发货通知）"),
                (.es, "Envío", "Spanish shipment tracking", "西班牙文「Envío」（物流追踪）"),
            ]
        case "code-ci-archive":
            return [
                (.en, "Workflow run", "GitHub Actions CI alert", "CI 工作流运行通知"),
                (.zhHans, "流水线", "Chinese CI/CD pipeline notice", "中文流水线构建通知"),
                (.ja, "ビルド", "Japanese build notification", "日文「ビルド」（构建通知）"),
                (.ko, "빌드", "Korean build pipeline alert", "韩文「빌드」（构建告警）"),
                (.de, "Pipeline", "German CI pipeline alert", "德文 CI 流水线通知"),
                (.fr, "Compilation", "French build compilation alert", "法文编译构建通知"),
                (.es, "Canalización", "Spanish CI pipeline alert", "西班牙文流水线通知"),
            ]
        case "promotions-archive":
            return [
                (.zhHans, "促销", "Chinese promotional campaign", "中文促销活动关键词"),
                (.ja, "セール", "Japanese seasonal sale", "日文「セール」（特惠促销）"),
                (.ko, "할인", "Korean discount campaign", "韩文「할인」（折扣优惠）"),
                (.de, "Rabatt", "German discount offer", "德文「Rabatt」（折扣推广）"),
                (.fr, "Promotion", "French marketing offer", "法文「Promotion」（促销邮件）"),
                (.es, "Descuento", "Spanish discount offer", "西班牙文「Descuento」（优惠折扣）"),
            ]
        case "newsletters-organize":
            return [
                (.zhHans, "简报", "Chinese curated briefing", "中文邮件简报关键词"),
                (.ja, "メルマガ", "Japanese mail magazine", "日文「メルマガ」（电子订阅）"),
                (.ko, "뉴스레터", "Korean newsletter digest", "韩文「뉴스레터」（订阅简报）"),
                (.de, "Rundschreiben", "German circular newsletter", "德文「Rundschreiben」（行业简报）"),
                (.fr, "Infolettre", "French newsletter digest", "法文「Infolettre」（订阅简报）"),
                (.es, "Boletín", "Spanish bulletin digest", "西班牙文「Boletín」（电子周刊）"),
            ]
        default:
            return [
                (.en, "Calendar", "English calendar invite", "英文日程邀请关键词"),
                (.zhHans, "日程", "Chinese calendar event", "中文日程邀请关键词"),
                (.ja, "会議の招待", "Japanese meeting invitation", "日文「会議の招待」（会议邀请）"),
                (.ko, "회의 초대", "Korean meeting invitation", "韩文「회의 초대」（会议邀请）"),
                (.de, "Einladung:", "German calendar invitation", "德文「Einladung:」（日程邀请）"),
                (.fr, "Invitation :", "French calendar invitation", "法文「Invitation :」（会议邀请）"),
                (.es, "Invitación:", "Spanish calendar invitation", "西班牙文「Invitación:」（会议邀请）"),
            ]
        }
    }

    private static func applyNaturalLanguageCustomizations(
        prompt: String,
        diffs: inout [RuleTemplateAiConditionDiff],
        seenConditionKeys: inout Set<String>,
        matchMode: inout RuleMatchMode,
        actions: inout [RuleAction],
        stopProcessing: inout Bool,
        isZh: Bool
    ) {
        guard !prompt.isEmpty else { return }
        let lower = prompt.lowercased()
        let domainRegex = try? NSRegularExpression(pattern: #"(?:@|exclude\s+|skip\s+|排除|跳过)([a-zA-Z0-9.-]+\.[a-zA-Z]{2,})"#)
        let nsPrompt = prompt as NSString
        if let matches = domainRegex?.matches(in: prompt, range: NSRange(location: 0, length: nsPrompt.length)) {
            for (idx, match) in matches.enumerated() where match.numberOfRanges > 1 {
                let domain = nsPrompt.substring(with: match.range(at: 1)).lowercased()
                let cond = RuleCondition(field: .fromDomain, op: .notContains, value: domain)
                guard seenConditionKeys.insert(canonicalConditionKey(cond)).inserted else { continue }
                diffs.append(RuleTemplateAiConditionDiff(
                    id: "nl-domain-\(idx)", field: .fromDomain, op: .notContains, value: domain,
                    languageCode: "DOMAIN", isFromBaseTemplate: false, isEnabledByDefault: diffs.filter(\.isEnabledByDefault).count < 10,
                    bilingualReason: isZh ? "自然语言排除发件域名「\(domain)」" : "NL exclusion for sender domain \"\(domain)\""
                ))
            }
        }
        if (lower.contains("mark read") || prompt.contains("已读")) && !actions.contains(where: { $0.kind == .markRead }) { actions.append(RuleAction(kind: .markRead)) }
        if (lower.contains("star") || prompt.contains("标星") || prompt.contains("加星")) && !actions.contains(where: { $0.kind == .star }) { actions.append(RuleAction(kind: .star)) }
        if (lower.contains("archive") || prompt.contains("归档")) && !actions.contains(where: { $0.kind == .archive }) { actions.append(RuleAction(kind: .archive)) }
        if lower.contains("stop processing") || prompt.contains("停止后续") { stopProcessing = true }
        if lower.contains("match all") || prompt.contains("全部条件") { matchMode = .all }
        else if lower.contains("match any") || prompt.contains("任一条件") { matchMode = .any }
    }

    private static func evaluateCondition(_ cond: RuleCondition, against msg: MessageSummary) -> Bool {
        switch cond.field {
        case .from: return matchText([msg.from.address, msg.from.name ?? ""], op: cond.op, needle: cond.value)
        case .fromDomain:
            let target = cond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !target.isEmpty, let senderDomain = extractDomain(from: msg.from.address) else { return cond.op == .notContains }
            switch cond.op {
            case .equals, .isOp, .endsWith: return senderDomain == target || senderDomain.hasSuffix(".\(target)")
            case .contains: return senderDomain.contains(target)
            case .notContains: return !senderDomain.contains(target)
            }
        case .to: return matchText(msg.to.map(\.address), op: cond.op, needle: cond.value)
        case .subject: return matchText([msg.subject], op: cond.op, needle: cond.value)
        case .body: return matchText([msg.snippet], op: cond.op, needle: cond.value)
        case .hasAttachment: return parseBool(cond.value) == msg.hasAttachments
        case .hasUnsubscribe: return parseBool(cond.value) == msg.hasUnsubscribeAction
        case .category: return MailCategory(rawValue: cond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) == msg.category
        }
    }

    private static func matchText(_ haystacks: [String], op: RuleConditionOp, needle rawNeedle: String) -> Bool {
        let needle = rawNeedle.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return false }
        switch op {
        case .contains: return haystacks.contains { $0.lowercased().contains(needle) }
        case .notContains: return haystacks.allSatisfy { !$0.lowercased().contains(needle) }
        case .equals, .isOp: return haystacks.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == needle }
        case .endsWith: return haystacks.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasSuffix(needle) }
        }
    }

    private static func detectFalsePositiveReason(msg: MessageSummary, matchedValues: [String], isZh: Bool) -> String? {
        if msg.isVip {
            return isZh ? "发件人为 VIP 联系人，若包含自动归档动作请确认是否放行。" : "Sender is marked VIP; verify non-archive handling before installing."
        }
        let lowerSubj = msg.subject.lowercased()
        let sensitiveTerms = ["otp", "verification", "security", "contract", "agreement", "验证码", "安全", "合同"]
        if let hit = sensitiveTerms.first(where: { lowerSubj.contains($0) }),
           !matchedValues.contains(where: { $0.lowercased().contains(hit) }) {
            return isZh ? "主题含敏感词「\(hit)」，建议确认多语种扩展词不会误归档重要单据。" : "Subject contains sensitive term \"\(hit)\"; verify before auto-archiving."
        }
        return nil
    }

    private static func assessRisk(
        matchMode: RuleMatchMode, diffs: [RuleTemplateAiConditionDiff], actions: [RuleAction], samples: [RuleTemplateAiMatchSample], isZh: Bool
    ) -> (level: RuleTemplateAiRiskLevel, advice: String) {
        let hasSweep = actions.contains { $0.kind == .archive || $0.kind == .markRead }
        let fpCount = samples.filter(\.potentialFalsePositive).count
        let enabledCount = diffs.filter(\.isEnabledByDefault).count
        if fpCount > 0 && hasSweep {
            return (.high, isZh ? "演练发现 \(fpCount) 封高敏/VIP 邮件可能触发静默归档，建议添加域名排除条件后再安装。" : "Dry-run flagged \(fpCount) VIP/sensitive email(s) for silent archive; consider adding an exclusion.")
        }
        if matchMode == .any && enabledCount >= 6 && hasSweep {
            return (.moderate, isZh ? "当前为「满足任一条件」且含多语种扩展词，建议先在 Dry-Run 核对命中列表再保存。" : "Broad ANY-match with \(enabledCount) multilingual predicates; review Dry-Run matches before installing.")
        }
        return (.low, isZh ? "所有扩展关键词均已通过 Fact Guard 校验，无空通配符与误伤风险。" : "All expanded keywords passed Fact Guard with no unsafe wildcards.")
    }

    private static func buildSummaryText(
        templateTitle: String, languages: [RuleTemplateAiLanguagePack], addedCount: Int, customPrompt: String, isZh: Bool
    ) -> String {
        let langs = languages.map(\.shortTag).joined(separator: " / ")
        if customPrompt.isEmpty {
            return isZh ? "基于「\(templateTitle)」扩展至 \(langs)（新增 \(addedCount) 条多语种条件）。" : "Expanded \"\(templateTitle)\" across \(langs) (+\(addedCount) multilingual predicates)."
        }
        return isZh ? "基于「\(templateTitle)」扩展至 \(langs)，并融合自然语言微调「\(customPrompt)」。" : "Expanded \"\(templateTitle)\" across \(langs) with NL customization: \"\(customPrompt)\"."
    }

    private static func demoSamplesForTemplate(_ templateId: String, isZh: Bool) -> [RuleTemplateAiMatchSample] {
        switch templateId {
        case "shipping-travel-star":
            return [
                RuleTemplateAiMatchSample(messageId: "demo-ship-ja", subject: "【ヤマト運輸】お荷物お届けのお知らせ（追跡番号: 4920-8812）", sender: "Yamato Transport", matchedConditionValues: ["追跡番号"], detectedLanguage: "JA", potentialFalsePositive: false, explanation: isZh ? "精准命中日文「追跡番号」，自动标星归类。" : "Matched Japanese tracking keyword cleanly."),
                RuleTemplateAiMatchSample(messageId: "demo-ship-zh", subject: "顺丰速运：您的国际快件运单 SF1029384 已清关发出", sender: "SF Express", matchedConditionValues: ["运单"], detectedLanguage: "ZH", potentialFalsePositive: false, explanation: isZh ? "精准命中中文「运单」扩展词。" : "Matched expanded Chinese waybill term."),
                RuleTemplateAiMatchSample(messageId: "demo-ship-de", subject: "DHL Lieferung & Vertrag Versandbestätigung #DE-881", sender: "DHL Parcel", matchedConditionValues: ["Lieferung"], detectedLanguage: "DE", potentialFalsePositive: true, explanation: isZh ? "命中德文「Lieferung」，但含合同附件字样请核对。" : "Matched German Lieferung; review attached contract term."),
            ]
        default:
            return [
                RuleTemplateAiMatchSample(messageId: "demo-inv-ja", subject: "【AWS Japan】2026年12月分のご請求書（PDF添付）", sender: "AWS Billing Japan", matchedConditionValues: ["請求書"], detectedLanguage: "JA", potentialFalsePositive: false, explanation: isZh ? "命中日文扩展词「請求書」，原生英文规则原本会漏抓。" : "Matched Japanese 請求書 (previously missed by EN-only rule)."),
                RuleTemplateAiMatchSample(messageId: "demo-inv-zh", subject: "腾讯云：您的 12 月电子发票已开具，请查收报销单据", sender: "Tencent Cloud Billing", matchedConditionValues: ["电子发票", "报销"], detectedLanguage: "ZH", potentialFalsePositive: false, explanation: isZh ? "精准命中中文「电子发票」与「报销」同义词。" : "Matched Chinese e-invoice & reimbursement keywords."),
                RuleTemplateAiMatchSample(messageId: "demo-inv-de", subject: "Rechnung & Security Contract Renewal #2026-441", sender: "Hetzner Online GmbH", matchedConditionValues: ["Rechnung"], detectedLanguage: "DE", potentialFalsePositive: true, explanation: isZh ? "命中德文「Rechnung」，同时包含合同字样，建议保留在重要收件箱。" : "Matched German Rechnung alongside contract term; verify handling."),
            ]
        }
    }

    private static func isSafeCondition(_ cond: RuleCondition) -> Bool {
        let trimmed = cond.value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !["*", "**", "?", ".*", ".+", "%"].contains(trimmed) else { return false }
        switch cond.field {
        case .hasAttachment, .hasUnsubscribe: return (cond.op == .isOp || cond.op == .equals) && parseBool(trimmed) != nil
        case .category: return (cond.op == .isOp || cond.op == .equals) && MailCategory(rawValue: trimmed.lowercased()) != nil
        case .fromDomain: return !trimmed.contains("@") && !trimmed.contains(where: { $0.isWhitespace || $0.isNewline })
        case .from, .to, .subject, .body: return trimmed.count <= 200
        }
    }

    private static func sanitizeActions(_ actions: [RuleAction]) -> [RuleAction] {
        actions.compactMap { action in
            switch action.kind {
            case .markRead, .star, .archive: return RuleAction(kind: action.kind, value: nil)
            case .moveToFolder:
                let folder = action.value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return folder.isEmpty ? nil : RuleAction(kind: .moveToFolder, value: folder)
            case .setCategory:
                let raw = action.value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
                return RuleAction(kind: .setCategory, value: (MailCategory(rawValue: raw) ?? .primary).rawValue)
            case .markNeedsReply:
                return RuleAction(kind: .markNeedsReply, value: (parseBool(action.value ?? "") ?? true) ? "true" : "false")
            }
        }
    }

    private static func canonicalConditionKey(_ cond: RuleCondition) -> String {
        "\(cond.field.rawValue)|\(cond.op.rawValue)|\(cond.value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }

    private static func detectKeywordLanguageTag(_ text: String) -> String {
        for scalar in text.unicodeScalars {
            if (0x3040 ... 0x30FF).contains(scalar.value) { return "JA" }
            if (0xAC00 ... 0xD7AF).contains(scalar.value) { return "KO" }
        }
        for scalar in text.unicodeScalars where (0x4E00 ... 0x9FFF).contains(scalar.value) { return "ZH" }
        let lower = text.lowercased()
        if lower.contains("rechnung") || lower.contains("lieferung") || lower.contains("einladung") { return "DE" }
        if lower.contains("facture") || lower.contains("expédition") || lower.contains("infolettre") { return "FR" }
        if lower.contains("factura") || lower.contains("envío") || lower.contains("boletín") { return "ES" }
        return "EN"
    }

    private static func extractDomain(from email: String) -> String? {
        guard let idx = email.lastIndex(of: "@") else { return nil }
        let raw = String(email[email.index(after: idx)...]).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return raw.isEmpty ? nil : raw
    }

    private static func parseBool(_ raw: String) -> Bool? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true": true
        case "false": false
        default: nil
        }
    }

    private static func parseJsonDictionary(from rawText: String) -> [String: Any]? {
        var trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            trimmed = trimmed.components(separatedBy: .newlines).dropFirst().joined(separator: "\n")
            if let endRange = trimmed.range(of: "```", options: .backwards) { trimmed = String(trimmed[..<endRange.lowerBound]) }
        }
        if let start = trimmed.firstIndex(of: "{"), let end = trimmed.lastIndex(of: "}"), start <= end {
            trimmed = String(trimmed[start ... end])
        }
        guard let data = trimmed.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private static func nonEmptyString(_ value: Any?) -> String? {
        guard let s = value as? String else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func isChinese(_ localeCode: String) -> Bool { localeCode.lowercased().hasPrefix("zh") }

    private static func fnv1aHex(_ string: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x0000_0100_0000_01b3
        }
        return String(format: "%016llx", hash)
    }
}
