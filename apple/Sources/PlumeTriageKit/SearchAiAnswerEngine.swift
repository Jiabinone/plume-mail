import Foundation
import PlumeModels

/// Deterministic prompt builder, multilingual script detector, streaming prose extractor,
/// citation resolver, Markdown exporter, and `--demo` stream planner for inline AI search answers.
public enum SearchAiAnswerEngine: Sendable {
    public static let maxSourceMessages = 8
    public static let evidenceFenceMarker = "---EVIDENCE---"

    private struct RawEvidencePayload: Decodable {
        struct EvidenceEntry: Decodable {
            let index: Int?
            let language: String?
            let takeaway: String?
        }

        struct SuggestedQueryEntry: Decodable {
            let query: String?
            let rationale: String?
        }

        let evidence: [EvidenceEntry]?
        let suggested_queries: [SuggestedQueryEntry]?
        let suggestedQueries: [SuggestedQueryEntry]?
    }

    /// Demo streaming plan for realistic chunked output without external API keys.
    public struct DemoStreamPlan: Sendable {
        public let reasoningSteps: [String]
        public let answerChunks: [String]
        public let finalRawText: String
        public let glossaryInjectedCount: Int

        public init(
            reasoningSteps: [String],
            answerChunks: [String],
            finalRawText: String,
            glossaryInjectedCount: Int
        ) {
            self.reasoningSteps = reasoningSteps
            self.answerChunks = answerChunks
            self.finalRawText = finalRawText
            self.glossaryInjectedCount = glossaryInjectedCount
        }
    }

    public static func topSourceMessages(from messages: [MessageSummary]) -> [MessageSummary] {
        Array(messages.prefix(maxSourceMessages))
    }

    // MARK: - Lightweight Language Detection

