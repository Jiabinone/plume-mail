import Foundation
import PlumeModels

/// Pure-Swift compiler, cache codec, cross-language synonym orchestrator, and
/// plain-language bilingual query explainer for Saved Smart Views.
public enum SavedViewAiArchitectEngine: Sendable {
    private struct TopicRule: Sendable {
        let triggers: [String]
        let primaryEn: String
        let primaryZh: String
        let titleEn: String
        let titleZh: String
        let icon: String
        let color: String
    }

    private static let topicRules: [TopicRule] = [
        TopicRule(triggers: ["invoice", "invoices", "receipt", "receipts", "billing", "发票", "收据", "账单", "对账单", "报销", "請求書"], primaryEn: "invoice", primaryZh: "发票", titleEn: "Invoices & Receipts", titleZh: "发票与收据", icon: "doc.text.fill", color: "teal"),
        TopicRule(triggers: ["contract", "contracts", "agreement", "agreements", "msa", "nda", "合同", "协议", "签署", "契約書"], primaryEn: "contract", primaryZh: "合同", titleEn: "Contracts & Agreements", titleZh: "合同与协议", icon: "doc.text.fill", color: "amber"),
        TopicRule(triggers: ["flight", "flights", "itinerary", "travel", "trip", "hotel", "机票", "航班", "行程", "出差", "旅行", "航空券"], primaryEn: "flight", primaryZh: "机票", titleEn: "Travel & Flights", titleZh: "出行与机票", icon: "paperclip", color: "blue"),
        TopicRule(triggers: ["delivery", "tracking", "shipment", "package", "courier", "快递", "物流", "发货", "包裹", "配送"], primaryEn: "delivery", primaryZh: "快递", titleEn: "Shipments & Tracking", titleZh: "物流与快递", icon: "paperclip", color: "blue"),
        TopicRule(triggers: ["security", "alert", "alerts", "audit", "breach", "password", "安全", "告警", "风险", "审计", "セキュリティ"], primaryEn: "security", primaryZh: "安全", titleEn: "Security & Alerts", titleZh: "安全与告警", icon: "bolt.fill", color: "purple"),
        TopicRule(triggers: ["verification", "otp", "code", "2fa", "验证码", "校验码", "認証コード"], primaryEn: "verification", primaryZh: "验证码", titleEn: "Verification Codes", titleZh: "验证码与校验", icon: "bolt.fill", color: "teal"),
        TopicRule(triggers: ["quote", "proposal", "pricing", "报价", "报价单", "方案", "見積書"], primaryEn: "quote", primaryZh: "报价", titleEn: "Quotes & Proposals", titleZh: "报价与方案", icon: "doc.text.fill", color: "indigo"),
        TopicRule(triggers: ["renewal", "subscription", "续约", "续费", "订阅"], primaryEn: "renewal", primaryZh: "续约", titleEn: "Renewals", titleZh: "续约与订阅", icon: "bell.fill", color: "purple"),
        TopicRule(triggers: ["meeting", "standup", "agenda", "invite", "会议", "例会", "邀约", "会議"], primaryEn: "meeting", primaryZh: "会议", titleEn: "Meetings & Invites", titleZh: "会议与邀约", icon: "bell.fill", color: "indigo"),
        TopicRule(triggers: ["refund", "credit", "退款", "退费", "返金"], primaryEn: "refund", primaryZh: "退款", titleEn: "Refunds", titleZh: "退款与退费", icon: "doc.text.fill", color: "green"),
        TopicRule(triggers: ["tax", "withholding", "税务", "税票", "完税", "税金"], primaryEn: "tax", primaryZh: "税务", titleEn: "Tax & Filings", titleZh: "税务与票据", icon: "doc.text.fill", color: "teal"),
        TopicRule(triggers: ["payment", "settlement", "budget", "付款", "结算", "预算", "支払い"], primaryEn: "payment", primaryZh: "付款", titleEn: "Payments & Budget", titleZh: "付款与预算", icon: "doc.text.fill", color: "green"),
        TopicRule(triggers: ["weekly", "digest", "newsletter", "周报", "简报", "日报"], primaryEn: "weekly", primaryZh: "周报", titleEn: "Digests & Reports", titleZh: "周报与简报", icon: "doc.text.fill", color: "indigo"),
        TopicRule(triggers: ["order", "purchase", "订单", "采购", "注文"], primaryEn: "order", primaryZh: "订单", titleEn: "Orders & Purchases", titleZh: "订单与采购", icon: "tag.fill", color: "blue"),
    ]

