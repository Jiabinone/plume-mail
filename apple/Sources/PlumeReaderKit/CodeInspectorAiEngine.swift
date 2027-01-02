import Foundation
import PlumeModels

/// Pure-Foundation AI forensic engine for `CodeInspectorSheetView`:
/// compact block digest builder, secret exposure scanner, FNV-1a cache keys,
/// technical identifier guard, Responses API prompts, resilient JSON parser,
/// Markdown incident brief exporter, and rich `--demo` bilingual fixtures.
public enum CodeInspectorAiEngine: Sendable {
    public static let maxDigestLines = 90
    public static let maxDigestChars = 6_500
    public static let maxGlossaryEntries = 14

    // MARK: - Hashing & SQLite KV Cache Keys

    public static func fnv1a64(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        let prime: UInt64 = 0x100000001b3
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        block: ExtractedCodeBlock,
        subject: String,
        targetLanguage: TranslationTargetLanguage,
        audience: CodeAiAudience,
        glossaryFingerprint: String
    ) -> String {
        let fp = fnv1a64("\(block.kind.rawValue)|\(subject)|\(block.rawContent)")
        let gfp = glossaryFingerprint.isEmpty ? "none" : glossaryFingerprint
        return "code_ai_debug:\(fp):\(targetLanguage.rawValue):\(audience.rawValue):\(gfp)"
    }

