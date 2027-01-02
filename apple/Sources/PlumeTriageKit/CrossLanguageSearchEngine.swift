import Foundation
import PlumeModels

/// Pure, deterministic query manipulation, built-in multilingual workplace lexicon,
/// and AI response parser for cross-language bilingual email search recall.
public enum CrossLanguageSearchEngine: Sendable {
    public static let maxOrGroupTerms = 8
    public static let maxSuggestedTerms = 4

    private struct LexiconGroup: Sendable {
        let zh: [String]
        let en: [String]
        let ja: [String]
    }

    /// 24 high-frequency workplace bilingual/trilingual email topic clusters.
    private static let lexiconGroups: [LexiconGroup] = [
        LexiconGroup(zh: ["发票", "收据"], en: ["invoice", "receipt"], ja: ["請求書", "領収書"]),
        LexiconGroup(zh: ["账单", "对账单"], en: ["bill", "invoice", "billing"], ja: ["請求書"]),
        LexiconGroup(zh: ["合同", "协议"], en: ["contract", "agreement", "MSA"], ja: ["契約書"]),
        LexiconGroup(zh: ["续约", "续费"], en: ["renewal", "subscription", "addendum"], ja: ["更新"]),
        LexiconGroup(zh: ["会议", "例会"], en: ["meeting", "standup", "agenda", "invite"], ja: ["会議"]),
        LexiconGroup(zh: ["评审", "复盘"], en: ["review", "sign-off", "feedback"], ja: ["レビュー"]),
        LexiconGroup(zh: ["机票", "航班"], en: ["flight", "itinerary", "boarding"], ja: ["航空券"]),
        LexiconGroup(zh: ["行程", "出差", "旅行"], en: ["itinerary", "trip", "flight"], ja: ["旅程"]),
        LexiconGroup(zh: ["快递", "物流", "发货"], en: ["delivery", "tracking", "shipment"], ja: ["配送"]),
        LexiconGroup(zh: ["验证码", "校验码"], en: ["verification", "code", "otp"], ja: ["認証コード"]),
        LexiconGroup(zh: ["报价", "报价单"], en: ["quote", "proposal", "pricing"], ja: ["見積書"]),
        LexiconGroup(zh: ["报销", "费用"], en: ["reimbursement", "expense"], ja: ["経費精算"]),
        LexiconGroup(zh: ["安全", "告警"], en: ["security", "alert", "audit"], ja: ["セキュリティ"]),
        LexiconGroup(zh: ["周报", "简报", "日报"], en: ["weekly", "digest", "dispatch", "newsletter"], ja: ["週報"]),
        LexiconGroup(zh: ["折扣", "促销", "大促"], en: ["discount", "sale", "offer"], ja: ["セール"]),
        LexiconGroup(zh: ["退款", "退费"], en: ["refund", "reimbursement", "credit"], ja: ["返金"]),
        LexiconGroup(zh: ["订单", "采购"], en: ["order", "shipment", "purchase"], ja: ["注文"]),
        LexiconGroup(zh: ["设计", "视觉"], en: ["design", "palette", "review"], ja: ["デザイン"]),
        LexiconGroup(zh: ["邀请", "邀约"], en: ["invite", "invitation", "RSVP"], ja: ["招待"]),
        LexiconGroup(zh: ["审批", "签署"], en: ["approval", "sign-off", "signature"], ja: ["承認"]),
        LexiconGroup(zh: ["面试", "招聘"], en: ["interview", "hiring", "offer"], ja: ["面接"]),
        LexiconGroup(zh: ["付款", "结算", "预算"], en: ["payment", "settlement", "budget"], ja: ["支払い"]),
        LexiconGroup(zh: ["税务", "税票", "完税"], en: ["tax", "withholding", "invoice"], ja: ["税金"]),
        LexiconGroup(zh: ["里程碑", "路线图", "项目"], en: ["milestone", "roadmap", "project"], ja: ["マイルストーン"]),
    ]

