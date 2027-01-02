import Foundation
import PlumeModels

/// Deterministic paragraph segmentation, cross-language local pre-scan, AI prompt construction,
/// tolerant JSON parsing with verbatim quote snapping & Fact-Guard verification, and rich `--demo` fixtures.
public enum ReaderSemanticFindEngine {
    public static let maxPassages: Int = 60
    public static let maxPromptCharacters: Int = 14_000
    public static let maxGlossaryTerms: Int = 24

    // MARK: - 1. Paragraph Extraction

    public static func extractPassages(html: String?, plainText: String) -> [ReaderPassageSegment] {
        let htmlText = html.map(stripHtmlToStructuredParagraphs) ?? ""
        let rawBlocks = !htmlText.isEmpty
            ? splitNormalizedBlocks(htmlText)
            : splitNormalizedBlocks(normalizeNewlines(plainText))
        let blocks = rawBlocks.isEmpty ? splitNormalizedBlocks(normalizeNewlines(plainText)) : rawBlocks

        var segments: [ReaderPassageSegment] = []
        segments.reserveCapacity(min(blocks.count, maxPassages))
        var cursor = 0
        var seen: Set<String> = []

        for block in blocks {
            let cleaned = collapseInlineWhitespace(block)
            guard cleaned.count >= 4 else { continue }
            let key = cleaned.lowercased()
            if seen.contains(key) && cleaned.count < 40 { continue }
            seen.insert(key)

            segments.append(ReaderPassageSegment(
                index: segments.count + 1, text: cleaned, charOffset: cursor,
                detectedLanguageHint: EmailTranslationHelper.detectSourceLanguageIdentifier(for: cleaned)
            ))
            cursor += cleaned.count + 2
            if segments.count >= maxPassages { break }
        }
        return segments
    }

    // MARK: - 2. Fast Deterministic Local Pre-Scan (Instant Feedback & Offline Fallback)

    public static func localPreScan(
        query: String,
        passages: [ReaderPassageSegment],
        targetLanguage: TranslationTargetLanguage = .zhHans,
        localeCode: String = "en"
    ) -> [ReaderSemanticFindHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !passages.isEmpty else { return [] }

        let loweredQuery = trimmed.lowercased()
        let queryTokens = extractSearchTokens(from: trimmed)
        let concepts = expandCrossLanguageConcepts(for: trimmed)
        var scored: [(hit: ReaderSemanticFindHit, rank: Int)] = []

        for passage in passages {
            let loweredText = passage.text.lowercased()
            var score = 0
            var matchedExact = false
            var matchedTokens: [String] = []
            var matchedConcepts: [String] = []

            if loweredQuery.count >= 2 && loweredText.contains(loweredQuery) {
                score += 62
                matchedExact = true
            }
            for token in queryTokens where token.count >= 2 && loweredText.contains(token) {
                score += token.count >= 4 ? 18 : 12
                if matchedTokens.count < 4 { matchedTokens.append(token) }
            }
            for concept in concepts {
                if let kw = concept.keywords.first(where: { loweredText.contains($0) }) {
                    score += 22
                    if matchedConcepts.count < 3 { matchedConcepts.append(kw) }
                }
            }

            guard score >= 18 else { continue }
            let clampedScore = min(98, max(35, score))
            let matchKind: ReaderSemanticMatchKind = matchedExact
                ? .exact
                : ((!matchedConcepts.isEmpty && matchedTokens.isEmpty) ? .crossLanguage : .semantic)

            let quote = excerptSentenceWindow(from: passage.text, anchors: [loweredQuery] + matchedTokens + matchedConcepts)
            let prefix = ReaderSemanticFindL10n.format("engine.fallback.untranslated_prefix", localeCode: localeCode, targetLanguage.nativeName)
            let why: String
            if matchedExact {
                why = ReaderSemanticFindL10n.string("engine.fallback.why_exact", localeCode: localeCode)
            } else if !matchedConcepts.isEmpty && matchedTokens.isEmpty {
                why = ReaderSemanticFindL10n.format("engine.fallback.why_cross_lang", localeCode: localeCode, matchedConcepts.joined(separator: ", "))
            } else {
                let evidence = (matchedTokens + matchedConcepts).prefix(4).joined(separator: ", ")
                why = ReaderSemanticFindL10n.format("engine.fallback.why_semantic", localeCode: localeCode, evidence.isEmpty ? trimmed : evidence)
            }

            let hit = ReaderSemanticFindHit(
                paragraphIndex: passage.index, relevanceScore: clampedScore, matchKind: matchKind,
                sourceQuote: quote, translatedExcerpt: prefix + quote, whyItMatches: why,
                facts: extractDeterministicFacts(from: quote, translatedExcerpt: quote, localeCode: localeCode),
                suggestedTerms: extractCandidateTerms(from: quote)
            )
            scored.append((hit, clampedScore))
        }

        return scored
            .sorted { $0.rank != $1.rank ? $0.rank > $1.rank : $0.hit.paragraphIndex < $1.hit.paragraphIndex }
            .prefix(8).map(\.hit)
    }

