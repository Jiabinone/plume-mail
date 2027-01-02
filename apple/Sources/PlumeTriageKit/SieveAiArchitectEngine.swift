import Foundation
import PlumeModels

// MARK: - AI Sieve Architect & Auditor Engine

public enum SieveAiArchitectEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = 86_400
    public static let maxDigestChars: Int = 12_000

    private struct CacheEnvelope<T: Codable & Sendable>: Codable, Sendable {
        let storedAtTs: Int64
        let payload: T
    }

    // MARK: - Cache Keys & 24h TTL Envelope

    public static func auditCacheKey(script: String, server: SieveTargetServer, localeCode: String) -> String {
        let lang = SieveAiArchitectL10n.isChineseLocale(localeCode) ? "zh-Hans" : "en"
        let hash = fnv1aHex("\(server.rawValue)|\(lang)|\(boundedScriptDigest(script))")
        return "sieve_ai_audit:\(hash):\(server.rawValue):\(lang)"
    }

    public static func compileCacheKey(prompt: String, server: SieveTargetServer, localeCode: String) -> String {
        let lang = SieveAiArchitectL10n.isChineseLocale(localeCode) ? "zh-Hans" : "en"
        let hash = fnv1aHex("\(server.rawValue)|\(lang)|\(prompt.trimmingCharacters(in: .whitespacesAndNewlines))")
        return "sieve_ai_compile:\(hash):\(server.rawValue):\(lang)"
    }

    public static func handoffCacheKey(
        script: String,
        server: SieveTargetServer,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let lang = SieveAiArchitectL10n.isChineseLocale(localeCode) ? "zh-Hans" : "en"
        let hash = fnv1aHex("\(server.rawValue)|\(targetLanguage.rawValue)|\(lang)|\(boundedScriptDigest(script))")
        return "sieve_ai_handoff:\(hash):\(server.rawValue):\(targetLanguage.rawValue):\(lang)"
    }

    public static func encodeCache<T: Codable & Sendable>(_ payload: T, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> String? {
        guard let data = try? JSONEncoder().encode(CacheEnvelope(storedAtTs: nowTs, payload: payload)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache<T: Codable & Sendable>(
        _ type: T.Type,
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> T? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(CacheEnvelope<T>.self, from: data),
              nowTs - env.storedAtTs <= cacheTTLSeconds else {
            return nil
        }
        return env.payload
    }

    public static func boundedScriptDigest(_ script: String, maxChars: Int = maxDigestChars) -> String {
        let trimmed = script.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > maxChars else { return trimmed }
        return "\(trimmed.prefix(maxChars))\n# [truncated to \(maxChars) chars]"
    }

    // MARK: - Server Capability Matrix

    public static func supportedCapabilities(for server: SieveTargetServer) -> Set<String> {
        switch server {
        case .genericRfc5228:
            ["fileinto", "comparator-i;ascii-casemap", "envelope", "encoded-character"]
        case .fastmail:
            ["fileinto", "imap4flags", "copy", "relational", "comparator-i;ascii-casemap", "reject", "vacation", "envelope", "variables", "subaddress", "body"]
        case .dovecot:
            ["fileinto", "imap4flags", "copy", "relational", "comparator-i;ascii-casemap", "reject", "vacation", "envelope", "variables", "subaddress", "regex", "body", "date"]
        case .protonMail:
            ["fileinto", "imap4flags", "comparator-i;ascii-casemap", "relational", "variables", "extlists", "vnd.proton.expire"]
        case .cyrus:
            ["fileinto", "imap4flags", "copy", "relational", "comparator-i;ascii-casemap", "reject", "vacation", "envelope", "subaddress", "regex"]
        }
    }

    // MARK: - Responses API Prompt Builders

    public static func buildAuditInstruction(script: String, server: SieveTargetServer, localeCode: String) -> String {
        let isZh = SieveAiArchitectL10n.isChineseLocale(localeCode)
        let primaryLang = isZh ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let secondaryLang = isZh ? "English (en)" : "Simplified Chinese (zh-Hans)"
        return """
        You are Plume Mail's RFC 5228 Sieve Logic Auditor and Cross-Server Portability Expert.
        Target server: \(server.displayName) (supported capabilities: \(supportedCapabilities(for: server).sorted().joined(separator: ", "))).
        Write `summary` and finding/rule fields in \(primaryLang), and `secondarySummary` in \(secondaryLang).
        Return STRICT JSON ONLY (no markdown fences) matching:
        {"grade":"A|B|C|D|F","summary":"2-sentence overview","secondarySummary":"translation in \(secondaryLang)","findings":[{"id":"f1","severity":"critical|warning|tip","category":"missing_require|stop_shadowing|redirect_loop|server_capability|case_sensitivity|general","title":"short title","detail":"issue detail","remediationHint":"safe fix"}],"explanations":[{"id":"r1","blockTitle":"Rule name","conditionSummary":"When ...","actionSummary":"Then ...","secondarySummary":"in \(secondaryLang)"}],"rewrittenScript":"Normalized RFC 5228 script or null"}
        Sieve script:
        \(boundedScriptDigest(script))
        """
    }

    public static func buildCompileInstruction(prompt: String, server: SieveTargetServer, localeCode: String) -> String {
        let isZh = SieveAiArchitectL10n.isChineseLocale(localeCode)
        let primaryLang = isZh ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let secondaryLang = isZh ? "English (en)" : "Simplified Chinese (zh-Hans)"
        return """
        You are Plume Mail's RFC 5228 Sieve Bilingual Architect.
        Convert the user's routing policy into a valid, portable RFC 5228 Sieve script for \(server.displayName) (supported: \(supportedCapabilities(for: server).sorted().joined(separator: ", "))).
        Preserve EVERY email address, @domain, quoted folder path, and X-* header from the prompt verbatim.
        Prefer standard `if anyof/allof (...) { fileinto "..."; addflag "\\Flagged"; stop; }` syntax compatible with Plume's SieveRulesParser.
        Write `bilingualSummary` and `annotations` in \(primaryLang), and `secondarySummary` in \(secondaryLang).
        Return STRICT JSON ONLY:
        {"script":"require [...];\\n\\n# Rule: ...","bilingualSummary":"summary","secondarySummary":"translation","annotations":["note 1","note 2"],"capabilities":["fileinto","imap4flags"]}
        User policy:
        \(prompt)
        """
    }

    public static func buildHandoffInstruction(
        script: String,
        server: SieveTargetServer,
        prompt: String,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        """
        Draft a concise, professional IT/mail-admin migration handoff email in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) for deploying this RFC 5228 Sieve script on \(server.displayName).
        Preserve all folder names, email addresses, domains, and Sieve capabilities accurately.
        Return STRICT JSON ONLY: {"subject":"email subject","body":"email body including checklist and Sieve code block"}
        Original intent: \(prompt)
        Sieve script:
        \(boundedScriptDigest(script, maxChars: 6_000))
        """
    }

    public static func buildBackTranslationPrompt(subject: String, body: String, nativeLocaleCode: String) -> String {
        let targetLang = SieveAiArchitectL10n.isChineseLocale(nativeLocaleCode) ? "Simplified Chinese (zh-Hans)" : "English (en)"
        return """
        Translate this IT migration email faithfully back into \(targetLang) for human verification.
        Return STRICT JSON ONLY: {"subject":"translated subject","body":"translated body"}
        Subject: \(subject)
        Body:
        \(body)
        """
    }

    // MARK: - Tolerant JSON & Code-Fence Parsing

    public static func extractJsonObject(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines).dropFirst()
            var bodyLines: [String] = []
            for line in lines {
                if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { break }
                bodyLines.append(line)
            }
            text = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end {
            return String(text[start...end])
        }
        return text
    }

    public static func extractSieveCodeFence(from raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let fenceStart = trimmed.range(of: "```") else { return trimmed }
        let afterStart = trimmed[fenceStart.upperBound...]
        guard let lineEnd = afterStart.firstIndex(of: "\n") else { return trimmed }
        let rest = afterStart[afterStart.index(after: lineEnd)...]
        if let fenceEnd = rest.range(of: "```") {
            return String(rest[..<fenceEnd.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return String(rest).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func parseAuditResponse(
        _ rawText: String,
        script: String,
        server: SieveTargetServer,
        localeCode: String
    ) -> SieveAiAuditReport? {
        guard let data = extractJsonObject(from: rawText).data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let staticReport = heuristicAudit(script: script, server: server, localeCode: localeCode)
        let grade = SieveAiHealthGrade(rawValue: (dict["grade"] as? String ?? "").uppercased()) ?? staticReport.grade
        let summary = nonEmpty(dict["summary"] as? String) ?? staticReport.summary
        let secondary = nonEmpty(dict["secondarySummary"] as? String) ?? staticReport.secondarySummary

        var findings: [SieveAiAuditFinding] = []
        for (idx, item) in (dict["findings"] as? [[String: Any]] ?? []).enumerated() {
            guard let title = nonEmpty(item["title"] as? String),
                  let detail = nonEmpty(item["detail"] as? String) else { continue }
            findings.append(SieveAiAuditFinding(
                id: nonEmpty(item["id"] as? String) ?? "ai-f-\(idx)",
                severity: SieveAiRiskSeverity(rawValue: (item["severity"] as? String ?? "").lowercased()) ?? .warning,
                category: SieveAiFindingCategory(rawValue: (item["category"] as? String ?? "").lowercased()) ?? .general,
                title: title,
                detail: detail,
                remediationHint: nonEmpty(item["remediationHint"] as? String) ?? ""
            ))
        }
        let existingCats = Set(findings.map(\.category))
        for sf in staticReport.findings where !existingCats.contains(sf.category) {
            findings.append(sf)
        }

        var explanations: [SieveAiRuleExplanation] = []
        for (idx, item) in (dict["explanations"] as? [[String: Any]] ?? []).enumerated() {
            guard let block = nonEmpty(item["blockTitle"] as? String) else { continue }
            explanations.append(SieveAiRuleExplanation(
                id: nonEmpty(item["id"] as? String) ?? "ai-r-\(idx)",
                blockTitle: block,
                conditionSummary: nonEmpty(item["conditionSummary"] as? String) ?? "",
                actionSummary: nonEmpty(item["actionSummary"] as? String) ?? "",
                secondarySummary: nonEmpty(item["secondarySummary"] as? String)
            ))
        }
        if explanations.isEmpty { explanations = staticReport.explanations }

        let rewritten = nonEmpty(dict["rewrittenScript"] as? String).map { extractSieveCodeFence(from: $0) }
            ?? staticReport.rewrittenScript

        return SieveAiAuditReport(
            grade: grade,
            server: server,
            summary: summary,
            secondarySummary: secondary,
            findings: findings,
            explanations: explanations,
            rewrittenScript: rewritten,
            outputLanguage: SieveAiArchitectL10n.isChineseLocale(localeCode) ? "zh-Hans" : "en",
            isHeuristicFallback: false
        )
    }

    public static func parseCompileResponse(
        _ rawText: String,
        prompt: String,
        server: SieveTargetServer,
        localeCode: String
    ) -> SieveAiGeneratedProposal? {
        guard let data = extractJsonObject(from: rawText).data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scriptRaw = nonEmpty(dict["script"] as? String) else {
            return nil
        }

        let cleanScript = extractSieveCodeFence(from: scriptRaw)
        let fallback = heuristicCompile(prompt: prompt, server: server, localeCode: localeCode)
        let caps = (dict["capabilities"] as? [String])?.filter { !$0.isEmpty } ?? extractDeclaredCapabilities(from: cleanScript)
        let annotations = (dict["annotations"] as? [String])?.filter { !$0.isEmpty } ?? fallback.annotations

        return SieveAiGeneratedProposal(
            prompt: prompt,
            server: server,
            script: cleanScript,
            bilingualSummary: nonEmpty(dict["bilingualSummary"] as? String) ?? fallback.bilingualSummary,
            secondarySummary: nonEmpty(dict["secondarySummary"] as? String) ?? fallback.secondarySummary,
            annotations: annotations,
            capabilities: caps,
            isHeuristicFallback: false
        )
    }

    public static func parseHandoffResponse(
        _ rawText: String,
        targetLanguage: TranslationTargetLanguage,
        script: String,
        server: SieveTargetServer,
        prompt: String,
        localeCode: String
    ) -> SieveAiHandoffDraft? {
        guard let data = extractJsonObject(from: rawText).data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let subject = nonEmpty(dict["subject"] as? String),
              let body = nonEmpty(dict["body"] as? String) else {
            return nil
        }
        let fallback = heuristicHandoffDraft(script: script, server: server, prompt: prompt, targetLanguage: targetLanguage, localeCode: localeCode)
        return SieveAiHandoffDraft(
            targetLanguage: targetLanguage,
            subject: subject,
            body: body,
            backTranslationSubject: fallback.backTranslationSubject,
            backTranslationBody: fallback.backTranslationBody,
            isHeuristicFallback: false
        )
    }

    public static func parseBackTranslationResponse(_ rawText: String) -> (subject: String, body: String)? {
        guard let data = extractJsonObject(from: rawText).data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let subject = nonEmpty(dict["subject"] as? String),
              let body = nonEmpty(dict["body"] as? String) else {
            return nil
        }
        return (subject, body)
    }

    // MARK: - Deterministic Identifier & Mailbox Fact Guard

    public static func verifyIdentifierPreservation(prompt: String, script: String) -> SieveAiFactGuardReport {
        var seenKeys: Set<String> = []
        var items: [SieveAiFactGuardItem] = []
        let loweredScript = script.lowercased()

        func appendToken(_ raw: String, kind: SieveAiFactGuardKind) {
            let trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"'“”「」(),;"))
            guard trimmed.count >= 2, seenKeys.insert("\(kind.rawValue):\(trimmed.lowercased())").inserted else { return }
            items.append(SieveAiFactGuardItem(token: trimmed, kind: kind, isPreserved: loweredScript.contains(trimmed.lowercased())))
        }

        for m in regexMatches(in: prompt, pattern: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#) { appendToken(m, kind: .email) }
        for m in regexMatches(in: prompt, pattern: #"(?<![A-Za-z0-9._%+\-])@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#) { appendToken(m, kind: .domain) }
        for m in regexMatches(in: prompt, pattern: #"\b(?:X-[A-Za-z0-9\-]+|List-Unsubscribe)\b"#) { appendToken(m, kind: .header) }
        for m in regexMatches(in: prompt, pattern: #"\"([^\"]+)\"|“([^”]+)”|「([^」]+)」"#) {
            let clean = m.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”「」"))
            let l = clean.lowercased()
            let isFolder = clean.contains("/") || l.contains("inbox") || l.contains("archive") || l.contains("finance")
                || l.contains("vip") || l.contains("security") || l.contains("newsletter")
            appendToken(clean, kind: isFolder ? .folder : .keyword)
        }
        return SieveAiFactGuardReport(items: items)
    }

    // MARK: - Deterministic Static Audit & --demo Fixtures

    public static func demoAuditReport(script: String, server: SieveTargetServer, localeCode: String) -> SieveAiAuditReport {
        let r = heuristicAudit(script: script, server: server, localeCode: localeCode)
        return SieveAiAuditReport(
            grade: r.grade, server: server, summary: r.summary, secondarySummary: r.secondarySummary,
            findings: r.findings, explanations: r.explanations, rewrittenScript: r.rewrittenScript,
            outputLanguage: r.outputLanguage, isHeuristicFallback: false, fromCache: false, generatedAtTs: r.generatedAtTs
        )
    }

    public static func heuristicAudit(script: String, server: SieveTargetServer, localeCode: String) -> SieveAiAuditReport {
        let isZh = SieveAiArchitectL10n.isChineseLocale(localeCode)
        let declared = extractDeclaredCapabilities(from: script)
        let declaredSet = Set(declared)
        let usedCaps = detectUsedCapabilities(in: script)
        let supported = supportedCapabilities(for: server)
        var findings: [SieveAiAuditFinding] = []

        let missingRequires = usedCaps.subtracting(declaredSet).sorted()
        if !missingRequires.isEmpty {
            let joined = missingRequires.joined(separator: ", ")
            findings.append(SieveAiAuditFinding(
                id: "static-missing-require", severity: .critical, category: .missingRequire,
                title: isZh ? "缺少 require 扩展声明" : "Missing `require` Capability Declaration",
                detail: isZh ? "脚本使用了扩展（\(joined)），但顶部 `require [...]` 未声明。" : "Script uses (\(joined)) without declaring them in `require [...]`.",
                remediationHint: isZh ? "点击下方按钮即可自动补全规范的 `require [...]` 头部。" : "Load the cleaned script below to inject a canonical `require [...]` header."
            ))
        }

        let unsupported = declaredSet.union(usedCaps).subtracting(supported).sorted()
        if !unsupported.isEmpty {
            let joined = unsupported.joined(separator: ", ")
            findings.append(SieveAiAuditFinding(
                id: "static-server-cap", severity: .warning, category: .serverCapability,
                title: isZh ? "\(server.displayName) 不支持的扩展" : "Unsupported on \(server.displayName)",
                detail: isZh ? "目标服务器 \(server.displayName) 可能不支持扩展：\(joined)。" : "Target server \(server.displayName) does not standardly support: \(joined).",
                remediationHint: isZh ? "建议移除不兼容扩展或切换至 Dovecot / Fastmail 方言。" : "Remove unsupported extensions or switch server dialect."
            ))
        }

        let blocks = extractRuleBlocks(from: script)
        if blocks.count >= 2, let idx = (0..<(blocks.count - 1)).first(where: { blocks[$0].body.lowercased().contains("stop") }) {
            findings.append(SieveAiAuditFinding(
                id: "static-stop-shadow-\(idx)", severity: .warning, category: .stopShadowing,
                title: isZh ? "早期 `stop;` 可能遮蔽后续规则" : "Early `stop;` May Shadow Downstream Rules",
                detail: isZh ? "规则「\(blocks[idx].title)」包含 `stop;`，会跳过后续 \(blocks.count - idx - 1) 条规则。" : "Block \"\(blocks[idx].title)\" uses `stop;`, skipping \(blocks.count - idx - 1) downstream rule(s).",
                remediationHint: isZh ? "确认高优规则排在最前，或移除非排他规则的 `stop;`。" : "Keep narrow rules first or remove `stop;` for additive tagging."
            ))
        }

        if script.lowercased().contains("redirect") && !script.lowercased().contains("x-loop") && !script.lowercased().contains("auto-submitted") {
            findings.append(SieveAiAuditFinding(
                id: "static-redirect-loop", severity: server == .protonMail ? .critical : .warning, category: .redirectLoop,
                title: isZh ? "检测到 `redirect` 转发环路风险" : "Potential `redirect` Forwarding Loop",
                detail: isZh ? "使用 `redirect` 但缺少防环路头检查，且部分服务禁用转发。" : "`redirect` lacks an anti-loop header guard and is blocked on Proton Mail.",
                remediationHint: isZh ? "优先使用 `fileinto` 归档或增加 `X-Loop` 防护。" : "Prefer `fileinto` or add an `X-Loop` guard."
            ))
        }

        if (script.contains(":is") || script.contains(":contains")) && !declaredSet.contains("comparator-i;ascii-casemap") {
            findings.append(SieveAiAuditFinding(
                id: "static-case-tip", severity: .tip, category: .caseSensitivity,
                title: isZh ? "建议显式声明大小写不敏感比较器" : "Declare Case-Insensitive Comparator",
                detail: isZh ? "显式声明 `comparator-i;ascii-casemap` 可确保跨服大小写匹配一致。" : "Declaring `comparator-i;ascii-casemap` ensures consistent case-insensitive matching.",
                remediationHint: isZh ? "在顶部 `require` 中保留该比较器。" : "Include `comparator-i;ascii-casemap` in `require`."
            ))
        }

        let explanations = blocks.enumerated().map { idx, block in
            let condEn = summarizeBlockConditions(block.condition, isZh: false)
            let actEn = summarizeBlockActions(block.body, isZh: false)
            let condZh = summarizeBlockConditions(block.condition, isZh: true)
            let actZh = summarizeBlockActions(block.body, isZh: true)
            return SieveAiRuleExplanation(
                id: "rule-\(idx)", blockTitle: block.title,
                conditionSummary: isZh ? condZh : condEn, actionSummary: isZh ? actZh : actEn,
                secondarySummary: isZh ? "\(condEn) → \(actEn)" : "\(condZh) → \(actZh)"
            )
        }

        let hasCritical = findings.contains { $0.severity == .critical }
        let warnCount = findings.filter { $0.severity == .warning }.count
        let grade: SieveAiHealthGrade = hasCritical ? .d : (warnCount >= 2 ? .c : (warnCount == 1 ? .b : .a))
        let summaryEn = "Audited \(blocks.count) Sieve block(s) for \(server.displayName): \(findings.count) finding(s) (\(declared.isEmpty ? "no explicit require" : declared.joined(separator: ", ")))."
        let summaryZh = "已针对 \(server.displayName) 完成 \(blocks.count) 个规则块审计：发现 \(findings.count) 项提示（声明扩展：\(declared.isEmpty ? "无" : declared.joined(separator: "、"))）。"
        let rewritten = (!missingRequires.isEmpty || !unsupported.isEmpty)
            ? rebuildScriptWithNormalizedRequire(script: script, capabilities: declaredSet.union(usedCaps).intersection(supported).sorted())
            : nil

        return SieveAiAuditReport(
            grade: grade, server: server, summary: isZh ? summaryZh : summaryEn,
            secondarySummary: isZh ? summaryEn : summaryZh, findings: findings, explanations: explanations,
            rewrittenScript: rewritten, outputLanguage: isZh ? "zh-Hans" : "en", isHeuristicFallback: true
        )
    }

    // MARK: - Deterministic Compiler & --demo Proposals

    public static func demoCompileProposal(prompt: String, server: SieveTargetServer, localeCode: String) -> SieveAiGeneratedProposal {
        let base = heuristicCompile(prompt: prompt, server: server, localeCode: localeCode)
        return SieveAiGeneratedProposal(
            prompt: base.prompt, server: base.server, script: base.script,
            bilingualSummary: base.bilingualSummary, secondarySummary: base.secondarySummary,
            annotations: base.annotations, capabilities: base.capabilities,
            isHeuristicFallback: false, fromCache: false, generatedAtTs: base.generatedAtTs
        )
    }

    public static func heuristicCompile(prompt: String, server: SieveTargetServer, localeCode: String) -> SieveAiGeneratedProposal {
        let isZh = SieveAiArchitectL10n.isChineseLocale(localeCode)
        let lowered = prompt.lowercased()
        let supported = supportedCapabilities(for: server)
        let emails = regexMatches(in: prompt, pattern: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#)
        let domains = regexMatches(in: prompt, pattern: #"(?<![A-Za-z0-9._%+\-])@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#)
        let headers = regexMatches(in: prompt, pattern: #"\b(?:X-[A-Za-z0-9\-]+|List-Unsubscribe)\b"#)
        let quoted = regexMatches(in: prompt, pattern: #"\"([^\"]+)\"|“([^”]+)”|「([^」]+)」"#)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”「」")) }

        var folder = "Inbox/Filtered"
        var keywords: [String] = []
        for token in quoted {
            let l = token.lowercased()
            if token.contains("/") || l == "archive" || l.contains("finance") || l.contains("vip") || l.contains("security") || l.contains("newsletter") {
                folder = token
            } else {
                keywords.append(token)
            }
        }
        if folder == "Inbox/Filtered" {
            if lowered.contains("invoice") || lowered.contains("发票") || lowered.contains("請求書") { folder = "Finance/Invoices" }
            else if lowered.contains("vip") || lowered.contains("urgent") || lowered.contains("加急") { folder = "VIP/Escalations" }
            else if lowered.contains("newsletter") || lowered.contains("digest") || lowered.contains("周刊") { folder = "Newsletters/Digest" }
            else if lowered.contains("security") || lowered.contains("2fa") || lowered.contains("安全") { folder = "Security/Alerts" }
        }
        if keywords.isEmpty {
            if lowered.contains("invoice") || lowered.contains("发票") { keywords = ["Invoice", "Receipt", "請求書", "发票"] }
            else if lowered.contains("urgent") || lowered.contains("加急") { keywords = ["Urgent", "緊急", "加急"] }
            else if lowered.contains("newsletter") || lowered.contains("digest") { keywords = ["Newsletter", "Weekly Digest"] }
            else if lowered.contains("2fa") || lowered.contains("security") { keywords = ["2FA", "Login Alert"] }
            else { keywords = ["Important"] }
        }

        var testClauses: [String] = []
        for email in emails { testClauses.append("address :is \"From\" \"\(SieveRulesEngine.escapeQuotedString(email))\"") }
        for dom in domains { testClauses.append("address :domain :is \"From\" \"\(SieveRulesEngine.escapeQuotedString(String(dom.dropFirst())))\"") }
        for hdr in headers {
            testClauses.append(hdr.lowercased() == "list-unsubscribe" ? "exists \"List-Unsubscribe\"" : "header :contains \"\(SieveRulesEngine.escapeQuotedString(hdr))\" \"\"")
        }
        for kw in keywords { testClauses.append("header :contains \"Subject\" \"\(SieveRulesEngine.escapeQuotedString(kw))\"") }
        if testClauses.isEmpty { testClauses.append("header :contains \"Subject\" \"Notice\"") }

        let wantStar = lowered.contains("star") || lowered.contains("flag") || lowered.contains("星")
        let wantRead = lowered.contains("read") || lowered.contains("已读")
        let wantKeepCopy = lowered.contains("copy") || lowered.contains("keep") || lowered.contains("保留副本")
        let wantStop = lowered.contains("stop") || lowered.contains("停止") || !wantKeepCopy

        var actions: [String] = []
        var caps: [String] = ["fileinto"]
        if (wantStar || wantRead) && supported.contains("imap4flags") {
            caps.append("imap4flags")
            if wantStar { actions.append("    addflag \"\\\\Flagged\";") }
            if wantRead { actions.append("    addflag \"\\\\Seen\";") }
        }
        if wantKeepCopy && supported.contains("copy") {
            caps.append("copy")
            actions.append("    fileinto :copy \"\(SieveRulesEngine.escapeQuotedString(folder))\";")
            actions.append("    keep;")
        } else {
            actions.append("    fileinto \"\(SieveRulesEngine.escapeQuotedString(folder))\";")
            if wantKeepCopy { actions.append("    keep;") }
        }
        if wantStop { actions.append("    stop;") }

        let ruleName = folder.components(separatedBy: "/").last ?? "AI Sieve Rule"
        let condBlock = testClauses.count == 1 ? testClauses[0] : "anyof (\n    \(testClauses.joined(separator: ",\n    "))\n)"
        let reqCaps = caps.filter { supported.contains($0) }
        let reqLine = reqCaps.isEmpty ? "" : "require [\(reqCaps.map { "\"\($0)\"" }.joined(separator: ", "))];\n\n"
        let script = "# Plume AI Sieve Architect — Target: \(server.displayName)\n\(reqLine)# Rule: \(ruleName)\nif \(condBlock) {\n\(actions.joined(separator: "\n"))\n}"

        let summaryEn = "Compiled portable \(server.displayName) Sieve rule \"\(ruleName)\" routing matching mail to \"\(folder)\" with \(testClauses.count) condition(s)."
        let summaryZh = "已针对 \(server.displayName) 编译生成「\(ruleName)」Sieve 规则，包含 \(testClauses.count) 个匹配条件并投递至「\(folder)」。"
        let annotations = isZh
            ? ["顶部 `require` 仅声明 \(server.displayName) 支持扩展：\(reqCaps.joined(separator: ", "))。", "使用 `anyof (...)` 聚合多语种关键词、发件域与邮件头。", wantStop ? "末尾 `stop;` 防止命中后被后续通用规则覆盖。" : "保留 `keep;` 在收件箱与目标文件夹双份留存。"]
            : ["Header `require` declares \(server.displayName)-supported extensions: \(reqCaps.joined(separator: ", ")).", "`anyof (...)` safely combines multilingual subjects, sender domains, and headers.", wantStop ? "Ends with `stop;` to prevent downstream override." : "Includes `keep;` to retain a copy in Inbox."]

        return SieveAiGeneratedProposal(
            prompt: prompt, server: server, script: script,
            bilingualSummary: isZh ? summaryZh : summaryEn, secondarySummary: isZh ? summaryEn : summaryZh,
            annotations: annotations, capabilities: reqCaps, isHeuristicFallback: true
        )
    }

    // MARK: - 7-Language Admin Handoff & Back-Translation

    public static func demoHandoffDraft(
        script: String,
        server: SieveTargetServer,
        prompt: String,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> SieveAiHandoffDraft {
        let b = heuristicHandoffDraft(script: script, server: server, prompt: prompt, targetLanguage: targetLanguage, localeCode: localeCode)
        return SieveAiHandoffDraft(
            targetLanguage: b.targetLanguage, subject: b.subject, body: b.body,
            backTranslationSubject: b.backTranslationSubject, backTranslationBody: b.backTranslationBody,
            isHeuristicFallback: false, fromCache: false, generatedAtTs: b.generatedAtTs
        )
    }

    public static func heuristicHandoffDraft(
        script: String,
        server: SieveTargetServer,
        prompt: String,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> SieveAiHandoffDraft {
        let caps = extractDeclaredCapabilities(from: script).joined(separator: ", ")
        let capDisplay = caps.isEmpty ? "core RFC 5228" : caps
        let isZhUi = SieveAiArchitectL10n.isChineseLocale(localeCode)
        let tpl = handoffTemplate(for: targetLanguage)
        let subject = String(format: tpl.subjectFmt, server.displayName)
        let body = """
        \(tpl.greeting)

        \(String(format: tpl.introFmt, server.displayName))
        • \(tpl.capLabel): \(capDisplay)
        • \(tpl.intentLabel): \(prompt)

        \(tpl.checklist)

        ```sieve
        \(script)
        ```

        \(tpl.signOff)
        """
        let backSub = isZhUi
            ? "【回译核验】请求在 \(server.displayName) 部署 RFC 5228 Sieve 过滤脚本"
            : "[Back-Translation] Request to Deploy RFC 5228 Sieve Script (\(server.displayName))"
        let backBody = isZhUi
            ? "（回译确认）请管理员在 \(server.displayName) 上线该 Sieve 脚本；声明扩展为 \(capDisplay)，业务目标：\(prompt)，并附完整脚本代码块供上线前校验。"
            : "(Verified Back-Translation) Asks the mail admin to deploy this Sieve script on \(server.displayName) using capabilities [\(capDisplay)], summarizes the routing intent, and includes the full Sieve block for pre-activation check."

        return SieveAiHandoffDraft(
            targetLanguage: targetLanguage, subject: subject, body: body,
            backTranslationSubject: backSub, backTranslationBody: backBody, isHeuristicFallback: true
        )
    }

    private struct HandoffTemplate {
        let subjectFmt: String, greeting: String, introFmt: String
        let capLabel: String, intentLabel: String, checklist: String, signOff: String
    }

    private static func handoffTemplate(for lang: TranslationTargetLanguage) -> HandoffTemplate {
        switch lang {
        case .zhHans:
            HandoffTemplate(subjectFmt: "【邮件系统迁移】请求部署 RFC 5228 Sieve 过滤脚本（%@）", greeting: "您好，", introFmt: "请协助在 %@ 邮件服务器上部署以下 RFC 5228 Sieve 过滤规则脚本。", capLabel: "所需扩展", intentLabel: "业务目标", checklist: "请确认目标文件夹已创建并在上线前完成语法校验：", signOff: "谢谢！")
        case .en:
            HandoffTemplate(subjectFmt: "[Mail Migration] Request to Deploy RFC 5228 Sieve Script (%@)", greeting: "Hi Mail Admin Team,", introFmt: "Please deploy the following RFC 5228 Sieve filter script on our %@ server.", capLabel: "Required capabilities", intentLabel: "Routing intent", checklist: "Please verify folder paths exist before activating:", signOff: "Best regards,")
        case .ja:
            HandoffTemplate(subjectFmt: "【メール移行依頼】RFC 5228 Sieve フィルタ設定の適用（%@）", greeting: "メールサーバー管理者各位", introFmt: "%@ 環境へ以下の RFC 5228 Sieve スクリプトの適用をお願いいたします。", capLabel: "必要な拡張機能", intentLabel: "振り分け要件", checklist: "適用前に対象フォルダの作成および構文チェックをお願いいたします：", signOff: "よろしくお願いいたします。")
        case .ko:
            HandoffTemplate(subjectFmt: "[메일 마이그레이션] RFC 5228 Sieve 필터 스크립트 배포 요청 (%@)", greeting: "메일 시스템 관리자님께,", introFmt: "%@ 서버에 아래 RFC 5228 Sieve 필터 스크립트 적용을 요청드립니다.", capLabel: "필요 확장 기능", intentLabel: "라우팅 목적", checklist: "활성화 전 대상 폴더 존재 여부와 구문 검증을 부탁드립니다:", signOff: "감사합니다.")
        case .fr:
            HandoffTemplate(subjectFmt: "[Migration Messagerie] Déploiement d'un script Sieve RFC 5228 (%@)", greeting: "Bonjour l'équipe messagerie,", introFmt: "Merci de bien vouloir déployer le script Sieve RFC 5228 ci-dessous sur %@.", capLabel: "Extensions requises", intentLabel: "Objectif de routage", checklist: "Merci de vérifier l'existence des dossiers cibles avant activation :", signOff: "Cordialement,")
        case .de:
            HandoffTemplate(subjectFmt: "[Mail-Migration] Bereitstellung eines RFC 5228 Sieve-Skripts (%@)", greeting: "Hallo Mail-Admin-Team,", introFmt: "bitte aktivieren Sie das folgende RFC 5228 Sieve-Filterskript auf %@.", capLabel: "Erforderliche Erweiterungen", intentLabel: "Routing-Ziel", checklist: "Bitte prüfen Sie vor der Aktivierung, ob die Zielordner vorhanden sind:", signOff: "Vielen Dank!")
        case .es:
            HandoffTemplate(subjectFmt: "[Migración de Correo] Solicitud de despliegue Sieve RFC 5228 (%@)", greeting: "Hola equipo de administración de correo,", introFmt: "Por favor, desplieguen el siguiente script Sieve RFC 5228 en nuestro servidor %@.", capLabel: "Extensiones requeridas", intentLabel: "Objetivo de enrutamiento", checklist: "Por favor verifiquen que las carpetas de destino existan antes de activarlo:", signOff: "Saludos cordiales,")
        }
    }

    // MARK: - Private Sieve Inspection Helpers

    private struct RawRuleBlock { let title, condition, body: String }

    private static func extractDeclaredCapabilities(from script: String) -> [String] {
        guard let range = script.range(of: #"require\s+(\[[^\]]*\]|\"[^\"]+\")\s*;"#, options: .regularExpression) else { return [] }
        return regexMatches(in: String(script[range]), pattern: #"\"([^\"]+)\""#)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
    }

    private static func detectUsedCapabilities(in script: String) -> Set<String> {
        let lower = script.lowercased()
        var caps: Set<String> = []
        if lower.contains("fileinto") { caps.insert("fileinto") }
        if lower.contains("addflag") || lower.contains("setflag") || lower.contains("removeflag") { caps.insert("imap4flags") }
        if lower.contains(":copy") { caps.insert("copy") }
        if lower.contains("vacation") { caps.insert("vacation") }
        if lower.contains("reject") { caps.insert("reject") }
        if lower.contains(":count") || lower.contains(":value") { caps.insert("relational") }
        return caps
    }

    private struct SieveLexerState {
        var inBlockComment = false, inQuotedString = false, inTextLiteral = false
        var isNormalCode: Bool { !inBlockComment && !inQuotedString && !inTextLiteral }
    }

    private static func scanSieveLine(
        _ line: String,
        state: inout SieveLexerState,
        onBrace: (_ charIndex: String.Index, _ isOpen: Bool) -> Void
    ) {
        if state.inTextLiteral {
            if line.trimmingCharacters(in: CharacterSet(charactersIn: "\r")) == "." { state.inTextLiteral = false }
            return
        }
        var idx = line.startIndex
        while idx < line.endIndex {
            let ch = line[idx]
            let nextIdx = line.index(after: idx)
            if state.inBlockComment {
                if ch == "*", nextIdx < line.endIndex, line[nextIdx] == "/" {
                    state.inBlockComment = false
                    idx = line.index(after: nextIdx)
                } else { idx = nextIdx }
                continue
            }
            if state.inQuotedString {
                if ch == "\\", nextIdx < line.endIndex { idx = line.index(after: nextIdx) }
                else if ch == "\"" { state.inQuotedString = false; idx = nextIdx }
                else { idx = nextIdx }
                continue
            }
            if ch == "#" { break }
            if ch == "/", nextIdx < line.endIndex, line[nextIdx] == "*" {
                state.inBlockComment = true
                idx = line.index(after: nextIdx)
                continue
            }
            if ch == "\"" { state.inQuotedString = true; idx = nextIdx; continue }
            if isSieveTextLiteralToken(in: line, at: idx) { state.inTextLiteral = true; break }
            if ch == "{" { onBrace(idx, true) } else if ch == "}" { onBrace(idx, false) }
            idx = nextIdx
        }
    }

    private static func isSieveTextLiteralToken(in line: String, at idx: String.Index) -> Bool {
        if idx > line.startIndex {
            let prev = line[line.index(before: idx)]
            if prev.isLetter || prev.isNumber || prev == "_" { return false }
        }
        guard let endIdx = line.index(idx, offsetBy: 5, limitedBy: line.endIndex),
              line[idx..<endIdx].lowercased() == "text:" else { return false }
        let trailing = line[endIdx...].trimmingCharacters(in: .whitespacesAndNewlines)
        return trailing.isEmpty || trailing.hasPrefix("#")
    }

    private static func extractRuleBlocks(from script: String) -> [RawRuleBlock] {
        let lines = script.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").components(separatedBy: "\n")
        var blocks: [RawRuleBlock] = []
        var pendingComment: String?
        var lexer = SieveLexerState()
        var idx = 0

        while idx < lines.count {
            let line = lines[idx]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let lower = trimmed.lowercased()
            if lexer.isNormalCode, trimmed.hasPrefix("#") {
                let note = trimmed.dropFirst().trimmingCharacters(in: .whitespaces)
                if !note.isEmpty && !note.lowercased().hasPrefix("plume") { pendingComment = note }
                idx += 1
                continue
            }
            if lexer.isNormalCode, lower.hasPrefix("if ") || lower.hasPrefix("if(") || lower.hasPrefix("elsif ") || lower.hasPrefix("elsif(") {
                var depth = 0, seenBrace = false, collected: [String] = []
                var firstBrace: (lineOffset: Int, charIndex: String.Index)?
                while idx < lines.count {
                    let blockLine = lines[idx]
                    let offset = collected.count
                    collected.append(blockLine)
                    scanSieveLine(blockLine, state: &lexer) { charIdx, isOpen in
                        if isOpen {
                            if !seenBrace { firstBrace = (offset, charIdx) }
                            depth += 1; seenBrace = true
                        } else { depth -= 1 }
                    }
                    idx += 1
                    if seenBrace && depth <= 0 { break }
                }
                let cond: String
                let body: String
                if let (braceLine, braceIndex) = firstBrace {
                    cond = (collected[0..<braceLine] + [String(collected[braceLine][..<braceIndex])]).joined(separator: "\n")
                    let afterBrace = collected[braceLine].index(after: braceIndex)
                    body = ([String(collected[braceLine][afterBrace...])] + collected[(braceLine + 1)...]).joined(separator: "\n")
                } else {
                    cond = trimmed; body = ""
                }
                blocks.append(RawRuleBlock(title: pendingComment ?? "Rule #\(blocks.count + 1)", condition: cond, body: body))
                pendingComment = nil
                continue
            }
            scanSieveLine(line, state: &lexer) { _, _ in }
            idx += 1
        }
        return blocks
    }

    private static func summarizeBlockConditions(_ cond: String, isZh: Bool) -> String {
        let clean = regexMatches(in: cond, pattern: #"\"([^\"]+)\""#)
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"")) }
            .prefix(4).joined(separator: ", ")
        guard !clean.isEmpty else { return isZh ? "当满足预设邮件条件时" : "When message matches condition" }
        return isZh ? "当发件人或主题匹配：\(clean)" : "When sender/header matches: \(clean)"
    }

    private static func summarizeBlockActions(_ body: String, isZh: Bool) -> String {
        let lower = body.lowercased()
        var parts: [String] = []
        if let folderMatch = regexMatches(in: body, pattern: #"fileinto(?:\s+:copy)?\s+\"([^\"]+)\""#).first {
            let folder = regexMatches(in: folderMatch, pattern: #"\"([^\"]+)\""#).first?
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"")) ?? "Folder"
            parts.append(isZh ? "归档至「\(folder)」" : "File into \"\(folder)\"")
        }
        if lower.contains("\\flagged") { parts.append(isZh ? "加星标" : "Flag / Star") }
        if lower.contains("\\seen") { parts.append(isZh ? "标为已读" : "Mark Read") }
        if lower.contains("redirect") { parts.append(isZh ? "转发邮件" : "Redirect") }
        if lower.contains("keep") { parts.append(isZh ? "保留收件箱副本" : "Keep copy") }
        if lower.contains("stop") { parts.append(isZh ? "停止后续规则" : "Stop processing") }
        return parts.isEmpty ? (isZh ? "执行 Sieve 动作" : "Execute Sieve action") : parts.joined(separator: isZh ? "、" : ", ")
    }

    private static func rebuildScriptWithNormalizedRequire(script: String, capabilities: [String]) -> String {
        let stripped = script.replacingOccurrences(
            of: #"(?m)^require\s+(?:\[[^\]]*\]|\"[^\"]+\")\s*;\s*\n?"#, with: "", options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !capabilities.isEmpty else { return stripped }
        return "require [\(capabilities.map { "\"\($0)\"" }.joined(separator: ", "))];\n\n\(stripped)"
    }

    private static func regexMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap { Range($0.range, in: text).map { String(text[$0]) } }
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func fnv1aHex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in input.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        return String(format: "%016llx", hash)
    }
}