    private static let ignoredMetaTokens: Set<String> = [
        "email", "emails", "mail", "search", "keyword", "keywords", "query", "term", "terms",
        "expansion", "primary", "source", "target", "language", "list", "concise", "topic",
        "synonym", "synonyms", "equivalent", "equivalents", "translation", "translated",
        "english", "chinese", "japanese", "format", "example", "output", "result", "none",
        "邮件", "搜索", "检索", "关键词", "扩展", "等价词", "同义词", "原词", "主题", "翻译",
    ]

    // MARK: - Normalization & Cache Keys

    public static func normalizedKeyword(_ raw: String) -> String {
        sanitizeTerm(raw).lowercased()
    }

    public static func cacheKey(for keyword: String) -> String {
        "xlang_search:\(normalizedKeyword(keyword))"
    }

    public static func sanitizeTerm(_ raw: String) -> String {
        let stripped = raw
            .replacingOccurrences(of: "|", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'`“”‘’.,;!?()[]{}<>•-–—·"))
        let collapsed = stripped
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .joined(separator: " ")
        return collapsed
    }

    // MARK: - Query Extraction & Lossless OR-Group Mutation

    /// Extracts the primary free-text keyword from `searchText`, skipping all structured
    /// Search 2.0 operators (`from:`, `to:`, `has:`, `is:`, `after:`, `before:`, `category:`,
    /// `label:`, `account:`). If the primary term is already an `a|b|c` OR-group, returns `a`.
    public static func extractPrimaryKeyword(from searchText: String) -> String? {
        let parsed = SearchQueryParser.parse(searchText)
        guard let firstTerm = parsed.textTerms.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return nil
        }
        let head = firstTerm
            .split(separator: "|", omittingEmptySubsequences: true)
            .map { sanitizeTerm(String($0)) }
            .first(where: { !$0.isEmpty })
        guard let candidate = head, !candidate.isEmpty else {
            return nil
        }
        // Avoid noisy flicker on a single ASCII character while typing.
        guard candidate.count >= 2 || containsEastAsianScript(candidate) else {
            return nil
        }
        return candidate
    }

    /// Returns all active terms in the primary OR-group (including the source keyword at index 0).
    public static func activeOrTerms(in searchText: String) -> [String] {
        let parsed = SearchQueryParser.parse(searchText)
        guard let target = primaryTerm(in: parsed) else { return [] }
        return splitUniqueOrTerms(target)
    }

    /// Returns only the expanded cross-language terms (excluding the primary source term).
    public static func activeExpandedTerms(in searchText: String) -> [String] {
        let all = activeOrTerms(in: searchText)
        guard all.count > 1 else { return [] }
        return Array(all.dropFirst())
    }

    /// Toggles `term` in or out of the primary `|` OR-group while preserving every structured
    /// operator chip (`from:`, `after:`, `has:attachment`, etc.) losslessly.
    public static func togglingExpandedTerm(_ term: String, in searchText: String) -> String {
        let cleanTerm = sanitizeTerm(term)
        guard !cleanTerm.isEmpty else { return searchText }

        var parsed = SearchQueryParser.parse(searchText)
        guard let idx = primaryTermIndex(in: parsed) else { return searchText }

        var parts = splitUniqueOrTerms(parsed.textTerms[idx])
        guard !parts.isEmpty else { return searchText }

        if let existingIdx = parts.firstIndex(where: { $0.caseInsensitiveCompare(cleanTerm) == .orderedSame }) {
            // Never remove the original source keyword at index 0.
            if existingIdx > 0 {
                parts.remove(at: existingIdx)
            }
        } else if parts.count < maxOrGroupTerms {
            parts.append(cleanTerm)
        }

        parsed.textTerms[idx] = parts.joined(separator: "|")
        return parsed.toQueryString()
    }

