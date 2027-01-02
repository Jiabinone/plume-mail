import Foundation
import PlumeModels

/// Deterministic local pre-clustering, AI prompt builder, strict ID-validated JSON parser,
/// bilingual brief formatter, and live-ID-mapped demo storyboard generator.
package enum InboxTopicClustersEngine: Sendable {
    private static let maxLocalScanCount = 60
    private static let maxAiPromptCount = 45

    // MARK: - Language & Subject Normalization

    package static func detectLanguageBadge(subject: String, snippet: String) -> String {
        let combined = "\(subject)\n\(snippet)"
        var kanaCount = 0
        var hangulCount = 0
        var cjkCount = 0
        var latinCount = 0
        var germanSpecific = 0
        var frenchSpecific = 0
        var spanishSpecific = 0

        for scalar in combined.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v) {
                kanaCount += 1
            } else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) {
                hangulCount += 1
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                cjkCount += 1
            } else if (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v) {
                latinCount += 1
            } else if "äöüßÄÖÜ".unicodeScalars.contains(scalar) {
                germanSpecific += 1
                latinCount += 1
            } else if "éèêëàâçîïôùûœæÉÈÊËÀÂÇÎÏÔÙÛŒÆ".unicodeScalars.contains(scalar) {
                frenchSpecific += 1
                latinCount += 1
            } else if "ñáíóúü¿¡ÑÁÍÓÚÜ".unicodeScalars.contains(scalar) {
                spanishSpecific += 1
                latinCount += 1
            }
        }

        if kanaCount >= 2 { return "JA" }
        if hangulCount >= 2 { return "KO" }
        if cjkCount >= 3 && latinCount >= 28 { return "MULTI" }
        if cjkCount >= 2 { return "ZH" }

        let lower = combined.lowercased()
        if germanSpecific > 0 || containsAnyKeyword(lower, ["betreff:", "rechnung", "lieferung", "dringend", "sehr geehrte"]) {
            return "DE"
        }
        if frenchSpecific > 0 || containsAnyKeyword(lower, ["objet:", "facture", "réunion", "bonjour", "cordialement"]) {
            return "FR"
        }
        if spanishSpecific > 0 || containsAnyKeyword(lower, ["asunto:", "factura", "reunión", "saludos", "hola "]) {
            return "ES"
        }
        if cjkCount > 0 { return "ZH" }
        return "EN"
    }

    package static func normalizedSubjectStem(_ subject: String) -> String {
        var working = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "re:", "re：", "fwd:", "fwd：", "fw:", "fw：", "aw:", "wg:", "rv:",
            "回复:", "回复：", "转发:", "转发：", "返信:", "返信：", "転送:", "転送：",
            "[ext]", "[external]", "[urgent]", "【紧急】",
        ]

        var changed = true
        while changed {
            changed = false
            let lower = working.lowercased()
            for prefix in prefixes where lower.hasPrefix(prefix) {
                working = String(working.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
                break
            }
        }

        let trimmedPunct = working.trimmingCharacters(in: .punctuationCharacters.union(.whitespacesAndNewlines))
        return trimmedPunct.isEmpty ? subject.trimmingCharacters(in: .whitespacesAndNewlines) : trimmedPunct
    }

    // MARK: - Local Heuristic Pre-Clustering

    package static func buildLocalPreClusters(
        messages: [MessageSummary],
        localeCode: String
    ) -> InboxTopicClustersReport {
        let isZh = InboxTopicClustersL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let scanned = Array(messages.prefix(maxLocalScanCount))
        guard !scanned.isEmpty else {
            return InboxTopicClustersReport(
                headline: isZh ? "当前无可聚类的邮件" : "No messages in current scope",
                totalMessagesAnalyzed: 0,
                crossLanguageClusterCount: 0,
                clusters: [],
                isAiEnriched: false
            )
        }

        var buckets: [String: [MessageSummary]] = [:]
        var bucketOrder: [String] = []
        var bucketTitleByKey: [String: String] = [:]

        for msg in scanned {
            let key: String
            let label: String
            if msg.category == .promotions || msg.category == .newsletters {
                key = "cat::\(msg.category.rawValue)"
                label = msg.category == .promotions
                    ? (isZh ? "促销优惠与营销推广" : "Promotions & Marketing Offers")
                    : (isZh ? "订阅周刊与行业简报" : "Newsletters & Tech Digests")
            } else {
                let stem = normalizedSubjectStem(msg.subject)
                let stemKey = stemKeyToken(stem)
                if !stemKey.isEmpty {
                    key = "stem::\(stemKey)"
                    label = stem
                } else {
                    let domain = senderDomain(from: msg.from.address)
                    key = "domain::\(domain)"
                    label = domain.isEmpty ? msg.from.displayLabel : domain
                }
            }

            if buckets[key] == nil {
                bucketOrder.append(key)
                bucketTitleByKey[key] = label
            }
            buckets[key, default: []].append(msg)
        }

        // Merge singletons sharing a non-generic organization sender domain.
        var mergedBuckets: [String: [MessageSummary]] = [:]
        var mergedOrder: [String] = []
        var mergedTitles: [String: String] = [:]

        for key in bucketOrder {
            guard let items = buckets[key] else { continue }
            if items.count == 1,
               let only = items.first,
               !key.hasPrefix("cat::"),
               let domain = nonGenericSenderDomain(from: only.from.address) {
                let domKey = "org::\(domain)"
                if mergedBuckets[domKey] == nil {
                    mergedOrder.append(domKey)
                    mergedTitles[domKey] = only.from.displayLabel.isEmpty
                        ? domain
                        : "\(domain) · \(normalizedSubjectStem(only.subject))"
                }
                mergedBuckets[domKey, default: []].append(only)
            } else {
                if mergedBuckets[key] == nil {
                    mergedOrder.append(key)
                    mergedTitles[key] = bucketTitleByKey[key] ?? ""
                }
                mergedBuckets[key, default: []].append(contentsOf: items)
            }
        }

        var clusters: [InboxTopicCluster] = []
        for (idx, key) in mergedOrder.enumerated() {
            guard let group = mergedBuckets[key], !group.isEmpty else { continue }
            let sortedGroup = group.sorted { $0.dateTs > $1.dateTs }
            let cited = sortedGroup.map(citedMessage(from:))
            let langs = orderedLanguageBadges(from: cited)
            let urgency = inferUrgency(for: sortedGroup)
            let stakeholders = orderedStakeholders(from: sortedGroup)
            let rawTitle = mergedTitles[key] ?? normalizedSubjectStem(sortedGroup[0].subject)
            let title = rawTitle.isEmpty ? sortedGroup[0].subject : rawTitle

            clusters.append(
                InboxTopicCluster(
                    id: "local-\(idx)-\(sortedGroup[0].id)",
                    title: title,
                    secondaryTag: secondaryTagForLocalCluster(key: key, langs: langs, stakeholders: stakeholders, isZh: isZh),
                    urgency: urgency,
                    languageBadges: langs,
                    isCrossLanguage: langs.count > 1,
                    executiveSummary: localExecutiveSummary(messages: sortedGroup, langs: langs, isZh: isZh),
                    recommendedAction: localRecommendedAction(urgency: urgency, messages: sortedGroup, isZh: isZh),
                    stakeholders: stakeholders,
                    citedMessages: cited,
                    unreadCount: cited.filter(\.isUnread).count
                )
            )
        }

        clusters.sort { lhs, rhs in
            if lhs.urgency.sortOrder != rhs.urgency.sortOrder { return lhs.urgency.sortOrder < rhs.urgency.sortOrder }
            if lhs.isCrossLanguage != rhs.isCrossLanguage { return lhs.isCrossLanguage && !rhs.isCrossLanguage }
            if lhs.unreadCount != rhs.unreadCount { return lhs.unreadCount > rhs.unreadCount }
            return (lhs.citedMessages.first?.date ?? .distantPast) > (rhs.citedMessages.first?.date ?? .distantPast)
        }

        let crossCount = clusters.filter(\.isCrossLanguage).count
        let headline = isZh
            ? "已为 \(scanned.count) 封邮件生成 \(clusters.count) 个本地主题簇（\(crossCount) 个跨语种）"
            : "Grouped \(scanned.count) emails into \(clusters.count) instant clusters (\(crossCount) cross-language)"

        return InboxTopicClustersReport(
            headline: headline,
            totalMessagesAnalyzed: scanned.count,
            crossLanguageClusterCount: crossCount,
            clusters: clusters,
            isAiEnriched: false
        )
    }

    // MARK: - AI Cross-Language Clustering Prompt & Parser

    package static func buildAiPrompt(
        messages: [MessageSummary],
        uiLocaleCode: String
    ) -> (system: String, prompt: String) {
        let isZh = InboxTopicClustersL10n.resolvedLocaleCode(from: uiLocaleCode) == "zh-Hans"
        let targetLangName = isZh ? "Simplified Chinese (简体中文)" : "English"
        let secondaryLangName = isZh ? "English" : "Simplified Chinese or source language"
        let scoped = Array(messages.prefix(maxAiPromptCount))

        let system = """
        You are Plume Mail's Cross-Language Semantic Topic Clustering & Bilingual Storyboard engine.
        Analyze the provided inbox messages (which span multiple languages such as EN, ZH, JA, DE, FR, ES and different subject lines) and semantically merge related messages into 3 to 7 crisp, non-overlapping topic clusters.

        Rules:
        1. Output STRICT JSON only (no markdown fences, no commentary).
        2. Merge emails about the SAME project, incident, vendor negotiation, security/billing alert, or digest stream EVEN WHEN they use completely different subject lines or different languages.
        3. Every `message_ids` entry MUST be an exact `id` string from the input list. Never invent or alter IDs.
        4. Write `headline`, cluster `title`, `executive_summary`, and `recommended_action` clearly in \(targetLangName), and write `secondary_tag` as a concise complementary-language / cross-language thematic label in \(secondaryLangName).
        5. `urgency` must be one of: "critical", "actionNeeded", "fyi", "noise".

        JSON Schema:
        {
          "headline": "One-sentence executive overview of the inbox themes",
          "clusters": [
            {
              "title": "Concise topic title in \(targetLangName)",
              "secondary_tag": "Short bilingual subtitle in \(secondaryLangName)",
              "urgency": "critical|actionNeeded|fyi|noise",
              "executive_summary": "2-3 sentence synthesis connecting what happened across all cited emails and languages",
              "recommended_action": "Concrete next step or open decision",
              "stakeholders": ["Person or Org 1", "Person or Org 2"],
              "message_ids": ["exact_id_1", "exact_id_2"]
            }
          ]
        }
        """

        struct CompactDigestItem: Encodable {
            let id: String
            let sender: String
            let domain: String
            let subject: String
            let snippet: String
            let lang: String
            let unread: Bool
            let vip: Bool
            let needs_reply: Bool
            let category: String
        }

        let items = scoped.map { msg in
            CompactDigestItem(
                id: msg.id,
                sender: msg.from.displayLabel,
                domain: senderDomain(from: msg.from.address),
                subject: String(msg.subject.prefix(160)),
                snippet: String(msg.snippet.prefix(200)),
                lang: detectLanguageBadge(subject: msg.subject, snippet: msg.snippet),
                unread: !msg.isRead,
                vip: msg.isVip,
                needs_reply: msg.needsReply,
                category: msg.category.rawValue
            )
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let jsonBody = (try? encoder.encode(items)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let prompt = "UI Locale: \(uiLocaleCode)\nTotal Messages: \(scoped.count)\nMessages JSON:\n\(jsonBody)"
        return (system, prompt)
    }

    package static func parseAiResponse(
        _ rawText: String,
        sourceMessages: [MessageSummary],
        localeCode: String
    ) -> InboxTopicClustersReport? {
        guard let jsonString = extractOutermostJSON(from: rawText),
              let data = jsonString.data(using: .utf8) else {
            return nil
        }

        struct RawCluster: Decodable {
            let title: String?
            let secondary_tag: String?
            let secondaryTag: String?
            let urgency: String?
            let executive_summary: String?
            let executiveSummary: String?
            let recommended_action: String?
            let recommendedAction: String?
            let stakeholders: [String]?
            let message_ids: [String]?
            let messageIds: [String]?
        }

        struct RawReport: Decodable {
            let headline: String?
            let clusters: [RawCluster]?
        }

        guard let decoded = try? JSONDecoder().decode(RawReport.self, from: data),
              let rawClusters = decoded.clusters,
              !rawClusters.isEmpty else {
            return nil
        }

        let isZh = InboxTopicClustersL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let analyzedMessages = Array(sourceMessages.prefix(maxAiPromptCount))
        var messageById: [String: MessageSummary] = [:]
        for msg in sourceMessages { messageById[msg.id] = msg }

        var usedIds: Set<String> = []
        var clusters: [InboxTopicCluster] = []

        for (index, raw) in rawClusters.enumerated() {
            let candidateIds = raw.message_ids ?? raw.messageIds ?? []
            var matchedSummaries: [MessageSummary] = []
            var seenInCluster: Set<String> = []

            for rawId in candidateIds {
                let trimmedId = rawId.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedId.isEmpty, !seenInCluster.contains(trimmedId), let msg = messageById[trimmedId] else {
                    continue
                }
                seenInCluster.insert(trimmedId)
                usedIds.insert(trimmedId)
                matchedSummaries.append(msg)
            }

            guard !matchedSummaries.isEmpty else { continue }
            let sortedSummaries = matchedSummaries.sorted { $0.dateTs > $1.dateTs }
            let cited = sortedSummaries.map(citedMessage(from:))
            let langs = orderedLanguageBadges(from: cited)
            let urgency = TopicClusterUrgency.from(raw: raw.urgency ?? "fyi")
            let rawStakeholders = (raw.stakeholders ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            clusters.append(
                InboxTopicCluster(
                    id: "ai-\(index)-\(sortedSummaries[0].id)",
                    title: nonEmpty(raw.title) ?? normalizedSubjectStem(sortedSummaries[0].subject),
                    secondaryTag: nonEmpty(raw.secondary_tag) ?? nonEmpty(raw.secondaryTag) ?? langs.joined(separator: " · "),
                    urgency: urgency,
                    languageBadges: langs,
                    isCrossLanguage: langs.count > 1,
                    executiveSummary: nonEmpty(raw.executive_summary) ?? nonEmpty(raw.executiveSummary)
                        ?? localExecutiveSummary(messages: sortedSummaries, langs: langs, isZh: isZh),
                    recommendedAction: nonEmpty(raw.recommended_action) ?? nonEmpty(raw.recommendedAction)
                        ?? localRecommendedAction(urgency: urgency, messages: sortedSummaries, isZh: isZh),
                    stakeholders: rawStakeholders.isEmpty ? orderedStakeholders(from: sortedSummaries) : Array(rawStakeholders.prefix(5)),
                    citedMessages: cited,
                    unreadCount: cited.filter(\.isUnread).count
                )
            )
        }

        guard !clusters.isEmpty else { return nil }

        let unclustered = analyzedMessages.filter { !usedIds.contains($0.id) }
        if !unclustered.isEmpty {
            let sortedUnclustered = unclustered.sorted { $0.dateTs > $1.dateTs }
            let cited = sortedUnclustered.map(citedMessage(from:))
            let langs = orderedLanguageBadges(from: cited)
            let urgency: TopicClusterUrgency = sortedUnclustered.allSatisfy {
                $0.category == .promotions || $0.category == .newsletters
            } ? .noise : .fyi

            clusters.append(
                InboxTopicCluster(
                    id: "ai-remaining-\(sortedUnclustered[0].id)",
                    title: isZh ? "其他关联与长尾线程" : "Additional & Long-Tail Threads",
                    secondaryTag: isZh ? "Additional Inbox Items" : "其他长尾往来",
                    urgency: urgency,
                    languageBadges: langs,
                    isCrossLanguage: langs.count > 1,
                    executiveSummary: localExecutiveSummary(messages: sortedUnclustered, langs: langs, isZh: isZh),
                    recommendedAction: localRecommendedAction(urgency: urgency, messages: sortedUnclustered, isZh: isZh),
                    stakeholders: orderedStakeholders(from: sortedUnclustered),
                    citedMessages: cited,
                    unreadCount: cited.filter(\.isUnread).count
                )
            )
        }

        clusters.sort { lhs, rhs in
            if lhs.urgency.sortOrder != rhs.urgency.sortOrder { return lhs.urgency.sortOrder < rhs.urgency.sortOrder }
            if lhs.unreadCount != rhs.unreadCount { return lhs.unreadCount > rhs.unreadCount }
            return (lhs.citedMessages.first?.date ?? .distantPast) > (rhs.citedMessages.first?.date ?? .distantPast)
        }

        let crossCount = clusters.filter(\.isCrossLanguage).count
        let headline = nonEmpty(decoded.headline) ?? (
            isZh
                ? "AI 已将 \(analyzedMessages.count) 封邮件归并成 \(clusters.count) 个双语主题故事（含 \(crossCount) 个跨语种）"
                : "AI merged \(analyzedMessages.count) emails into \(clusters.count) bilingual stories (\(crossCount) cross-language)"
        )

        return InboxTopicClustersReport(
            headline: headline,
            totalMessagesAnalyzed: analyzedMessages.count,
            crossLanguageClusterCount: crossCount,
            clusters: clusters,
            isAiEnriched: true
        )
    }

    // MARK: - Bilingual Brief Formatter

    package static func formatClusterBrief(
        _ cluster: InboxTopicCluster,
        localeCode: String
    ) -> String {
        let isZh = InboxTopicClustersL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        var lines: [String] = [
            "[\(cluster.urgency.localizedTitle(localeCode: localeCode))] \(cluster.title)",
        ]
        if !cluster.secondaryTag.isEmpty { lines.append(cluster.secondaryTag) }
        if !cluster.languageBadges.isEmpty {
            lines.append("\(isZh ? "语种分布" : "Languages"): \(cluster.languageBadges.joined(separator: " · "))")
        }
        lines.append("")
        lines.append(isZh ? "【双语综合脉络 / Bilingual Synthesis】" : "[Bilingual Synthesis]")
        lines.append(cluster.executiveSummary)
        lines.append("")
        lines.append(isZh ? "【建议下一步 / Recommended Next Action】" : "[Recommended Next Action]")
        lines.append(cluster.recommendedAction)
        if !cluster.stakeholders.isEmpty {
            lines.append("")
            lines.append("\(isZh ? "干系人" : "Stakeholders"): \(cluster.stakeholders.joined(separator: ", "))")
        }
        if !cluster.citedMessages.isEmpty {
            lines.append("")
            lines.append(isZh ? "关联邮件 (\(cluster.citedMessages.count)):" : "Cited Emails (\(cluster.citedMessages.count)):")
            for msg in cluster.citedMessages {
                lines.append("- [\(msg.languageBadge)] \(msg.senderLabel): \(msg.subject)")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Bilingual Storyboard Generator (Mapped to Real store.messages IDs)

    package static func buildDemoReport(
        messages: [MessageSummary],
        localeCode: String
    ) -> InboxTopicClustersReport {
        let isZh = InboxTopicClustersL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let scoped = Array(messages.prefix(maxAiPromptCount))
        guard !scoped.isEmpty else {
            return buildLocalPreClusters(messages: [], localeCode: localeCode)
        }

        var launchBucket: [MessageSummary] = []
        var securityBillingBucket: [MessageSummary] = []
        var logisticsTravelBucket: [MessageSummary] = []
        var noiseBucket: [MessageSummary] = []
        var generalBucket: [MessageSummary] = []

        for msg in scoped {
            let haystack = "\(msg.subject) \(msg.snippet) \(msg.from.displayLabel) \(msg.from.address)".lowercased()
            if msg.category == .promotions || msg.category == .newsletters
                || containsAnyKeyword(haystack, ["weekly", "digest", "craft", "sale", "大促", "折扣", "newsletter", "7 折"]) {
                noiseBucket.append(msg)
            } else if containsAnyKeyword(haystack, ["paypal", "github", "apple account", "stripe", "invoice", "receipt", "阿里云", "验证码", "verify", "security", "光子易", "lease", "renewal", "quote"]) {
                securityBillingBucket.append(msg)
            } else if containsAnyKeyword(haystack, ["plume", "q1", "架构", "客户端", "press kit", "launch", "release", "api", "webhook", "ci - main", "design", "contract", "standup", "milestone"]) {
                launchBucket.append(msg)
            } else if containsAnyKeyword(haystack, ["flight", "hnd", "pvg", "studio display", "发货", "订单", "徒步", "trip", "kyoto"]) {
                logisticsTravelBucket.append(msg)
            } else {
                generalBucket.append(msg)
            }
        }

        let hasCriticalSecurity = securityBillingBucket.contains { msg in
            let lower = msg.subject.lowercased()
            return lower.contains("unusual") || lower.contains("security") || msg.otpCode != nil
        }

        var clusters: [InboxTopicCluster] = []
        if let c = makeDemoCluster(
            idPrefix: "demo-launch",
            messages: launchBucket,
            urgency: .critical,
            title: isZh ? "Q1 产品发布、客户端定稿与 API 契约阻断" : "Q1 Launch Sign-Off, Client Polish & API Contract",
            secondaryTag: isZh ? "Q1 Product Launch & Cross-Team Sign-Off" : "Q1 产品发布与客户端架构定稿评审",
            summary: isZh
                ? "中文客户端视觉定稿评审与英文 API Rate-Limit / Press Kit 签核、CI 失败告警指向同一发布窗口：需在今日 18:00 前完成架构评审会确认并合并最终发布说明。"
                : "Chinese client UI sign-off threads converge with English API webhook contract reviews, CI failure alerts, and the 18:00 Q1 press-kit deadline under one release milestone.",
            action: isZh
                ? "优先核查失败的 CI 构建与 API 重试契约，随后向架构评审组发出中英双语发布确认。"
                : "Triage the failing CI run and webhook retry contract first, then dispatch a bilingual launch readiness sign-off."
        ) { clusters.append(c) }

        if let c = makeDemoCluster(
            idPrefix: "demo-sec-bill",
            messages: securityBillingBucket,
            urgency: hasCriticalSecurity ? .critical : .actionNeeded,
            title: isZh ? "账户安全验证、合规更新与云端账单续约" : "Account Security Alerts, Compliance & Billing Renewals",
            secondaryTag: isZh ? "Security Verification, Invoices & Compliance" : "账户安全验证、账单发票与协议合规",
            summary: isZh
                ? "汇总英文 PayPal 异常登录告警、Stripe 账单及中文阿里云/光子易协议通知；跨语种账号安全核验与月度结算可在此一站式核对并归档。"
                : "Combines urgent English security verification alerts and Stripe billing notices with Chinese cloud login codes and vendor policy updates for unified audit.",
            action: isZh
                ? "确认 PayPal / GitHub 异常登录状态并核对本月发票金额，其余已验证通知可直接标为已读。"
                : "Verify PayPal/GitHub sign-in legitimacy and reconcile invoice totals, then mark verified alerts read."
        ) { clusters.append(c) }

        if let c = makeDemoCluster(
            idPrefix: "demo-travel",
            messages: logisticsTravelBucket,
            urgency: .fyi,
            title: isZh ? "差旅行程确认与硬件订单物流追踪" : "Travel Confirmations & Hardware Order Logistics",
            secondaryTag: isZh ? "Flights, Hardware Delivery & Weekend Plans" : "航班行程与设备发货物流跟踪",
            summary: isZh
                ? "将英文 PVG→HND 航班确认单与中文 Apple Studio Display 发货通知及周末日程汇总，便于出发前统一核对时间节点与单号。"
                : "Unifies English flight booking details (PVG → HND) with Chinese Apple hardware shipment tracking and schedule notes in one travel & logistics view.",
            action: isZh
                ? "星标保留航班预订参考号，确认收货地址后即可归档物流通知。"
                : "Star the flight booking reference for quick access and archive completed shipment confirmations."
        ) { clusters.append(c) }

        if let c = makeDemoCluster(
            idPrefix: "demo-general",
            messages: generalBucket,
            urgency: .actionNeeded,
            title: isZh ? "日常协作沟通与待跟进事项" : "Team Collaboration & Active Follow-Ups",
            secondaryTag: isZh ? "General Threads & Partner Inquiries" : "日常协作与外部咨询跟进",
            summary: isZh
                ? "集中呈现团队例会、外部合作问询与常规往来邮件，避免与核心发布线程混杂。"
                : "Groups partner inquiries and recurring team coordination messages separate from release blockers.",
            action: isZh
                ? "按优先级回复需要响应的外部联系人，其余会议议程可批量标为已读。"
                : "Reply to external partner inquiries first and batch-clear informational agendas."
        ) { clusters.append(c) }

        if let c = makeDemoCluster(
            idPrefix: "demo-noise",
            messages: noiseBucket,
            urgency: .noise,
            title: isZh ? "中英文技术周刊与限时促销简报" : "Bilingual Tech Newsletters & Promo Offers",
            secondaryTag: isZh ? "Tech Digests & Seasonal Promotions" : "技术订阅与促销活动降噪簇",
            summary: isZh
                ? "已自动聚拢 Interface Craft、Cloud Weekly 等英文技术期刊及中文软件促销邮件，支持一键整簇归档以实现快速 Inbox Zero。"
                : "Consolidates English engineering newsletters (Interface Craft, Cloud Weekly) and Chinese seasonal software promotions for one-click bulk archive.",
            action: isZh
                ? "若暂无精读计划，建议直接点击「归档整簇」清空收件箱干扰。"
                : "Archive this cluster in one click to clear promotional and digest noise from your inbox."
        ) { clusters.append(c) }

        let crossCount = clusters.filter(\.isCrossLanguage).count
        let headline = isZh
            ? "双语故事板已将 \(scoped.count) 封演示邮件归并为 \(clusters.count) 个主题簇（\(crossCount) 个跨语种）"
            : "Bilingual Storyboard grouped \(scoped.count) demo emails into \(clusters.count) clusters (\(crossCount) cross-language)"

        return InboxTopicClustersReport(
            headline: headline,
            totalMessagesAnalyzed: scoped.count,
            crossLanguageClusterCount: crossCount,
            clusters: clusters,
            isAiEnriched: true
        )
    }

    // MARK: - Private Helpers

    private static func makeDemoCluster(
        idPrefix: String,
        messages: [MessageSummary],
        urgency: TopicClusterUrgency,
        title: String,
        secondaryTag: String,
        summary: String,
        action: String
    ) -> InboxTopicCluster? {
        guard !messages.isEmpty else { return nil }
        let sorted = messages.sorted { $0.dateTs > $1.dateTs }
        let cited = sorted.map(citedMessage(from:))
        let langs = orderedLanguageBadges(from: cited)
        return InboxTopicCluster(
            id: "\(idPrefix)-\(sorted[0].id)",
            title: title,
            secondaryTag: secondaryTag,
            urgency: urgency,
            languageBadges: langs,
            isCrossLanguage: langs.count > 1,
            executiveSummary: summary,
            recommendedAction: action,
            stakeholders: orderedStakeholders(from: sorted),
            citedMessages: cited,
            unreadCount: cited.filter(\.isUnread).count
        )
    }

    private static func citedMessage(from msg: MessageSummary) -> TopicClusterCitedMessage {
        TopicClusterCitedMessage(
            id: msg.id,
            subject: msg.subject,
            senderLabel: msg.from.displayLabel,
            snippet: msg.snippet,
            languageBadge: detectLanguageBadge(subject: msg.subject, snippet: msg.snippet),
            isUnread: !msg.isRead,
            date: msg.date
        )
    }

    private static func orderedLanguageBadges(from cited: [TopicClusterCitedMessage]) -> [String] {
        var counts: [String: Int] = [:]
        var firstOrder: [String] = []
        for item in cited {
            let codes = item.languageBadge == "MULTI" ? ["ZH", "EN"] : [item.languageBadge]
            for code in codes {
                if counts[code] == nil { firstOrder.append(code) }
                counts[code, default: 0] += 1
            }
        }
        return firstOrder.sorted { (counts[$0] ?? 0) > (counts[$1] ?? 0) }
    }

    private static func orderedStakeholders(from messages: [MessageSummary]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for msg in messages {
            let label = msg.from.displayLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !label.isEmpty, !seen.contains(label) else { continue }
            seen.insert(label)
            result.append(label)
            if result.count >= 5 { break }
        }
        return result
    }

    private static func inferUrgency(for messages: [MessageSummary]) -> TopicClusterUrgency {
        if messages.contains(where: { msg in
            let lower = msg.subject.lowercased()
            return msg.isPinned || (msg.isVip && !msg.isRead)
                || containsAnyKeyword(lower, ["urgent", "unusual", "failed", "critical", "紧急", "阻断"])
        }) {
            return .critical
        }
        if messages.contains(where: { $0.needsReply || $0.isVip || $0.otpCode != nil }) {
            return .actionNeeded
        }
        if messages.allSatisfy({ $0.category == .promotions || $0.category == .newsletters }) {
            return .noise
        }
        return .fyi
    }

    private static func secondaryTagForLocalCluster(
        key: String,
        langs: [String],
        stakeholders: [String],
        isZh: Bool
    ) -> String {
        if key == "cat::promotions" { return isZh ? "Promotions & Offers" : "促销与营销推广" }
        if key == "cat::newsletters" { return isZh ? "Newsletters & Digests" : "行业周刊与订阅简报" }
        let langPart = langs.joined(separator: " · ")
        if let first = stakeholders.first, !first.isEmpty { return "\(langPart) · \(first)" }
        return langPart
    }

    private static func localExecutiveSummary(messages: [MessageSummary], langs: [String], isZh: Bool) -> String {
        let unread = messages.filter { !$0.isRead }.count
        let senders = orderedStakeholders(from: messages).prefix(3).joined(separator: "、")
        let langSummary = langs.joined(separator: " / ")
        let previewSubject = messages.first?.subject ?? ""
        if isZh {
            return "包含 \(messages.count) 封邮件（\(unread) 封未读，语种：\(langSummary)），主要来自 \(senders.isEmpty ? "当前发件人" : senders)。代表主题：「\(previewSubject)」。"
        }
        return "Groups \(messages.count) email(s) (\(unread) unread, languages: \(langSummary)) involving \(senders.isEmpty ? "current senders" : senders). Lead subject: \"\(previewSubject)\"."
    }

    private static func localRecommendedAction(urgency: TopicClusterUrgency, messages: [MessageSummary], isZh: Bool) -> String {
        switch urgency {
        case .critical:
            return isZh
                ? "优先点击下方引用邮件核实阻断/安全详情，处理后可整簇标为已读。"
                : "Inspect the cited message below immediately and mark the cluster read once resolved."
        case .actionNeeded:
            let needsReplyCount = messages.filter(\.needsReply).count
            if needsReplyCount > 0 {
                return isZh
                    ? "该簇有 \(needsReplyCount) 封需回复邮件，建议打开最新一封处理或起草双语同步邮件。"
                    : "\(needsReplyCount) message(s) await reply — jump to the latest email or draft a cluster update."
            }
            return isZh
                ? "核对关键摘要与干系人往来后，可直接加星留存或标为已读。"
                : "Review the latest cited item and either star for follow-up or mark the cluster read."
        case .fyi:
            return isZh
                ? "信息同步类主题，快速浏览引用标题即可整簇标为已读或归档。"
                : "Informational cluster — skim cited subjects and mark read or archive."
        case .noise:
            return isZh
                ? "低优先级促销或订阅简报，点击「归档整簇」可立即完成降噪。"
                : "Low-priority newsletter or promotional cluster — archive in one click to declutter."
        }
    }

    private static func stemKeyToken(_ stem: String) -> String {
        let lower = stem.lowercased()
        let allowed = lower.unicodeScalars.filter { scalar in
            CharacterSet.alphanumerics.contains(scalar) || (0x4E00...0x9FFF).contains(scalar.value)
        }
        return String(String(String.UnicodeScalarView(allowed)).prefix(48))
    }

    private static func senderDomain(from address: String) -> String {
        let parts = address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().split(separator: "@")
        return parts.count == 2 ? String(parts[1]) : ""
    }

    private static func nonGenericSenderDomain(from address: String) -> String? {
        let domain = senderDomain(from: address)
        guard !domain.isEmpty else { return nil }
        let generic: Set<String> = [
            "gmail.com", "googlemail.com", "icloud.com", "me.com", "mac.com",
            "outlook.com", "hotmail.com", "live.com", "yahoo.com",
            "qq.com", "163.com", "126.com", "foxmail.com", "proton.me", "protonmail.com",
        ]
        return generic.contains(domain) ? nil : domain
    }

    private static func containsAnyKeyword(_ haystack: String, _ keywords: [String]) -> Bool {
        keywords.contains { haystack.contains($0) }
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func extractOutermostJSON(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if text.hasSuffix("```") {
                text = String(text.dropLast(3))
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start <= end else {
            return nil
        }
        return String(text[start...end])
    }
}