    public static func detectLanguageCode(for text: String) -> String {
        var hasHiraganaOrKatakana = false
        var hasHangul = false
        var hasCjk = false
        var hasEuropeanDiacritic = false

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) {
                hasHiraganaOrKatakana = true
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) {
                hasHangul = true
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                hasCjk = true
            } else if (0x00C0...0x024F).contains(v) {
                hasEuropeanDiacritic = true
            }
        }

        if hasHiraganaOrKatakana { return "日本語" }
        if hasHangul { return "한국어" }
        if hasCjk { return "中文" }
        if hasEuropeanDiacritic { return "EU" }
        return "EN"
    }

    public static func detectLanguageCode(for message: MessageSummary) -> String {
        detectLanguageCode(for: "\(message.subject) \(message.snippet)")
    }

    public static func detectLanguageSummary(for messages: [MessageSummary]) -> [String] {
        var seen: Set<String> = []
        var ordered: [String] = []
        for message in topSourceMessages(from: messages) {
            let code = detectLanguageCode(for: message)
            if seen.insert(code).inserted {
                ordered.append(code)
            }
        }
        return ordered
    }

    // MARK: - Prompt Construction

    public static func buildPrompts(
        query: String,
        messages: [MessageSummary],
        outputLanguage: SearchAiAnswerOutputLanguage,
        localeCode: String
    ) -> (system: String, prompt: String) {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedCode = outputLanguage.resolvedLanguageCode(appLocaleCode: localeCode)
        let targetLanguageDesc: String = switch resolvedCode {
        case "zh-Hans": "Simplified Chinese (简体中文)"
        case "ja": "Japanese (日本語)"
        default: "English"
        }

        let sources = topSourceMessages(from: messages)
        if sources.isEmpty {
            let system = """
            You are Plume Mail's cross-language search recovery assistant.
            The user's search query matched 0 emails.
            Write 2-3 concise sentences in \(targetLanguageDesc) explaining why the query may have missed multilingual emails (e.g., searching in one language when emails use another, or overly strict operators).
            Then on a new line output \(evidenceFenceMarker) followed by compact valid JSON:
            {"evidence": [], "suggested_queries": [{"query": "...", "rationale": "..."}]}
            Suggest 3-4 practical alternative or cross-language OR queries (e.g. `keyword|english|日本語`).
            """
            let prompt = """
            Search query (0 hits): \(trimmedQuery)
            Output language: \(targetLanguageDesc)
            """
            return (system, prompt)
        }

        let languages = detectLanguageSummary(for: sources).joined(separator: ", ")
        let system = """
        You are Plume Mail's grounded cross-language email search synthesizer.
        Rules:
        1. Ground every single fact, amount, date, sender, and action strictly in the numbered source emails [1]..[\(sources.count)] below. Never invent details.
        2. Write the answer in \(targetLanguageDesc), synthesizing across multilingual emails while preserving key exact identifiers (amounts, invoice numbers, tracking codes, dates).
        3. Stream a crisp, directly readable answer FIRST (2-4 concise bullet points or short summary lines) using inline citations like [1], [2]. Do NOT wrap the main answer in JSON.
        4. At the very end, on a new line output \(evidenceFenceMarker) followed by compact valid JSON:
        {"evidence": [{"index": 1, "language": "EN", "takeaway": "1-sentence takeaway in \(targetLanguageDesc)"}], "suggested_queries": []}
        Include one evidence entry for each cited email index.
        """

        var lines: [String] = [
            "Search query: \(trimmedQuery)",
            "Output language: \(targetLanguageDesc)",
            "Detected hit languages: \(languages)",
            "Matched emails (\(sources.count)):"
        ]

        for (offset, msg) in sources.enumerated() {
            let idx = offset + 1
            let lang = detectLanguageCode(for: msg)
            let dateText = formatIsoDate(msg.dateTs)
            let sender = msg.from.displayLabel
            let snippet = msg.snippet
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            lines.append(
                "[\(idx)] (\(lang)) | \(dateText) | From: \(sender) <\(msg.from.address)> | Subject: \(msg.subject) | Snippet: \(snippet)"
            )
        }

        return (system, lines.joined(separator: "\n"))
    }

    // MARK: - Live Stream Extraction & Citation Resolution

    /// Strips any trailing `---EVIDENCE---` marker (including partial marker tails mid-stream)
    /// so live streaming prose remains clean and free of raw JSON scaffolding.
    public static func extractDisplayableStreamText(from rawStream: String) -> String {
        if let markerRange = rawStream.range(of: evidenceFenceMarker) {
            return String(rawStream[..<markerRange.lowerBound])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        // Guard against partial `---EVIDENCE---` prefix at the very end while streaming.
        let trimmedTail = rawStream.replacingOccurrences(
            of: #"\n*-{1,3}[A-Z\-]*$"#,
            with: "",
            options: .regularExpression
        )
        return trimmedTail.trimmingCharacters(in: .newlines)
    }

    /// Extracts deduplicated 1-based citation indices `[1]`, `[2]`, `[1, 2]` in order of appearance.
    public static func extractCitedIndices(from text: String, maxIndex: Int) -> [Int] {
        guard maxIndex > 0, !text.isEmpty else { return [] }
        var seen: Set<Int> = []
        var ordered: [Int] = []

        var idx = text.startIndex
        while idx < text.endIndex {
            if text[idx] == "[" {
                var cursor = text.index(after: idx)
                var inside = ""
                var closed = false
                while cursor < text.endIndex && inside.count <= 24 {
                    let ch = text[cursor]
                    if ch == "]" {
                        closed = true
                        break
                    }
                    inside.append(ch)
                    cursor = text.index(after: cursor)
                }
                if closed {
                    let parts = inside.split(whereSeparator: { $0 == "," || $0 == " " })
                    let validNums = parts.compactMap { part -> Int? in
                        let clean = part.hasPrefix("#") ? String(part.dropFirst()) : String(part)
                        guard let num = Int(clean), num >= 1, num <= maxIndex else { return nil }
                        return num
                    }
                    if !parts.isEmpty && validNums.count == parts.count {
                        for num in validNums where seen.insert(num).inserted {
                            ordered.append(num)
                        }
                    }
                    idx = text.index(after: cursor)
                    continue
                }
            }
            idx = text.index(after: idx)
        }

        return ordered
    }

    // MARK: - Completed Response Parsing

    public static func parseCompletedResponse(
        rawText: String,
        reasoningTrace: String,
        query: String,
        messages: [MessageSummary],
        outputLanguage: SearchAiAnswerOutputLanguage,
        localeCode: String,
        glossaryInjectedCount: Int,
        ttftMs: Int?,
        elapsedMs: Int,
        charsPerSecond: Double,
        isDemo: Bool,
        wasCanceled: Bool
    ) -> SearchAiAnswerSynthesis {
        let sources = topSourceMessages(from: messages)
        let resolvedCode = outputLanguage.resolvedLanguageCode(appLocaleCode: localeCode)
        let detectedLanguages = detectLanguageSummary(for: sources)

        let splitParts = splitAnswerAndEvidenceJson(from: rawText)
        let answerBody = splitParts.answer
        let payload = decodeEvidencePayload(from: splitParts.jsonText)

        let cited = extractCitedIndices(from: answerBody, maxIndex: sources.count)
        let evidence = resolveEvidenceItems(
            payload: payload,
            citedIndices: cited,
            sources: sources
        )

        var suggested = resolveSuggestedQueries(payload: payload)
        if sources.isEmpty && suggested.isEmpty {
            suggested = fallbackZeroHitSuggestions(for: query, localeCode: resolvedCode)
        }

        return SearchAiAnswerSynthesis(
            query: query,
            outputLanguage: outputLanguage,
            resolvedLanguageCode: resolvedCode,
            answerText: answerBody,
            reasoningTrace: reasoningTrace.trimmingCharacters(in: .whitespacesAndNewlines),
            evidence: evidence,
            suggestedQueries: suggested,
            citedIndices: cited.isEmpty ? evidence.map(\.index) : cited,
            glossaryInjectedCount: glossaryInjectedCount,
            ttftMs: ttftMs,
            elapsedMs: elapsedMs,
            charsPerSecond: charsPerSecond,
            isDemo: isDemo,
            isZeroHitRecovery: sources.isEmpty,
            wasCanceled: wasCanceled,
            detectedLanguages: detectedLanguages
        )
    }

    // MARK: - Deterministic `--demo` Stream Plan

    public static func buildDemoStreamPlan(
        query: String,
        messages: [MessageSummary],
        outputLanguage: SearchAiAnswerOutputLanguage,
        localeCode: String
    ) -> DemoStreamPlan {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedCode = outputLanguage.resolvedLanguageCode(appLocaleCode: localeCode)
        let isZh = resolvedCode.lowercased().hasPrefix("zh")
        let isJa = resolvedCode.lowercased().hasPrefix("ja")
        let sources = topSourceMessages(from: messages)

        if sources.isEmpty {
            let suggestions = fallbackZeroHitSuggestions(for: trimmedQuery, localeCode: resolvedCode)
            let reasoningSteps: [String] = isZh
                ? [
                    "1. 检查检索式「\(trimmedQuery)」，当前命中 0 封邮件。\n",
                    "2. 分析是否存在语种差异（中文 / English / 日本語）或限定条件过窄。\n",
                    "3. 生成 3 组可一键替换的跨语种联合检索建议。"
                ]
                : [
                    "1. Checked query \"\(trimmedQuery)\" — 0 emails matched in current scope.\n",
                    "2. Inspecting language mismatch (EN / 中文 / 日本語) and restrictive search operators.\n",
                    "3. Building 3 one-click cross-language recovery queries."
                ]

            let answerProse: String
            if isZh {
                answerProse = "当前搜索「\(trimmedQuery)」未命中邮件，可能是邮件正文使用了其他语种（如英文或日文）或过滤条件过严。点击下方推荐词组即可一键跨语种找回。"
            } else if isJa {
                answerProse = "「\(trimmedQuery)」に一致するメールが見つかりませんでした。他言語の表記や検索演算子を広げた候補をクリックして再検索できます。"
            } else {
                answerProse = "No emails matched \"\(trimmedQuery)\" in this view — relevant messages may use another language or broader keywords. Try one of the cross-language queries below."
            }

            let suggestionJsonItems = suggestions.map { item in
                "{\"query\": \(jsonString(item.query)), \"rationale\": \(jsonString(item.rationale))}"
            }.joined(separator: ", ")

            let finalRaw = "\(answerProse)\n\(evidenceFenceMarker)\n{\"evidence\": [], \"suggested_queries\": [\(suggestionJsonItems)]}"
            return DemoStreamPlan(
                reasoningSteps: reasoningSteps,
                answerChunks: chunkProseForStreaming(answerProse),
                finalRawText: finalRaw,
                glossaryInjectedCount: 2
            )
        }

        let langs = detectLanguageSummary(for: sources).joined(separator: " / ")
        let reasoningSteps: [String] = isZh
            ? [
                "1. 扫描当前命中列表前 \(sources.count) 封邮件（语种：\(langs)）。\n",
                "2. 提取「\(trimmedQuery)」相关的发件人、主题摘要与关键时间节点。\n",
                "3. 对齐术语表并用 [1]..[\(min(sources.count, 3))] 生成带溯源引用的双语直答。"
            ]
            : [
                "1. Scanning top \(sources.count) matching emails across \(langs).\n",
                "2. Cross-referencing senders, subjects, and snippet details for \"\(trimmedQuery)\".\n",
                "3. Grounding synthesis with inline [1]..[\(min(sources.count, 3))] citations."
            ]

        let featured = Array(sources.prefix(3))
        var bulletLines: [String] = []
        var evidenceJsonItems: [String] = []

        if isZh {
            bulletLines.append("针对「\(trimmedQuery)」共命中 \(sources.count) 封邮件（\(langs)），核心要点如下：")
        } else if isJa {
            bulletLines.append("「\(trimmedQuery)」に関して \(sources.count) 件のメールが一致しました（\(langs)）：")
        } else {
            bulletLines.append("Synthesized from \(sources.count) matching emails (\(langs)) for \"\(trimmedQuery)\":")
        }

        for (idxOffset, msg) in featured.enumerated() {
            let citationNum = idxOffset + 1
            let lang = detectLanguageCode(for: msg)
            let sender = msg.from.displayLabel
            let cleanSnippet = compactSnippet(msg.snippet, maxLength: 92)
            let takeaway: String
            if isZh {
                takeaway = "\(sender)《\(msg.subject)》：\(cleanSnippet)"
                bulletLines.append("• **\(sender)**（\(lang)）：\(msg.subject) — \(cleanSnippet) [\(citationNum)]")
            } else if isJa {
                takeaway = "\(sender)『\(msg.subject)』: \(cleanSnippet)"
                bulletLines.append("• **\(sender)** (\(lang)): \(msg.subject) — \(cleanSnippet) [\(citationNum)]")
            } else {
                takeaway = "\(sender) — \(msg.subject): \(cleanSnippet)"
                bulletLines.append("• **\(sender)** (\(lang)): \(msg.subject) — \(cleanSnippet) [\(citationNum)]")
            }
            evidenceJsonItems.append(
                "{\"index\": \(citationNum), \"language\": \(jsonString(lang)), \"takeaway\": \(jsonString(takeaway))}"
            )
        }

        let prose = bulletLines.joined(separator: "\n")
        let finalRaw = "\(prose)\n\(evidenceFenceMarker)\n{\"evidence\": [\(evidenceJsonItems.joined(separator: ", "))], \"suggested_queries\": []}"

        return DemoStreamPlan(
            reasoningSteps: reasoningSteps,
            answerChunks: chunkProseForStreaming(prose),
            finalRawText: finalRaw,
            glossaryInjectedCount: 3
        )
    }

    // MARK: - Markdown Export

    public static func markdownExport(
        for synthesis: SearchAiAnswerSynthesis,
        localeCode: String
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        var lines: [String] = []
        lines.append(isZh ? "## AI 搜索直答：\(synthesis.query)" : "## AI Search Answer: \(synthesis.query)")
        lines.append("")
        lines.append(synthesis.answerText)

        if !synthesis.evidence.isEmpty {
            lines.append("")
            lines.append(isZh ? "### 溯源证据" : "### Cited Sources")
            for item in synthesis.evidence {
                lines.append("- [\(item.index)] **\(item.sender)** (\(item.detectedLanguage)) — \(item.subject): \(item.bilingualTakeaway)")
            }
        }

        if !synthesis.suggestedQueries.isEmpty {
            lines.append("")
            lines.append(isZh ? "### 跨语种检索建议" : "### Suggested Recovery Queries")
            for suggestion in synthesis.suggestedQueries {
                lines.append("- `\(suggestion.query)` — \(suggestion.rationale)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func splitAnswerAndEvidenceJson(from rawText: String) -> (answer: String, jsonText: String?) {
        guard let markerRange = rawText.range(of: evidenceFenceMarker) else {
            return (rawText.trimmingCharacters(in: .whitespacesAndNewlines), nil)
        }
        let prose = String(rawText[..<markerRange.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var tail = String(rawText[markerRange.upperBound...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if tail.hasPrefix("```") {
            if let nl = tail.firstIndex(of: "\n") {
                tail = String(tail[tail.index(after: nl)...])
            }
            if tail.hasSuffix("```") {
                tail = String(tail.dropLast(3))
            }
            tail = tail.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return (prose, tail.isEmpty ? nil : tail)
    }

    private static func decodeEvidencePayload(from jsonText: String?) -> RawEvidencePayload? {
        guard let jsonText,
              let startIdx = jsonText.firstIndex(of: "{"),
              let endIdx = jsonText.lastIndex(of: "}"),
              startIdx <= endIdx else {
            return nil
        }
        let slice = String(jsonText[startIdx...endIdx])
        guard let data = slice.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(RawEvidencePayload.self, from: data)
    }

    private static func resolveEvidenceItems(
        payload: RawEvidencePayload?,
        citedIndices: [Int],
        sources: [MessageSummary]
    ) -> [SearchAiEvidenceItem] {
        guard !sources.isEmpty else { return [] }
        var itemsByIndex: [Int: SearchAiEvidenceItem] = [:]

        if let rawEntries = payload?.evidence {
            for entry in rawEntries {
                guard let idx = entry.index, idx >= 1, idx <= sources.count else { continue }
                let msg = sources[idx - 1]
                let lang = (entry.language?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                    $0.isEmpty ? nil : $0
                } ?? detectLanguageCode(for: msg)
                let takeaway = (entry.takeaway?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                    $0.isEmpty ? nil : $0
                } ?? compactSnippet(msg.snippet, maxLength: 110)

                itemsByIndex[idx] = SearchAiEvidenceItem(
                    index: idx,
                    messageId: msg.id,
                    sender: msg.from.displayLabel,
                    subject: msg.subject,
                    detectedLanguage: lang,
                    bilingualTakeaway: takeaway,
                    originalSnippet: msg.snippet,
                    dateTs: msg.dateTs
                )
            }
        }

        let targetIndices: [Int]
        if !citedIndices.isEmpty {
            targetIndices = citedIndices
        } else if itemsByIndex.isEmpty {
            targetIndices = Array(1...min(3, sources.count))
        } else {
            targetIndices = Array(itemsByIndex.keys.sorted())
        }

        for idx in targetIndices where itemsByIndex[idx] == nil {
            guard idx >= 1, idx <= sources.count else { continue }
            let msg = sources[idx - 1]
            itemsByIndex[idx] = SearchAiEvidenceItem(
                index: idx,
                messageId: msg.id,
                sender: msg.from.displayLabel,
                subject: msg.subject,
                detectedLanguage: detectLanguageCode(for: msg),
                bilingualTakeaway: compactSnippet(msg.snippet, maxLength: 110),
                originalSnippet: msg.snippet,
                dateTs: msg.dateTs
            )
        }

        return itemsByIndex.values.sorted { $0.index < $1.index }
    }

    private static func resolveSuggestedQueries(payload: RawEvidencePayload?) -> [SearchAiSuggestedQuery] {
        let rawList = payload?.suggested_queries ?? payload?.suggestedQueries ?? []
        var seen: Set<String> = []
        var result: [SearchAiSuggestedQuery] = []
        for entry in rawList {
            guard let query = entry.query?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !query.isEmpty else {
                continue
            }
            let key = query.lowercased()
            guard seen.insert(key).inserted else { continue }
            let rationale = entry.rationale?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            result.append(SearchAiSuggestedQuery(query: query, rationale: rationale))
        }
        return Array(result.prefix(4))
    }

    private static func fallbackZeroHitSuggestions(for query: String, localeCode: String) -> [SearchAiSuggestedQuery] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let keyword = CrossLanguageSearchEngine.extractPrimaryKeyword(from: query)
            ?? query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return [] }

        var suggestions: [SearchAiSuggestedQuery] = []

        if let local = CrossLanguageSearchEngine.localExpansion(for: keyword, activeTerms: [keyword]),
           !local.suggestions.isEmpty {
            let terms = ([keyword] + local.suggestions.prefix(3).map(\.term)).joined(separator: "|")
            suggestions.append(
                SearchAiSuggestedQuery(
                    query: terms,
                    rationale: isZh ? "跨语种联合词组" : "Cross-language OR group"
                )
            )
            for item in local.suggestions.prefix(2) {
                suggestions.append(
                    SearchAiSuggestedQuery(
                        query: item.term,
                        rationale: isZh ? "\(item.languageTag) 等价词" : "\(item.languageTag) equivalent"
                    )
                )
            }
        } else {
            suggestions.append(
                SearchAiSuggestedQuery(
                    query: keyword,
                    rationale: isZh ? "去除额外过滤条件，仅搜核心词" : "Core keyword without narrow filters"
                )
            )
            suggestions.append(
                SearchAiSuggestedQuery(
                    query: "\(keyword) has:attachment",
                    rationale: isZh ? "限定含附件邮件" : "Narrow to emails with attachments"
                )
            )
        }

        return Array(suggestions.prefix(4))
    }

    private static func compactSnippet(_ raw: String, maxLength: Int) -> String {
        let normalized = raw
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
            .joined(separator: " ")
        guard normalized.count > maxLength else { return normalized }
        return String(normalized.prefix(maxLength - 1)) + "…"
    }

    private static func formatIsoDate(_ ts: Int64) -> String {
        guard ts > 0 else { return "unknown" }
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        return formatter.string(from: date)
    }

    private static func chunkProseForStreaming(_ prose: String) -> [String] {
        var chunks: [String] = []
        var buffer = ""
        for ch in prose {
            buffer.append(ch)
            if buffer.count >= 14 || ch == "\n" {
                chunks.append(buffer)
                buffer = ""
            }
        }
        if !buffer.isEmpty {
            chunks.append(buffer)
        }
        return chunks
    }

    private static func jsonString(_ raw: String) -> String {
        let escaped = raw
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
            .replacingOccurrences(of: "\t", with: "\\t")
        return "\"\(escaped)\""
    }
}
