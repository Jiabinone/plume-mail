import Foundation
import PlumeModels

/// Pure, deterministic FTS5 multilingual search recall diagnostician, prompt & digest builder,
/// resilient JSON parser, Fact Guard verifier, 6-hour FNV-1a SQLite KV cache codec,
/// bilingual Markdown exporter, and `--demo` / offline fallback engine.
public enum SearchIndexAiDoctorEngine: Sendable {
    public static let cacheTTLSeconds: TimeInterval = 6 * 3_600

    private struct CachedEnvelope<Payload: Codable & Sendable>: Codable, Sendable {
        let cachedAtTs: Int64
        let payload: Payload
    }

    // MARK: - FNV-1a 64-bit Hashing & 6h SQLite KV Cache

    public static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        let prime: UInt64 = 0x100000001b3
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return hash
    }

    public static func diagnosisCacheKey(
        report: SearchIndexHealthReport,
        glossary: [TranslationGlossaryEntry],
        outputLocale: String
    ) -> String {
        let acctLines = report.accounts
            .sorted { $0.accountId < $1.accountId }
            .map { "\($0.accountId)|\($0.messageCount)|\($0.bodyCachedCount)|\($0.indexedCount)|\($0.missingCount)" }
            .joined(separator: ";")
        let shadowLines = report.shadowTables
            .sorted { $0.tableName < $1.tableName }
            .map { "\($0.tableName)|\($0.estimatedBytes)|\($0.sizeAvailable)" }
            .joined(separator: ";")
        let glFp = TranslationGlossaryEntry.fingerprint(for: glossary)
        let normLocale = AppLanguage.from(code: outputLocale) == .zhHans ? "zh-Hans" : "en"
        let integrity = report.integrityOk.map { $0 ? "1" : "0" } ?? "nil"
        let seed = [
            "tok=\(report.tokenizer)", "st=\(report.status.rawValue)",
            "msg=\(report.messageCount)", "body=\(report.bodyCachedCount)",
            "fts=\(report.ftsRowCount)", "miss=\(report.missingFtsCount)",
            "orph=\(report.orphanFtsCount)", "int=\(integrity)",
            "bytes=\(report.ftsTotalBytes)", "accts=\(acctLines)",
            "shadow=\(shadowLines)", "gl=\(glFp)", "loc=\(normLocale)",
        ].joined(separator: "\n")
        return "fts5_ai_diag_v1_\(String(format: "%016llx", fnv1a64(seed)))"
    }

    public static func queryCacheKey(
        intent: String,
        tokenizer: String,
        glossary: [TranslationGlossaryEntry],
        outputLocale: String
    ) -> String {
        let cleanIntent = intent.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTok = tokenizer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let glFp = TranslationGlossaryEntry.fingerprint(for: glossary)
        let normLocale = AppLanguage.from(code: outputLocale) == .zhHans ? "zh-Hans" : "en"
        let seed = "\(cleanIntent)\n__tok:\(cleanTok)\n__gl:\(glFp)\n__loc:\(normLocale)"
        return "fts5_ai_query_v1_\(String(format: "%016llx", fnv1a64(seed)))"
    }

    public static func encodeDiagnosisCache(
        _ diagnosis: SearchIndexAiDiagnosisReport,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        encodeJSON(CachedEnvelope(cachedAtTs: nowTs, payload: diagnosis))
    }

    public static func decodeDiagnosisCache(
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> SearchIndexAiDiagnosisReport? {
        guard let envelope: CachedEnvelope<SearchIndexAiDiagnosisReport> = decodeJSON(json),
              Double(nowTs - envelope.cachedAtTs) <= cacheTTLSeconds else { return nil }
        var report = envelope.payload
        report.fromCache = true
        return report
    }

    public static func encodeQueryPackCache(
        _ pack: SearchIndexAiQueryPack,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        encodeJSON(CachedEnvelope(cachedAtTs: nowTs, payload: pack))
    }

    public static func decodeQueryPackCache(
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> SearchIndexAiQueryPack? {
        guard let envelope: CachedEnvelope<SearchIndexAiQueryPack> = decodeJSON(json),
              Double(nowTs - envelope.cachedAtTs) <= cacheTTLSeconds else { return nil }
        var pack = envelope.payload
        pack.fromCache = true
        return pack
    }

    private static func encodeJSON<T: Encodable>(_ value: T) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) }
    }

    private static func decodeJSON<T: Decodable>(_ json: String) -> T? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    // MARK: - Deterministic Local Multilingual Analyzer

    public static func diagnoseLocally(
        report: SearchIndexHealthReport,
        localeCode: String = "en",
        isDemo: Bool = false
    ) -> SearchIndexAiDiagnosisReport {
        _ = localeCode
        let (cjkGrade, tokenizerProfileZh, tokenizerProfileEn) = tokenizerAssessment(for: report.tokenizer)
        var score = 100
        var findings: [SearchIndexAiFinding] = []
        var sequence: [SearchIndexAction] = []

        if report.integrityOk == false {
            score -= 40
            let detail = report.integrityDetail ?? "SQLite integrity mismatch"
            findings.append(SearchIndexAiFinding(
                id: "finding-integrity", severity: .critical, kind: .integrityFailure,
                titleZh: "FTS5 索引完整性校验失败",
                titleEn: "FTS5 Index Integrity Verification Failed",
                detailZh: "SQLite FTS5 返回内部一致性错误（\(detail)），部分关键词可能无声漏搜。建议立即执行「重建索引」，操作在单事务内原子完成且不会删除邮件。",
                detailEn: "SQLite FTS5 reported an internal inconsistency (\(detail)), which can silently drop search hits. Run Rebuild Index now — it executes atomically without deleting any mail.",
                recommendedAction: .rebuild
            ))
            sequence.append(.rebuild)
        }

        if report.missingFtsCount > 0 || report.coveragePct < 99.9 {
            let pctGap = max(0.0, 100.0 - min(100.0, max(0.0, report.coveragePct)))
            score -= min(35, Int((pctGap * 0.45).rounded()) + (report.missingFtsCount > 0 ? 6 : 0))
            let isSevere = report.coveragePct < 85.0 || report.missingFtsCount > 25
            let cov = SearchIndexHealthReport.formattedCoveragePct(report.coveragePct)
            findings.append(SearchIndexAiFinding(
                id: "finding-missing-fts", severity: isSevere ? .critical : .advisory, kind: .missingFtsCoverageGap,
                titleZh: "存在 \(report.missingFtsCount) 封漏索引邮件（覆盖率 \(cov)）",
                titleEn: "\(report.missingFtsCount) Messages Missing from FTS5 (\(cov) Coverage)",
                detailZh: "漏索引邮件的主题与正文当前无法通过本地全文检索命中。执行「重建索引」可将所有已缓存邮件重新写入 `messages_fts`。",
                detailEn: "Unindexed messages are invisible to local FTS5 queries on subject and body. Running Rebuild Index repopulates `messages_fts` safely inside a single transaction.",
                recommendedAction: .rebuild
            ))
            sequence.append(.rebuild)
        }

        let uncachedBodyCount = report.messageCount > report.bodyCachedCount ? report.messageCount - report.bodyCachedCount : 0
        if uncachedBodyCount > 0 {
            let ratio = Double(uncachedBodyCount) / Double(max(1, report.messageCount))
            score -= min(18, max(4, Int((ratio * 22.0).rounded())))
            findings.append(SearchIndexAiFinding(
                id: "finding-uncached-bodies", severity: .advisory, kind: .uncachedBodyBlindSpot,
                titleZh: "有 \(uncachedBodyCount) 封邮件尚未缓存本地正文",
                titleEn: "\(uncachedBodyCount) Messages Have Uncached Local Bodies",
                detailZh: "这些邮件仅索引了主题与发件人，正文中包含的发票明细、合同条款或日语/中文附件摘要暂无法本地召回，需等待增量正文同步或打开邮件加载正文。",
                detailEn: "These messages are indexed by subject and sender only; body-only invoice numbers, contract clauses, and CJK text will not match locally until bodies are synced or opened.",
                recommendedAction: nil
            ))
        }

        if report.orphanFtsCount > 0 {
            score -= min(12, Int(min(12, report.orphanFtsCount)))
            findings.append(SearchIndexAiFinding(
                id: "finding-orphan-drift", severity: .advisory, kind: .orphanIndexDrift,
                titleZh: "检测到 \(report.orphanFtsCount) 条孤儿 FTS5 索引记录",
                titleEn: "\(report.orphanFtsCount) Orphan FTS5 Index Rows Detected",
                detailZh: "已归档或删除的邮件在 `messages_fts` 中仍有残留指针，可能造成无效命中与额外存储占用。执行「重建索引」可彻底清理。",
                detailEn: "Stale pointers remain in `messages_fts` for removed messages, risking phantom hits and wasted shadow-table pages. Rebuild Index clears all orphan entries.",
                recommendedAction: .rebuild
            ))
            sequence.append(.rebuild)
        }

        let dataBytes = report.shadowTables.first(where: { $0.tableName.hasSuffix("_data") })?.estimatedBytes ?? 0
        let idxBytes = report.shadowTables.first(where: { $0.tableName.hasSuffix("_idx") })?.estimatedBytes ?? 0
        let perRowBytes = report.ftsRowCount > 0 ? dataBytes / report.ftsRowCount : 0
        let hasShadowBloat = report.dbstatAvailable && (
            report.ftsTotalBytes > 16_000_000 || (dataBytes > 0 && idxBytes > dataBytes) || (report.ftsRowCount > 50 && perRowBytes > 32_768)
        )
        if hasShadowBloat {
            score -= 5
            findings.append(SearchIndexAiFinding(
                id: "finding-shadow-bloat", severity: .advisory, kind: .shadowTableBloat,
                titleZh: "FTS5 影子表分段存在膨胀迹象",
                titleEn: "FTS5 Shadow-Table Segment Fragmentation",
                detailZh: "`messages_fts_data` / `messages_fts_idx` 占用了较高页空间。建议执行「优化分段」（FTS5 optimize）合并倒排索引 B-tree，提升多词查询吞吐。",
                detailEn: "`messages_fts_data` / `messages_fts_idx` show elevated segment overhead. Running Optimize Segments merges inverted-index b-trees and tightens query latency.",
                recommendedAction: .optimize
            ))
            sequence.append(.optimize)
        }

        if cjkGrade == .limited {
            score -= 10
            findings.append(SearchIndexAiFinding(
                id: "finding-cjk-boundary", severity: .advisory, kind: .cjkTokenizerBoundaryRisk,
                titleZh: "分词器 `\(report.tokenizer)` 存在中日韩词边界漏召回风险",
                titleEn: "Tokenizer `\(report.tokenizer)` Has CJK Word-Boundary Blind Spots",
                detailZh: "非 `trigram` 分词器对无空格的中日韩连续词组缺乏子串切片能力；请使用「跨语言查询实验室」生成带英文同义词与精确引用词的复合查询。",
                detailEn: "Non-trigram tokenizers lack sliding CJK substring indexing; use the Cross-Language Query Lab to pair CJK terms with English synonyms and exact tokens.",
                recommendedAction: nil
            ))
        } else if cjkGrade == .medium {
            score -= 5
            findings.append(SearchIndexAiFinding(
                id: "finding-cjk-medium", severity: .advisory, kind: .cjkTokenizerBoundaryRisk,
                titleZh: "自定义分词器 `\(report.tokenizer)` 需补充双语词元",
                titleEn: "Custom Tokenizer `\(report.tokenizer)` Benefits from Bilingual Synonyms",
                detailZh: "建议在跨语言检索时同时包含中/英文核心词与发件域名，降低分词差异导致的漏检。",
                detailEn: "Include both Chinese/Japanese and English equivalents plus sender domains to hedge against custom tokenization differences.",
                recommendedAction: nil
            ))
        } else if findings.isEmpty {
            let cov = SearchIndexHealthReport.formattedCoveragePct(report.coveragePct)
            findings.append(SearchIndexAiFinding(
                id: "finding-trigram-optimal", severity: .optimal, kind: .cjkTokenizerBoundaryRisk,
                titleZh: "Trigram 多语种子串索引就绪（覆盖率 \(cov)）",
                titleEn: "Trigram Multilingual Substring Indexing Optimal (\(cov) Coverage)",
                detailZh: "`trigram` 分词器已覆盖全部 \(report.ftsRowCount) 封本地邮件；对 1–2 字中文短词仍建议使用 3 字词组或英文同义词组合以获得最高召回。",
                detailEn: "The `trigram` tokenizer covers all \(report.ftsRowCount) indexed messages for CJK/Latin substring matching; for 1–2 character CJK queries, pair with 3+ char phrases or English synonyms.",
                recommendedAction: .optimize
            ))
        }

        if report.integrityOk == nil {
            sequence.insert(.integrityCheck, at: 0)
        } else if sequence.isEmpty {
            sequence.append(.optimize)
        }

        let clampedScore = min(100, max(0, score))
        let overallSeverity: SearchIndexAiSeverity =
            (findings.contains { $0.severity == .critical } || clampedScore < 65) ? .critical :
            (findings.contains { $0.severity == .advisory } || clampedScore < 90) ? .advisory : .optimal

        return SearchIndexAiDiagnosisReport(
            recallScore: clampedScore, overallSeverity: overallSeverity,
            tokenizerProfileZh: tokenizerProfileZh, tokenizerProfileEn: tokenizerProfileEn,
            cjkRecallGrade: cjkGrade, findings: findings,
            executiveSummaryZh: buildExecutiveSummaryZh(report: report, score: clampedScore, cjkGrade: cjkGrade, uncachedBodies: uncachedBodyCount),
            executiveSummaryEn: buildExecutiveSummaryEn(report: report, score: clampedScore, cjkGrade: cjkGrade, uncachedBodies: uncachedBodyCount),
            recommendedMaintenanceSequence: deduplicateActions(sequence),
            isDemoFallback: isDemo, fromCache: false, generatedAtIso: isoTimestampNow()
        )
    }

    private static func tokenizerAssessment(for tokenizer: String) -> (SearchIndexAiCjkGrade, String, String) {
        let tokLower = tokenizer.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if tokLower.contains("trigram") {
            return (.high,
                    "当前分词器 `\(tokenizer)` 支持 3 字符连续子串切分，中文、日文、韩文无需空格即可高精度命中任意 3 字及以上词组，并支持发票号/域名局部匹配；检索 1–2 字超短中文词时建议搭配双语同义词或至少 3 字扩展词组。",
                    "Active tokenizer `\(tokenizer)` indexes 3-character sliding substrings, enabling strong CJK/Japanese/Korean recall without word boundaries as well as partial invoice ID/domain matches; for 1–2 character CJK terms, pair with 3+ char synonyms or quoted English terms.")
        } else if tokLower.contains("porter") {
            return (.limited,
                    "当前分词器 `\(tokenizer)` 偏重英文词干还原（Porter stemming），对中文/日文连续文本按整段词元切分，极易导致子串漏召回；建议通过跨语言查询实验室补充英文同义词与精确引用词。",
                    "Active tokenizer `\(tokenizer)` optimizes English Porter stemming and splits unspaced CJK text into whole runs, risking CJK substring misses; pair searches with English synonyms and exact quoted phrases.")
        } else if tokLower.contains("unicode61") {
            return (.limited,
                    "当前分词器 `\(tokenizer)` 依赖空格与标点断词，对英文与连字符分段较稳定，但连续中文/日文长句无法按子串命中；建议配合双语扩展词或启用 trigram 索引策略。",
                    "Active tokenizer `\(tokenizer)` segments on whitespace and punctuation, working well for Latin tokens while limiting unspaced CJK substring recall; combine bilingual synonyms or quoted phrases for reliable recall.")
        }
        return (.medium,
                "当前使用自定义分词器 `\(tokenizer)`；跨语言搜索时建议同时保留英文核心词、发件域名与完整编号以防边界切分差异。",
                "Active tokenizer `\(tokenizer)` uses custom segmentation; include bilingual synonyms alongside exact domains and IDs to guard against boundary mismatches.")
    }

    // MARK: - Prompt Builders (Strict JSON + Glossary Locking)

    public static func buildDiagnosisPrompt(
        report: SearchIndexHealthReport,
        localReport: SearchIndexAiDiagnosisReport,
        glossary: [TranslationGlossaryEntry],
        outputLocale: String
    ) -> String {
        let acctLines = report.accounts.prefix(12).map { acct in
            let uncached = acct.messageCount > acct.bodyCachedCount ? acct.messageCount - acct.bodyCachedCount : 0
            return "- \(acct.displayName): msgs=\(acct.messageCount), bodies=\(acct.bodyCachedCount), indexed=\(acct.indexedCount), missing=\(acct.missingCount), uncached=\(uncached), coverage=\(SearchIndexHealthReport.formattedCoveragePct(acct.coveragePct))"
        }.joined(separator: "\n")
        let shadowLines = report.shadowTables.prefix(8).map {
            "- \($0.tableName): \($0.sizeAvailable ? "\($0.estimatedBytes) bytes" : "size unavailable")"
        }.joined(separator: "\n")
        let glossarySection = glossaryPromptSection(entries: glossary)
        let targetLangName = AppLanguage.from(code: outputLocale) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English (en)"

        return """
        You are Plume Mail's AI Multilingual FTS5 Search Recall Doctor. Analyze the privacy-safe SQLite FTS5 telemetry below (no email content exists here) and return ONLY valid JSON (no markdown fences).
        Primary UI language is \(targetLangName), and you MUST provide BOTH Simplified Chinese (`*Zh`) and English (`*En`) fields.
        Keep `recallScore` aligned near local baseline \(localReport.recallScore) (0..100), `overallSeverity` in `optimal|advisory|critical`, `cjkRecallGrade` in `high|medium|limited`, `kind` in `cjk_tokenizer_boundary_risk|missing_fts_coverage_gap|uncached_body_blind_spot|orphan_index_drift|integrity_failure|shadow_table_bloat`, and `recommendedAction` / `recommendedMaintenanceSequence` items in `integrity_check|optimize|rebuild` (or null).
        \(glossarySection)
        Schema:
        {"recallScore":95,"overallSeverity":"optimal","cjkRecallGrade":"high","tokenizerProfileZh":"","tokenizerProfileEn":"","executiveSummaryZh":"","executiveSummaryEn":"","findings":[{"severity":"advisory","kind":"cjk_tokenizer_boundary_risk","titleZh":"","titleEn":"","detailZh":"","detailEn":"","recommendedAction":null}],"recommendedMaintenanceSequence":["optimize"]}

        Telemetry:
        status=\(report.status.rawValue), tokenizer=\(report.tokenizer), messages=\(report.messageCount), bodyCached=\(report.bodyCachedCount), ftsRows=\(report.ftsRowCount), missing=\(report.missingFtsCount), orphan=\(report.orphanFtsCount), coverage=\(SearchIndexHealthReport.formattedCoveragePct(report.coveragePct)), integrityOk=\(report.integrityOk.map { $0 ? "true" : "false" } ?? "null"), ftsTotalBytes=\(report.ftsTotalBytes)
        Accounts:
        \(acctLines.isEmpty ? "- none" : acctLines)
        ShadowTables:
        \(shadowLines.isEmpty ? "- none" : shadowLines)
        """
    }

    public static func buildQueryPackPrompt(
        intent: String,
        tokenizer: String,
        glossary: [TranslationGlossaryEntry],
        outputLocale: String
    ) -> String {
        let glossarySection = glossaryPromptSection(entries: glossary)
        let uiHint = AppLanguage.from(code: outputLocale) == .zhHans ? "zh-Hans" : "en"

        return """
        You are Plume Mail's Cross-Language FTS5 Search Compiler. Convert the user's natural-language search intent into a practical FTS5-safe Plume Mail query pack and return ONLY valid JSON (no markdown fences).
        Plume Mail supported search operators: `from:<email_or_domain>`, `to:<email>`, `has:attachment`, `is:unread|read|starred|vip`, `after:YYYY-MM-DD`, `before:YYYY-MM-DD`, `"exact quoted phrase"`, and space-separated keywords.
        Active SQLite FTS5 tokenizer: `\(tokenizer)`.
        CRITICAL FACT GUARD RULES:
        1. Preserve EVERY explicit email address, domain, invoice/order ID, number, and `"quoted phrase"` from the user intent VERBATIM inside `compiledQuery`.
        2. If `tokenizer` contains `trigram`, prefer `cjkFallbackTerms` of >= 3 characters so trigram substring matching hits reliably; also include bilingual ZH/EN keywords.
        3. Provide `explanationZh` and `explanationEn` plus `reasoningSummary` (preferred UI locale: \(uiHint)).
        \(glossarySection)
        Schema:
        {"compiledQuery":"","primaryKeywordsZh":[""],"primaryKeywordsEn":[""],"cjkFallbackTerms":[""],"explanationZh":"","explanationEn":"","reasoningSummary":""}

        User Intent:
        \(intent)
        """
    }

    public static func glossaryPromptSection(entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !active.isEmpty else { return "" }
        let lines = active.prefix(20).map { entry -> String in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return (entry.preserveOriginal || tgt.isEmpty) ? "- Preserve `\(src)` verbatim" : "- Map `\(src)` <-> `\(tgt)`"
        }.joined(separator: "\n")
        return "GLOSSARY LOCKED TERMS (strictly enforce):\n\(lines)"
    }

    public static func glossaryParams(from entries: [TranslationGlossaryEntry]) -> [TranslationGlossaryParam] {
        entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .compactMap { $0.toRpcParam() }
    }

    // MARK: - Resilient JSON Parsers

    public static func extractJSONObject(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            if lines.count >= 2 {
                var collected: [Substring] = []
                for line in lines.dropFirst() {
                    if line.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") { break }
                    collected.append(line)
                }
                text = collected.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0
        var inString = false
        var escaped = false
        var idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if escaped { escaped = false }
            else if ch == "\\" && inString { escaped = true }
            else if ch == "\"" { inString.toggle() }
            else if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 { return String(text[start...idx]) }
                }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    public static func parseDiagnosisResponse(
        _ rawText: String,
        report: SearchIndexHealthReport,
        localFallback: SearchIndexAiDiagnosisReport
    ) -> SearchIndexAiDiagnosisReport {
        _ = report
        guard let jsonStr = extractJSONObject(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return localFallback
        }

        let score = (obj["recallScore"] as? Int) ?? Int((obj["recallScore"] as? Double) ?? Double(localFallback.recallScore))
        let severity = SearchIndexAiSeverity(rawValue: (obj["overallSeverity"] as? String ?? "").lowercased()) ?? localFallback.overallSeverity
        let cjkGrade = SearchIndexAiCjkGrade(rawValue: (obj["cjkRecallGrade"] as? String ?? "").lowercased()) ?? localFallback.cjkRecallGrade
        let tokZh = nonEmpty(obj["tokenizerProfileZh"] as? String) ?? localFallback.tokenizerProfileZh
        let tokEn = nonEmpty(obj["tokenizerProfileEn"] as? String) ?? localFallback.tokenizerProfileEn
        let sumZh = nonEmpty(obj["executiveSummaryZh"] as? String) ?? localFallback.executiveSummaryZh
        let sumEn = nonEmpty(obj["executiveSummaryEn"] as? String) ?? localFallback.executiveSummaryEn

        let rawFindings = obj["findings"] as? [[String: Any]] ?? []
        let parsedFindings: [SearchIndexAiFinding] = rawFindings.enumerated().compactMap { idx, item in
            let titleZh = nonEmpty(item["titleZh"] as? String)
            let titleEn = nonEmpty(item["titleEn"] as? String)
            let detailZh = nonEmpty(item["detailZh"] as? String)
            let detailEn = nonEmpty(item["detailEn"] as? String)
            guard let tZh = titleZh ?? titleEn, let tEn = titleEn ?? titleZh,
                  let dZh = detailZh ?? detailEn, let dEn = detailEn ?? detailZh else { return nil }
            let sev = SearchIndexAiSeverity(rawValue: (item["severity"] as? String ?? "").lowercased()) ?? .advisory
            let kind = SearchIndexAiFindingKind(rawValue: (item["kind"] as? String ?? "").lowercased()) ?? .cjkTokenizerBoundaryRisk
            let recAction = nonEmpty(item["recommendedAction"] as? String).flatMap { SearchIndexAction(rawValue: $0.lowercased()) }
            return SearchIndexAiFinding(
                id: "ai-finding-\(idx)-\(fnv1a64(tEn))", severity: sev, kind: kind,
                titleZh: tZh, titleEn: tEn, detailZh: dZh, detailEn: dEn, recommendedAction: recAction
            )
        }

        let rawSeq = (obj["recommendedMaintenanceSequence"] as? [String]) ?? []
        let parsedSeq = deduplicateActions(rawSeq.compactMap { SearchIndexAction(rawValue: $0.lowercased()) })

        return SearchIndexAiDiagnosisReport(
            recallScore: min(100, max(0, score)), overallSeverity: severity,
            tokenizerProfileZh: tokZh, tokenizerProfileEn: tokEn, cjkRecallGrade: cjkGrade,
            findings: parsedFindings.isEmpty ? localFallback.findings : Array(parsedFindings.prefix(6)),
            executiveSummaryZh: sumZh, executiveSummaryEn: sumEn,
            recommendedMaintenanceSequence: parsedSeq.isEmpty ? localFallback.recommendedMaintenanceSequence : parsedSeq,
            isDemoFallback: false, fromCache: false, generatedAtIso: isoTimestampNow()
        )
    }

    public static func parseQueryPackResponse(
        _ rawText: String,
        intent: String,
        tokenizer: String,
        fallback: SearchIndexAiQueryPack,
        localeCode: String = "en"
    ) -> SearchIndexAiQueryPack {
        _ = tokenizer
        guard let jsonStr = extractJSONObject(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return fallback
        }

        let compiled = nonEmpty(obj["compiledQuery"] as? String) ?? fallback.compiledQuery
        let kwZh = nonEmptyStringArray(obj["primaryKeywordsZh"]) ?? fallback.primaryKeywordsZh
        let kwEn = nonEmptyStringArray(obj["primaryKeywordsEn"]) ?? fallback.primaryKeywordsEn
        let cjkFallback = nonEmptyStringArray(obj["cjkFallbackTerms"]) ?? fallback.cjkFallbackTerms
        let expZh = nonEmpty(obj["explanationZh"] as? String) ?? fallback.explanationZh
        let expEn = nonEmpty(obj["explanationEn"] as? String) ?? fallback.explanationEn
        let reasoning = nonEmpty(obj["reasoningSummary"] as? String) ?? fallback.reasoningSummary
        let guardReport = verifyFactGuard(intent: intent, compiledQuery: compiled, localeCode: localeCode)

        return SearchIndexAiQueryPack(
            originalIntent: intent, compiledQuery: compiled,
            primaryKeywordsZh: kwZh, primaryKeywordsEn: kwEn, cjkFallbackTerms: cjkFallback,
            explanationZh: expZh, explanationEn: expEn, factGuard: guardReport,
            reasoningSummary: reasoning, isDemoFallback: false, fromCache: false
        )
    }

    // MARK: - Deterministic Fact Guard Verifier

    public static func verifyFactGuard(
        intent: String,
        pack: SearchIndexAiQueryPack,
        localeCode: String = "en"
    ) -> SearchIndexAiFactGuardReport {
        verifyFactGuard(intent: intent, compiledQuery: pack.compiledQuery, localeCode: localeCode)
    }

    public static func verifyFactGuard(
        intent: String,
        compiledQuery: String,
        localeCode: String = "en"
    ) -> SearchIndexAiFactGuardReport {
        let emails = extractMatches(pattern: #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#, in: intent)
        let emailDomains = Set(emails.compactMap { $0.split(separator: "@").last.map { String($0).lowercased() } })
        let rawDomains = extractMatches(
            pattern: #"(?<![A-Za-z0-9@._\-])[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.(?:com|org|net|io|ai|co|dev|app|jp|cn|uk|de|fr|edu|gov|co\.jp|com\.cn|co\.uk)(?![A-Za-z0-9\-])"#,
            in: intent
        )
        let domains = rawDomains.filter { !emailDomains.contains($0.lowercased()) }
        let quoted = extractQuotedTokens(in: intent)
        let rawIds = extractMatches(pattern: #"(?<![A-Za-z0-9._\-])(?:[A-Za-z]{1,8}[-_#])?\d[\dA-Za-z\-_.]{1,}(?![A-Za-z0-9._\-])"#, in: intent)
        let identifiers = rawIds.filter { tok in
            let lower = tok.lowercased()
            return !emails.contains { $0.lowercased().contains(lower) }
                && !domains.contains { $0.lowercased().contains(lower) }
                && !quoted.contains { $0.lowercased().contains(lower) }
        }

        let queryLower = compiledQuery.lowercased()
        let (presEmails, missEmails) = partitionTokens(emails, queryLower: queryLower)
        let (presDomains, missDomains) = partitionTokens(domains, queryLower: queryLower)
        let (presIds, missIds) = partitionTokens(identifiers, queryLower: queryLower)
        let (presQuotes, missQuotes) = partitionTokens(quoted, queryLower: queryLower)

        var warnings: [String] = []
        warnings.append(contentsOf: missEmails.map { SearchIndexAiDoctorL10n.format("fts_ai.guard.missing_email", localeCode: localeCode, $0) })
        warnings.append(contentsOf: missDomains.map { SearchIndexAiDoctorL10n.format("fts_ai.guard.missing_domain", localeCode: localeCode, $0) })
        warnings.append(contentsOf: missIds.map { SearchIndexAiDoctorL10n.format("fts_ai.guard.missing_id", localeCode: localeCode, $0) })
        warnings.append(contentsOf: missQuotes.map { SearchIndexAiDoctorL10n.format("fts_ai.guard.missing_quote", localeCode: localeCode, $0) })

        return SearchIndexAiFactGuardReport(
            preservedEmails: presEmails, missingEmails: missEmails,
            preservedDomains: presDomains, missingDomains: missDomains,
            preservedIdentifiers: presIds, missingIdentifiers: missIds,
            preservedQuotedTokens: presQuotes, missingQuotedTokens: missQuotes,
            warnings: warnings
        )
    }

    // MARK: - Bilingual Markdown Diagnostic Exporter

    public static func exportBilingualDiagnosticBrief(
        report: SearchIndexHealthReport,
        diagnosis: SearchIndexAiDiagnosisReport,
        localeCode: String = "en"
    ) -> String {
        let checkedStr = ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: TimeInterval(report.checkedAtTs)))
        let integrityText: String = switch report.integrityOk {
        case .some(true): "PASS"
        case .some(false): "FAIL (\(report.integrityDetail ?? "unknown"))"
        case .none: "NOT_RUN"
        }

        var lines: [String] = [
            "# Plume Mail — AI Multilingual FTS5 Search Recall Audit (ZH / EN)", "",
            "- **Multilingual Recall Score / 召回评分**: `\(diagnosis.recallScore)/100` (`\(diagnosis.overallSeverity.rawValue)`)",
            "- **CJK Recall Grade / 中日韩召回等级**: `\(diagnosis.cjkRecallGrade.rawValue)`",
            "- **Active FTS5 Tokenizer / 分词器**: `\(report.tokenizer)`",
            "- **Index Status / 索引状态**: `\(report.status.rawValue)` · Coverage \(SearchIndexHealthReport.formattedCoveragePct(report.coveragePct)) · Integrity \(integrityText)",
            "- **Checked At / 检查时间**: `\(checkedStr)`", "",
            "## Executive Diagnosis / 双语诊断摘要", "",
            "- **中文摘要**: \(diagnosis.executiveSummaryZh)",
            "- **English Summary**: \(diagnosis.executiveSummaryEn)", "",
            "## Tokenizer Profile / 分词器画像", "",
            "- **中文**: \(diagnosis.tokenizerProfileZh)",
            "- **English**: \(diagnosis.tokenizerProfileEn)", "",
            "## Per-Account Recall Coverage / 按账户覆盖明细", "",
            "| Account | Messages | Bodies Cached | Indexed | Missing | Uncached Bodies | Coverage |",
            "| --- | ---: | ---: | ---: | ---: | ---: | ---: |",
        ]

        if report.accounts.isEmpty {
            lines.append("| — | 0 | 0 | 0 | 0 | 0 | 100% |")
        } else {
            for acct in report.accounts {
                let uncached = acct.messageCount > acct.bodyCachedCount ? acct.messageCount - acct.bodyCachedCount : 0
                lines.append("| \(acct.displayName) | \(acct.messageCount) | \(acct.bodyCachedCount) | \(acct.indexedCount) | \(acct.missingCount) | \(uncached) | \(SearchIndexHealthReport.formattedCoveragePct(acct.coveragePct)) |")
            }
        }

        lines.append(contentsOf: ["", "## Findings / 诊断发现", ""])
        for finding in diagnosis.findings {
            let actionTag = finding.recommendedAction.map { " · Action: `\($0.rawValue)`" } ?? ""
            lines.append("- **[\(finding.severity.rawValue.uppercased())]** \(finding.titleZh) / \(finding.titleEn)\(actionTag)")
            lines.append("  - 中文：\(finding.detailZh)")
            lines.append("  - English：\(finding.detailEn)")
        }

        lines.append(contentsOf: ["", "## Recommended Maintenance Checklist / 推荐维护顺序", ""])
        for (idx, action) in diagnosis.recommendedMaintenanceSequence.enumerated() {
            lines.append("\(idx + 1). [ ] `\(action.rawValue)` — \(action.label(localeCode: localeCode))")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Deterministic Demo & Offline Query Pack Fallback

    public static func demoQueryPack(
        intent: String,
        tokenizer: String,
        glossary: [TranslationGlossaryEntry] = [],
        isDemo: Bool = true,
        localeCode: String = "en"
    ) -> SearchIndexAiQueryPack {
        let trimmed = intent.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let tokNote = tokenizer.lowercased().contains("trigram")
            ? "trigram (3+ char CJK substring ready)"
            : "\(tokenizer) (word-boundary mode; paired with EN synonyms)"

        var zhTerms: [String] = []
        var enTerms: [String] = []
        var cjkSafe: [String] = []
        var operators: [String] = []
        var expZh = ""
        var expEn = ""

        if lower.contains("stripe") || lower.contains("发票") || lower.contains("invoice") || lower.contains("收据") || lower.contains("receipt") {
            zhTerms = ["发票", "收据", "付款凭证", "对账单"]
            enTerms = ["invoice", "receipt", "billing", "payment"]
            cjkSafe = ["发票凭证", "付款收据", "电子发票"]
            if lower.contains("附件") || lower.contains("attachment") { operators.append("has:attachment") }
            expZh = "同步匹配中文「发票/收据/付款凭证」与英文 `invoice/receipt/billing`，保留发件邮箱与发票编号并过滤附件邮件。"
            expEn = "Bridges Chinese invoice/receipt terms with English `invoice/receipt/billing`, preserves exact sender/ID tokens, and narrows to attachments when requested."
        } else if lower.contains("nda") || lower.contains("合同") || lower.contains("保密") || lower.contains("contract") || lower.contains("master services") {
            zhTerms = ["保密协议", "合同", "修订条款", "法务"]
            enTerms = ["NDA", "contract", "redline", "agreement"]
            cjkSafe = ["保密协议", "修订条款", "主服务协议"]
            expZh = "联合检索中英文保密协议与合同修订关键词，原样锁定引号短语以确保精确短语命中。"
            expEn = "Combines bilingual NDA/contract terminology and locks quoted legal phrases verbatim for precision recall."
        } else if lower.contains("东京") || lower.contains("tokyo") || lower.contains("yamato") || lower.contains("清关") || lower.contains("报价") || lower.contains("shipment") {
            zhTerms = ["清关发票", "提单", "报价单", "供应商"]
            enTerms = ["customs", "waybill", "quotation", "invoice"]
            cjkSafe = ["清关发票", "东京供应商", "物流提单"]
            expZh = "针对跨境供应链邮件扩展「清关/提单/报价单」与英文 `customs/waybill/quotation`，并锁定供应商域名。"
            expEn = "Expands cross-border logistics terms (`customs`, `waybill`, `quotation`) alongside 3+ char CJK phrases and preserves the vendor domain."
        } else if lower.contains("vip") || lower.contains("未读") || lower.contains("unread") || lower.contains("审批") || lower.contains("budget") {
            zhTerms = ["审批", "截止日期", "待办跟进"]
            enTerms = ["approval", "deadline", "follow-up"]
            cjkSafe = ["待办跟进", "截止日期", "审批确认"]
            operators = ["is:unread", "is:vip"]
            expZh = "自动映射 `is:unread is:vip` 状态过滤符，并结合中英文「审批/截止日期」扩展词检索关键跟进邮件。"
            expEn = "Maps `is:unread is:vip` status filters and expands bilingual approval/deadline terms while preserving quoted budget tokens."
        } else {
            let splitWords = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            let cjkWords = splitWords.filter { containsCJK($0) }
            let asciiWords = splitWords.filter { !containsCJK($0) && !$0.contains("@") && !$0.contains(":") }
            zhTerms = cjkWords.isEmpty ? ["邮件检索", "跨语言"] : Array(cjkWords.prefix(4))
            enTerms = asciiWords.isEmpty ? ["search", "summary"] : Array(asciiWords.prefix(4))
            cjkSafe = zhTerms.filter { $0.count >= 3 }
            if cjkSafe.isEmpty { cjkSafe = ["邮件主题", "附件正文"] }
            expZh = "基于当前分词器（\(tokNote)）生成中英文核心关键词，并由事实守卫锁定所有邮箱、域名、数字编号与引号短语。"
            expEn = "Compiles bilingual keywords calibrated for `\(tokNote)` while preserving every email, domain, numeric ID, and quoted phrase via Fact Guard."
        }

        let baselineGuard = verifyFactGuard(intent: trimmed, compiledQuery: "", localeCode: localeCode)
        var preservedParts: [String] = operators
        preservedParts.append(contentsOf: baselineGuard.missingEmails.map { "from:\($0)" })
        preservedParts.append(contentsOf: baselineGuard.missingDomains)
        preservedParts.append(contentsOf: baselineGuard.missingIdentifiers)
        preservedParts.append(contentsOf: baselineGuard.missingQuotedTokens.map { "\"\($0)\"" })
        for entry in glossary where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if !src.isEmpty && trimmed.localizedCaseInsensitiveContains(src) && !tgt.isEmpty && !entry.preserveOriginal {
                enTerms.append(tgt)
            }
        }

        let coreKeywords = Array((zhTerms.prefix(2) + enTerms.prefix(3)).map { $0 })
        let compiledQuery = deduplicateStrings(preservedParts + coreKeywords).joined(separator: " ")
        let verifiedGuard = verifyFactGuard(intent: trimmed, compiledQuery: compiledQuery, localeCode: localeCode)

        return SearchIndexAiQueryPack(
            originalIntent: trimmed, compiledQuery: compiledQuery,
            primaryKeywordsZh: deduplicateStrings(zhTerms), primaryKeywordsEn: deduplicateStrings(enTerms),
            cjkFallbackTerms: deduplicateStrings(cjkSafe), explanationZh: expZh, explanationEn: expEn,
            factGuard: verifiedGuard,
            reasoningSummary: "Tokenizer=\(tokNote) | Preserved=\(verifiedGuard.preservedCount)/\(verifiedGuard.checkedCount) exact tokens",
            isDemoFallback: isDemo, fromCache: false
        )
    }

    // MARK: - Private Helpers

    private static func buildExecutiveSummaryZh(report: SearchIndexHealthReport, score: Int, cjkGrade: SearchIndexAiCjkGrade, uncachedBodies: UInt64) -> String {
        let cov = SearchIndexHealthReport.formattedCoveragePct(report.coveragePct)
        let gradeText = cjkGrade.localizedLabel(localeCode: "zh-Hans")
        if report.integrityOk == false {
            return "多语种召回评分 \(score)/100（\(gradeText)）：检测到 FTS5 完整性错误，建议立即执行「重建索引」以恢复全文检索。"
        }
        if report.missingFtsCount > 0 || report.orphanFtsCount > 0 {
            return "多语种召回评分 \(score)/100（\(gradeText)）：当前索引覆盖率 \(cov)，存在 \(report.missingFtsCount) 封漏索引与 \(report.orphanFtsCount) 条孤儿记录，建议重建索引。"
        }
        if uncachedBodies > 0 {
            return "多语种召回评分 \(score)/100（\(gradeText)）：索引覆盖率 \(cov)，但有 \(uncachedBodies) 封邮件尚未缓存正文，正文关键词暂无法离线命中。"
        }
        return "多语种召回评分 \(score)/100（\(gradeText)）：全部 \(report.ftsRowCount) 封邮件已同步至 `\(report.tokenizer)` FTS5 索引，中/英/日混合检索处于健康状态。"
    }

    private static func buildExecutiveSummaryEn(report: SearchIndexHealthReport, score: Int, cjkGrade: SearchIndexAiCjkGrade, uncachedBodies: UInt64) -> String {
        let cov = SearchIndexHealthReport.formattedCoveragePct(report.coveragePct)
        let gradeText = cjkGrade.localizedLabel(localeCode: "en")
        if report.integrityOk == false {
            return "Multilingual recall score \(score)/100 (\(gradeText)): FTS5 integrity check failed — run Rebuild Index immediately to restore consistent full-text hits."
        }
        if report.missingFtsCount > 0 || report.orphanFtsCount > 0 {
            return "Multilingual recall score \(score)/100 (\(gradeText)): coverage is \(cov) with \(report.missingFtsCount) missing and \(report.orphanFtsCount) orphan rows; Rebuild Index recommended."
        }
        if uncachedBodies > 0 {
            return "Multilingual recall score \(score)/100 (\(gradeText)): FTS coverage is \(cov), though \(uncachedBodies) messages lack cached bodies and are only searchable by subject/sender."
        }
        return "Multilingual recall score \(score)/100 (\(gradeText)): all \(report.ftsRowCount) messages are synchronized under `\(report.tokenizer)` for healthy cross-language recall."
    }

    private static func partitionTokens(_ tokens: [String], queryLower: String) -> ([String], [String]) {
        var preserved: [String] = []
        var missing: [String] = []
        for token in tokens {
            if queryLower.contains(token.lowercased()) { preserved.append(token) } else { missing.append(token) }
        }
        return (preserved, missing)
    }

    private static func deduplicateActions(_ actions: [SearchIndexAction]) -> [SearchIndexAction] {
        var seen: Set<SearchIndexAction> = []
        return actions.filter { seen.insert($0).inserted }
    }

    private static func deduplicateStrings(_ items: [String]) -> [String] {
        var seen: Set<String> = []
        var out: [String] = []
        for item in items {
            let trimmed = item.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && seen.insert(trimmed.lowercased()).inserted { out.append(trimmed) }
        }
        return out
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func nonEmptyStringArray(_ raw: Any?) -> [String]? {
        guard let items = raw as? [String] else { return nil }
        let cleaned = items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return cleaned.isEmpty ? nil : cleaned
    }

    private static func containsCJK(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            switch $0.value {
            case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0x3040...0x30FF, 0xAC00...0xD7AF: true
            default: false
            }
        }
    }

    private static func extractMatches(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen: Set<String> = []
        return regex.matches(in: text, range: nsRange).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let token = String(text[range])
            return seen.insert(token.lowercased()).inserted ? token : nil
        }
    }

    private static func extractQuotedTokens(in text: String) -> [String] {
        let patterns = [#"\"([^\"]{2,})\""#, #"“([^”]{2,})”"#, #"「([^」]{2,})」"#]
        var seen: Set<String> = []
        var results: [String] = []
        for pat in patterns {
            guard let regex = try? NSRegularExpression(pattern: pat) else { continue }
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, range: nsRange) where match.numberOfRanges > 1 {
                guard let range = Range(match.range(at: 1), in: text) else { continue }
                let token = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !token.isEmpty && seen.insert(token.lowercased()).inserted { results.append(token) }
            }
        }
        return results
    }

    private static func isoTimestampNow() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}