    public static func makeLocalFallbackReport(
        query: String, passages: [ReaderPassageSegment],
        targetLanguage: TranslationTargetLanguage, localeCode: String, latencyMs: Int? = nil
    ) -> ReaderSemanticFindReport {
        let hits = localPreScan(query: query, passages: passages, targetLanguage: targetLanguage, localeCode: localeCode)
        let answer = hits.isEmpty
            ? ReaderSemanticFindL10n.format("engine.fallback.direct_answer_empty", localeCode: localeCode, query)
            : ReaderSemanticFindL10n.format("engine.fallback.direct_answer_hits", localeCode: localeCode, Int64(hits.count), query)
        return ReaderSemanticFindReport(
            query: query, targetLanguage: targetLanguage, detectedEmailLanguage: detectDominantLanguage(from: passages),
            directAnswerBilingual: answer, hits: hits, source: .localFallback, latencyMs: latencyMs,
            factGuardSummary: summarizeFacts(across: hits), passageCount: passages.count
        )
    }

    // MARK: - 3. Live AI Prompt Builder

    public static func buildPrompt(
        query: String,
        detail: MessageDetail,
        passages: [ReaderPassageSegment],
        targetLanguage: TranslationTargetLanguage,
        glossary: [TranslationGlossaryEntry]
    ) -> (system: String, user: String) {
        let targetDesc = "\(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))"
        let system = """
        You are Plume Mail's Cross-Language Semantic Find & Bilingual Passage Decoder.
        Locate every passage in the email that semantically answers the user's query across any language pair, and decode each faithfully into \(targetDesc).

        STRICT CONTRACT:
        1. Output ONLY a single valid JSON object (no markdown fences, no commentary outside JSON).
        2. Every hit's "source_quote" MUST be copied VERBATIM (exact characters & punctuation, 15-320 chars) from the cited indexed passage [P#] for deterministic DOM highlighting.
        3. Every hit's "translated_excerpt" MUST faithfully translate "source_quote" into \(targetDesc), preserving ALL numbers, dates, percentages, currencies, IDs, and glossary terms.
        4. "direct_answer_bilingual" concisely answers the query in \(targetDesc) (1-3 grounded sentences).
        5. "match_kind" is one of: "exact", "cross_language", "semantic", "implied".
        6. "facts" lists key dates, amounts, entities, or terms appearing verbatim in "source_quote" with "kind" in ["date","amount","entity","term"], "original_value", and "localized_meaning" in \(targetDesc).
        7. "suggested_terms" lists up to 3 domain/brand/contract terms worth locking in Glossary ("source","target","note").
        8. Rank up to 6 hits by descending "relevance_score" (0-100). Return empty "hits" if nothing matches.

        JSON SCHEMA:
        {"detected_email_language":"en","direct_answer_bilingual":"string","hits":[{"paragraph_index":1,"relevance_score":95,"match_kind":"cross_language","source_quote":"verbatim substring from [P1]","translated_excerpt":"faithful translation","why_it_matches":"concise reason","facts":[{"kind":"amount","original_value":"$12,500","localized_meaning":"费用 $12,500"}],"suggested_terms":[{"source":"SLA","target":"服务级别协议 (SLA)","note":"合同条款"}]}]}
        """

        var passageLines: [String] = []
        var usedChars = 0
        for segment in passages {
            let line = "[P\(segment.index)] \(segment.text)"
            if usedChars + line.count > maxPromptCharacters && !passageLines.isEmpty { break }
            passageLines.append(line)
            usedChars += line.count + 1
        }

        let activeGlossary = glossary
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(maxGlossaryTerms)
        let glossaryBlock = activeGlossary.isEmpty
            ? "None"
            : activeGlossary.map { entry in
                entry.effectivePreserveOriginal
                    ? "- \"\(entry.source)\" -> KEEP ORIGINAL VERBATIM"
                    : "- \"\(entry.source)\" -> \"\(entry.target)\""
            }.joined(separator: "\n")

        let user = """
        USER QUERY: \(query)
        TARGET OUTPUT LANGUAGE: \(targetDesc)
        EMAIL SUBJECT: \(detail.summary.subject)
        EMAIL FROM: \(detail.summary.from.displayLabel)

        ACTIVE GLOSSARY RULES (MUST HONOR):
        \(glossaryBlock)

        INDEXED EMAIL PASSAGES:
        \(passageLines.joined(separator: "\n"))
        """
        return (system: system, user: user)
    }

    // MARK: - 4. Tolerant JSON Parser + Quote Snapping + Deterministic Fact-Guard