    // MARK: - Cache Helpers

    public static func cacheKey(
        prompt: String,
        localeCode: String,
        includeCrossLanguage: Bool
    ) -> String {
        let normalizedPrompt = prompt
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let normLocale = localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
        let xlangTag = includeCrossLanguage ? "xlang" : "exact"
        return "saved_view_ai:\(fnv1a64Hex(normalizedPrompt)):\(normLocale):\(xlangTag)"
    }

    public static func encodeProposal(_ proposal: SavedViewAiProposal) -> String? {
        guard let data = try? JSONEncoder().encode(proposal) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeProposal(_ json: String) -> SavedViewAiProposal? {
        guard let data = json.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(SavedViewAiProposal.self, from: data),
              !decoded.structuredQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return decoded
    }

    private static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        let prime: UInt64 = 1_099_511_628_211
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return String(format: "%016llx", hash)
    }

    // MARK: - Deterministic Heuristic NL Compiler

    public static func parsePromptHeuristically(
        prompt: String,
        localeCode: String,
        includeCrossLanguage: Bool,
        referenceDate: Date = Date()
    ) -> SavedViewAiProposal {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let isZh = localeCode.lowercased().hasPrefix("zh")

        var query = StructuredSearchQuery()

        if containsAny(lower, ["unread", "unopened", "未读"]) {
            query.isRead = false
        } else if containsWord(lower, word: "read") || trimmed.contains("已读") {
            query.isRead = true
        }

        if containsAny(lower, ["vip", "important", "重要客户", "大客户", "核心客户"]) {
            query.isVip = true
        }
        if containsAny(lower, ["starred", "star", "星标", "加星"]) {
            query.isStarred = true
        }
        if containsAny(lower, ["pinned", "pin", "置顶"]) {
            query.isPinned = true
        }
        if containsAny(lower, ["muted", "mute", "静音", "免打扰"]) {
            query.isMuted = true
        }
        if containsAny(lower, ["attachment", "attachments", "attached", "pdf", "pdfs", "附件", "文件"]) {
            query.hasAttachment = true
        }

        if let days = detectRecencyDays(in: trimmed, lower: lower) {
            let cutoff = SavedViewQueryBuilderEngine.utcDateString(daysAgo: days, from: referenceDate)
            if let parsedDate = SearchQueryParser.parseUTCDate(cutoff) {
                query.afterDate = parsedDate.canonical
                query.afterTs = parsedDate.startTs
            }
        }

        query.from = extractSenderNeedles(from: trimmed)

        let matchedTopic = topicMatch(in: trimmed, lower: lower)
        if containsAny(lower, ["newsletter", "newsletters", "通讯", "订阅邮件"]) {
            query.category = .newsletters
        } else if containsAny(lower, ["promotion", "promotions", "促销", "推广"]) {
            query.category = .promotions
        } else if containsAny(lower, ["updates", "notifications", "通知", "动态"]) && matchedTopic == nil {
            query.category = .updates
        }

        let promptHasZh = CrossLanguageSearchEngine.detectLanguageTag(for: trimmed) == "ZH"
        var primaryKeyword: String?

        if let topic = matchedTopic {
            let chosen = promptHasZh ? topic.primaryZh : topic.primaryEn
            primaryKeyword = chosen
            query.textTerms = [chosen]
        } else if query.isEmpty, let fallbackWord = extractFallbackKeyword(from: trimmed), !fallbackWord.isEmpty {
            primaryKeyword = fallbackWord
            query.textTerms = [fallbackWord]
        }

        let baseQuery = query.toQueryString()
        let candidates = primaryKeyword.map {
            localSynonymCandidates(for: $0, selectedByDefault: includeCrossLanguage)
        } ?? []

        let finalQuery: String
        if includeCrossLanguage, let keyword = primaryKeyword, !candidates.isEmpty {
            finalQuery = CrossLanguageSearchEngine.applyingAllExpandedTerms(
                candidates.map(\.term),
                sourceTerm: keyword,
                in: baseQuery
            )
        } else {
            finalQuery = baseQuery
        }

        let (name, icon, color) = inferAppearance(
            query: query,
            matchedTopic: matchedTopic,
            primaryKeyword: primaryKeyword,
            isZh: isZh,
            localeCode: localeCode
        )

        return SavedViewAiProposal(
            suggestedName: name,
            structuredQuery: finalQuery,
            baseQuery: baseQuery,
            primaryKeyword: primaryKeyword,
            suggestedIcon: icon,
            suggestedColor: color,
            aiExplanation: SavedViewAiArchitectL10n.string("saved_view_ai.compile.summary_local", localeCode: localeCode),
            synonymCandidates: candidates,
            usedLiveAi: false,
            fromCache: false
        )
    }