    public static func encodeCache(_ envelope: CodeAiCacheEnvelope) -> String? {
        let report = envelope.report
        guard !report.isDemoFallback, !report.isHeuristicFallback,
              let data = try? JSONEncoder().encode(envelope) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache(
        _ json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> CodeAiDiagnosisReport? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(CodeAiCacheEnvelope.self, from: data),
              env.isValid(nowTs: nowTs),
              !env.report.isDemoFallback,
              !env.report.isHeuristicFallback else {
            return nil
        }
        var report = env.report
        report.isFromCache = true
        return report
    }

    // MARK: - Glossary Injection

    @MainActor
    public static func activeGlossaryEntries(
        matching block: ExtractedCodeBlock,
        subject: String,
        isDemo: Bool,
        localeCode: String,
        limit: Int = maxGlossaryEntries
    ) -> (entries: [TranslationGlossaryEntry], fingerprint: String) {
        let store = TranslationGlossaryStore.shared
        store.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let corpus = "\(subject)\n\(block.title)\n\(block.rawContent)".lowercased()
        var matched: [TranslationGlossaryEntry] = []
        var seen = Set<String>()
        for entry in store.enabledEntries {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, seen.insert(src.lowercased()).inserted else { continue }
            if corpus.contains(src.lowercased()) {
                matched.append(entry)
                if matched.count >= limit { break }
            }
        }
        return (matched, store.glossaryFingerprint)
    }

    public static func buildGlossaryConstraintBlock(entries: [TranslationGlossaryEntry]) -> String {
        let rules = entries.prefix(maxGlossaryEntries).compactMap { entry -> String? in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            if entry.preserveOriginal {
                return "- Keep \"\(src)\" verbatim."
            }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return tgt.isEmpty ? nil : "- Translate \"\(src)\" as \"\(tgt)\"."
        }
        guard !rules.isEmpty else { return "" }
        return "Terminology constraints:\n" + rules.joined(separator: "\n")
    }

    // MARK: - Compact Block Digest & Secret Exposure Scanner

    /// Preserves lines around `block.errorLineIndices` plus leading/trailing context
    /// with 1-based line numbers (`L12: ...`) while staying bounded for fast AI inference.
    public static func buildCompactBlockDigest(
        _ block: ExtractedCodeBlock,
        maxLines: Int = maxDigestLines,
        maxChars: Int = maxDigestChars
    ) -> String {
        let lines = CodeInspectorEngine.splitLines(block.rawContent)
        guard !lines.isEmpty else { return "" }

        var selected = Set<Int>()
        for i in 0..<min(18, lines.count) { selected.insert(i) }
        for errIdx in block.errorLineIndices {
            let lo = max(0, errIdx - 5)
            let hi = min(lines.count - 1, errIdx + 6)
            for i in lo...hi { selected.insert(i) }
        }
        for i in max(0, lines.count - 12)..<lines.count { selected.insert(i) }

        var ordered = selected.sorted()
        if ordered.count < min(maxLines, lines.count) {
            for i in 0..<lines.count where selected.count < maxLines { selected.insert(i) }
            ordered = selected.sorted()
        }
        if ordered.count > maxLines { ordered = Array(ordered.prefix(maxLines)) }

        var output = ""
        var prevIdx: Int? = nil
        for idx in ordered {
            if let prev = prevIdx, idx > prev + 1 { output.append("... (\(idx - prev - 1) lines omitted) ...\n") }
            let row = "L\(idx + 1): \(String(lines[idx].prefix(240)))\n"
            if output.count + row.count > maxChars { output.append("... (truncated) ...\n"); break }
            output.append(row)
            prevIdx = idx
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Scans code/log text for unredacted credentials, tokens, or private keys.
    /// Never echoes full secret values; masks middle characters for safe display.
    public static func detectPotentialSecrets(in rawContent: String) -> [String] {
        let patterns: [(label: String, regex: String)] = [
            ("Bearer token", #"Bearer\s+([A-Za-z0-9\-_\.=]{16,})"#),
            ("OpenAI / API key", #"\b(sk-[A-Za-z0-9_-]{14,})"#),
            ("AWS access key", #"\b(AKIA[0-9A-Z]{16})\b"#),
            ("GitHub token", #"\b(gh[pousr]_[A-Za-z0-9]{16,})"#),
            ("Private key header", #"(-----BEGIN [A-Z ]*PRIVATE KEY-----)"#),
            ("Credential assignment", #"(?i)\b(?:password|secret|api_key|apikey|token)\s*[:=]\s*["']?([A-Za-z0-9!@#$%^&*_+\-.]{8,})["']?"#),
        ]

        var warnings: [String] = []
        var seen = Set<String>()
        let nsRange = NSRange(rawContent.startIndex..., in: rawContent)

        for (label, pattern) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: rawContent, range: nsRange) {
                let captureIdx = match.numberOfRanges > 1 ? 1 : 0
                guard let range = Range(match.range(at: captureIdx), in: rawContent) else { continue }
                let value = String(rawContent[range])
                if isPlaceholderSecret(value) { continue }
                let warning = "\(label): \(maskSecret(value))"
                if seen.insert(warning).inserted { warnings.append(warning) }
            }
        }
        return warnings
    }

    private static func isPlaceholderSecret(_ value: String) -> Bool {
        let lower = value.lowercased()
        let placeholders = ["example", "placeholder", "your_", "redacted", "dummy", "changeme", "xxxx", "****"]
        return placeholders.contains(where: { lower.contains($0) })
    }

    private static func maskSecret(_ raw: String) -> String {
        if raw.hasPrefix("-----BEGIN") { return "-----BEGIN ... PRIVATE KEY-----" }
        if raw.count <= 8 { return String(repeating: "*", count: raw.count) }
        return "\(raw.prefix(4))••••\(raw.suffix(4))"
    }

    // MARK: - Technical Identifier Extraction & Fact Guard

    /// Extracts deterministic technical tokens (HTTP 4xx/5xx, error codes, file:line, git SHAs).
    public static func extractTechnicalIdentifiers(from rawContent: String) -> [String] {
        var tokens: [String] = []
        var seen = Set<String>()

        func add(_ token: String) {
            let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed.lowercased()).inserted else { return }
            tokens.append(trimmed)
        }

        let patterns: [(regex: String, group: Int)] = [
            (#"\b(ORA-\d{4,5}|E\d{4}|ERR_[A-Z0-9_]{2,}|SQLITE_[A-Z0-9_]+|EXIT\s+\d+)\b"#, 1),
            (#"(?i)\b(?:HTTP/?\d(?:\.\d)?\s+|status(?:_code)?["':=\s]+)([45]\d{2})\b"#, 1),
            (#"([A-Za-z0-9_.-]+\.(?:rs|swift|ts|tsx|js|jsx|py|go|java|kt|sql|ya?ml|json|sh|c|cpp):\d+)\b"#, 1),
            (#"\b([0-9a-f]{7,40})\b"#, 1),
        ]

        let nsRange = NSRange(rawContent.startIndex..., in: rawContent)
        for (pattern, group) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: rawContent, range: nsRange) {
                guard match.numberOfRanges > group,
                      let r = Range(match.range(at: group), in: rawContent) else { continue }
                let candidate = String(rawContent[r])
                if pattern.contains("[0-9a-f]{7,40}") {
                    // Require both digits and hex letters to avoid matching numeric IDs or plain words.
                    let hasDigit = candidate.contains(where: \.isNumber)
                    let hasHexAlpha = candidate.contains(where: { ("a"..."f").contains($0) })
                    guard hasDigit && hasHexAlpha else { continue }
                }
                if candidate.hasSuffix(".rs:\(candidate.components(separatedBy: ":").last ?? "")"),
                   rawContent.contains("/rustc/library/std/src/\(candidate)") {
                    continue
                }
                add(candidate)
                if tokens.count >= 8 { return tokens }
            }
        }
        return tokens
    }

    /// Checks whether every extracted technical identifier appears verbatim in `draftText`.
    public static func verifyTechnicalFactPreservation(
        block: ExtractedCodeBlock,
        draftText: String
    ) -> CodeAiTechnicalFactCheck {
        let expected = extractTechnicalIdentifiers(from: block.rawContent)
        guard !expected.isEmpty else {
            return CodeAiTechnicalFactCheck(expectedTokens: [], matchedTokens: [], missingTokens: [])
        }
        var matched: [String] = []
        var missing: [String] = []
        for token in expected {
            if draftText.localizedCaseInsensitiveContains(token) { matched.append(token) } else { missing.append(token) }
        }
        return CodeAiTechnicalFactCheck(expectedTokens: expected, matchedTokens: matched, missingTokens: missing)
    }

    // MARK: - Diagnosis Prompts & Parser

    public static func buildDiagnosisPrompt(
        block: ExtractedCodeBlock,
        subject: String,
        targetLanguage: TranslationTargetLanguage,
        audience: CodeAiAudience,
        glossaryTerms: [TranslationGlossaryEntry],
        uiLocaleCode: String
    ) -> String {
        let digest = buildCompactBlockDigest(block)
        let glossaryBlock = buildGlossaryConstraintBlock(entries: glossaryTerms)
        let counterpartLang = targetLanguage == .en ? TranslationTargetLanguage.zhHans : TranslationTargetLanguage.en
        let audienceHint: String = {
            switch audience {
            case .engineerRootCause: "Deep technical root-cause analysis for engineers with exact line citations and commands."
            case .leadTriage: "Triage summary for a tech lead emphasizing blast radius, ownership, and priority."
            case .bilingualClientUpdate: "Clear non-alarmist technical explanation suitable for cross-team or vendor updates."
            }
        }()

        return """
        Analyze the following \(block.kind.rawValue) snippet (\(block.languageLabel)) from an email titled "\(subject)".
        Target language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Counterpart comparison language: \(counterpartLang.nativeName) (\(counterpartLang.aiLanguageCode)).
        UI locale: \(uiLocaleCode). Audience mode: \(audienceHint)
        \(glossaryBlock)

        Return ONLY valid JSON matching this schema (no markdown fences):
        {
          "severity": "critical|high|medium|info",
          "category": "runtime_exception|build_ci|sql_schema|api_payload|git_diff|config_secret",
          "headline": "concise 1-line title in target language",
          "rootCauseSummary": "2-4 sentence diagnosis in target language",
          "bilingualCounterpartSummary": "same diagnosis translated into \(counterpartLang.nativeName)",
          "lineFindings": [
            { "lineNumber": 1, "snippet": "exact short snippet", "whyItFails": "explanation in target language" }
          ],
          "fixSteps": [
            { "title": "action title", "detail": "step description", "commandOrPatch": "optional CLI command or patch", "riskNote": "optional caveat" }
          ],
          "secretWarnings": ["only list masked warning if real secret leaked, never full secret"],
          "glossaryPills": [
            { "term": "technical term", "localizedMeaning": "concise meaning in target language" }
          ]
        }

        Code/Log Digest (1-based line numbers):
        \(digest)
        """
    }

    public static func parseDiagnosisResponse(
        _ rawText: String,
        block: ExtractedCodeBlock,
        targetLanguage: TranslationTargetLanguage,
        audience: CodeAiAudience,
        uiLocaleCode: String
    ) -> CodeAiDiagnosisReport {
        let localSecrets = detectPotentialSecrets(in: block.rawContent)
        let lines = CodeInspectorEngine.splitLines(block.rawContent)
        let maxLine = max(1, lines.count)
        let counterpartLang = targetLanguage == .en ? TranslationTargetLanguage.zhHans : TranslationTargetLanguage.en

        guard let jsonString = extractJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawDiagnosisPayload.self, from: data),
              let headline = raw.headline?.trimmingCharacters(in: .whitespacesAndNewlines), !headline.isEmpty,
              let summary = raw.rootCauseSummary?.trimmingCharacters(in: .whitespacesAndNewlines), !summary.isEmpty else {
            return heuristicDiagnosis(
                for: block, subject: "", targetLanguage: targetLanguage,
                audience: audience, localeCode: uiLocaleCode, rawFallbackNote: rawText
            )
        }

        let severity = CodeAiSeverity(rawValue: raw.severity ?? "") ?? (block.hasErrorSignal ? .high : .info)
        let category = CodeAiCategory(rawValue: raw.category ?? "") ?? defaultCategory(for: block)

        let findings = (raw.lineFindings ?? []).prefix(6).compactMap { item -> CodeAiLineFinding? in
            guard let ln = item.lineNumber, ln >= 1 else { return nil }
            let clamped = min(maxLine, ln)
            let fallbackLine = clamped - 1 < lines.count ? lines[clamped - 1].trimmingCharacters(in: .whitespaces) : ""
            let snippet = (item.snippet?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? fallbackLine
            let reason = (item.whyItFails?.trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
            guard !reason.isEmpty else { return nil }
            return CodeAiLineFinding(lineNumber: clamped, snippet: String(snippet.prefix(120)), whyItFails: reason)
        }
        let fixes = (raw.fixSteps ?? []).prefix(5).compactMap { item -> CodeAiFixStep? in
            guard let title = item.title?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty else { return nil }
            let detail = item.detail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let cmd = item.commandOrPatch?.trimmingCharacters(in: .whitespacesAndNewlines)
            let risk = item.riskNote?.trimmingCharacters(in: .whitespacesAndNewlines)
            return CodeAiFixStep(title: title, detail: detail, commandOrPatch: (cmd?.isEmpty == false) ? cmd : nil, riskNote: (risk?.isEmpty == false) ? risk : nil)
        }
        let mergedSecrets = Array(Set(localSecrets + (raw.secretWarnings ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })).sorted()
        let pills = (raw.glossaryPills ?? []).prefix(8).compactMap { item -> CodeAiGlossaryPill? in
            guard let term = item.term?.trimmingCharacters(in: .whitespacesAndNewlines), !term.isEmpty,
                  let meaning = item.localizedMeaning?.trimmingCharacters(in: .whitespacesAndNewlines), !meaning.isEmpty else { return nil }
            return CodeAiGlossaryPill(term: term, localizedMeaning: meaning)
        }

        let counterpart = raw.bilingualCounterpartSummary?.trimmingCharacters(in: .whitespacesAndNewlines)
        return CodeAiDiagnosisReport(
            severity: severity, category: category, headline: headline, rootCauseSummary: summary,
            bilingualCounterpartSummary: (counterpart?.isEmpty == false) ? counterpart : nil,
            bilingualCounterpartLanguageCode: counterpartLang.rawValue,
            lineFindings: findings, fixSteps: fixes, secretWarnings: mergedSecrets, glossaryPills: pills,
            targetLanguage: targetLanguage, audience: audience,
            isFromCache: false, isDemoFallback: false, isHeuristicFallback: false
        )
    }

    public static func heuristicDiagnosis(
        for block: ExtractedCodeBlock,
        subject: String,
        targetLanguage: TranslationTargetLanguage,
        audience: CodeAiAudience,
        localeCode: String,
        rawFallbackNote: String? = nil
    ) -> CodeAiDiagnosisReport {
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && localeCode.lowercased().hasPrefix("zh"))
        let lines = CodeInspectorEngine.splitLines(block.rawContent)
        let secrets = detectPotentialSecrets(in: block.rawContent)
        let identifiers = extractTechnicalIdentifiers(from: block.rawContent)

        let findings: [CodeAiLineFinding] = block.errorLineIndices.prefix(4).compactMap { idx in
            guard idx >= 0 && idx < lines.count else { return nil }
            let snippet = lines[idx].trimmingCharacters(in: .whitespaces)
            let reason = isZh ? "检测到异常信号或失败断言行。" : "Error signal or failing assertion detected on this line."
            return CodeAiLineFinding(lineNumber: idx + 1, snippet: String(snippet.prefix(120)), whyItFails: reason)
        }

        let headline: String = {
            if !secrets.isEmpty {
                return isZh ? "检测到未脱敏凭据与代码上下文" : "Potential Unredacted Credentials in Snippet"
            }
            if block.hasErrorSignal {
                return isZh ? "检测到 \(block.languageLabel) 错误信号（\(block.errorLineIndices.count) 处）" : "Detected \(block.languageLabel) Error Signal (\(block.errorLineIndices.count) line(s))"
            }
            return isZh ? "\(block.languageLabel) 结构化技术片段解析" : "Structured \(block.languageLabel) Technical Analysis"
        }()

        let extraTokens = identifiers.isEmpty ? "" : (isZh ? " 关键标识：\(identifiers.joined(separator: ", "))。" : " Key identifiers: \(identifiers.joined(separator: ", ")).")
        let fallbackNote = (rawFallbackNote?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : String($0.prefix(240)) }
        let summary: String = fallbackNote ?? (isZh
            ? "共解析 \(block.lineCount) 行 \(block.languageLabel) 内容\(subject.isEmpty ? "" : "（来自「\(subject)」）")。\(extraTokens)建议开启 AI 后获取深度根因推理。"
            : "Parsed \(block.lineCount) lines of \(block.languageLabel)\(subject.isEmpty ? "" : " from \"\(subject)\"").\(extraTokens) Enable Live AI in Settings for deep semantic root-cause reasoning.")

        let counterpart = isZh
            ? "Local heuristic summary for \(block.languageLabel) (\(block.lineCount) lines)."
            : "本地启发式摘要：共解析 \(block.lineCount) 行 \(block.languageLabel) 内容。"

        let fixes: [CodeAiFixStep] = [
            CodeAiFixStep(
                title: isZh ? "核对高危行与关键错误标识" : "Inspect flagged lines & identifiers",
                detail: isZh ? "点击下方行号标签可直接跳转到代码视图定位上下文。" : "Click any line chip above to jump directly to the corresponding line in the viewer.",
                commandOrPatch: identifiers.first
            )
        ]

        return CodeAiDiagnosisReport(
            severity: !secrets.isEmpty ? .critical : (block.hasErrorSignal ? .high : .info),
            category: !secrets.isEmpty ? .configSecret : defaultCategory(for: block),
            headline: headline, rootCauseSummary: summary,
            bilingualCounterpartSummary: counterpart,
            bilingualCounterpartLanguageCode: isZh ? "en" : "zh-Hans",
            lineFindings: findings, fixSteps: fixes, secretWarnings: secrets, glossaryPills: [],
            targetLanguage: targetLanguage, audience: audience,
            isFromCache: false, isDemoFallback: false, isHeuristicFallback: true
        )
    }

    // MARK: - Incident Reply Prompts & Parser

    public static func buildReplyPrompt(
        block: ExtractedCodeBlock,
        diagnosis: CodeAiDiagnosisReport?,
        subject: String,
        intent: CodeAiReplyIntent,
        tone: CodeAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        glossaryTerms: [TranslationGlossaryEntry]
    ) -> String {
        let digest = buildCompactBlockDigest(block, maxLines: 45, maxChars: 3_200)
        let identifiers = extractTechnicalIdentifiers(from: block.rawContent)
        let nativeLang = TranslationTargetLanguage.from(code: uiLocaleCode)
        let glossaryBlock = buildGlossaryConstraintBlock(entries: glossaryTerms)
        let diagContext = diagnosis.map { "Headline: \($0.headline)\nRoot Cause: \($0.rootCauseSummary)" } ?? "No prior diagnosis."

        return """
        Draft a \(tone.rawValue) engineering email reply in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Intent: \(intent.rawValue). Original subject: "\(subject)".
        CRITICAL RULE: Preserve these exact technical tokens verbatim if applicable: \(identifiers.joined(separator: ", ")).
        Also provide a faithful back-translation in \(nativeLang.nativeName) (\(nativeLang.aiLanguageCode)).
        \(glossaryBlock)

        Diagnosis context:
        \(diagContext)

        Code/Log excerpt:
        \(digest)

        Return ONLY valid JSON (no markdown fences):
        {
          "subject": "Re: ...",
          "body": "email body in \(targetLanguage.nativeName)",
          "backTranslation": "faithful translation of body into \(nativeLang.nativeName)"
        }
        """
    }

    public static func parseReplyResponse(
        _ rawText: String,
        rawSubject: String? = nil,
        block: ExtractedCodeBlock,
        diagnosis: CodeAiDiagnosisReport?,
        subject: String,
        intent: CodeAiReplyIntent,
        tone: CodeAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> CodeAiReplyDraft {
        let cleanSubjectFallback = subject.lowercased().hasPrefix("re:") ? subject : "Re: \(subject)"
        var parsedSubject = rawSubject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? cleanSubjectFallback
        var parsedBody = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        var backTranslation = ""

        if let jsonString = extractJsonObject(from: rawText),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawReplyPayload.self, from: data) {
            if let s = decoded.subject?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty {
                parsedSubject = s
            }
            if let b = decoded.body?.trimmingCharacters(in: .whitespacesAndNewlines), !b.isEmpty {
                parsedBody = b
            }
            if let bt = decoded.backTranslation?.trimmingCharacters(in: .whitespacesAndNewlines), !bt.isEmpty {
                backTranslation = bt
            }
        }

        let appendix = buildBilingualAppendix(diagnosis: diagnosis, localeCode: uiLocaleCode)
        let factCheck = verifyTechnicalFactPreservation(block: block, draftText: "\(parsedSubject)\n\(parsedBody)")
        return CodeAiReplyDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage,
            subject: parsedSubject.isEmpty ? cleanSubjectFallback : parsedSubject,
            body: parsedBody, backTranslation: backTranslation,
            bilingualAppendix: appendix, factCheck: factCheck, isDemoFallback: false
        )
    }

    public static func buildBilingualAppendix(diagnosis: CodeAiDiagnosisReport?, localeCode: String) -> String {
        guard let diagnosis else { return "" }
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let header = isZh ? "--- 双语技术根因参考 ---" : "--- Bilingual Diagnostic Summary ---"
        var lines = [header, diagnosis.headline, diagnosis.rootCauseSummary]
        if let counterpart = diagnosis.bilingualCounterpartSummary, !counterpart.isEmpty {
            lines.append(counterpart)
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Markdown Incident Report Export

    public static func buildIncidentMarkdown(
        block: ExtractedCodeBlock,
        subject: String,
        report: CodeAiDiagnosisReport,
        localeCode: String
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        var md: [String] = []
        md.append("# \(report.headline)")
        md.append("- **\(isZh ? "邮件主题" : "Subject")**: \(subject)")
        md.append("- **\(isZh ? "代码块" : "Block")**: \(block.title) (`\(block.languageLabel)`, \(block.lineCount) lines)")
        md.append("- **\(isZh ? "严重等级" : "Severity")**: \(report.severity.localizedTitle(localeCode: localeCode)) | **\(isZh ? "分类" : "Category")**: \(report.category.localizedTitle(localeCode: localeCode))")
        md.append("")
        md.append("## \(isZh ? "根因分析" : "Root Cause")")
        md.append(report.rootCauseSummary)
        if let counterpart = report.bilingualCounterpartSummary, !counterpart.isEmpty {
            md.append("")
            md.append("> \(counterpart)")
        }
        if !report.secretWarnings.isEmpty {
            md.append("")
            md.append("## \(isZh ? "敏感凭据告警" : "Secret Exposure Alert")")
            report.secretWarnings.forEach { md.append("- ⚠️ \($0)") }
        }
        if !report.lineFindings.isEmpty {
            md.append("")
            md.append("## \(isZh ? "问题行定位" : "Line Findings")")
            for f in report.lineFindings {
                md.append("- **L\(f.lineNumber)**: `\(f.snippet)` — \(f.whyItFails)")
            }
        }
        if !report.fixSteps.isEmpty {
            md.append("")
            md.append("## \(isZh ? "修复建议" : "Remediation Steps")")
            for (idx, step) in report.fixSteps.enumerated() {
                md.append("\(idx + 1). **\(step.title)** — \(step.detail)")
                if let cmd = step.commandOrPatch, !cmd.isEmpty {
                    md.append("   ```sh\n   \(cmd)\n   ```")
                }
            }
        }
        return md.joined(separator: "\n")
    }

    // MARK: - Demo Fixtures

    public static func demoDiagnosis(
        for block: ExtractedCodeBlock,
        targetLanguage: TranslationTargetLanguage,
        audience: CodeAiAudience,
        localeCode: String
    ) -> CodeAiDiagnosisReport {
        let isZhTarget = targetLanguage == .zhHans || (targetLanguage != .en && localeCode.lowercased().hasPrefix("zh"))
        let counterpartCode = targetLanguage == .en ? "zh-Hans" : "en"
        let secrets = detectPotentialSecrets(in: block.rawContent)

        if block.kind == .json {
            let headline = targetLanguage == .zhHans
                ? "CI 主干流水线失败：plume-store 测试退出码 101"
                : (targetLanguage == .ja ? "CI 失敗: plume-store の cargo-test が終了コード 101 で停止" : "CI Main Pipeline Failed: plume-store exited with code 101")
            let summary = isZhTarget
                ? "提交 7f3a1c2 在 run_id 1042 中触发了 plume-store 的 cargo-test 失败（exit_code=101），而 swift-build 已通过。故障标记为可重试，建议优先复现 WAL 并发测试并核对锁超时配置。"
                : "Commit 7f3a1c2 failed cargo-test in plume-store (exit_code 101) during run 1042 while swift-build passed. The failure is marked retryable; reproduce the failing crate test and inspect SQLite lock handling."
            let counterpart = isZhTarget
                ? "Commit 7f3a1c2 failed cargo-test in plume-store (exit_code 101) during run 1042; swift-build succeeded."
                : "提交 7f3a1c2 在 run 1042 触发 plume-store 的 cargo-test 失败（退出码 101），swift-build 通过。"
            return CodeAiDiagnosisReport(
                severity: .high, category: .buildCi, headline: headline, rootCauseSummary: summary,
                bilingualCounterpartSummary: counterpart, bilingualCounterpartLanguageCode: counterpartCode,
                lineFindings: [
                    CodeAiLineFinding(lineNumber: 1, snippet: "\"failing_crate\":\"plume-store\", \"exit_code\":101",
                                      whyItFails: isZhTarget ? "Rust 单元/集成测试进程异常退出，阻塞本次 CI 合并。" : "Rust test runner exited non-zero (101), blocking the pipeline.")
                ],
                fixSteps: [
                    CodeAiFixStep(title: isZhTarget ? "本地定向复现 plume-store 测试" : "Reproduce plume-store tests locally",
                                  detail: isZhTarget ? "缩小测试范围并打印完整错误输出。" : "Run the failing crate tests with nocapture output.",
                                  commandOrPatch: "cargo test -p plume-store -- --nocapture",
                                  riskNote: isZhTarget ? "仅本地只读测试，无副作用" : "Safe local read-only test run")
                ],
                secretWarnings: secrets,
                glossaryPills: [
                    CodeAiGlossaryPill(term: "exit_code 101", localizedMeaning: isZhTarget ? "Rust Cargo 测试或编译 panic 退出码" : "Standard Rust Cargo panic / test failure exit code"),
                    CodeAiGlossaryPill(term: "retryable", localizedMeaning: isZhTarget ? "疑似瞬时或并发抖动，可重试验证" : "Indicates transient or concurrency flake safe to retry")
                ],
                targetLanguage: targetLanguage, audience: audience, isDemoFallback: true
            )
        }

        if block.kind == .diff {
            let headline = isZhTarget ? "WAL 检查点补丁修复：增加 busy_timeout 并降级为 PASSIVE" : "WAL Checkpoint Fix: Add busy_timeout & Switch to PASSIVE"
            let summary = isZhTarget
                ? "补丁在 wal.rs 中移除会阻塞读写连接的 TRUNCATE 检查点，改为设置至少 250ms 的 busy_timeout 后执行 PASSIVE 检查点，避免高并发写入下触发 SQLITE_BUSY。"
                : "This diff replaces blocking TRUNCATE checkpoints in wal.rs with a 250ms+ busy_timeout and PASSIVE checkpointing, preventing SQLITE_BUSY under concurrent write load."
            let counterpart = isZhTarget
                ? "Replaces blocking TRUNCATE checkpoint in wal.rs with busy_timeout >= 250ms and PASSIVE mode."
                : "在 wal.rs 中以 250ms busy_timeout + PASSIVE 检查点替换阻塞的 TRUNCATE。"
            return CodeAiDiagnosisReport(
                severity: .medium, category: .gitDiff, headline: headline, rootCauseSummary: summary,
                bilingualCounterpartSummary: counterpart, bilingualCounterpartLanguageCode: counterpartCode,
                lineFindings: [
                    CodeAiLineFinding(lineNumber: 7, snippet: "- conn.execute_batch(\"PRAGMA wal_checkpoint(TRUNCATE);\")?;",
                                      whyItFails: isZhTarget ? "旧逻辑要求独占锁，并发读/写时会直接报错。" : "TRUNCATE requires an exclusive lock and fails under active readers."),
                    CodeAiLineFinding(lineNumber: 10, snippet: "+ conn.execute_batch(\"PRAGMA wal_checkpoint(PASSIVE);\")?;",
                                      whyItFails: isZhTarget ? "新逻辑非阻塞推进 WAL，需观察长事务场景下的 WAL 体积。" : "PASSIVE avoids blocking; monitor WAL growth under long transactions.")
                ],
                fixSteps: [
                    CodeAiFixStep(title: isZhTarget ? "验证 WAL 并发压力测试" : "Verify WAL concurrency stress test",
                                  detail: isZhTarget ? "确认 busy_timeout 生效且无 SQLITE_BUSY 回归。" : "Confirm busy_timeout prevents SQLITE_BUSY regressions.",
                                  commandOrPatch: "cargo test -p plume-store wal_checkpoint_under_load")
                ],
                secretWarnings: secrets,
                glossaryPills: [
                    CodeAiGlossaryPill(term: "WAL PASSIVE", localizedMeaning: isZhTarget ? "尽力回写页但不阻塞并发读写事务" : "Checkpoints frames without waiting for active readers"),
                    CodeAiGlossaryPill(term: "busy_timeout", localizedMeaning: isZhTarget ? "SQLite 锁冲突时的毫秒级退避等待阈值" : "Millisecond backoff before SQLite returns SQLITE_BUSY")
                ],
                targetLanguage: targetLanguage, audience: audience, isDemoFallback: true
            )
        }

        let headline = isZhTarget ? "SQLITE_BUSY 引发 WAL 检查点断言崩溃 (wal.rs:45)" : "Panic on SQLITE_BUSY During Concurrent WAL Checkpoint (wal.rs:45)"
        let summary = isZhTarget
            ? "并发压力测试在 wal.rs:45 处触发 panic：后台检查点未能获取到足够锁等待时间而返回 SQLITE_BUSY。建议配置 busy_timeout >= 250ms 并将检查点模式调整为 PASSIVE。"
            : "wal_checkpoint_under_load panicked at wal.rs:45 due to SQLITE_BUSY during concurrent writes. Configure busy_timeout >= 250ms and use PASSIVE checkpointing."
        let counterpart = isZhTarget
            ? "wal_checkpoint_under_load panicked at wal.rs:45 due to SQLITE_BUSY under concurrent writes."
            : "并发写入下 wal.rs:45 触发 SQLITE_BUSY 断言崩溃。"
        return CodeAiDiagnosisReport(
            severity: .critical, category: .sqlSchema, headline: headline, rootCauseSummary: summary,
            bilingualCounterpartSummary: counterpart, bilingualCounterpartLanguageCode: counterpartCode,
            lineFindings: [
                CodeAiLineFinding(lineNumber: 1, snippet: "panicked at crates/plume-store/src/ops/wal.rs:45:9",
                                  whyItFails: isZhTarget ? "并发写入锁冲突导致断言失败并中止测试。" : "Lock contention caused an unhandled error assertion panic."),
                CodeAiLineFinding(lineNumber: 2, snippet: "assertion `left == right` failed: SQLITE_BUSY",
                                  whyItFails: isZhTarget ? "数据库返回 SQLITE_BUSY（错误码 5），缺少退避重试。" : "SQLite returned SQLITE_BUSY without sufficient busy_timeout.")
            ],
            fixSteps: [
                CodeAiFixStep(title: isZhTarget ? "注入 busy_timeout 并重跑压力测试" : "Apply busy_timeout & rerun stress test",
                              detail: isZhTarget ? "确保 SQLite 连接初始化阶段统一设置忙碌超时。" : "Ensure connection pool sets PRAGMA busy_timeout >= 250.",
                              commandOrPatch: "RUST_BACKTRACE=1 cargo test -p plume-store wal_checkpoint_under_load",
                              riskNote: isZhTarget ? "高并发下需留意 WAL 文件上限" : "Monitor WAL file size under sustained writes")
            ],
            secretWarnings: secrets,
            glossaryPills: [
                CodeAiGlossaryPill(term: "SQLITE_BUSY", localizedMeaning: isZhTarget ? "锁竞争超时错误，常见于并发写/检查点" : "Database lock contention error during concurrent writes"),
                CodeAiGlossaryPill(term: "RUST_BACKTRACE", localizedMeaning: isZhTarget ? "启用完整 Rust 调用栈输出的环境变量" : "Env var enabling full Rust panic stack frames")
            ],
            targetLanguage: targetLanguage, audience: audience, isDemoFallback: true
        )
    }

    public static func demoReplyDraft(
        for block: ExtractedCodeBlock,
        diagnosis: CodeAiDiagnosisReport?,
        subject: String,
        intent: CodeAiReplyIntent,
        tone: CodeAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> CodeAiReplyDraft {
        let tokens = extractTechnicalIdentifiers(from: block.rawContent)
        let tokenClause = tokens.isEmpty ? "" : " (\(tokens.joined(separator: ", ")))"
        let cleanSubject = subject.lowercased().hasPrefix("re:") ? subject : "Re: \(subject)"

        let body: String = {
            switch targetLanguage {
            case .zhHans:
                switch intent {
                case .acknowledgeEta:
                    return "您好，我们已收到并确认该问题\(tokenClause)。团队正在定位日志与相关代码上下文，预计 30 分钟内同步阶段性排查进展。"
                case .requestReproLogs:
                    return "您好，为进一步确认\(tokenClause)的触发条件，请协助补充完整上下文日志与复现步骤（含并发配置与环境变量），谢谢！"
                case .rootCauseFixHandoff:
                    return "您好，已完成\(tokenClause)根因分析：问题源于并发锁等待不足导致的异常退出。修复补丁已验证通过，请查收并安排合入验证。"
                case .escalateVendorInfra:
                    return "您好，我们在排查\(tokenClause)时观察到基础设施层返回异常状态，已附上脱敏诊断摘录，请协助升级至值班引擎团队联合排查。"
                }
            case .ja:
                return "ご連絡ありがとうございます。\(tokenClause) に関する障害を確認しました。原因の切り分けを進めており、30分以内に進捗をご報告いたします。"
            case .ko:
                return "안녕하세요. \(tokenClause) 관련 오류를 확인했습니다. 현재 로그와 스택 트레이스를 분석 중이며 30분 내로 후속 업데이트를 공유드리겠습니다."
            case .fr:
                return "Bonjour, nous avons bien pris en compte l'incident\(tokenClause). L'équipe analyse actuellement les journaux et vous fera un point d'avancement d'ici 30 minutes."
            case .de:
                return "Hallo, wir haben den Vorfall\(tokenClause) bestätigt. Unser Team prüft derzeit die Logs und meldet sich innerhalb von 30 Minuten mit einem Update."
            case .es:
                return "Hola, hemos confirmado el incidente\(tokenClause). El equipo está analizando los registros y compartirá una actualización en los próximos 30 minutos."
            case .en:
                switch intent {
                case .acknowledgeEta:
                    return "Hi team, we have acknowledged the incident\(tokenClause) and are actively inspecting the trace. We will share an engineering update within 30 minutes."
                case .requestReproLogs:
                    return "Hi team, to isolate\(tokenClause), could you share the full reproduction steps along with the concurrency settings and surrounding logs?"
                case .rootCauseFixHandoff:
                    return "Hi team, we identified the root cause behind\(tokenClause) (insufficient lock backoff under concurrent writes) and verified the fix locally. Ready for review."
                case .escalateVendorInfra:
                    return "Hi Support, we are escalating an infrastructure-level failure\(tokenClause). Please route the attached sanitized diagnostic summary to the on-call team."
                }
            }
        }()

        let backTranslation: String = {
            if targetLanguage == nativeLanguage { return "" }
            if nativeLanguage == .zhHans {
                return "【回译核对】已确认问题\(tokenClause)，当前按「\(intent.localizedTitle(localeCode: "zh-Hans"))」（\(tone.localizedTitle(localeCode: "zh-Hans"))）语气起草回复。"
            }
            return "[Back-translation] Confirmed incident\(tokenClause); drafted for intent '\(intent.localizedTitle(localeCode: "en"))' (\(tone.rawValue) tone)."
        }()

        let appendix = buildBilingualAppendix(diagnosis: diagnosis, localeCode: localeCode)
        let factCheck = verifyTechnicalFactPreservation(block: block, draftText: "\(cleanSubject)\n\(body)")
        return CodeAiReplyDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage,
            subject: cleanSubject, body: body, backTranslation: backTranslation,
            bilingualAppendix: appendix, factCheck: factCheck, isDemoFallback: true
        )
    }

    // MARK: - Helpers

    private static func defaultCategory(for block: ExtractedCodeBlock) -> CodeAiCategory {
        switch block.kind {
        case .json: .apiPayload
        case .diff: .gitDiff
        case .sql: .sqlSchema
        case .stackTrace: .runtimeException
        case .shell: .buildCi
        case .yaml, .code: .configSecret
        }
    }

    private static func extractJsonObject(from raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: "\n")
            let stripped = lines.dropFirst().prefix(while: { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
            cleaned = stripped.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = cleaned.firstIndex(of: "{"),
              let end = cleaned.lastIndex(of: "}"),
              start < end else {
            return nil
        }
        return String(cleaned[start...end])
    }
}

// MARK: - Resilient Raw JSON Decodables

private struct RawDiagnosisPayload: Decodable {
    let severity: String?, category: String?, headline: String?, rootCauseSummary: String?, bilingualCounterpartSummary: String?
    let lineFindings: [RawLineFinding]?, fixSteps: [RawFixStep]?, secretWarnings: [String]?, glossaryPills: [RawGlossaryPill]?
}
private struct RawLineFinding: Decodable { let lineNumber: Int?, snippet: String?, whyItFails: String? }
private struct RawFixStep: Decodable { let title: String?, detail: String?, commandOrPatch: String?, riskNote: String? }
private struct RawGlossaryPill: Decodable { let term: String?, localizedMeaning: String? }
private struct RawReplyPayload: Decodable { let subject: String?, body: String?, backTranslation: String? }