    public static func parseResponse(
        _ raw: String,
        query: String,
        passages: [ReaderPassageSegment],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        latencyMs: Int? = nil
    ) -> ReaderSemanticFindReport {
        guard let jsonString = extractFirstJsonObject(from: raw),
              let data = jsonString.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return makeLocalFallbackReport(
                query: query, passages: passages, targetLanguage: targetLanguage,
                localeCode: localeCode, latencyMs: latencyMs
            )
        }

        let detectedRaw = (obj["detected_email_language"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveLang = (detectedRaw?.isEmpty == false) ? detectedRaw : detectDominantLanguage(from: passages)
        let rawAnswer = (obj["direct_answer_bilingual"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let rawHits = (obj["hits"] as? [[String: Any]]) ?? []

        var parsedHits: [ReaderSemanticFindHit] = []
        var seenQuotes: Set<String> = []

        for item in rawHits {
            let preferredIdx = (item["paragraph_index"] as? Int) ?? Int((item["paragraph_index"] as? Double) ?? 1)
            let rawQuote = ((item["source_quote"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawTranslated = ((item["translated_excerpt"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawWhy = ((item["why_it_matches"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawScore = (item["relevance_score"] as? Int) ?? Int((item["relevance_score"] as? Double) ?? 80)
            let matchKind = ReaderSemanticMatchKind.from(raw: item["match_kind"] as? String)

            let snapped = snapQuoteToPassages(rawQuote: rawQuote, preferredParagraphIndex: preferredIdx, passages: passages)
            guard !snapped.quote.isEmpty else { continue }
            let dedupKey = "\(snapped.paragraphIndex)::\(snapped.quote.lowercased().prefix(64))"
            guard seenQuotes.insert(dedupKey).inserted else { continue }

            let effectiveTranslation = rawTranslated.isEmpty ? snapped.quote : rawTranslated
            var facts = parseAiFacts((item["facts"] as? [[String: Any]]) ?? [], translatedExcerpt: effectiveTranslation)
            let deterministicFacts = extractDeterministicFacts(
                from: snapped.quote, translatedExcerpt: effectiveTranslation, localeCode: localeCode
            )
            let existingKeys = Set(facts.map { normalizeAnchorToken($0.originalValue) })
            for df in deterministicFacts where !existingKeys.contains(normalizeAnchorToken(df.originalValue)) {
                facts.append(df)
            }

            let terms = ((item["suggested_terms"] as? [[String: Any]]) ?? []).compactMap { t -> ReaderSemanticTermSuggestion? in
                let src = ((t["source"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !src.isEmpty else { return nil }
                let tgt = ((t["target"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let note = ((t["note"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return ReaderSemanticTermSuggestion(source: src, target: tgt.isEmpty ? src : tgt, note: note)
            }

            let fallbackWhy = ReaderSemanticFindL10n.format("engine.fallback.why_semantic", localeCode: localeCode, query)
            parsedHits.append(ReaderSemanticFindHit(
                paragraphIndex: snapped.paragraphIndex, relevanceScore: rawScore, matchKind: matchKind,
                sourceQuote: snapped.quote, translatedExcerpt: effectiveTranslation,
                whyItMatches: rawWhy.isEmpty ? fallbackWhy : rawWhy,
                facts: Array(facts.prefix(8)), suggestedTerms: Array(terms.prefix(4))
            ))
        }

        parsedHits.sort { $0.relevanceScore != $1.relevanceScore ? $0.relevanceScore > $1.relevanceScore : $0.paragraphIndex < $1.paragraphIndex }
        let finalAnswer = !rawAnswer.isEmpty
            ? rawAnswer
            : (parsedHits.first?.translatedExcerpt ?? ReaderSemanticFindL10n.format("engine.fallback.direct_answer_empty", localeCode: localeCode, query))

        return ReaderSemanticFindReport(
            query: query, targetLanguage: targetLanguage, detectedEmailLanguage: effectiveLang,
            directAnswerBilingual: finalAnswer, hits: parsedHits, source: .ai, latencyMs: latencyMs,
            factGuardSummary: summarizeFacts(across: parsedHits), passageCount: passages.count
        )
    }

    // MARK: - 5. Rich Offline `--demo` Fixture Generator

    public static func demoReport(
        for detail: MessageDetail,
        passages existingPassages: [ReaderPassageSegment]? = nil,
        query: String,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> ReaderSemanticFindReport {
        let passages = existingPassages ?? extractPassages(html: detail.sanitizedHtml, plainText: detail.textBody)
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = trimmedQuery.isEmpty
            ? ReaderSemanticQueryPreset.deadlinesAndDates.queryText(localeCode: localeCode)
            : trimmedQuery
        let detected = detectDominantLanguage(from: passages) ?? "en"
        let isZhOutput = targetLanguage == .zhHans
        let isZhUI = localeCode.lowercased().hasPrefix("zh")

        let localMatches = localPreScan(
            query: effectiveQuery, passages: passages, targetLanguage: targetLanguage, localeCode: localeCode
        )
        var chosen: [(segment: ReaderPassageSegment, score: Int, kind: ReaderSemanticMatchKind)] = []
        for hit in localMatches.prefix(3) {
            if let seg = passages.first(where: { $0.index == hit.paragraphIndex }) {
                chosen.append((seg, max(82, hit.relevanceScore), hit.matchKind == .exact ? .exact : .crossLanguage))
            }
        }
        if chosen.isEmpty {
            let informative = passages
                .filter { $0.text.count >= 24 }
                .sorted { scoreDemoInformativeness($0.text) > scoreDemoInformativeness($1.text) }
            for (offset, seg) in informative.prefix(3).enumerated() {
                chosen.append((seg, max(76, 94 - offset * 7), offset == 0 ? .crossLanguage : .semantic))
            }
        }
        if chosen.isEmpty, let first = passages.first {
            chosen = [(first, 88, .crossLanguage)]
        }

        let demoHits: [ReaderSemanticFindHit] = chosen.enumerated().map { idx, item in
            let quote = excerptSentenceWindow(from: item.segment.text, anchors: extractSearchTokens(from: effectiveQuery))
            let translated = synthesizeDemoTranslation(
                quote: quote, targetLanguage: targetLanguage, subject: detail.summary.subject, rank: idx
            )
            let why = demoWhyText(query: effectiveQuery, rank: idx, isZh: isZhOutput || isZhUI)
            var facts = extractDeterministicFacts(from: quote, translatedExcerpt: translated, localeCode: localeCode)
            if facts.isEmpty && idx == 0 {
                let senderLabel = (detail.summary.from.name?.isEmpty == false)
                    ? (detail.summary.from.name ?? detail.summary.from.address)
                    : detail.summary.from.address
                facts = [ReaderSemanticFactItem(kind: .entity, originalValue: senderLabel, localizedMeaning: isZhOutput ? "发件方主体" : "Sender entity", preservedInTranslation: true)]
            }
            var terms = extractCandidateTerms(from: quote)
            if terms.isEmpty && idx == 0 {
                terms = [ReaderSemanticTermSuggestion(source: "SLA", target: isZhOutput ? "服务级别协议 (SLA)" : "Service Level Agreement (SLA)", note: isZhOutput ? "合同服务承诺术语" : "Service uptime commitment")]
            }
            return ReaderSemanticFindHit(
                paragraphIndex: item.segment.index, relevanceScore: item.score, matchKind: item.kind,
                sourceQuote: quote, translatedExcerpt: translated, whyItMatches: why, facts: facts, suggestedTerms: terms
            )
        }

        let summaryText: String
        if demoHits.isEmpty {
            summaryText = ReaderSemanticFindL10n.format("engine.fallback.direct_answer_empty", localeCode: localeCode, effectiveQuery)
        } else if isZhOutput || isZhUI {
            summaryText = "在《\(detail.summary.subject)》中共定位到 \(demoHits.count) 处与「\(effectiveQuery)」语义匹配的原文段落（最高相关度 \(demoHits[0].relevanceScore)%），已完成跨语种忠实释义与数字/日期保真校验，点击任意结果即可在正文中高亮定位。"
        } else {
            summaryText = "Located \(demoHits.count) passage(s) semantically matching “\(effectiveQuery)” in “\(detail.summary.subject)” (top relevance \(demoHits[0].relevanceScore)%), with bilingual decoding and Fact-Guard verification ready for instant in-email highlight."
        }

        return ReaderSemanticFindReport(
            query: effectiveQuery, targetLanguage: targetLanguage, detectedEmailLanguage: detected,
            directAnswerBilingual: summaryText, hits: demoHits, source: .demo, latencyMs: 140,
            factGuardSummary: summarizeFacts(across: demoHits), passageCount: passages.count
        )
    }

    // MARK: - 6. Citation & Quote-Reply Formatting Helpers

    public static func formatBilingualCitation(
        hit: ReaderSemanticFindHit,
        detail: MessageDetail,
        localeCode: String
    ) -> String {
        let header = ReaderSemanticFindL10n.format("engine.citation.header", localeCode: localeCode, detail.summary.subject)
        let passageLine = ReaderSemanticFindL10n.format(
            "engine.citation.passage",
            localeCode: localeCode,
            Int64(hit.paragraphIndex),
            hit.matchKind.localizedLabel(localeCode: localeCode)
        )
        let origLabel = ReaderSemanticFindL10n.string("engine.citation.original", localeCode: localeCode)
        let trLabel = ReaderSemanticFindL10n.string("engine.citation.translation", localeCode: localeCode)
        let noteLabel = ReaderSemanticFindL10n.string("engine.citation.note", localeCode: localeCode)
        return "\(header)\n\(passageLine)\n\(origLabel): \"\(hit.sourceQuote)\"\n\(trLabel): \(hit.translatedExcerpt)\n\(noteLabel): \(hit.whyItMatches)"
    }

    public static func buildQuoteReplyDraft(
        hit: ReaderSemanticFindHit,
        detail: MessageDetail,
        detectedEmailLanguage: String?,
        localeCode: String
    ) -> (subject: String, body: String, suggestedLanguage: TranslationTargetLanguage) {
        let senderLangCode = detectedEmailLanguage
            ?? EmailTranslationHelper.detectSourceLanguageIdentifier(for: hit.sourceQuote)
            ?? "en"
        let senderLanguage = TranslationTargetLanguage.from(code: senderLangCode)
        let replyLocale = senderLanguage == .zhHans ? "zh-Hans" : "en"

        let rawSubject = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let replySubject = rawSubject.lowercased().hasPrefix("re:") ? rawSubject : "Re: \(rawSubject)"
        let contextLine = ReaderSemanticFindL10n.string("engine.reply.context_line", localeCode: replyLocale)
        let promptLine = ReaderSemanticFindL10n.string("engine.reply.prompt_line", localeCode: replyLocale)
        let quotedLines = hit.sourceQuote.components(separatedBy: "\n").map { "> \($0)" }.joined(separator: "\n")

        let senderName = detail.summary.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let greeting: String
        switch senderLanguage {
        case .zhHans:
            greeting = senderName.isEmpty ? "您好，" : "\(senderName) 您好，"
        case .ja:
            greeting = senderName.isEmpty ? "お世話になっております。" : "\(senderName) 様\nいつもお世話になっております。"
        default:
            greeting = senderName.isEmpty ? "Hi," : "Hi \(senderName),"
        }

        let body = "\(greeting)\n\n\(contextLine)\n\(quotedLines)\n\n\(promptLine)"
        return (subject: replySubject, body: body, suggestedLanguage: senderLanguage)
    }

    public static func localizedLanguageName(for code: String?, localeCode: String) -> String {
        guard let code, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ReaderSemanticFindL10n.string("lang.unknown", localeCode: localeCode)
        }
        let norm = code.replacingOccurrences(of: "_", with: "-")
        let directKey = "lang.\(norm)"
        let resolved = ReaderSemanticFindL10n.string(directKey, localeCode: localeCode)
        if resolved != directKey { return resolved }
        return ReaderSemanticFindL10n.string("lang.\(TranslationTargetLanguage.from(code: norm).rawValue)", localeCode: localeCode)
    }

    // MARK: - Deterministic Fact-Guard

    public static func extractDeterministicFacts(
        from sourceQuote: String,
        translatedExcerpt: String,
        localeCode: String
    ) -> [ReaderSemanticFactItem] {
        var facts: [ReaderSemanticFactItem] = []
        var seen: Set<String> = []
        let isZh = localeCode.lowercased().hasPrefix("zh")

        let patterns: [(ReaderSemanticFactKind, String, String)] = [
            (.amount, "(?:US\\$|USD\\s?|EUR\\s?|CNY\\s?|RMB\\s?|JPY\\s?|[$€£¥])\\s?\\d[\\d,]*(?:\\.\\d{1,2})?(?:[KkMmBb])?", isZh ? "金额数字锚点" : "Monetary figure"),
            (.amount, "\\b\\d+(?:\\.\\d+)?%", isZh ? "百分比数值" : "Percentage value"),
            (.date, "\\b20\\d{2}[-/.]\\d{1,2}[-/.]\\d{1,2}\\b", isZh ? "显式日期" : "Explicit date"),
            (.date, "\\b(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\\s+\\d{1,2}(?:,\\s*20\\d{2})?\\b", isZh ? "英文日期锚点" : "Calendar date"),
            (.date, "\\b\\d{1,3}\\s+(?:business\\s+days?|days?|weeks?|months?)\\b", isZh ? "周期 / 时限" : "Timeframe / period"),
        ]

        let fullRange = NSRange(sourceQuote.startIndex..., in: sourceQuote)
        for (kind, pattern, label) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: sourceQuote, range: fullRange) {
                guard let range = Range(match.range, in: sourceQuote) else { continue }
                let value = String(sourceQuote[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                let norm = normalizeAnchorToken(value)
                guard !norm.isEmpty, seen.insert(norm).inserted else { continue }
                facts.append(
                    ReaderSemanticFactItem(
                        kind: kind,
                        originalValue: value,
                        localizedMeaning: "\(label): \(value)",
                        preservedInTranslation: isFactPreserved(originalValue: value, in: translatedExcerpt)
                    )
                )
                if facts.count >= 6 { return facts }
            }
        }
        return facts
    }

    public static func isFactPreserved(originalValue: String, in translatedExcerpt: String) -> Bool {
        let trimmed = originalValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        if translatedExcerpt.localizedCaseInsensitiveContains(trimmed) { return true }
        let digits = extractNumericTokens(from: trimmed)
        if !digits.isEmpty {
            let normalized = translatedExcerpt.replacingOccurrences(of: ",", with: "")
            return digits.allSatisfy { normalized.contains($0) }
        }
        let core = normalizeAnchorToken(trimmed)
        return core.count < 2 || normalizeAnchorToken(translatedExcerpt).contains(core)
    }

    // MARK: - Internal Helpers

    private struct ConceptBridge {
        let triggers: [String]
        let keywords: [String]
    }

    private static let conceptBridges: [ConceptBridge] = [
        ConceptBridge(
            triggers: ["费用", "价格", "报价", "金额", "账单", "违约金", "退款", "发票", "cost", "fee", "price", "quote", "invoice", "refund", "penalty", "charge", "budget", "payment"],
            keywords: ["$", "€", "£", "¥", "usd", "eur", "jpy", "cny", "rmb", "price", "pricing", "fee", "fees", "cost", "invoice", "payment", "refund", "penalty", "charge", "total", "discount", "billing", "费用", "价格", "报价", "金额", "退款", "违约金", "账单", "料金"]
        ),
        ConceptBridge(
            triggers: ["截止", "日期", "时间", "期限", "交付日", "周期", "deadline", "date", "due", "schedule", "timeline", "period", "notice", "expire", "renewal"],
            keywords: ["deadline", "due", "by ", "before ", "until ", "schedule", "timeline", "q1", "q2", "q3", "q4", "jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec", "days", "week", "month", "202", "截止", "日期", "期限", "工作日", "納期"]
        ),
        ConceptBridge(
            triggers: ["待办", "行动", "确认", "审批", "签署", "回复", "需要", "action", "approve", "approval", "confirm", "sign", "reply", "respond", "review", "please", "required"],
            keywords: ["please ", "action required", "confirm", "approve", "approval", "sign", "signature", "review", "let us know", "reply", "respond", "feedback", "submit", "next step", "请确认", "审批", "签署", "回复", "ご対応"]
        ),
        ConceptBridge(
            triggers: ["风险", "违约", "例外", "取消", "免责", "终止", "赔偿", "risk", "exception", "liability", "penalty", "termination", "cancel", "cancellation", "indemnity", "sla", "breach", "warning"],
            keywords: ["risk", "exception", "liability", "indemn", "penalty", "liquidated", "terminate", "termination", "cancel", "non-refundable", "forfeit", "breach", "compliance", "audit", "warning", "suspend", "风险", "违约", "取消", "终止", "免责", "例外", "解約"]
        ),
        ConceptBridge(
            triggers: ["交付", "里程碑", "附件", "范围", "版本", "产出", "deliverable", "deliverables", "milestone", "scope", "release", "shipment", "attachment", "artifact", "package"],
            keywords: ["deliverable", "deliver", "delivery", "milestone", "scope", "release", "rollout", "shipment", "attached", "attachment", "report", "deck", "specification", "proposal", "交付", "里程碑", "范围", "附件", "版本", "納品"]
        ),
    ]

    private static func expandCrossLanguageConcepts(for query: String) -> [ConceptBridge] {
        let lower = query.lowercased()
        return conceptBridges.filter { bridge in bridge.triggers.contains { lower.contains($0) } }
    }

    private static func parseAiFacts(_ rawFacts: [[String: Any]], translatedExcerpt: String) -> [ReaderSemanticFactItem] {
        rawFacts.compactMap { f in
            let originalVal = ((f["original_value"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !originalVal.isEmpty else { return nil }
            let meaning = ((f["localized_meaning"] as? String) ?? originalVal).trimmingCharacters(in: .whitespacesAndNewlines)
            return ReaderSemanticFactItem(
                kind: ReaderSemanticFactKind.from(raw: f["kind"] as? String),
                originalValue: originalVal,
                localizedMeaning: meaning,
                preservedInTranslation: isFactPreserved(originalValue: originalVal, in: translatedExcerpt)
            )
        }
    }

    private static func extractSearchTokens(from query: String) -> [String] {
        let latinParts = query.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 2 }
        var tokens: [String] = []
        var seen: Set<String> = []
        for part in latinParts where seen.insert(part).inserted { tokens.append(part) }
        let cjk = query.unicodeScalars.filter { (0x4E00...0x9FFF).contains($0.value) || (0x3040...0x30FF).contains($0.value) }.map(Character.init)
        if cjk.count >= 2 {
            for i in 0..<(cjk.count - 1) {
                let gram = String([cjk[i], cjk[i + 1]])
                if seen.insert(gram).inserted { tokens.append(gram) }
            }
        }
        return tokens
    }

    private static func excerptSentenceWindow(from text: String, anchors: [String]) -> String {
        let clean = collapseInlineWhitespace(text)
        guard clean.count > 260 else { return clean }
        let lower = clean.lowercased()
        for anchor in anchors where anchor.count >= 2 {
            if let range = lower.range(of: anchor) {
                let offset = lower.distance(from: lower.startIndex, to: range.lowerBound)
                let startOffset = max(0, offset - 80)
                let startIdx = clean.index(clean.startIndex, offsetBy: startOffset)
                let endIdx = clean.index(clean.startIndex, offsetBy: min(clean.count, startOffset + 240))
                return String(clean[startIdx..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return String(clean.prefix(240)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func snapQuoteToPassages(
        rawQuote: String,
        preferredParagraphIndex: Int,
        passages: [ReaderPassageSegment]
    ) -> (paragraphIndex: Int, quote: String) {
        guard !passages.isEmpty else { return (max(1, preferredParagraphIndex), rawQuote) }
        let cleaned = collapseInlineWhitespace(rawQuote)
        let preferred = passages.first { $0.index == preferredParagraphIndex }

        if let preferred, !cleaned.isEmpty, let snapped = findVerbatimSubstring(cleaned, in: preferred.text) {
            return (preferred.index, snapped)
        }
        if !cleaned.isEmpty {
            for seg in passages {
                if let snapped = findVerbatimSubstring(cleaned, in: seg.text) { return (seg.index, snapped) }
            }
        }
        if cleaned.count >= 16 {
            let anchor = String(cleaned.prefix(36))
            if let preferred, let snapped = findAnchorWindow(anchor, in: preferred.text, targetLength: cleaned.count) {
                return (preferred.index, snapped)
            }
            for seg in passages {
                if let snapped = findAnchorWindow(anchor, in: seg.text, targetLength: cleaned.count) {
                    return (seg.index, snapped)
                }
            }
        }
        let fallbackSeg = preferred ?? passages[min(max(0, preferredParagraphIndex - 1), passages.count - 1)]
        return (fallbackSeg.index, excerptSentenceWindow(from: fallbackSeg.text, anchors: extractSearchTokens(from: cleaned)))
    }

    private static func findVerbatimSubstring(_ needle: String, in haystack: String) -> String? {
        if let range = haystack.range(of: needle) { return String(haystack[range]) }
        if let range = haystack.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) {
            return String(haystack[range])
        }
        return nil
    }

    private static func findAnchorWindow(_ prefixAnchor: String, in haystack: String, targetLength: Int) -> String? {
        guard let range = haystack.range(of: prefixAnchor, options: [.caseInsensitive, .diacriticInsensitive]) else {
            return nil
        }
        let start = range.lowerBound
        let remaining = haystack.distance(from: start, to: haystack.endIndex)
        let end = haystack.index(start, offsetBy: min(min(max(targetLength, 80), 280), remaining))
        return String(haystack[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func summarizeFacts(across hits: [ReaderSemanticFindHit]) -> ReaderSemanticFactGuardSummary {
        let allFacts = hits.flatMap(\.facts)
        guard !allFacts.isEmpty else { return .empty }
        let preserved = allFacts.filter(\.preservedInTranslation).count
        var missing: [String] = []
        var seen: Set<String> = []
        for fact in allFacts where !fact.preservedInTranslation && seen.insert(fact.originalValue).inserted {
            missing.append(fact.originalValue)
        }
        return ReaderSemanticFactGuardSummary(totalFacts: allFacts.count, preservedCount: preserved, missingValues: missing)
    }

    private static func extractNumericTokens(from text: String) -> [String] {
        let cleaned = text.replacingOccurrences(of: ",", with: "")
        guard let regex = try? NSRegularExpression(pattern: "\\d+(?:\\.\\d+)?") else { return [] }
        return regex.matches(in: cleaned, range: NSRange(cleaned.startIndex..., in: cleaned)).compactMap {
            Range($0.range, in: cleaned).map { String(cleaned[$0]) }
        }
    }

    private static func normalizeAnchorToken(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
    }

    private static func extractCandidateTerms(from quote: String) -> [ReaderSemanticTermSuggestion] {
        guard let regex = try? NSRegularExpression(pattern: "\\b[A-Z]{2,6}\\b") else { return [] }
        let skip: Set<String> = ["THE", "AND", "FOR", "NOT", "UTC", "GMT", "EST", "PST", "AM", "PM", "RE", "FW"]
        var terms: [ReaderSemanticTermSuggestion] = []
        var seen: Set<String> = []
        for match in regex.matches(in: quote, range: NSRange(quote.startIndex..., in: quote)) {
            guard let r = Range(match.range, in: quote) else { continue }
            let token = String(quote[r])
            guard !skip.contains(token), seen.insert(token).inserted else { continue }
            terms.append(ReaderSemanticTermSuggestion(source: token, target: token, note: "Acronym / Term"))
            if terms.count >= 2 { break }
        }
        return terms
    }

    private static func detectDominantLanguage(from passages: [ReaderPassageSegment]) -> String? {
        EmailTranslationHelper.detectSourceLanguageIdentifier(for: passages.prefix(8).map(\.text).joined(separator: "\n"))
    }

    private static func scoreDemoInformativeness(_ text: String) -> Int {
        var score = min(40, text.count / 5)
        if text.range(of: "\\d", options: .regularExpression) != nil { score += 30 }
        if text.contains("$") || text.contains("€") || text.contains("¥") || text.contains("%") { score += 25 }
        return score
    }

    private static func demoWhyText(query: String, rank: Int, isZh: Bool) -> String {
        if isZh {
            switch rank {
            case 0: return "该段落直接回应了「\(query)」的核心语义，并包含可核验的关键事实与上下文约束。"
            case 1: return "跨语种概念对齐：该段补充了与「\(query)」相关的执行前提、时间窗口或责任边界。"
            default: return "语义延伸命中：该段提供了配套条款或后续跟进指引，建议一并复核。"
            }
        }
        switch rank {
        case 0: return "Directly answers “\(query)” across languages with verifiable factual anchors."
        case 1: return "Cross-language semantic match covering operational conditions, timeline, or ownership tied to “\(query)”."
        default: return "Supporting passage providing adjacent context or follow-up requirements."
        }
    }

    private static func synthesizeDemoTranslation(
        quote: String,
        targetLanguage: TranslationTargetLanguage,
        subject: String,
        rank: Int
    ) -> String {
        let quoteLang = EmailTranslationHelper.detectSourceLanguageIdentifier(for: quote)
        let nums = extractNumericTokens(from: quote)
        let zhNums = nums.isEmpty ? "" : "（关键数值：\(nums.prefix(3).joined(separator: " / "))）"
        let enNums = nums.isEmpty ? "" : " (Key figures: \(nums.prefix(3).joined(separator: " / ")))"

        switch targetLanguage {
        case .zhHans:
            if quoteLang == "zh-Hans" || quoteLang == "zh-Hant" { return quote }
            switch rank {
            case 0: return "核心段落释义（《\(subject)》）：\(quote)\(zhNums)"
            case 1: return "关联条款双语解读：该段进一步明确了具体约束与执行细节 — “\(quote)”\(zhNums)"
            default: return "补充上下文译解：\(quote)\(zhNums)"
            }
        case .en:
            return quoteLang == "en" ? quote : "Faithful English decoding (\(subject)): \(quote)\(enNums)"
        default:
            return "[\(targetLanguage.nativeName)] \(quote)"
        }
    }

    private static func normalizeNewlines(_ input: String) -> String {
        input.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    private static func collapseInlineWhitespace(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func splitNormalizedBlocks(_ text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let doubleSplit = trimmed.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        if doubleSplit.count > 1 { return doubleSplit }
        return trimmed.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private static func stripHtmlToStructuredParagraphs(_ html: String) -> String {
        var result = normalizeNewlines(html)
        let patterns: [(String, String)] = [
            ("(?is)<!--.*?-->", " "), ("(?is)<script[^>]*>.*?</script>", " "),
            ("(?is)<style[^>]*>.*?</style>", " "), ("(?i)<br\\s*/?>", "\n"),
            ("(?i)</(p|div|li|tr|h[1-6]|blockquote|section|article|pre)>", "\n\n"), ("<[^>]+>", " "),
        ]
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                result = regex.stringByReplacingMatches(in: result, range: NSRange(result.startIndex..., in: result), withTemplate: replacement)
            }
        }
        let entities: [(String, String)] = [
            ("&nbsp;", " "), ("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
            ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&mdash;", "—"), ("&ndash;", "–"), ("&hellip;", "…"),
        ]
        for (entity, value) in entities { result = result.replacingOccurrences(of: entity, with: value) }
        return decodeNumericHtmlEntities(result).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeNumericHtmlEntities(_ text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "&#(x[0-9A-Fa-f]+|\\d+);") else { return text }
        var output = text
        for match in regex.matches(in: output, range: NSRange(output.startIndex..., in: output)).reversed() {
            guard match.numberOfRanges >= 2,
                  let fullRange = Range(match.range, in: output),
                  let codeRange = Range(match.range(at: 1), in: output) else { continue }
            let rawCode = String(output[codeRange])
            let scalarValue = rawCode.lowercased().hasPrefix("x")
                ? UInt32(rawCode.dropFirst(), radix: 16)
                : UInt32(rawCode, radix: 10)
            if let value = scalarValue, let scalar = UnicodeScalar(value) {
                output.replaceSubrange(fullRange, with: String(scalar))
            }
        }
        return output
    }

    private static func extractFirstJsonObject(from raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let newline = cleaned.firstIndex(of: "\n") { cleaned = String(cleaned[cleaned.index(after: newline)...]) }
            if let fenceEnd = cleaned.range(of: "```", options: .backwards) { cleaned = String(cleaned[..<fenceEnd.lowerBound]) }
            cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start < end else { return nil }
        return String(cleaned[start...end])
    }
}