    // MARK: - Live AI Proposal Builder

    public static func buildProposal(
        from parseResult: AiParseSearchResult,
        originalPrompt: String,
        localeCode: String,
        includeCrossLanguage: Bool,
        extraAiTerms: [SavedViewAiSynonymCandidate] = []
    ) -> SavedViewAiProposal {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let rawStructured = parseResult.structuredQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = rawStructured.isEmpty ? parseResult.parsed.toQueryString() : rawStructured
        let baseQuery = CrossLanguageSearchEngine.clearingExpandedTerms(in: effectiveQuery)
        var parsed = SearchQueryParser.parse(baseQuery)

        let matchedTopic = topicMatch(in: originalPrompt, lower: originalPrompt.lowercased())
        var primaryKeyword = CrossLanguageSearchEngine.extractPrimaryKeyword(from: baseQuery)
        if primaryKeyword == nil, let topic = matchedTopic {
            let promptHasZh = CrossLanguageSearchEngine.detectLanguageTag(for: originalPrompt) == "ZH"
            let fallback = promptHasZh ? topic.primaryZh : topic.primaryEn
            primaryKeyword = fallback
            parsed.textTerms.append(fallback)
        }
        let normalizedBase = parsed.toQueryString()

        var mergedCandidates: [SavedViewAiSynonymCandidate] = []
        var seenLower: Set<String> = primaryKeyword.map { [$0.lowercased()] } ?? []

        for term in CrossLanguageSearchEngine.activeExpandedTerms(in: effectiveQuery) {
            appendUniqueCandidate(
                term: term,
                languageTag: CrossLanguageSearchEngine.detectLanguageTag(for: term),
                isSelected: includeCrossLanguage,
                into: &mergedCandidates,
                seenLower: &seenLower
            )
        }
        if let kw = primaryKeyword {
            for item in localSynonymCandidates(for: kw, selectedByDefault: includeCrossLanguage) {
                appendUniqueCandidate(
                    term: item.term,
                    languageTag: item.languageTag,
                    isSelected: includeCrossLanguage,
                    into: &mergedCandidates,
                    seenLower: &seenLower
                )
            }
        }
        for item in extraAiTerms {
            appendUniqueCandidate(
                term: item.term,
                languageTag: item.languageTag,
                isSelected: includeCrossLanguage,
                into: &mergedCandidates,
                seenLower: &seenLower
            )
        }

        let cappedCandidates = Array(mergedCandidates.prefix(max(0, CrossLanguageSearchEngine.maxOrGroupTerms - 1)))
        let finalQuery: String
        if includeCrossLanguage, let kw = primaryKeyword, !cappedCandidates.isEmpty {
            finalQuery = CrossLanguageSearchEngine.applyingAllExpandedTerms(
                cappedCandidates.filter(\.isSelected).map(\.term),
                sourceTerm: kw,
                in: normalizedBase
            )
        } else {
            finalQuery = normalizedBase
        }

        let (name, icon, color) = inferAppearance(
            query: parsed,
            matchedTopic: matchedTopic,
            primaryKeyword: primaryKeyword,
            isZh: isZh,
            localeCode: localeCode
        )

        let rawExplanation = parseResult.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
        let explanation = rawExplanation.isEmpty
            ? SavedViewAiArchitectL10n.string("saved_view_ai.compile.summary_live", localeCode: localeCode)
            : rawExplanation

        return SavedViewAiProposal(
            suggestedName: name,
            structuredQuery: finalQuery,
            baseQuery: normalizedBase,
            primaryKeyword: primaryKeyword,
            suggestedIcon: icon,
            suggestedColor: color,
            aiExplanation: explanation,
            synonymCandidates: cappedCandidates,
            usedLiveAi: true,
            fromCache: false
        )
    }

