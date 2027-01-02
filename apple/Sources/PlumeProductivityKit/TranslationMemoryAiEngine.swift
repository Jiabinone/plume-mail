import Foundation
import PlumeModels

/// Async text completion bridge invoked by `TranslationMemoryAiEngine` (backed by
/// `PlumeAPIClient.aiCompleteText` in UI targets so `PlumeProductivityKit` remains decoupled).
public typealias TranslationMemoryCompleteTextFn = @Sendable (
    _ system: String,
    _ prompt: String,
    _ scenario: String,
    _ outputLanguage: String?,
    _ responseFormat: String
) async throws -> String

public enum TranslationMemoryAiEngineError: Error, LocalizedError, Sendable {
    case emptyInstruction
    case aiDisabled
    case malformedAiPayload

    public var errorDescription: String? {
        switch self {
        case .emptyInstruction:
            return "Policy instruction must not be empty."
        case .aiDisabled:
            return "AI Assistant is disabled."
        case .malformedAiPayload:
            return "AI returned an unexpected JSON payload."
        }
    }
}

/// Domain engine powering natural-language auto-translation policy compilation,
/// terminology consistency & drift auditing, and TSV/JSON memory exports.
public enum TranslationMemoryAiEngine: Sendable {
    // MARK: - Formatting & Export

    public static func formatBytes(_ bytes: UInt64) -> String {
        if bytes < 1_024 {
            return "\(bytes) B"
        }
        let kb = Double(bytes) / 1_024.0
        if kb < 1_024.0 {
            return String(format: "%.1f KB", kb)
        }
        let mb = kb / 1_024.0
        if mb < 1_024.0 {
            return String(format: "%.2f MB", mb)
        }
        let gb = mb / 1_024.0
        return String(format: "%.2f GB", gb)
    }

    public static func exportEntriesAsTSV(_ entries: [TranslationMemoryEntry]) -> String {
        let formatter = ISO8601DateFormatter()
        var lines: [String] = ["source_lang\ttarget_lang\tkey\tpreview\tupdated_at"]
        lines.reserveCapacity(entries.count + 1)
        for entry in entries {
            let src = escapeTSV(entry.sourceLanguage ?? "auto")
            let tgt = escapeTSV(entry.targetLanguage)
            let key = escapeTSV(entry.cacheKey)
            let combinedPreview = entry.subjectPreview.isEmpty
                ? entry.bodyPreview
                : "\(entry.subjectPreview) | \(entry.bodyPreview)"
            let preview = escapeTSV(combinedPreview)
            let updatedAt = formatter.string(from: Date(timeIntervalSince1970: TimeInterval(entry.createdAtTs)))
            lines.append("\(src)\t\(tgt)\t\(key)\t\(preview)\t\(updatedAt)")
        }
        return lines.joined(separator: "\n")
    }