    /// Applies all supplied `terms` into the primary `|` OR-group alongside `sourceTerm`,
    /// preserving all structured operators losslessly.
    public static func applyingAllExpandedTerms(
        _ terms: [String],
        sourceTerm: String,
        in searchText: String
    ) -> String {
        var parsed = SearchQueryParser.parse(searchText)
        let cleanSource = sanitizeTerm(sourceTerm)

        let targetIdx: Int
        if let idx = primaryTermIndex(in: parsed) {
            targetIdx = idx
        } else if !cleanSource.isEmpty {
            parsed.textTerms.insert(cleanSource, at: 0)
            targetIdx = 0
        } else {
            return searchText
        }

        var parts = splitUniqueOrTerms(parsed.textTerms[targetIdx])
        if parts.isEmpty, !cleanSource.isEmpty {
            parts.append(cleanSource)
        }

        for raw in terms {
            guard parts.count < maxOrGroupTerms else { break }
            let clean = sanitizeTerm(raw)
            guard !clean.isEmpty else { continue }
            if !parts.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
                parts.append(clean)
            }
        }

        parsed.textTerms[targetIdx] = parts.joined(separator: "|")
        return parsed.toQueryString()
    }

    /// Strips expanded `|` alternatives from the search bar, leaving only the original source keyword
    /// and all structured operators intact.
    public static func clearingExpandedTerms(in searchText: String) -> String {
        var parsed = SearchQueryParser.parse(searchText)
        var changed = false
        for idx in parsed.textTerms.indices {
            if parsed.textTerms[idx].contains("|") {
                let parts = splitUniqueOrTerms(parsed.textTerms[idx])
                if let first = parts.first {
                    parsed.textTerms[idx] = first
                    changed = true
                }
            }
        }
        return changed ? parsed.toQueryString() : searchText
    }

    // MARK: - Language Detection & Local Lexicon

    public static func detectLanguageTag(for term: String) -> String {
        var hasKana = false
        var hasHan = false
        for scalar in term.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) {
                hasKana = true
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                hasHan = true
            }
        }
        if hasKana { return "JA" }
        if hasHan { return "ZH" }
        return "EN"
    }

    public static func containsEastAsianScript(_ text: String) -> Bool {
        let tag = detectLanguageTag(for: text)
        return tag == "ZH" || tag == "JA"
    }

    public static func preferredAiTargetLanguage(for keyword: String) -> String {
        let tag = detectLanguageTag(for: keyword)
        return tag == "EN" ? "zh-Hans" : "en"
    }

    /// Instant zero-latency lookup against the built-in 24-cluster ZH/EN/JA workplace lexicon.
    public static func localExpansion(
        for keyword: String,
        activeTerms: [String] = []
    ) -> CrossLanguageSearchExpansion? {
        let clean = sanitizeTerm(keyword)
        guard !clean.isEmpty else { return nil }
        let lower = clean.lowercased()
        let sourceLang = detectLanguageTag(for: clean)

        let matchedGroups = matchLexiconGroups(clean: clean, lower: lower)
        guard !matchedGroups.isEmpty else { return nil }

        var rawCandidates: [(String, String)] = []
        for group in matchedGroups {
            switch sourceLang {
            case "ZH":
                rawCandidates.append(contentsOf: group.en.map { ($0, "EN") })
                rawCandidates.append(contentsOf: group.ja.map { ($0, "JA") })
            case "JA":
                rawCandidates.append(contentsOf: group.en.map { ($0, "EN") })
                rawCandidates.append(contentsOf: group.zh.map { ($0, "ZH") })
            default:
                rawCandidates.append(contentsOf: group.zh.map { ($0, "ZH") })
                rawCandidates.append(contentsOf: group.ja.map { ($0, "JA") })
                rawCandidates.append(contentsOf: group.en.map { ($0, "EN") })
            }
        }

        let suggestions = buildUniqueSuggestions(
            from: rawCandidates,
            excluding: clean,
            activeTerms: activeTerms,
            limit: maxSuggestedTerms
        )
        guard !suggestions.isEmpty else { return nil }

        return CrossLanguageSearchExpansion(
            sourceTerm: clean,
            suggestions: suggestions,
            latencyMs: 0,
            isDemoFallback: false,
            fromCache: false,
            source: .localDictionary
        )
    }

    /// Offline `--demo` mode AI expansion fallback.
    public static func demoExpansion(
        for keyword: String,
        activeTerms: [String] = []
    ) -> CrossLanguageSearchExpansion {
        let clean = sanitizeTerm(keyword)
        if let local = localExpansion(for: clean, activeTerms: activeTerms) {
            return CrossLanguageSearchExpansion(
                sourceTerm: clean,
                suggestions: local.suggestions,
                latencyMs: 42,
                isDemoFallback: true,
                fromCache: false,
                source: .demoFallback
            )
        }

        let sourceLang = detectLanguageTag(for: clean)
        let fallbackCandidates: [(String, String)]
        if sourceLang == "ZH" {
            fallbackCandidates = [
                ("update", "EN"),
                ("notice", "EN"),
                ("summary", "EN"),
            ]
        } else {
            fallbackCandidates = [
                ("通知", "ZH"),
                ("更新", "ZH"),
                ("确认", "ZH"),
            ]
        }
        let suggestions = buildUniqueSuggestions(
            from: fallbackCandidates,
            excluding: clean,
            activeTerms: activeTerms,
            limit: 3
        )
        return CrossLanguageSearchExpansion(
            sourceTerm: clean,
            suggestions: suggestions,
            latencyMs: 48,
            isDemoFallback: true,
            fromCache: false,
            source: .demoFallback
        )
    }

    // MARK: - Live AI Prompt Construction & Tolerant Parser

    /// Builds a compact body payload sent via `ai.translate_text` (backed by Rust Responses API)
    /// that yields both a direct subject translation and 3–4 cross-language search terms.
    public static func buildAiExpansionPrompt(for keyword: String) -> String {
        let clean = sanitizeTerm(keyword)
        let sourceLang = detectLanguageTag(for: clean)
        if sourceLang == "EN" {
            return """
            Email search keyword expansion for: \(clean)
            Provide 3 to 4 concise Chinese and Japanese email search equivalents (one per line as ZH: term or JA: term, no explanations).
            Primary keyword: \(clean)
            """
        }
        return """
        Email search keyword expansion for: \(clean)
        Provide 3 to 4 concise English and Japanese email search equivalents (one per line as EN: term or JA: term, no explanations).
        Primary keyword: \(clean)
        """
    }

    /// Tolerantly parses the response from `ai.translate_text` into up to 4 clean cross-language
    /// search suggestions, filtering punctuation, boilerplate, and overly long sentences.
    public static func parseAiExpansion(
        translatedSubject: String,
        translatedBody: String,
        sourceTerm: String,
        latencyMs: Int,
        activeTerms: [String] = []
    ) -> CrossLanguageSearchExpansion {
        let cleanSource = sanitizeTerm(sourceTerm)
        var candidates: [(String, String)] = []

        // 1. Direct translation of the subject is always a strong primary equivalent.
        let cleanedSubject = stripDemoPrefix(translatedSubject)
        if let validSubj = extractValidTerm(cleanedSubject, excluding: cleanSource) {
            candidates.append((validSubj, detectLanguageTag(for: validSubj)))
        }

        // 2. Parse structured lines from translatedBody (`EN: invoice`, `ZH: 发票`, `JA: 請求書`, etc.).
        let cleanedBody = stripDemoPrefix(translatedBody)
        let lines = cleanedBody.components(separatedBy: .newlines)
        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if let tagged = parseTaggedLine(line, excluding: cleanSource) {
                candidates.append(contentsOf: tagged)
                continue
            }

            // Handle literal translation of "Primary keyword: <translated>" or "for: <translated>".
            if let colonRange = line.range(of: ":") ?? line.range(of: "：") {
                let prefixLower = line[..<colonRange.lowerBound].lowercased()
                let tail = String(line[colonRange.upperBound...])
                if prefixLower.contains("primary")
                    || prefixLower.contains("keyword")
                    || prefixLower.contains("expansion")
                    || prefixLower.contains("关键词")
                    || prefixLower.contains("原词")
                    || prefixLower.contains("扩展") {
                    for chunk in splitTermList(tail) {
                        if let valid = extractValidTerm(chunk, excluding: cleanSource) {
                            candidates.append((valid, detectLanguageTag(for: valid)))
                        }
                    }
                    continue
                }
            }

            // Plain short bullet/list items (e.g. "- receipt", "• billing").
            let strippedBullet = line.trimmingCharacters(in: CharacterSet(charactersIn: "-*•·1234567890.) "))
            if strippedBullet.count <= 28 {
                for chunk in splitTermList(strippedBullet) {
                    if let valid = extractValidTerm(chunk, excluding: cleanSource) {
                        candidates.append((valid, detectLanguageTag(for: valid)))
                    }
                }
            }
        }

        // 3. Supplement with local lexicon if AI returned fewer than 2 terms.
        if candidates.count < 2, let local = localExpansion(for: cleanSource, activeTerms: activeTerms) {
            for item in local.suggestions {
                candidates.append((item.term, item.languageTag))
            }
        }

        let suggestions = buildUniqueSuggestions(
            from: candidates,
            excluding: cleanSource,
            activeTerms: activeTerms,
            limit: maxSuggestedTerms
        )

        return CrossLanguageSearchExpansion(
            sourceTerm: cleanSource,
            suggestions: suggestions,
            latencyMs: max(0, latencyMs),
            isDemoFallback: false,
            fromCache: false,
            source: .aiLive
        )
    }

    /// Merges any already-active OR-group expanded terms in the search bar with the current
    /// suggestion list so users can always inspect and toggle off active cross-language terms.
    public static func mergedSuggestions(
        expansion: CrossLanguageSearchExpansion?,
        activeTerms: [String],
        sourceTerm: String
    ) -> [CrossLanguageSearchSuggestion] {
        var result: [CrossLanguageSearchSuggestion] = []
        var seenLower: Set<String> = [sourceTerm.lowercased()]

        if let expansion {
            for item in expansion.suggestions {
                let lower = item.term.lowercased()
                guard !seenLower.contains(lower) else { continue }
                seenLower.insert(lower)
                let selected = activeTerms.contains { $0.caseInsensitiveCompare(item.term) == .orderedSame }
                result.append(
                    CrossLanguageSearchSuggestion(
                        term: item.term,
                        languageTag: item.languageTag,
                        isSelected: selected
                    )
                )
            }
        }

        // Append any active expanded terms from `store.searchText` (e.g. from `ai.parse_search`)
        // that aren't already represented in the suggestion chips.
        for active in activeTerms.dropFirst() {
            let clean = sanitizeTerm(active)
            let lower = clean.lowercased()
            guard !clean.isEmpty, !seenLower.contains(lower) else { continue }
            seenLower.insert(lower)
            result.append(
                CrossLanguageSearchSuggestion(
                    term: clean,
                    languageTag: detectLanguageTag(for: clean),
                    isSelected: true
                )
            )
        }

        return result
    }

    // MARK: - Private Helpers

    private static func primaryTermIndex(in query: StructuredSearchQuery) -> Int? {
        if let orIdx = query.textTerms.firstIndex(where: { $0.contains("|") }) {
            return orIdx
        }
        return query.textTerms.firstIndex(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
    }

    private static func primaryTerm(in query: StructuredSearchQuery) -> String? {
        guard let idx = primaryTermIndex(in: query) else { return nil }
        return query.textTerms[idx]
    }

    private static func splitUniqueOrTerms(_ raw: String) -> [String] {
        var out: [String] = []
        for segment in raw.split(separator: "|", omittingEmptySubsequences: true) {
            let clean = sanitizeTerm(String(segment))
            guard !clean.isEmpty else { continue }
            if !out.contains(where: { $0.caseInsensitiveCompare(clean) == .orderedSame }) {
                out.append(clean)
            }
            if out.count >= maxOrGroupTerms { break }
        }
        return out
    }

    private static func matchLexiconGroups(clean: String, lower: String) -> [LexiconGroup] {
        var exact: [LexiconGroup] = []
        var partial: [LexiconGroup] = []

        for group in lexiconGroups {
            let allEntries = group.zh + group.en + group.ja
            if allEntries.contains(where: { $0.lowercased() == lower }) {
                exact.append(group)
                continue
            }
            let isPartial = allEntries.contains { entry in
                let entryLower = entry.lowercased()
                if entry.allSatisfy(\.isASCII) {
                    return lower.count >= 4 && (lower.contains(entryLower) || entryLower.contains(lower))
                }
                return clean.contains(entry) || (clean.count >= 2 && entry.contains(clean))
            }
            if isPartial {
                partial.append(group)
            }
        }

        return exact.isEmpty ? Array(partial.prefix(2)) : exact
    }

    private static func buildUniqueSuggestions(
        from candidates: [(String, String)],
        excluding sourceTerm: String,
        activeTerms: [String],
        limit: Int
    ) -> [CrossLanguageSearchSuggestion] {
        var out: [CrossLanguageSearchSuggestion] = []
        var seenLower: Set<String> = [sourceTerm.lowercased()]

        for (rawTerm, langTag) in candidates {
            guard out.count < limit else { break }
            let clean = sanitizeTerm(rawTerm)
            let lower = clean.lowercased()
            guard !clean.isEmpty, !seenLower.contains(lower) else { continue }
            seenLower.insert(lower)
            let isSelected = activeTerms.contains { $0.caseInsensitiveCompare(clean) == .orderedSame }
            out.append(
                CrossLanguageSearchSuggestion(
                    term: clean,
                    languageTag: langTag.uppercased(),
                    isSelected: isSelected
                )
            )
        }
        return out
    }

    private static func stripDemoPrefix(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("["), let closeIdx = trimmed.firstIndex(of: "]") else {
            return trimmed
        }
        let after = trimmed.index(after: closeIdx)
        return String(trimmed[after...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseTaggedLine(_ line: String, excluding sourceTerm: String) -> [(String, String)]? {
        let cleanedLine = line.trimmingCharacters(in: CharacterSet(charactersIn: "-*•· "))
        let prefixes: [(String, String)] = [
            ("en:", "EN"), ("en：", "EN"), ("english:", "EN"),
            ("zh:", "ZH"), ("zh：", "ZH"), ("zh-hans:", "ZH"), ("中文:", "ZH"), ("中文：", "ZH"),
            ("ja:", "JA"), ("ja：", "JA"), ("jp:", "JA"), ("日文:", "JA"), ("日本語:", "JA"),
        ]
        let lower = cleanedLine.lowercased()
        for (prefix, tag) in prefixes {
            if lower.hasPrefix(prefix) {
                let tail = String(cleanedLine.dropFirst(prefix.count))
                let parsed = splitTermList(tail).compactMap { chunk -> (String, String)? in
                    guard let valid = extractValidTerm(chunk, excluding: sourceTerm) else { return nil }
                    return (valid, tag)
                }
                return parsed.isEmpty ? nil : parsed
            }
        }
        return nil
    }

    private static func splitTermList(_ raw: String) -> [String] {
        raw.components(separatedBy: CharacterSet(charactersIn: ",，、/|;；"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private static func extractValidTerm(_ raw: String, excluding sourceTerm: String) -> String? {
        let clean = sanitizeTerm(raw)
        guard !clean.isEmpty, clean.count <= 30 else { return nil }
        guard !clean.contains(":"), !clean.contains("http") else { return nil }
        guard clean.caseInsensitiveCompare(sourceTerm) != .orderedSame else { return nil }

        let words = clean.split(whereSeparator: \.isWhitespace)
        if clean.allSatisfy(\.isASCII), words.count > 3 {
            return nil
        }
        if words.count == 1, ignoredMetaTokens.contains(clean.lowercased()) {
            return nil
        }
        // Reject full-sentence prompt echoes.
        let lower = clean.lowercased()
        if lower.contains("email search") || lower.contains("provide 3") || lower.contains("one per line") {
            return nil
        }
        return clean
    }
}