    public static func extractAiSynonymCandidates(
        from translatedSubject: String,
        translatedBody: String,
        sourceTerm: String
    ) -> [SavedViewAiSynonymCandidate] {
        let parsed = CrossLanguageSearchEngine.parseAiExpansion(
            translatedSubject: translatedSubject,
            translatedBody: translatedBody,
            sourceTerm: sourceTerm,
            latencyMs: 0
        )
        return parsed.suggestions.map {
            SavedViewAiSynonymCandidate(term: $0.term, languageTag: $0.languageTag, isSelected: true)
        }
    }

    /// Reconstructs `structuredQuery` whenever the user toggles individual synonym pills.
    public static func rebuildQuery(for proposal: SavedViewAiProposal) -> String {
        let cleanBase = CrossLanguageSearchEngine.clearingExpandedTerms(in: proposal.baseQuery)
        let selectedTerms = proposal.synonymCandidates.filter(\.isSelected).map(\.term)
        guard !selectedTerms.isEmpty,
              let sourceTerm = proposal.primaryKeyword ?? CrossLanguageSearchEngine.extractPrimaryKeyword(from: cleanBase) else {
            return cleanBase
        }
        return CrossLanguageSearchEngine.applyingAllExpandedTerms(
            selectedTerms,
            sourceTerm: sourceTerm,
            in: cleanBase
        )
    }

    // MARK: - Plain-Language Bilingual Query Explainer