    public static func exportEntriesAsJSON(_ entries: [TranslationMemoryEntry]) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(entries),
              let str = String(data: data, encoding: .utf8)
        else {
            return "[]"
        }
        return str
    }

    private static func escapeTSV(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Natural Language Policy Compiler

    public static func compileNaturalLanguagePolicies(
        instruction: String,
        existingRules: [DomainTranslationRule],
        localeCode: String,
        isDemo: Bool,
        aiEnabled: Bool,
        completeText: TranslationMemoryCompleteTextFn? = nil
    ) async throws -> TranslationPolicyCompileResult {
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw TranslationMemoryAiEngineError.emptyInstruction
        }

        let resolvedLocale = TranslationMemoryAiL10n.resolvedLocaleCode(from: localeCode)
        let isZh = resolvedLocale == "zh-Hans"

        if aiEnabled, let completeText {
            let systemPrompt = """
            You are Plume Mail's Auto-Translation Policy Compiler.
            Convert the user's natural-language email translation preferences into a strict JSON object with schema:
            {
              "summary": "1-sentence summary in \(isZh ? "Simplified Chinese" : "English")",
              "rules": [
                {
                  "pattern": "domain pattern like *.co.jp or plume.dev or sender email",
                  "match_scope": "domain" | "sender",
                  "action": "auto_translate" | "never_translate",
                  "target_language": "zh-Hans" | "en" | "ja" | "ko" | "fr" | "de" | "es",
                  "display_mode": "bilingual" | "translated" | "original",
                  "tone": "natural" | "business_formal" | "concise" | "technical",
                  "rationale": "concise rationale in \(isZh ? "Simplified Chinese" : "English")"
                }
              ]
            }
            Return ONLY valid JSON without markdown commentary.
            """
            let existingSummary = existingRules.prefix(12).map {
                "\($0.matchScope.rawValue):\($0.pattern) -> \($0.action.rawValue) (\($0.targetLanguage))"
            }.joined(separator: "; ")
            let userPrompt = """
            Existing rules: \(existingSummary.isEmpty ? "none" : existingSummary)
            User instruction:
            \(trimmed)
            """
            do {
                let raw = try await completeText(
                    systemPrompt,
                    userPrompt,
                    "translation",
                    resolvedLocale,
                    "json"
                )
                if let parsed = parseCompiledPolicyJSON(raw, existingRules: existingRules, isZh: isZh) {
                    return parsed
                }
            } catch {
                if !isDemo {
                    throw error
                }
            }
        }

        if isDemo {
            return compileDeterministicDemoPolicies(
                instruction: trimmed,
                existingRules: existingRules,
                isZh: isZh
            )
        }

        throw TranslationMemoryAiEngineError.aiDisabled
    }

    // MARK: - Terminology Consistency & Drift Auditor

    public static func auditConsistencyAndDrift(
        entries: [TranslationMemoryEntry],
        glossaryTerms: [TranslationGlossaryEntry],
        localeCode: String,
        isDemo: Bool,
        aiEnabled: Bool,
        completeText: TranslationMemoryCompleteTextFn? = nil
    ) async throws -> TranslationConsistencyAuditResult {
        let resolvedLocale = TranslationMemoryAiL10n.resolvedLocaleCode(from: localeCode)
        let isZh = resolvedLocale == "zh-Hans"
        let sampleEntries = Array(entries.prefix(24))
        let validKeys = Set(sampleEntries.map(\.cacheKey))

        if aiEnabled, let completeText, !sampleEntries.isEmpty {
            let systemPrompt = """
            You are Plume Mail's Translation Terminology Consistency & Drift Auditor.
            Compare the cached translated emails against the active glossary and find terminology inconsistencies (same technical term or brand translated differently across emails) and high-value terms to lock into the glossary.
            Respond with strict JSON only:
            {
              "health_score": 0..100,
              "headline": "concise headline in \(isZh ? "Simplified Chinese" : "English")",
              "summary": "1-2 sentence audit summary in \(isZh ? "Simplified Chinese" : "English")",
              "drift_items": [
                {
                  "term": "canonical source term",
                  "variants": ["variant A", "variant B"],
                  "recommended_target": "standard translation or original term",
                  "preserve_original": false,
                  "rationale": "short explanation in \(isZh ? "Simplified Chinese" : "English")",
                  "affected_cache_keys": ["exact cache_key from input"],
                  "severity": "high" | "medium" | "low"
                }
              ],
              "glossary_candidates": [
                {
                  "source": "term",
                  "recommended_target": "standard target",
                  "preserve_original": false,
                  "note": "why lock this term",
                  "occurrences": 2
                }
              ]
            }
            Only cite cache_key values that exist verbatim in the provided entries.
            """
            let glossaryBlock = glossaryTerms.prefix(20).map { g in
                g.effectivePreserveOriginal
                    ? "- \(g.source): keep verbatim"
                    : "- \(g.source) => \(g.target)"
            }.joined(separator: "\n")
            let memoryBlock = sampleEntries.map { e in
                "KEY=\(e.cacheKey) | LANG=\(e.sourceLanguage ?? "auto")->\(e.targetLanguage) | SUBJ=\(e.subjectPreview) | BODY=\(e.bodyPreview)"
            }.joined(separator: "\n")
            let prompt = """
            Active Glossary:
            \(glossaryBlock.isEmpty ? "(none)" : glossaryBlock)

            Cached Translation Memory (\(sampleEntries.count) entries):
            \(memoryBlock)
            """
            do {
                let raw = try await completeText(
                    systemPrompt,
                    prompt,
                    "translation",
                    resolvedLocale,
                    "json"
                )
                if let parsed = parseAuditJSON(
                    raw,
                    validKeys: validKeys,
                    scannedCount: sampleEntries.count,
                    isZh: isZh
                ) {
                    return parsed
                }
            } catch {
                if !isDemo {
                    throw error
                }
            }
        }

        if isDemo {
            return deterministicDemoAudit(
                entries: sampleEntries,
                glossaryTerms: glossaryTerms,
                isZh: isZh
            )
        }

        throw TranslationMemoryAiEngineError.aiDisabled
    }

    // MARK: - Tolerant JSON Extraction & Parsing

    private static func extractJSONObject(from raw: String) -> [String: Any]? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidate = trimmed
        if candidate.hasPrefix("```") {
            if let firstNewline = candidate.firstIndex(of: "\n") {
                candidate = String(candidate[candidate.index(after: firstNewline)...])
            }
            if let closing = candidate.range(of: "```", options: .backwards) {
                candidate = String(candidate[..<closing.lowerBound])
            }
            candidate = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let data = candidate.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        {
            return obj
        }
        if let start = candidate.firstIndex(of: "{"),
           let end = candidate.lastIndex(of: "}"),
           start < end
        {
            let slice = String(candidate[start...end])
            if let data = slice.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            {
                return obj
            }
        }
        return nil
    }

    private static func parseCompiledPolicyJSON(
        _ raw: String,
        existingRules: [DomainTranslationRule],
        isZh: Bool
    ) -> TranslationPolicyCompileResult? {
        guard let root = extractJSONObject(from: raw),
              let rawRules = root["rules"] as? [[String: Any]]
        else {
            return nil
        }
        let existingKeys = Set(existingRules.map {
            "\($0.matchScope.rawValue):\(DomainTranslationRule.normalizedPattern($0.pattern, scope: $0.matchScope))"
        })

        var seen = Set<String>()
        var drafts: [CompiledTranslationPolicyDraft] = []
        for item in rawRules {
            let rawPattern = (item["pattern"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawPattern.isEmpty else { continue }
            let scopeStr = (item["match_scope"] as? String ?? "domain").lowercased()
            let scope: TranslationPolicyMatchScope = (scopeStr == "sender" || (rawPattern.contains("@") && !rawPattern.hasPrefix("@"))) ? .sender : .domain
            let normalized = DomainTranslationRule.normalizedPattern(rawPattern, scope: scope)
            guard !normalized.isEmpty else { continue }
            let dedupKey = "\(scope.rawValue):\(normalized)"
            guard seen.insert(dedupKey).inserted else { continue }

            let actionStr = (item["action"] as? String ?? "auto_translate").lowercased()
            let action: TranslationPolicyAction = actionStr.contains("never") ? .neverTranslate : .autoTranslate
            let targetLang = TranslationTargetLanguage.from(code: item["target_language"] as? String ?? "zh-Hans").rawValue
            let rawMode = (item["display_mode"] as? String ?? (action == .neverTranslate ? "original" : "bilingual")).lowercased()
            let displayMode = ["bilingual", "translated", "original"].contains(rawMode) ? rawMode : (action == .neverTranslate ? "original" : "bilingual")
            let rawTone = (item["tone"] as? String ?? "natural").lowercased()
            let tone = TranslationPolicyTone(rawValue: rawTone) ?? .natural
            let rationale = (item["rationale"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            drafts.append(CompiledTranslationPolicyDraft(
                pattern: normalized,
                matchScope: scope,
                action: action,
                targetLanguage: targetLang,
                displayMode: displayMode,
                tone: tone,
                rationale: rationale.isEmpty
                    ? (isZh ? "由 AI 根据自然语言策略指令编译生成" : "Compiled from natural-language instruction")
                    : rationale,
                replacesExisting: existingKeys.contains(dedupKey)
            ))
        }

        guard !drafts.isEmpty else { return nil }
        let summary = (root["summary"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return TranslationPolicyCompileResult(
            summary: (summary?.isEmpty == false)
                ? summary!
                : (isZh ? "已成功解析出 \(drafts.count) 条结构化翻译策略。" : "Compiled \(drafts.count) structured translation policy rule(s)."),
            drafts: drafts,
            usedLiveAi: true,
            isDemoFallback: false
        )
    }

    private static func parseAuditJSON(
        _ raw: String,
        validKeys: Set<String>,
        scannedCount: Int,
        isZh: Bool
    ) -> TranslationConsistencyAuditResult? {
        guard let root = extractJSONObject(from: raw) else { return nil }
        let score = (root["health_score"] as? Int)
            ?? Int((root["health_score"] as? Double ?? 84.0).rounded())
        let headline = (root["headline"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = (root["summary"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

        let rawDrifts = root["drift_items"] as? [[String: Any]] ?? []
        var driftItems: [TranslationTermDriftItem] = []
        for item in rawDrifts {
            let term = (item["term"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !term.isEmpty else { continue }
            let variants = (item["variants"] as? [String] ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let recommended = (item["recommended_target"] as? String ?? term).trimmingCharacters(in: .whitespacesAndNewlines)
            let preserveOriginal = item["preserve_original"] as? Bool ?? false
            let rationale = (item["rationale"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let keys = (item["affected_cache_keys"] as? [String] ?? []).filter { validKeys.contains($0) }
            let severity = TranslationDriftSeverity.parseLoose(item["severity"] as? String ?? "medium")
            driftItems.append(TranslationTermDriftItem(
                term: term,
                variants: variants.isEmpty ? [term] : variants,
                recommendedTarget: recommended.isEmpty ? term : recommended,
                preserveOriginal: preserveOriginal,
                rationale: rationale,
                affectedCacheKeys: keys,
                severity: severity
            ))
        }

        let rawCandidates = root["glossary_candidates"] as? [[String: Any]] ?? []
        var candidates: [TranslationGlossaryCandidate] = []
        for item in rawCandidates {
            let source = (item["source"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !source.isEmpty else { continue }
            let target = (item["recommended_target"] as? String ?? source).trimmingCharacters(in: .whitespacesAndNewlines)
            let preserve = item["preserve_original"] as? Bool ?? false
            let note = (item["note"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let occ = max(1, item["occurrences"] as? Int ?? 1)
            candidates.append(TranslationGlossaryCandidate(
                source: source,
                recommendedTarget: target,
                preserveOriginal: preserve,
                note: note,
                occurrences: occ
            ))
        }

        return TranslationConsistencyAuditResult(
            healthScore: score,
            headline: (headline?.isEmpty == false)
                ? headline!
                : (isZh ? "术语一致性审计完成" : "Terminology consistency audit complete"),
            summary: (summary?.isEmpty == false)
                ? summary!
                : (isZh ? "已完成 \(scannedCount) 条翻译记忆的交叉核验。" : "Cross-checked \(scannedCount) cached translation entries."),
            scannedEntries: scannedCount,
            driftItems: driftItems,
            glossaryCandidates: candidates,
            usedLiveAi: true,
            isDemoFallback: false
        )
    }

    // MARK: - Deterministic Demo Parsers & Auditors

    private static func compileDeterministicDemoPolicies(
        instruction: String,
        existingRules: [DomainTranslationRule],
        isZh: Bool
    ) -> TranslationPolicyCompileResult {
        let lower = instruction.lowercased()
        let existingKeys = Set(existingRules.map {
            "\($0.matchScope.rawValue):\(DomainTranslationRule.normalizedPattern($0.pattern, scope: $0.matchScope))"
        })

        let targetLang: String = {
            if lower.contains("english") || lower.contains("英文") || lower.contains("英语") {
                return "en"
            }
            if lower.contains("japanese") || lower.contains("日文") || lower.contains("日语") {
                return "ja"
            }
            return "zh-Hans"
        }()

        let tone: TranslationPolicyTone = {
            if lower.contains("formal") || lower.contains("正式") || lower.contains("商务") {
                return .businessFormal
            }
            if lower.contains("concise") || lower.contains("精简") || lower.contains("简洁") {
                return .concise
            }
            if lower.contains("technical") || lower.contains("技术") || lower.contains("专业") {
                return .technical
            }
            return .natural
        }()

        let displayMode = (lower.contains("only translated") || lower.contains("仅译文")) ? "translated" : "bilingual"
        var drafts: [CompiledTranslationPolicyDraft] = []
        var seen = Set<String>()

        func appendDraft(
            pattern: String,
            scope: TranslationPolicyMatchScope,
            action: TranslationPolicyAction,
            lang: String,
            mode: String,
            ruleTone: TranslationPolicyTone,
            rationale: String
        ) {
            let norm = DomainTranslationRule.normalizedPattern(pattern, scope: scope)
            let key = "\(scope.rawValue):\(norm)"
            guard !norm.isEmpty, seen.insert(key).inserted else { return }
            drafts.append(CompiledTranslationPolicyDraft(
                pattern: norm,
                matchScope: scope,
                action: action,
                targetLanguage: lang,
                displayMode: mode,
                tone: ruleTone,
                rationale: rationale,
                replacesExisting: existingKeys.contains(key)
            ))
        }

        // Extract explicit @domain or email mentions
        let domainRegex = try? NSRegularExpression(pattern: #"(?:[A-Za-z0-9._%+-]+)?@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
        if let domainRegex {
            let nsRange = NSRange(instruction.startIndex..., in: instruction)
            for match in domainRegex.matches(in: instruction, range: nsRange) {
                if let range = Range(match.range, in: instruction) {
                    let token = String(instruction[range])
                    let isDomainToken = token.hasPrefix("@")
                    let scope: TranslationPolicyMatchScope = isDomainToken ? .domain : .sender
                    let isNever = lower.contains("never") || lower.contains("不翻译") || lower.contains("不自动翻译") || lower.contains("保持原文")
                    appendDraft(
                        pattern: token,
                        scope: scope,
                        action: isNever ? .neverTranslate : .autoTranslate,
                        lang: targetLang,
                        mode: isNever ? "original" : displayMode,
                        ruleTone: tone,
                        rationale: isNever
                            ? (isZh ? "命中排除指令，保持原文不自动翻译" : "Matched exclusion clause; keep original untranslated")
                            : (isZh ? "命中指令中指定的对象自动翻译规则" : "Matched explicit pattern from instruction")
                    )
                }
            }
        }

        if lower.contains("日本") || lower.contains("jp") || lower.contains("japan") {
            appendDraft(
                pattern: "*.co.jp",
                scope: .domain,
                action: .autoTranslate,
                lang: targetLang,
                mode: displayMode,
                ruleTone: tone == .natural ? .businessFormal : tone,
                rationale: isZh ? "日本合作方域名自动双语翻译并保持商务语体" : "Auto-translate Japanese partner domains in bilingual business tone"
            )
        }
        if lower.contains("德国") || lower.contains("de") || lower.contains("german") {
            appendDraft(
                pattern: "*.de",
                scope: .domain,
                action: .autoTranslate,
                lang: targetLang,
                mode: displayMode,
                ruleTone: tone == .natural ? .businessFormal : tone,
                rationale: isZh ? "德国合作方域名自动双语翻译" : "Auto-translate German partner domains"
            )
        }
        if lower.contains("法国") || lower.contains("french") || lower.contains("paris") {
            appendDraft(
                pattern: "*.fr",
                scope: .domain,
                action: .autoTranslate,
                lang: targetLang,
                mode: displayMode,
                ruleTone: tone,
                rationale: isZh ? "法国合作方域名自动翻译" : "Auto-translate French partner domains"
            )
        }

        if drafts.isEmpty {
            appendDraft(
                pattern: "partner.example.com",
                scope: .domain,
                action: .autoTranslate,
                lang: targetLang,
                mode: displayMode,
                ruleTone: tone,
                rationale: isZh ? "根据自然语言描述生成的默认合作方自动翻译策略" : "Generated default partner translation policy from instruction"
            )
        }

        return TranslationPolicyCompileResult(
            summary: isZh
                ? "已编译 \(drafts.count) 条结构化翻译策略，确认后可一键应用至规则矩阵。"
                : "Compiled \(drafts.count) structured translation rule(s). Review and apply below.",
            drafts: drafts,
            usedLiveAi: false,
            isDemoFallback: true
        )
    }

    private static func deterministicDemoAudit(
        entries: [TranslationMemoryEntry],
        glossaryTerms: [TranslationGlossaryEntry],
        isZh: Bool
    ) -> TranslationConsistencyAuditResult {
        let existingSources = Set(glossaryTerms.map { $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        var driftItems: [TranslationTermDriftItem] = []

        func matchingKeys(_ needles: [String]) -> [String] {
            entries.compactMap { entry in
                let hay = "\(entry.subjectPreview) \(entry.bodyPreview)"
                return needles.contains(where: { hay.localizedCaseInsensitiveContains($0) }) ? entry.cacheKey : nil
            }
        }

        let rateLimitKeys = matchingKeys(["速率限制", "限流阈值"])
        if rateLimitKeys.count >= 2 {
            driftItems.append(TranslationTermDriftItem(
                term: "Rate Limit",
                variants: ["速率限制", "限流阈值"],
                recommendedTarget: isZh ? "速率限制 (Rate Limit)" : "Rate Limit",
                preserveOriginal: !isZh,
                rationale: isZh
                    ? "东京合作方邮件译为「速率限制」，慕尼黑硬件实验室邮件译为「限流阈值」，建议统一标准译法并重译漂移缓存。"
                    : "Translated inconsistently as \"速率限制\" vs \"限流阈值\" across JP and DE partner threads.",
                affectedCacheKeys: rateLimitKeys,
                severity: .high
            ))
        }

        let responsesApiKeys = matchingKeys(["响应接口", "Responses API"])
        if responsesApiKeys.contains(where: { key in
            entries.first(where: { $0.cacheKey == key })?.bodyPreview.contains("响应接口") == true
        }) {
            let staleOnly = matchingKeys(["响应接口"])
            driftItems.append(TranslationTermDriftItem(
                term: "Responses API",
                variants: ["响应接口", "Responses API"],
                recommendedTarget: "Responses API",
                preserveOriginal: true,
                rationale: isZh
                    ? "部分历史缓存将专有接口名直译为「响应接口」，与术语库中保留原文的规范冲突。"
                    : "An older cached translation rendered \"Responses API\" as \"响应接口\" instead of keeping the API name verbatim.",
                affectedCacheKeys: staleOnly,
                severity: .high
            ))
        }

        let slaKeys = matchingKeys(["服务等级协议", "服务级别协议 (SLA)"])
        if slaKeys.count >= 2 {
            let staleSla = matchingKeys(["服务等级协议"])
            driftItems.append(TranslationTermDriftItem(
                term: "SLA",
                variants: ["服务等级协议", "服务级别协议 (SLA)"],
                recommendedTarget: isZh ? "服务级别协议 (SLA)" : "Service Level Agreement (SLA)",
                preserveOriginal: false,
                rationale: isZh
                    ? "检测到合同邮件存在「服务等级协议」与「服务级别协议 (SLA)」混用，锁定后可统一商务口径。"
                    : "Mixed translations detected for SLA across partner threads; locking enforces a single canonical phrase.",
                affectedCacheKeys: staleSla.isEmpty ? slaKeys : staleSla,
                severity: .medium
            ))
        }

        var candidates: [TranslationGlossaryCandidate] = []
        if !existingSources.contains("rate limit") {
            candidates.append(TranslationGlossaryCandidate(
                source: "Rate Limit",
                recommendedTarget: isZh ? "速率限制 (Rate Limit)" : "Rate Limit",
                preserveOriginal: !isZh,
                note: isZh ? "高频 API 配额与告警术语" : "Recurring API quota & throttling term",
                occurrences: max(2, rateLimitKeys.count)
            ))
        }
        if !existingSources.contains("sqlite wal") {
            candidates.append(TranslationGlossaryCandidate(
                source: "SQLite WAL",
                recommendedTarget: "SQLite WAL",
                preserveOriginal: true,
                note: isZh ? "存储引擎专有名词保留原文" : "Keep storage engine acronym verbatim",
                occurrences: 2
            ))
        }

        let penalty = driftItems.reduce(0) { acc, item in
            switch item.severity {
            case .high: acc + 12
            case .medium: acc + 7
            case .low: acc + 3
            }
        }
        let score = max(48, 100 - penalty)

        let headline: String
        let summary: String
        if driftItems.isEmpty {
            headline = isZh ? "所有已缓存译文与术语库保持一致" : "All scanned translations align with your glossary"
            summary = isZh
                ? "已扫描 \(entries.count) 条翻译记忆，未发现跨邮件专有名词译法冲突。"
                : "Scanned \(entries.count) cached translation entries with no terminology drift detected."
        } else {
            headline = isZh
                ? "检测到 \(driftItems.count) 处跨邮件术语译法漂移"
                : "Detected \(driftItems.count) terminology drift(s) across cached memory"
            summary = isZh
                ? "在 \(entries.count) 条多语种翻译记忆中发现重复专有名词存在多套译法，可一键锁定标准术语并清除对应旧缓存。"
                : "Found conflicting translations across \(entries.count) cached entries. Lock canonical terms and invalidate stale entries below."
        }

        return TranslationConsistencyAuditResult(
            healthScore: score,
            headline: headline,
            summary: summary,
            scannedEntries: entries.count,
            driftItems: driftItems,
            glossaryCandidates: candidates,
            usedLiveAi: false,
            isDemoFallback: true
        )
    }
}
