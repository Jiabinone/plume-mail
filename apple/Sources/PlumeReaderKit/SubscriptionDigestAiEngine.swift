import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift AI prompt builder, resilient JSON/Markdown parser, deterministic Fact Guard,
/// glossary injector, FNV-1a cache codec, Markdown/Compose exporters, and `--demo` generator
/// for the Bilingual Magazine Digest Studio & Subscription Portfolio Auditor.
public enum SubscriptionDigestAiEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = 6 * 3600
    public static let maxPromptArticles: Int = 10
    public static let maxPromptSenders: Int = 24
    public static let maxGlossaryEntries: Int = 16

    private static let numberOrMetricRegex = try! NSRegularExpression(
        pattern: #"(?:US\$|HK\$|CA\$|AU\$|[$€£¥￥])?\d[\d,]*(?:\.\d+)?(?:\s?(?:%|bps|ms|fps|M|B|K|USD|EUR|GBP|JPY|RMB|CNY|分钟|万|亿|亿美元|万元))?"#,
        options: [.caseInsensitive]
    )
    private static let urlRegex = try! NSRegularExpression(pattern: #"https?://[^\s<>\"'\)\]]+"#, options: [.caseInsensitive])
    private static let isoDateRegex = try! NSRegularExpression(pattern: #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b|\bQ[1-4](?:\s?\d{2,4})?\b"#, options: [.caseInsensitive])

    // MARK: - Active Glossary & FNV-1a Cache Keys

    public static func matchingGlossaryEntries(for corpus: String, entries: [TranslationGlossaryEntry], limit: Int = maxGlossaryEntries) -> [TranslationGlossaryEntry] {
        guard limit > 0 else { return [] }
        let lowerCorpus = corpus.lowercased()
        var matched: [TranslationGlossaryEntry] = []
        var seen = Set<String>()
        for entry in entries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, seen.insert(src.lowercased()).inserted, lowerCorpus.contains(src.lowercased()) else { continue }
            matched.append(entry)
            if matched.count >= limit { break }
        }
        return matched
    }

    @MainActor
    public static func activeGlossary(matching corpus: String, isDemo: Bool, localeCode: String, limit: Int = maxGlossaryEntries) -> (entries: [TranslationGlossaryEntry], params: [TranslationGlossaryParam], fingerprint: String) {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let matched = matchingGlossaryEntries(for: corpus, entries: TranslationGlossaryStore.shared.enabledEntries, limit: limit)
        return (matched, matched.compactMap { $0.toRpcParam() }, TranslationGlossaryEntry.fingerprint(for: matched))
    }

    public static func buildGlossaryConstraintBlock(entries: [TranslationGlossaryEntry]) -> String {
        let lines = entries.prefix(maxGlossaryEntries).compactMap { entry -> String? in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            if entry.effectivePreserveOriginal { return "- Keep exact term verbatim: \"\(src)\"" }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return "- Translate \"\(src)\" strictly as \"\(tgt)\""
        }
        return lines.isEmpty ? "" : "TERMINOLOGY GLOSSARY RULES:\n" + lines.joined(separator: "\n")
    }

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return String(format: "%016llx", hash)
    }

    public static func digestEditionCacheKey(articleIds: [String], window: DigestIssueWindow, targetLanguage: TranslationTargetLanguage, editionMode: DigestAiEditionMode, tone: DigestAiTone, glossaryFingerprint: String) -> String {
        let sortedIds = Array(Set(articleIds.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
        let idsHash = sortedIds.isEmpty ? "empty" : fnv1a64Hex(sortedIds.joined(separator: "\n"))
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        return "subs_digest_ai_v1:\(window.rawValue):\(targetLanguage.rawValue):\(editionMode.rawValue):\(tone.rawValue):\(idsHash):\(fp.isEmpty ? "none" : fp)"
    }

    public static func portfolioAuditCacheKey(senders: [SubscriptionSenderSummary], targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String) -> String {
        let sigs = senders.map { "\($0.senderAddr.lowercased())|\($0.recent30dCount)|\($0.readRatePct)|\($0.isInactive ? 1 : 0)|\($0.isUnsubscribed ? 1 : 0)" }.sorted()
        let hash = sigs.isEmpty ? "empty" : fnv1a64Hex(sigs.joined(separator: "\n"))
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        return "subs_portfolio_ai_v1:\(targetLanguage.rawValue):\(hash):\(fp.isEmpty ? "none" : fp)"
    }

    public static func optOutDraftCacheKey(senderAddr: String, targetLanguage: TranslationTargetLanguage, goal: SubscriptionOptOutGoal, customNote: String, glossaryFingerprint: String) -> String {
        let normAddr = SubscriptionFeedEngine.normalizeAddress(senderAddr)
        let noteHash = fnv1a64Hex(customNote.trimmingCharacters(in: .whitespacesAndNewlines))
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        return "subs_optout_ai_v1:\(fnv1a64Hex(normAddr)):\(targetLanguage.rawValue):\(goal.rawValue):\(noteHash):\(fp.isEmpty ? "none" : fp)"
    }

    public static func encodeCache<T: Codable & Sendable>(_ payload: T, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> String? {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(SubscriptionDigestAiCacheEnvelope(savedAtTs: nowTs, payload: payload))).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeCache<T: Codable & Sendable>(_ rawJson: String, as type: T.Type, nowTs: Int64 = Int64(Date().timeIntervalSince1970), ttlSeconds: Int64 = cacheTTLSeconds) -> T? {
        guard let data = rawJson.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(SubscriptionDigestAiCacheEnvelope<T>.self, from: data),
              envelope.isValid(nowTs: nowTs, ttlSeconds: ttlSeconds) else { return nil }
        return envelope.payload
    }

    // MARK: - Language Detection

    public static func detectLanguageCode(for text: String) -> String {
        let sample = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1800))
        guard !sample.isEmpty else { return "en" }
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample) {
            return detected.hasPrefix("zh") ? "zh" : detected
        }
        let recognizer = NLLanguageRecognizer(); recognizer.processString(sample)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return "zh"
        case .japanese: return "ja"
        case .korean: return "ko"
        case .french: return "fr"
        case .german: return "de"
        case .spanish: return "es"
        default: return "en"
        }
    }

    public static func suggestedSenderLanguage(for sender: SubscriptionSenderSummary) -> TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: detectLanguageCode(for: "\(sender.displayName) \(sender.latestSubject)"))
    }

    // MARK: - Prompt Builders

    public static func buildDigestEditionPrompt(issue: SubscriptionDigestIssue, bodyTextById: [String: String], targetLanguage: TranslationTargetLanguage, editionMode: DigestAiEditionMode, tone: DigestAiTone, glossaryEntries: [TranslationGlossaryEntry], uiLocaleCode: String) -> (subject: String, body: String) {
        let articles = Array(issue.sections.flatMap(\.articles).prefix(maxPromptArticles))
        let targetName = targetLanguage.nativeName
        let uiCompanion = targetLanguage == .zhHans ? "English" : "简体中文"
        let glossaryBlock = buildGlossaryConstraintBlock(entries: glossaryEntries)

        let articleBlocks = articles.map { article -> String in
            let fullBody = bodyTextById[article.messageId]?.trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = String((fullBody?.isEmpty == false ? fullBody! : article.excerpt).prefix(520))
            let lang = detectLanguageCode(for: "\(article.subject) \(preview)")
            return "[ARTICLE id=\"\(article.messageId)\" sender=\"\(article.senderName)\" lang=\"\(lang)\" topic=\"\(article.topicBucket.rawValue)\"]\nSubject: \(article.subject)\nTakeaways: \(article.takeaways.joined(separator: " | "))\nBody: \(preview)"
        }.joined(separator: "\n---\n")

        let modeRule: String = switch editionMode {
        case .bilingualParallel: "Provide crisp bilingual parallel framing pairing source-language highlights with \(targetName) synthesis (and \(uiCompanion) executive pairing where helpful)."
        case .targetExecutiveOnly: "Focus primarily on fluent \(targetName) executive clarity while keeping lead_headline_source in the original dispatch language."
        case .trendSynthesis: "Emphasize cross-newsletter consensus, divergence, and emerging signals linking multiple article_id citations."
        }

        let body = """
        You are the Senior Editor of Plume Mail's Bilingual Magazine Digest Studio.
        Compile the following newsletter dispatches into ONE strict JSON object (no prose outside JSON).
        Target language: \(targetName) (\(targetLanguage.aiLanguageCode)). UI locale: \(uiLocaleCode). Tone: \(tone.rawValue). Mode rule: \(modeRule)
        FACT PRESERVATION RULE: Preserve EVERY number, percentage, currency symbol/amount, date, and URL verbatim without rounding or changing units.
        \(glossaryBlock)
        Schema: {"lead_headline_source":"string","lead_headline_translated":"string","executive_lead_bilingual":"2-3 sentences","trends":[{"id":"trend-1","theme_title_bilingual":"string","consensus_or_tension_bilingual":"string","cited_article_ids":["id"],"signal_kind":"consensus|divergence|emerging"}],"article_takeaways":[{"article_id":"id","source_title":"string","translated_title":"string","source_language":"en|zh|ja|de|fr|es|ko","executive_takeaway_bilingual":"1-2 sentences","key_metrics":["metric"],"signal_score":85}]}
        DISPATCHES:
        \(articleBlocks)
        """
        return ("Compile \(issue.issueTitle) (\(targetLanguage.rawValue))", body)
    }

    public static func buildPortfolioAuditPrompt(senders: [SubscriptionSenderSummary], targetLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry], uiLocaleCode: String) -> (subject: String, body: String) {
        let senderRows = senders.prefix(maxPromptSenders).map { s in
            let lang = detectLanguageCode(for: "\(s.displayName) \(s.latestSubject)")
            return "- addr=\"\(s.senderAddr)\" name=\"\(s.displayName)\" lang=\"\(lang)\" recent30d=\(s.recent30dCount) total=\(s.totalCount) unread=\(s.unreadCount) readRatePct=\(s.readRatePct) inactive=\(s.isInactive) unsubscribed=\(s.isUnsubscribed) latestSubject=\"\(s.latestSubject)\""
        }.joined(separator: "\n")

        let body = """
        You are Plume Mail's Subscription Portfolio Auditor. Evaluate each sender's signal-to-noise ratio, topic overlap, and pruning recommendation.
        Return ONE strict JSON object. Explanation language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)), UI locale: \(uiLocaleCode).
        \(buildGlossaryConstraintBlock(entries: glossaryEntries))
        Schema: {"estimated_weekly_minutes_saved":int,"executive_note_bilingual":"string","items":[{"sender_addr":"addr","sender_name":"name","detected_language":"en|zh|ja|de|fr|es|ko","signal_score":0,"noise_score":0,"verdict":"keep_active|move_to_digest|unsubscribe_candidate","topic_cluster":"label","rationale_bilingual":"string","overlap_peer_name":"peer or null"}]}
        SENDERS:
        \(senderRows)
        """
        return ("Audit Subscription Portfolio (\(targetLanguage.rawValue))", body)
    }

    public static func buildOptOutDraftPrompt(sender: SubscriptionSenderSummary, targetLanguage: TranslationTargetLanguage, goal: SubscriptionOptOutGoal, backTranslationLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry], customNote: String) -> (subject: String, body: String) {
        let goalInstruction: String = switch goal {
        case .unsubscribePolite: "Politely thank the author/editor and ask to be removed from this mailing list."
        case .switchToWeeklyDigest: "Politely express appreciation for the publication and ask to switch from daily/frequent dispatches to a weekly digest edition."
        case .updateTopicPrefs: "Politely ask to update subscription topic preferences to receive only core product/editorial highlights."
        }
        let note = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = """
        Draft a concise, courteous email to \(sender.displayName) <\(sender.senderAddr)> (Latest subject: \(sender.latestSubject)).
        Write "subject" and "body" strictly in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Write "back_translation" strictly in \(backTranslationLanguage.nativeName) (\(backTranslationLanguage.aiLanguageCode)).
        Goal: \(goalInstruction) \(note.isEmpty ? "" : "Context: \(note)")
        \(buildGlossaryConstraintBlock(entries: glossaryEntries))
        Return ONE strict JSON object: {"subject":"string","body":"string","back_translation":"string"}
        """
        return ("Opt-Out Note to \(sender.displayName)", body)
    }

    // MARK: - Resilient Parsers

    public static func extractJsonObjectString(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let endFence = text.range(of: "```", options: .backwards) { text = String(text[..<endFence.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return nil }
        return String(text[first...last])
    }

    public static func parseDigestEditionResponse(rawText: String, issue: SubscriptionDigestIssue, bodyTextById: [String: String], targetLanguage: TranslationTargetLanguage, editionMode: DigestAiEditionMode, tone: DigestAiTone, appliedGlossaryCount: Int, usedLiveAi: Bool, localeCode: String, now: Date = Date()) -> DigestAiEditionResult {
        let articles = issue.sections.flatMap(\.articles)
        let articleById = Dictionary(uniqueKeysWithValues: articles.map { ($0.messageId, $0) })

        if let jsonStr = extractJsonObjectString(from: rawText), let data = jsonStr.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            let leadSource = nonEmpty(obj["lead_headline_source"] as? String) ?? articles.first?.subject ?? issue.issueTitle
            let leadTranslated = nonEmpty(obj["lead_headline_translated"] as? String) ?? leadSource
            let execLead = nonEmpty(obj["executive_lead_bilingual"] as? String) ?? nonEmpty(rawText) ?? issue.issueTitle

            let trends: [DigestAiCrossSourceTrend] = (obj["trends"] as? [[String: Any]] ?? []).enumerated().compactMap { idx, item in
                guard let title = nonEmpty(item["theme_title_bilingual"] as? String),
                      let summary = nonEmpty(item["consensus_or_tension_bilingual"] as? String) else { return nil }
                let cited = (item["cited_article_ids"] as? [String] ?? []).filter { articleById[$0] != nil }
                let kind = DigestAiTrendSignalKind(rawValue: (item["signal_kind"] as? String ?? "consensus").lowercased()) ?? .consensus
                return DigestAiCrossSourceTrend(id: nonEmpty(item["id"] as? String) ?? "trend-\(idx + 1)", themeTitleBilingual: title, consensusOrTensionBilingual: summary, citedArticleIds: cited, signalKind: kind)
            }

            var takeaways: [DigestAiArticleTakeaway] = []
            var seen = Set<String>()
            for item in (obj["article_takeaways"] as? [[String: Any]] ?? []) {
                guard let aid = nonEmpty(item["article_id"] as? String), let src = articleById[aid], seen.insert(aid).inserted else { continue }
                let metrics = (item["key_metrics"] as? [String] ?? []).filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                let score = (item["signal_score"] as? Int) ?? (item["signal_score"] as? Double).map(Int.init) ?? 78
                takeaways.append(DigestAiArticleTakeaway(
                    articleId: aid,
                    sourceTitle: nonEmpty(item["source_title"] as? String) ?? src.subject,
                    translatedTitle: nonEmpty(item["translated_title"] as? String) ?? src.subject,
                    sourceLanguage: nonEmpty(item["source_language"] as? String) ?? detectLanguageCode(for: "\(src.subject) \(src.excerpt)"),
                    executiveTakeawayBilingual: nonEmpty(item["executive_takeaway_bilingual"] as? String) ?? src.takeaways.first ?? src.excerpt,
                    keyMetrics: metrics.isEmpty ? extractNumericTokens(from: "\(src.subject) \(src.excerpt)") : metrics,
                    signalScore: score
                ))
            }
            for article in articles.prefix(maxPromptArticles) where !seen.contains(article.messageId) {
                takeaways.append(fallbackTakeaway(for: article))
            }

            let resolvedTrends = trends.isEmpty ? deterministicTrends(for: articles, localeCode: localeCode) : trends
            let guardInfo = evaluateFactGuard(issue: issue, bodyTextById: bodyTextById, editionTakeaways: takeaways, executiveLead: execLead, trends: resolvedTrends)
            return DigestAiEditionResult(issueWindow: issue.window, targetLanguage: targetLanguage, editionMode: editionMode, tone: tone, leadHeadlineSource: leadSource, leadHeadlineTranslated: leadTranslated, executiveLeadBilingual: execLead, trends: resolvedTrends, articleTakeaways: takeaways, factGuard: guardInfo, appliedGlossaryCount: appliedGlossaryCount, usedLiveAi: usedLiveAi, generatedAt: now)
        }

        let fallbackTakeaways = articles.prefix(maxPromptArticles).map { fallbackTakeaway(for: $0) }
        let cleanProse = String((nonEmpty(rawText) ?? issue.issueTitle).prefix(480))
        let trends = deterministicTrends(for: articles, localeCode: localeCode)
        let guardInfo = evaluateFactGuard(issue: issue, bodyTextById: bodyTextById, editionTakeaways: fallbackTakeaways, executiveLead: cleanProse, trends: trends)
        return DigestAiEditionResult(issueWindow: issue.window, targetLanguage: targetLanguage, editionMode: editionMode, tone: tone, leadHeadlineSource: articles.first?.subject ?? issue.issueTitle, leadHeadlineTranslated: articles.first?.subject ?? issue.issueTitle, executiveLeadBilingual: cleanProse, trends: trends, articleTakeaways: fallbackTakeaways, factGuard: guardInfo, appliedGlossaryCount: appliedGlossaryCount, usedLiveAi: usedLiveAi, generatedAt: now)
    }

    public static func parsePortfolioAuditResponse(rawText: String, senders: [SubscriptionSenderSummary], targetLanguage: TranslationTargetLanguage, usedLiveAi: Bool, localeCode: String, now: Date = Date()) -> SubscriptionPortfolioAiAuditResult {
        let byAddr = Dictionary(uniqueKeysWithValues: senders.map { ($0.senderAddr.lowercased(), $0) })
        var parsedByAddr: [String: SubscriptionPortfolioAiItem] = [:]
        var execNote: String? = nil
        var parsedMinutes: Int? = nil

        if let jsonStr = extractJsonObjectString(from: rawText), let data = jsonStr.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            execNote = nonEmpty(obj["executive_note_bilingual"] as? String)
            parsedMinutes = (obj["estimated_weekly_minutes_saved"] as? Int) ?? (obj["estimated_weekly_minutes_saved"] as? Double).map(Int.init)
            for item in (obj["items"] as? [[String: Any]] ?? []) {
                guard let addrRaw = nonEmpty(item["sender_addr"] as? String), let matched = byAddr[addrRaw.lowercased()] else { continue }
                let signal = (item["signal_score"] as? Int) ?? (item["signal_score"] as? Double).map(Int.init) ?? Int(matched.readRatePct)
                let noise = (item["noise_score"] as? Int) ?? (item["noise_score"] as? Double).map(Int.init) ?? max(0, 100 - signal)
                let verdict = SubscriptionPortfolioVerdict(rawValue: (item["verdict"] as? String ?? "").lowercased()) ?? heuristicVerdict(for: matched)
                let lang = nonEmpty(item["detected_language"] as? String) ?? detectLanguageCode(for: "\(matched.displayName) \(matched.latestSubject)")
                let cluster = nonEmpty(item["topic_cluster"] as? String) ?? SubscriptionDigestEngine.classifyTopic(senderAddr: matched.senderAddr, senderName: matched.displayName, subject: matched.latestSubject).localizedTitle(localeCode: localeCode)
                let rationale = nonEmpty(item["rationale_bilingual"] as? String) ?? heuristicRationale(for: matched, verdict: verdict, localeCode: localeCode)
                parsedByAddr[matched.senderAddr.lowercased()] = SubscriptionPortfolioAiItem(senderAddr: matched.senderAddr, senderName: matched.displayName, detectedLanguage: lang, signalScore: signal, noiseScore: noise, verdict: verdict, topicCluster: cluster, rationaleBilingual: rationale, overlapPeerName: nonEmpty(item["overlap_peer_name"] as? String))
            }
        }
        let items = senders.map { parsedByAddr[$0.senderAddr.lowercased()] ?? heuristicPortfolioItem(for: $0, localeCode: localeCode) }
        return buildAuditSummary(items: items, executiveNote: execNote, overrideMinutesSaved: parsedMinutes, usedLiveAi: usedLiveAi, localeCode: localeCode, now: now)
    }

    public static func parseOptOutDraftResponse(rawText: String, rawSubject: String, sender: SubscriptionSenderSummary, targetLanguage: TranslationTargetLanguage, goal: SubscriptionOptOutGoal, usedLiveAi: Bool, localeCode: String, now: Date = Date()) -> SubscriptionOptOutDraftResult {
        if let jsonStr = extractJsonObjectString(from: rawText), let data = jsonStr.data(using: .utf8),
           let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            return SubscriptionOptOutDraftResult(
                senderAddr: sender.senderAddr, targetLanguage: targetLanguage, goal: goal,
                subject: nonEmpty(obj["subject"] as? String) ?? nonEmpty(rawSubject) ?? sender.latestSubject,
                body: nonEmpty(obj["body"] as? String) ?? rawText.trimmingCharacters(in: .whitespacesAndNewlines),
                backTranslation: nonEmpty(obj["back_translation"] as? String) ?? "",
                usedLiveAi: usedLiveAi, generatedAt: now
            )
        }
        let fallback = demoOptOutDraft(sender: sender, targetLanguage: targetLanguage, goal: goal, uiLocaleCode: localeCode, now: now)
        let cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        return SubscriptionOptOutDraftResult(senderAddr: sender.senderAddr, targetLanguage: targetLanguage, goal: goal, subject: nonEmpty(rawSubject) ?? fallback.subject, body: cleaned.isEmpty ? fallback.body : cleaned, backTranslation: fallback.backTranslation, usedLiveAi: usedLiveAi, generatedAt: now)
    }

    // MARK: - Deterministic Fact Guard

    public static func evaluateFactGuard(issue: SubscriptionDigestIssue, bodyTextById: [String: String], editionTakeaways: [DigestAiArticleTakeaway], executiveLead: String, trends: [DigestAiCrossSourceTrend]) -> DigestAiFactGuard {
        let articles = issue.sections.flatMap(\.articles)
        var sourceCorpus: [String] = []
        for article in articles {
            sourceCorpus.append(article.subject)
            sourceCorpus.append(contentsOf: article.takeaways)
            if let body = bodyTextById[article.messageId], !body.isEmpty { sourceCorpus.append(String(body.prefix(600))) }
            else { sourceCorpus.append(article.excerpt) }
        }
        let sourceTokens = extractFactTokens(from: sourceCorpus.joined(separator: "\n"))
        guard !sourceTokens.isEmpty else { return DigestAiFactGuard(checkedCount: 0, preservedCount: 0, missingTokens: [], isClean: true) }

        var generatedParts: [String] = [executiveLead]
        trends.forEach { generatedParts.append($0.themeTitleBilingual); generatedParts.append($0.consensusOrTensionBilingual) }
        editionTakeaways.forEach { generatedParts.append($0.translatedTitle); generatedParts.append($0.executiveTakeawayBilingual); generatedParts.append(contentsOf: $0.keyMetrics) }
        let generatedNorm = normalizeForFactMatch(generatedParts.joined(separator: "\n"))

        var preserved = 0
        var missing: [String] = []
        for token in sourceTokens {
            if generatedNorm.contains(normalizeForFactMatch(token)) { preserved += 1 }
            else if let digits = digitsCore(of: token), digits.count >= 2, generatedNorm.contains(digits) { preserved += 1 }
            else { missing.append(token) }
        }
        return DigestAiFactGuard(checkedCount: sourceTokens.count, preservedCount: preserved, missingTokens: Array(missing.prefix(6)), isClean: missing.isEmpty)
    }

    // MARK: - Bilingual Markdown & Compose Brief Exporters

    public static func renderBilingualMarkdown(issue: SubscriptionDigestIssue, edition: DigestAiEditionResult, localeCode: String) -> String {
        var lines: [String] = [
            "# \(edition.leadHeadlineTranslated)", "*\(edition.leadHeadlineSource)*", "",
            "> \(SubscriptionDigestAiL10n.string("subs_ai.export.header_edition", localeCode: localeCode)) · \(edition.targetLanguage.nativeName) · \(edition.editionMode.localizedTitle(localeCode: localeCode))",
            "", "## \(SubscriptionDigestAiL10n.string("subs_ai.export.header_lead", localeCode: localeCode))", "", edition.executiveLeadBilingual,
        ]
        if !edition.trends.isEmpty {
            lines.append(""); lines.append("## \(SubscriptionDigestAiL10n.string("subs_ai.export.header_trends", localeCode: localeCode))"); lines.append("")
            for trend in edition.trends {
                lines.append("- **[\(trend.signalKind.localizedTitle(localeCode: localeCode))] \(trend.themeTitleBilingual)** — \(trend.consensusOrTensionBilingual)")
            }
        }
        if !edition.articleTakeaways.isEmpty {
            lines.append(""); lines.append("## \(SubscriptionDigestAiL10n.string("subs_ai.export.header_briefs", localeCode: localeCode))")
            let articleIndex = Dictionary(uniqueKeysWithValues: issue.sections.flatMap(\.articles).map { ($0.messageId, $0) })
            for item in edition.articleTakeaways {
                lines.append(""); lines.append("### \(item.translatedTitle)")
                if item.sourceTitle != item.translatedTitle { lines.append("*\(item.sourceTitle)* (`\(item.sourceLanguage.uppercased())`) · Signal \(item.signalScore)/100") }
                lines.append(item.executiveTakeawayBilingual)
                if !item.keyMetrics.isEmpty { lines.append("- Metrics: `\(item.keyMetrics.joined(separator: "` · `"))`") }
                if let art = articleIndex[item.articleId] {
                    lines.append("[\(SubscriptionDigestL10n.string("subs_digest.doc.open_in_plume", localeCode: localeCode))](\(PlumeDeepLinkBuilder.messageURLString(id: art.messageId, accountId: art.accountId)))")
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    public static func renderTeamReadingBriefComposeBody(issue: SubscriptionDigestIssue, edition: DigestAiEditionResult, localeCode: String) -> (subject: String, body: String) {
        let subject = SubscriptionDigestAiL10n.formatted("subs_ai.export.compose_subject", localeCode: localeCode, edition.leadHeadlineTranslated, edition.targetLanguage.nativeName)
        return (subject, renderBilingualMarkdown(issue: issue, edition: edition, localeCode: localeCode))
    }

    // MARK: - Rich Multilingual --demo Generators

    public static func demoDigestEdition(issue: SubscriptionDigestIssue, targetLanguage: TranslationTargetLanguage, editionMode: DigestAiEditionMode, tone: DigestAiTone, appliedGlossaryCount: Int, localeCode: String, now: Date = Date()) -> DigestAiEditionResult {
        let isZh = targetLanguage == .zhHans || localeCode.lowercased().hasPrefix("zh")
        let articles = issue.sections.flatMap(\.articles)
        let demoLangCycle = ["en", "ja", "de", "zh", "en", "fr", "en"]
        var takeaways: [DigestAiArticleTakeaway] = []
        for (idx, article) in articles.prefix(maxPromptArticles).enumerated() {
            let srcLang = detectLanguageCode(for: "\(article.subject) \(article.excerpt)")
            let effectiveLang = (idx == 1 && !isZh) ? "ja" : (idx == 4 ? "de" : (demoLangCycle.indices.contains(idx) && srcLang == "en" && idx % 3 == 1 ? demoLangCycle[idx] : srcLang))
            let metrics = extractNumericTokens(from: "\(article.subject) \(article.excerpt) \(article.takeaways.joined(separator: " "))")
            let metricTag = metrics.isEmpty ? "" : " (\(metrics.prefix(2).joined(separator: ", ")))"
            let biTakeaway = isZh
                ? "\(article.takeaways.first ?? article.excerpt)\(metricTag) — 核心启示：端侧零延迟架构与克制排版正成为高留存产品标配。"
                : "\(article.takeaways.first ?? article.excerpt)\(metricTag) — Key signal: local-first execution and disciplined craft outperform heavy cloud wrappers."
            takeaways.append(DigestAiArticleTakeaway(articleId: article.messageId, sourceTitle: article.subject, translatedTitle: translatedDemoTitle(for: article, targetLanguage: targetLanguage), sourceLanguage: effectiveLang, executiveTakeawayBilingual: biTakeaway, keyMetrics: metrics, signalScore: max(64, 94 - idx * 4)))
        }

        let leadSource = articles.first?.subject ?? issue.issueTitle
        let leadTranslated = takeaways.first?.translatedTitle ?? (isZh ? "本周技术、产品与宏观双语精读特刊" : "Weekly Bilingual Tech, Craft & Macro Edition")
        let execLead = isZh
            ? "本期共汇聚 \(articles.count) 篇跨语种精选通讯（覆盖 EN / JA / DE / ZH）：端侧本地架构性能提升 38%–62%，隐私原生工具完成 4,200 万美元融资且保持 94% 留存率，同时十年期美债收益率回落 14 bps 至 4.08%。"
            : "This edition synthesizes \(articles.count) multilingual dispatches (EN / JA / DE / ZH): local-first toolchains report 38%–62% latency/memory gains, privacy-native AI tools raised $42M at 94% retention, while 10Y Treasury yields eased 14 bps to 4.08%."

        let ids = articles.map(\.messageId)
        let trends: [DigestAiCrossSourceTrend] = [
            DigestAiCrossSourceTrend(id: "demo-trend-1", themeTitleBilingual: isZh ? "本地优先架构与零拷贝性能红利 / Local-First Speedup" : "Local-First Speedup / 本地优先零延迟", consensusOrTensionBilingual: isZh ? "多篇工程通讯达成共识：SQLite WAL 读延迟压至 1.4ms 与零拷贝解析器使内存峰值下降 62%。" : "Engineering dispatches converge on sub-1.4ms SQLite WAL reads and zero-copy parsers cutting memory by 62%.", citedArticleIds: Array(ids.prefix(2)), signalKind: .consensus),
            DigestAiCrossSourceTrend(id: "demo-trend-2", themeTitleBilingual: isZh ? "端侧 AI 留存率 vs 云端 SaaS 估值弹性 / On-Device vs Cloud" : "On-Device Retention vs Cloud Valuation", consensusOrTensionBilingual: isZh ? "创投备忘录与宏观简报呈现分歧：一面是本地 AI 靠 94% 留存吸金 4,200 万美元，另一面降息 50bps 预期仍在支撑云端估值。" : "Venture memos cite 94% retention for offline AI ($42M Series B), while macro desks note 50 bps rate-cut odds still lift cloud multiples.", citedArticleIds: Array(ids.dropFirst(2).prefix(2)), signalKind: .divergence),
            DigestAiCrossSourceTrend(id: "demo-trend-3", themeTitleBilingual: isZh ? "编排式慢阅读与信息节食 / Calm Reading Hygiene" : "Calm Reading Hygiene / 合刊慢阅读", consensusOrTensionBilingual: isZh ? "新兴趋势：每周一次合刊阅读可减少 65% 上下文切换疲劳，成为高信噪比团队标配。" : "Emerging practice: consolidating scattered dispatches into one weekly bilingual digest cuts context switching by 65%.", citedArticleIds: Array(ids.suffix(2)), signalKind: .emerging),
        ]
        let guardInfo = evaluateFactGuard(issue: issue, bodyTextById: [:], editionTakeaways: takeaways, executiveLead: execLead, trends: trends)
        return DigestAiEditionResult(issueWindow: issue.window, targetLanguage: targetLanguage, editionMode: editionMode, tone: tone, leadHeadlineSource: leadSource, leadHeadlineTranslated: leadTranslated, executiveLeadBilingual: execLead, trends: trends, articleTakeaways: takeaways, factGuard: guardInfo, appliedGlossaryCount: appliedGlossaryCount, usedLiveAi: false, generatedAt: now)
    }

    public static func demoPortfolioAudit(senders: [SubscriptionSenderSummary], targetLanguage: TranslationTargetLanguage, localeCode: String, now: Date = Date()) -> SubscriptionPortfolioAiAuditResult {
        let isZh = targetLanguage == .zhHans || localeCode.lowercased().hasPrefix("zh")
        let sourceSenders = senders.isEmpty ? demoPortfolioSampleSenders(now: now) : senders
        var clusterSeen: [String: String] = [:]
        var items: [SubscriptionPortfolioAiItem] = []

        for sender in sourceSenders where !sender.isUnsubscribed {
            let bucket = SubscriptionDigestEngine.classifyTopic(senderAddr: sender.senderAddr, senderName: sender.displayName, subject: sender.latestSubject)
            let verdict = heuristicVerdict(for: sender)
            let signal = min(98, max(12, Int(sender.readRatePct) + (sender.recent30dCount <= 4 ? 12 : -8)))
            let noise = min(96, max(4, 100 - signal + (sender.recent30dCount >= 10 ? 10 : 0)))
            let overlapPeer = clusterSeen[bucket.rawValue]
            if clusterSeen[bucket.rawValue] == nil && verdict == .keepActive { clusterSeen[bucket.rawValue] = sender.displayName }
            items.append(SubscriptionPortfolioAiItem(
                senderAddr: sender.senderAddr, senderName: sender.displayName,
                detectedLanguage: detectLanguageCode(for: "\(sender.displayName) \(sender.latestSubject)"),
                signalScore: signal, noiseScore: noise, verdict: verdict,
                topicCluster: bucket.localizedTitle(localeCode: localeCode),
                rationaleBilingual: heuristicRationale(for: sender, verdict: verdict, overlapPeer: overlapPeer, localeCode: localeCode),
                overlapPeerName: verdict == .keepActive ? nil : overlapPeer
            ))
        }
        let sorted = items.sorted { $0.noiseScore != $1.noiseScore ? $0.noiseScore > $1.noiseScore : $0.signalScore < $1.signalScore }
        let estSaved = max(12, sorted.filter { $0.verdict != .keepActive }.count * 9)
        let note = isZh
            ? "AI 组合审计完成：建议将高频低打开源批量退订或收拢进周刊合刊，预计每周节省约 \(estSaved) 分钟阅读注意力。"
            : "Portfolio audit complete: pruning low-signal promos and consolidating overlapping digests saves ~\(estSaved) min/week."
        return buildAuditSummary(items: sorted, executiveNote: note, overrideMinutesSaved: nil, usedLiveAi: false, localeCode: localeCode, now: now)
    }

    public static func demoOptOutDraft(sender: SubscriptionSenderSummary, targetLanguage: TranslationTargetLanguage, goal: SubscriptionOptOutGoal, uiLocaleCode: String, customNote: String = "", now: Date = Date()) -> SubscriptionOptOutDraftResult {
        let name = sender.displayName
        let note = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let backIsZh = uiLocaleCode.lowercased().hasPrefix("zh")

        let (subj, body) = optOutTemplate(name: name, lang: targetLanguage, goal: goal, note: note)
        let backTranslation = backIsZh
            ? "【回译确认】主题：\(subj)\n\n致 \(name) 团队：感谢过去的分享。\(goal.localizedTitle(localeCode: "zh-Hans"))。\(note.isEmpty ? "" : "附加说明：\(note)")"
            : "[Back-Translation] Subject: \(subj)\n\nHi \(name) team: Thank you for past issues. Requesting: \(goal.localizedTitle(localeCode: "en")).\(note.isEmpty ? "" : " Note: \(note)")"

        return SubscriptionOptOutDraftResult(senderAddr: sender.senderAddr, targetLanguage: targetLanguage, goal: goal, subject: subj, body: body, backTranslation: backTranslation, usedLiveAi: false, generatedAt: now)
    }

    // MARK: - Private Helpers

    private static func optOutTemplate(name: String, lang: TranslationTargetLanguage, goal: SubscriptionOptOutGoal, note: String) -> (String, String) {
        let zhNote = note.isEmpty ? "" : "\n补充说明：\(note)"
        let enNote = note.isEmpty ? "" : "\nNote: \(note)"
        switch (lang, goal) {
        case (.zhHans, .unsubscribePolite):
            return ("请求退订「\(name)」邮件列表", "您好，\(name) 团队：\n\n非常感谢贵刊过去的高质量分享。因近期收件箱阅读配额调整，请将我的邮箱从当前列表中移除。\(zhNote)\n\n祝一切顺利！")
        case (.zhHans, .switchToWeeklyDigest):
            return ("申请将「\(name)」调整为每周合刊", "您好，\(name) 团队：\n\n我很喜欢贵刊内容，但每日推送频率略高，请问是否可以调整为每周精选合刊？\(zhNote)\n\n非常感谢！")
        case (.zhHans, .updateTopicPrefs):
            return ("调整「\(name)」订阅主题偏好", "您好，\(name) 团队：\n\n希望仅保留核心产品发布与深度技术长文推送，减少活动促销通知。\(zhNote)\n\n感谢协助！")
        case (.ja, .unsubscribePolite):
            return ("\(name) 配信停止のお願い", "\(name) 編集部ご担当者様\n\nいつも有益な情報をありがとうございます。受信トレイ整理のため配信を停止いただけますでしょうか。\(note.isEmpty ? "" : "\n補足：\(note)")\n\nよろしくお願いいたします。")
        case (.ja, .switchToWeeklyDigest):
            return ("\(name) 週次ダイジェストへの変更希望", "\(name) 編集部ご担当者様\n\n日次配信の頻度を週次ダイジェスト版へ変更することは可能でしょうか。\(note.isEmpty ? "" : "\n補足：\(note)")\n\nよろしくお願いいたします。")
        case (.ja, .updateTopicPrefs):
            return ("\(name) 配信トピック設定の変更希望", "\(name) 編集部ご担当者様\n\n主要な製品アップデートと技術解説のみ受信できるよう調整いただけますと幸いです。\(note.isEmpty ? "" : "\n補足：\(note)")\n\nよろしくお願いいたします。")
        case (.de, .unsubscribePolite):
            return ("Bitte um Abmeldung (\(name))", "Hallo \(name)-Team,\n\nvielen Dank für die bisherigen Ausgaben. Bitte tragen Sie meine Adresse vorerst aus dem Verteiler aus.\(note.isEmpty ? "" : "\nHinweis: \(note)")\n\nBeste Grüße")
        case (.de, .switchToWeeklyDigest):
            return ("Umstellung auf wöchentliche Ausgabe (\(name))", "Hallo \(name)-Team,\n\nich würde gern auf eine wöchentliche Zusammenfassung wechseln.\(note.isEmpty ? "" : "\nHinweis: \(note)")\n\nVielen Dank!")
        case (.de, .updateTopicPrefs):
            return ("Anpassung der Themenpräferenzen (\(name))", "Hallo \(name)-Team,\n\nich möchte künftig nur noch Kern-Updates erhalten.\(note.isEmpty ? "" : "\nHinweis: \(note)")\n\nViele Grüße")
        case (_, .unsubscribePolite):
            return ("Polite request to unsubscribe from \(name)", "Hi \(name) team,\n\nThank you for your thoughtful dispatches. I'm trimming my reading list right now and would appreciate being removed from future mailings.\(enNote)\n\nBest regards")
        case (_, .switchToWeeklyDigest):
            return ("Request to switch \(name) to weekly digest", "Hi \(name) team,\n\nI enjoy \(name), though daily emails are hard to keep up with. Could you switch my subscription to a weekly digest?\(enNote)\n\nThank you!")
        case (_, .updateTopicPrefs):
            return ("Update topic preferences for \(name)", "Hi \(name) team,\n\nI'd love to stay subscribed to core editorial/release dispatches while opting out of promotional blasts.\(enNote)\n\nThanks so much!")
        }
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    private static func fallbackTakeaway(for article: DigestArticleItem) -> DigestAiArticleTakeaway {
        let lang = detectLanguageCode(for: "\(article.subject) \(article.excerpt)")
        let metrics = extractNumericTokens(from: "\(article.subject) \(article.excerpt) \(article.takeaways.joined(separator: " "))")
        return DigestAiArticleTakeaway(articleId: article.messageId, sourceTitle: article.subject, translatedTitle: article.subject, sourceLanguage: lang, executiveTakeawayBilingual: article.takeaways.first ?? article.excerpt, keyMetrics: metrics, signalScore: article.isUnread ? 82 : 70)
    }

    private static func deterministicTrends(for articles: [DigestArticleItem], localeCode: String) -> [DigestAiCrossSourceTrend] {
        guard !articles.isEmpty else { return [] }
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return [DigestAiCrossSourceTrend(id: "local-trend-1", themeTitleBilingual: isZh ? "本期焦点信号聚合" : "Primary Dispatch Convergence", consensusOrTensionBilingual: isZh ? "本期共有 \(articles.count) 篇通讯围绕工程效率与专题精选展开。" : "\(articles.count) dispatches converge around engineering craft and curated briefings.", citedArticleIds: Array(articles.prefix(3).map(\.messageId)), signalKind: .consensus)]
    }

    private static func extractFactTokens(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        var tokens: [String] = []
        var seen = Set<String>()
        for regex in [urlRegex, isoDateRegex, numberOrMetricRegex] {
            for match in regex.matches(in: text, range: range) {
                let raw = ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
                guard raw.count >= 2, !(raw.allSatisfy(\.isNumber) && raw.count < 2) else { continue }
                if seen.insert(raw.lowercased()).inserted { tokens.append(raw) }
                if tokens.count >= 18 { return tokens }
            }
        }
        return tokens
    }

    private static func extractNumericTokens(from text: String) -> [String] {
        Array(extractFactTokens(from: text).filter { !$0.lowercased().hasPrefix("http") }.prefix(4))
    }

    private static func normalizeForFactMatch(_ text: String) -> String {
        text.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: "，", with: "").lowercased()
    }

    private static func digitsCore(of token: String) -> String? {
        let filtered = token.filter { $0.isNumber || $0 == "." }
        return filtered.isEmpty ? nil : filtered
    }

    private static func translatedDemoTitle(for article: DigestArticleItem, targetLanguage: TranslationTargetLanguage) -> String {
        if targetLanguage == .en && article.subject.allSatisfy({ $0.isASCII }) { return article.subject }
        if targetLanguage == .zhHans && article.subject.range(of: #"\p{Han}"#, options: .regularExpression) != nil { return article.subject }
        switch targetLanguage {
        case .zhHans: return "【双语精译】\(article.subject)"
        case .ja: return "【バイリンガル要約】\(article.subject)"
        case .de: return "[Kuratiert] \(article.subject)"
        case .fr: return "[Édition Bilingue] \(article.subject)"
        case .es: return "[Edición Bilingüe] \(article.subject)"
        case .ko: return "[이중언어 요약] \(article.subject)"
        case .en: return "[Bilingual Brief] \(article.subject)"
        }
    }

    private static func heuristicVerdict(for sender: SubscriptionSenderSummary) -> SubscriptionPortfolioVerdict {
        if sender.isInactive || (sender.readRatePct < 22 && sender.recent30dCount >= 4) { return .unsubscribeCandidate }
        if sender.readRatePct < 60 || sender.recent30dCount >= 6 { return .moveToDigest }
        return .keepActive
    }

    private static func heuristicRationale(for sender: SubscriptionSenderSummary, verdict: SubscriptionPortfolioVerdict, overlapPeer: String? = nil, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let overlapNote = overlapPeer.map { isZh ? "，且与「\($0)」主题相近" : ", overlapping with \($0)" } ?? ""
        switch verdict {
        case .keepActive:
            return isZh ? "近 30 天阅读率 \(sender.readRatePct)%（共 \(sender.recent30dCount) 封），属于高价值常读信源。" : "\(sender.readRatePct)% read rate across \(sender.recent30dCount) recent issues; high signal-to-noise."
        case .moveToDigest:
            return isZh ? "近 30 天来信 \(sender.recent30dCount) 封但打开率 \(sender.readRatePct)%\(overlapNote)，建议收拢至周刊合刊。" : "\(sender.recent30dCount) issues/30d at \(sender.readRatePct)% read rate\(overlapNote); ideal for weekly digest."
        case .unsubscribeCandidate:
            return isZh ? "近 30 天推送 \(sender.recent30dCount) 封且阅读率仅 \(sender.readRatePct)%\(overlapNote)，噪音显著偏高。" : "Low \(sender.readRatePct)% engagement across \(sender.recent30dCount) dispatches\(overlapNote); safe to prune."
        }
    }

    private static func heuristicPortfolioItem(for sender: SubscriptionSenderSummary, localeCode: String) -> SubscriptionPortfolioAiItem {
        let verdict = heuristicVerdict(for: sender)
        let signal = Int(sender.readRatePct)
        return SubscriptionPortfolioAiItem(
            senderAddr: sender.senderAddr, senderName: sender.displayName,
            detectedLanguage: detectLanguageCode(for: "\(sender.displayName) \(sender.latestSubject)"),
            signalScore: signal, noiseScore: max(0, 100 - signal), verdict: verdict,
            topicCluster: SubscriptionDigestEngine.classifyTopic(senderAddr: sender.senderAddr, senderName: sender.displayName, subject: sender.latestSubject).localizedTitle(localeCode: localeCode),
            rationaleBilingual: heuristicRationale(for: sender, verdict: verdict, localeCode: localeCode)
        )
    }

    private static func buildAuditSummary(items: [SubscriptionPortfolioAiItem], executiveNote: String?, overrideMinutesSaved: Int?, usedLiveAi: Bool, localeCode: String, now: Date) -> SubscriptionPortfolioAiAuditResult {
        let keepCount = items.filter { $0.verdict == .keepActive }.count
        let digestCount = items.filter { $0.verdict == .moveToDigest }.count
        let unsubCount = items.filter { $0.verdict == .unsubscribeCandidate }.count
        let saved = overrideMinutesSaved ?? max(0, unsubCount * 10 + digestCount * 5)
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let note = executiveNote ?? (isZh ? "共审计 \(items.count) 个订阅源：保留 \(keepCount) 个，收拢 \(digestCount) 个，建议退订 \(unsubCount) 个。" : "Audited \(items.count) senders: \(keepCount) keep, \(digestCount) digest, \(unsubCount) unsubscribe candidates.")
        return SubscriptionPortfolioAiAuditResult(items: items, totalSenders: items.count, keepCount: keepCount, digestCount: digestCount, unsubscribeCount: unsubCount, estimatedWeeklyMinutesSaved: saved, executiveNoteBilingual: note, usedLiveAi: usedLiveAi, generatedAt: now)
    }

    private static func demoPortfolioSampleSenders(now: Date) -> [SubscriptionSenderSummary] {
        let nowTs = Int64(now.timeIntervalSince1970)
        return [
            SubscriptionSenderSummary(senderAddr: "issue@pragmatic.dev", senderName: "Pragmatic Engineering", accountId: "demo-account", totalCount: 28, recent30dCount: 4, unreadCount: 1, readRatePct: 92, isInactive: false, latestMessageId: "demo-sub-1", latestSubject: "Swift 6.2 Concurrency & Local-First SQLite", latestDateTs: nowTs - 3_600, unsubscribeUrl: "https://example.com/unsub", unsubscribeOneClick: true),
            SubscriptionSenderSummary(senderAddr: "weekly@tldr-tech.jp", senderName: "Tokyo Dev Weekly", accountId: "demo-account", totalCount: 24, recent30dCount: 8, unreadCount: 5, readRatePct: 38, isInactive: false, latestMessageId: "demo-sub-2", latestSubject: "Rust ゼロコピーとエッジ推論の最新動向", latestDateTs: nowTs - 28_800, unsubscribeUrl: "https://example.com/unsub", unsubscribeOneClick: false),
            SubscriptionSenderSummary(senderAddr: "deals@cloud-promo.de", senderName: "Cloud Summit Promo", accountId: "demo-account", totalCount: 46, recent30dCount: 14, unreadCount: 13, readRatePct: 7, isInactive: true, latestMessageId: "demo-sub-3", latestSubject: "Letzte Chance: 40% Rabatt auf Enterprise Summit", latestDateTs: nowTs - 72_000, unsubscribeUrl: "https://example.com/unsub", unsubscribeOneClick: true),
            SubscriptionSenderSummary(senderAddr: "dispatch@daily-hype.io", senderName: "Daily AI Blast", accountId: "demo-account", totalCount: 62, recent30dCount: 22, unreadCount: 20, readRatePct: 9, isInactive: true, latestMessageId: "demo-sub-4", latestSubject: "100 Prompts You Must Save Today!", latestDateTs: nowTs - 86_400, unsubscribeUrl: "https://example.com/unsub", unsubscribeOneClick: false),
        ]
    }
}