    public static func explainQuery(
        _ rawQuery: String,
        matchCount: Int,
        localeCode: String
    ) -> SavedViewAiQueryExplanation {
        var parsed = SearchQueryParser.parse(rawQuery)
        parsed.normalize()
        guard !parsed.isEmpty else {
            return SavedViewAiQueryExplanation(summarySentence: "", bullets: [])
        }

        var bullets: [SavedViewAiExplanationBullet] = []
        func addBullet(_ id: String, _ icon: String, _ key: String, _ arg: String? = nil, warning: Bool = false) {
            let text = arg.map { SavedViewAiArchitectL10n.format(key, localeCode: localeCode, $0) }
                ?? SavedViewAiArchitectL10n.string(key, localeCode: localeCode)
            bullets.append(SavedViewAiExplanationBullet(id: id, icon: icon, text: text, isWarning: warning))
        }

        for (idx, sender) in parsed.from.enumerated() {
            addBullet("from:\(idx):\(sender)", "person", "saved_view_ai.explainer.bullet.from", sender)
        }
        for (idx, recipient) in parsed.to.enumerated() {
            addBullet("to:\(idx):\(recipient)", "arrow.turn.up.right", "saved_view_ai.explainer.bullet.to", recipient)
        }
        if parsed.hasAttachment == true {
            addBullet("has:attachment", "paperclip", "saved_view_ai.explainer.bullet.has_attachment")
        }
        if let isRead = parsed.isRead {
            addBullet(
                "is:read_state",
                isRead ? "envelope.open" : "envelope.badge",
                isRead ? "saved_view_ai.explainer.bullet.read" : "saved_view_ai.explainer.bullet.unread"
            )
        }
        if parsed.isVip == true {
            addBullet("is:vip", "crown.fill", "saved_view_ai.explainer.bullet.vip")
        }
        if parsed.isStarred == true {
            addBullet("is:starred", "star.fill", "saved_view_ai.explainer.bullet.starred")
        }
        if parsed.isPinned == true {
            addBullet("is:pinned", "pin.fill", "saved_view_ai.explainer.bullet.pinned")
        }
        if parsed.isMuted == true {
            addBullet("is:muted", "bell.slash.fill", "saved_view_ai.explainer.bullet.muted", warning: true)
        }
        if let category = parsed.category {
            addBullet("category:\(category.rawValue)", "tag", "saved_view_ai.explainer.bullet.category", category.localizedTitle(localeCode: localeCode))
        }
        for (idx, label) in parsed.labels.enumerated() {
            addBullet("label:\(idx):\(label)", "tag.fill", "saved_view_ai.explainer.bullet.label", label)
        }
        if let afterDate = parsed.afterDate {
            addBullet("after:\(afterDate)", "calendar", "saved_view_ai.explainer.bullet.after", afterDate)
        }
        if let beforeDate = parsed.beforeDate {
            addBullet("before:\(beforeDate)", "calendar.badge.clock", "saved_view_ai.explainer.bullet.before", beforeDate)
        }
        if let account = parsed.account {
            addBullet("account:\(account)", "at", "saved_view_ai.explainer.bullet.account", account)
        }

        let joinSep = localeCode.lowercased().hasPrefix("zh") ? " / " : " · "
        for (idx, term) in parsed.textTerms.enumerated() {
            if term.contains("|") {
                let parts = term
                    .split(separator: "|", omittingEmptySubsequences: true)
                    .map { CrossLanguageSearchEngine.sanitizeTerm(String($0)) }
                    .filter { !$0.isEmpty }
                addBullet("or:\(idx):\(term)", "globe", "saved_view_ai.explainer.bullet.or_group", parts.joined(separator: joinSep))
            } else {
                addBullet("kw:\(idx):\(term)", "magnifyingglass", "saved_view_ai.explainer.bullet.keyword", term)
            }
        }

        let summarySentence = bullets.count <= 1
            ? SavedViewAiArchitectL10n.string("saved_view_ai.explainer.summary_single", localeCode: localeCode)
            : SavedViewAiArchitectL10n.format("saved_view_ai.explainer.summary_all_match", localeCode: localeCode, Int64(bullets.count))

        let (tip, broadened) = zeroMatchSuggestion(for: parsed, matchCount: matchCount, localeCode: localeCode)
        return SavedViewAiQueryExplanation(
            summarySentence: summarySentence,
            bullets: bullets,
            broadeningTip: tip,
            broadenedQuery: broadened
        )
    }

    // MARK: - Private Helpers

    private static func zeroMatchSuggestion(
        for parsed: StructuredSearchQuery,
        matchCount: Int,
        localeCode: String
    ) -> (String?, String?) {
        guard matchCount == 0 else { return (nil, nil) }

        if let afterDate = parsed.afterDate {
            var r = parsed; r.afterDate = nil; r.afterTs = nil
            let next = r.toQueryString()
            if !next.isEmpty {
                return (SavedViewAiArchitectL10n.format("saved_view_ai.broaden.remove_after", localeCode: localeCode, afterDate), next)
            }
        }

        let relaxSteps: [(Bool, String, (inout StructuredSearchQuery) -> Void)] = [
            (parsed.isRead == false, "saved_view_ai.broaden.remove_unread", { $0.isRead = nil }),
            (parsed.isVip == true, "saved_view_ai.broaden.remove_vip", { $0.isVip = nil }),
            (parsed.category != nil, "saved_view_ai.broaden.remove_category", { $0.category = nil }),
            (parsed.hasAttachment == true, "saved_view_ai.broaden.remove_attachment", { $0.hasAttachment = nil }),
            (parsed.textTerms.count > 1, "saved_view_ai.broaden.trim_keywords", { $0.textTerms = [$0.textTerms[0]] }),
        ]

        for (condition, key, mutate) in relaxSteps where condition {
            var r = parsed
            mutate(&r)
            let next = r.toQueryString()
            if !next.isEmpty {
                return (SavedViewAiArchitectL10n.string(key, localeCode: localeCode), next)
            }
        }
        return (nil, nil)
    }

    private static func localSynonymCandidates(
        for keyword: String,
        selectedByDefault: Bool
    ) -> [SavedViewAiSynonymCandidate] {
        guard let expansion = CrossLanguageSearchEngine.localExpansion(for: keyword) else {
            return []
        }
        return expansion.suggestions.map {
            SavedViewAiSynonymCandidate(term: $0.term, languageTag: $0.languageTag, isSelected: selectedByDefault)
        }
    }

    private static func appendUniqueCandidate(
        term: String,
        languageTag: String,
        isSelected: Bool,
        into list: inout [SavedViewAiSynonymCandidate],
        seenLower: inout Set<String>
    ) {
        let clean = CrossLanguageSearchEngine.sanitizeTerm(term)
        let lower = clean.lowercased()
        guard !clean.isEmpty, seenLower.insert(lower).inserted else { return }
        list.append(SavedViewAiSynonymCandidate(term: clean, languageTag: languageTag, isSelected: isSelected))
    }

    private static func inferAppearance(
        query: StructuredSearchQuery,
        matchedTopic: TopicRule?,
        primaryKeyword: String?,
        isZh: Bool,
        localeCode: String
    ) -> (String, String, String) {
        var baseName: String
        var icon = "bookmark.fill"
        var color = "indigo"

        if let topic = matchedTopic {
            baseName = isZh ? topic.titleZh : topic.titleEn
            icon = topic.icon
            color = topic.color
        } else if let kw = primaryKeyword, !kw.isEmpty {
            baseName = kw.count <= 24 ? kw.capitalized : String(kw.prefix(24))
        } else if query.category == .updates {
            baseName = SavedViewAiArchitectL10n.string("saved_view_ai.default_name.updates", localeCode: localeCode)
            icon = "doc.text.fill"; color = "teal"
        } else if query.category == .newsletters {
            baseName = SavedViewAiArchitectL10n.string("saved_view_ai.default_name.newsletters", localeCode: localeCode)
            icon = "bell.fill"; color = "purple"
        } else if query.hasAttachment == true {
            baseName = SavedViewAiArchitectL10n.string("saved_view_ai.default_name.attachments", localeCode: localeCode)
            icon = "paperclip"; color = "blue"
        } else {
            baseName = SavedViewAiArchitectL10n.string("saved_view_ai.default_name.generic", localeCode: localeCode)
        }

        if query.isVip == true && !baseName.lowercased().contains("vip") {
            baseName = SavedViewAiArchitectL10n.format("saved_view_ai.default_name.vip_prefix", localeCode: localeCode, baseName)
            icon = "crown.fill"; color = "amber"
        } else if query.isRead == false && !baseName.lowercased().contains("unread") && !baseName.contains("未读") {
            baseName = SavedViewAiArchitectL10n.format("saved_view_ai.default_name.unread_prefix", localeCode: localeCode, baseName)
        }

        if query.isStarred == true && icon == "bookmark.fill" {
            icon = "star.fill"; color = "amber"
        }

        let allowedIcons = Set(SavedViewQueryBuilderEngine.editorIconOptions)
        return (
            baseName,
            allowedIcons.contains(icon) ? icon : "bookmark.fill",
            SavedViewFormDraft.colorOptions.contains(color) ? color : "indigo"
        )
    }

    private static func topicMatch(in raw: String, lower: String) -> TopicRule? {
        topicRules.first { rule in
            rule.triggers.contains { trigger in
                trigger.allSatisfy(\.isASCII)
                    ? (containsWord(lower, word: trigger) || lower.contains(trigger))
                    : raw.contains(trigger)
            }
        }
    }

    private static func detectRecencyDays(in raw: String, lower: String) -> Int? {
        if containsAny(lower, ["7d", "7 days", "last week", "past week", "7天", "七天", "一周", "本周"]) { return 7 }
        if containsAny(lower, ["14d", "14 days", "2 weeks", "two weeks", "14天", "两周", "十四天"]) { return 14 }
        if containsAny(lower, ["30d", "30 days", "last month", "past month", "30天", "三十天", "一个月", "近一月"]) { return 30 }
        if containsAny(lower, ["90d", "90 days", "3 months", "90天", "三个月", "3个月"]) { return 90 }
        if let regex = try? NSRegularExpression(pattern: #"(?:last|past|近|最近|过去)\s*(\d{1,3})\s*(?:days|day|d|天)"#, options: [.caseInsensitive]) {
            let range = NSRange(raw.startIndex..., in: raw)
            if let match = regex.firstMatch(in: raw, range: range),
               match.numberOfRanges > 1,
               let daysRange = Range(match.range(at: 1), in: raw),
               let days = Int(raw[daysRange]),
               (1...365).contains(days) {
                return days
            }
        }
        return nil
    }

    private static func extractSenderNeedles(from raw: String) -> [String] {
        var senders: [String] = []
        let patterns = [
            #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#,
            #"(?:from|来自)\s+([A-Za-z0-9.-]+\.[A-Za-z]{2,})"#,
        ]
        for (idx, pattern) in patterns.enumerated() {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let range = NSRange(raw.startIndex..., in: raw)
            for match in regex.matches(in: raw, range: range) {
                let capIndex = idx == 0 ? 0 : 1
                guard match.numberOfRanges > capIndex, let r = Range(match.range(at: capIndex), in: raw) else { continue }
                let val = String(raw[r])
                if !senders.contains(where: { $0.caseInsensitiveCompare(val) == .orderedSame }) {
                    senders.append(val)
                }
            }
        }
        return senders
    }

    private static func extractFallbackKeyword(from raw: String) -> String? {
        let stopWords: Set<String> = [
            "all", "the", "and", "with", "from", "last", "past", "days", "day", "week", "month",
            "unread", "read", "vip", "starred", "pinned", "emails", "email", "mail", "messages",
            "show", "find", "me", "for", "that", "have", "has", "in", "of", "to", "or", "recent",
            "的", "和", "与", "来自", "最近", "过去", "邮件", "包含", "所有", "未读", "已读", "附件",
        ]
        for token in raw.components(separatedBy: CharacterSet.alphanumerics.inverted) {
            let clean = token.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty, !stopWords.contains(clean.lowercased()), !clean.allSatisfy(\.isNumber) else { continue }
            if clean.count >= 2 || CrossLanguageSearchEngine.containsEastAsianScript(clean) {
                return clean
            }
        }
        return nil
    }

    private static func containsAny(_ haystackLower: String, _ needles: [String]) -> Bool {
        needles.contains { needle in
            needle.allSatisfy(\.isASCII) && !needle.contains(" ")
                ? containsWord(haystackLower, word: needle)
                : haystackLower.contains(needle)
        }
    }

    private static func containsWord(_ haystackLower: String, word: String) -> Bool {
        let pattern = "\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b"
        return haystackLower.range(of: pattern, options: .regularExpression) != nil
    }
}
