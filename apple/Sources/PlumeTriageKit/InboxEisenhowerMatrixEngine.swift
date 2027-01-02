import Foundation
import PlumeModels

/// Deterministic instant matrix builder, AI multilingual ranking prompt & tolerant parser,
/// manual quadrant reassignment, Markdown checklist export, and live-ID-mapped demo matrix.
package enum InboxEisenhowerMatrixEngine: Sendable {
    package static let maxMessagesToAnalyze = 24

    // MARK: - Language & Signal Detection

    package static func detectLanguageBadge(subject: String, snippet: String) -> String {
        let combined = "\(subject)\n\(snippet)"
        var kana = 0, hangul = 0, cjk = 0, latin = 0, de = 0, fr = 0, es = 0
        for scalar in combined.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) || (0x31F0...0x31FF).contains(v) { kana += 1 }
            else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) { hangul += 1 }
            else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) { cjk += 1 }
            else if (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v) { latin += 1 }
            else if "äöüßÄÖÜ".unicodeScalars.contains(scalar) { de += 1; latin += 1 }
            else if "éèêëàâçîïôùûœæÉÈÊËÀÂÇÎÏÔÙÛŒÆ".unicodeScalars.contains(scalar) { fr += 1; latin += 1 }
            else if "ñáíóúü¿¡ÑÁÍÓÚÜ".unicodeScalars.contains(scalar) { es += 1; latin += 1 }
        }
        if kana >= 2 { return "JA" }
        if hangul >= 2 { return "KO" }
        if cjk >= 3 && latin >= 28 { return "MULTI" }
        if cjk >= 2 { return "ZH" }
        let lower = combined.lowercased()
        if de > 0 || containsAny(lower, ["betreff:", "rechnung", "lieferung", "dringend", "freigabe", "vertrag"]) { return "DE" }
        if fr > 0 || containsAny(lower, ["objet:", "facture", "réunion", "bonjour", "cordialement"]) { return "FR" }
        if es > 0 || containsAny(lower, ["asunto:", "factura", "reunión", "saludos"]) { return "ES" }
        return cjk > 0 ? "ZH" : "EN"
    }

    package static func quickQ1Count(messages: [MessageSummary]) -> Int {
        scopedMessages(from: messages).reduce(into: 0) { count, msg in
            if scoreMessageHeuristically(msg, focusPreset: .balanced, customGoalTokens: []).quadrant == .doNow {
                count += 1
            }
        }
    }

    // MARK: - Zero-Latency Heuristic Matrix

    package static func buildHeuristicMatrix(
        messages: [MessageSummary],
        focusPreset: EisenhowerFocusPreset,
        customGoal: String,
        targetLanguage: String,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> EisenhowerMatrixSnapshot {
        let scoped = scopedMessages(from: messages)
        let goalTokens = tokenizeGoal(customGoal)
        let items = scoped.map {
            scoreMessageHeuristically($0, focusPreset: focusPreset, customGoalTokens: goalTokens)
        }
        let summary = buildExecutiveSummary(items: items, focusPreset: focusPreset, customGoal: customGoal, usedLiveAi: false)
        return EisenhowerMatrixSnapshot(
            items: items,
            focusPreset: focusPreset,
            focusGoal: customGoal.trimmingCharacters(in: .whitespacesAndNewlines),
            executiveSummaryZh: summary.zh,
            executiveSummaryEn: summary.en,
            usedLiveAi: false,
            isDemoPreview: false,
            generatedAtTs: nowTs
        )
    }

    // MARK: - AI Deep Ranking Prompt & Parser

    package static func buildAiRankingPrompt(
        messages: [MessageSummary],
        focusGoal: String,
        focusPreset: EisenhowerFocusPreset,
        targetLanguage: String,
        localeCode: String
    ) -> (system: String, prompt: String) {
        let scoped = scopedMessages(from: messages)
        let trimmedGoal = focusGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveGoal = trimmedGoal.isEmpty ? focusPreset.aiGoalDescription(localeCode: localeCode) : trimmedGoal

        let system = """
        You are an executive bilingual email triage chief of staff implementing the Eisenhower Priority & Effort Matrix.
        Classify EVERY provided message into exactly one quadrant:
        - "do_now" (Q1: Urgent & Important — blockers, deadlines today, security alerts, VIP/revenue risk)
        - "schedule" (Q2: Important, Not Urgent — deep reviews, contracts, planning, strategic threads)
        - "quick_delegate" (Q3: Urgent or time-sensitive, Low Effort — <2 min confirmation, scheduling, quick delegation)
        - "low_priority_sweep" (Q4: Low urgency & low value — newsletters, promos, automated FYI receipts)

        Estimate reply effort: "two_min", "short", "deep_work", or "no_reply".
        For foreign-language emails (relative to targetLanguage "\(targetLanguage)"), provide translated_subject.
        Provide concise bilingual reasons (reason_zh in Simplified Chinese, reason_en in English) AND suggested_reply_starter in the email's language when a reply makes sense.

        Return STRICT JSON only:
        {
          "executive_summary_zh": "1-2 sentences in Chinese summarizing Q1 blockers & effort plan",
          "executive_summary_en": "1-2 sentences in English summarizing Q1 blockers & effort plan",
          "items": [
            {
              "message_id": "exact message id from input",
              "quadrant": "do_now|schedule|quick_delegate|low_priority_sweep",
              "effort": "two_min|short|deep_work|no_reply",
              "urgency_score": 0,
              "importance_score": 0,
              "translated_subject": "optional translated subject or null",
              "reason_zh": "一句中文归类理由",
              "reason_en": "One concise English reason",
              "suggested_reply_starter": "optional 1-sentence reply opener in email language or null"
            }
          ]
        }
        """

        struct PromptItem: Encodable {
            let message_id: String, sender: String, email: String, subject: String, snippet: String
            let lang: String, unread: Bool, starred: Bool, vip: Bool, needs_reply: Bool, category: String
        }

        let payload = scoped.map {
            PromptItem(
                message_id: $0.id,
                sender: $0.from.displayLabel,
                email: $0.from.address,
                subject: String($0.subject.prefix(160)),
                snippet: String($0.snippet.prefix(240)),
                lang: detectLanguageBadge(subject: $0.subject, snippet: $0.snippet),
                unread: !$0.isRead,
                starred: $0.isStarred,
                vip: $0.isVip,
                needs_reply: $0.needsReply,
                category: $0.category.rawValue
            )
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let jsonList = (try? encoder.encode(payload)).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        let prompt = """
        UI Locale: \(localeCode)
        Target Language: \(targetLanguage)
        Focus Preset: \(focusPreset.rawValue)
        User Focus Goal: \(effectiveGoal)
        Emails JSON:
        \(jsonList)
        """
        return (system, prompt)
    }

    package static func parseAiRankingResponse(
        _ rawText: String,
        fallbackSnapshot: EisenhowerMatrixSnapshot
    ) -> EisenhowerMatrixSnapshot? {
        guard let jsonString = extractOutermostJSON(from: rawText),
              let data = jsonString.data(using: .utf8) else { return nil }

        struct RawItem: Decodable {
            let message_id: String?, messageId: String?
            let quadrant: String?, effort: String?
            let urgency_score: Int?, urgencyScore: Int?
            let importance_score: Int?, importanceScore: Int?
            let translated_subject: String?, translatedSubject: String?
            let reason_zh: String?, reasonZh: String?
            let reason_en: String?, reasonEn: String?
            let suggested_reply_starter: String?, suggestedReplyStarter: String?
        }
        struct RawResponse: Decodable {
            let executive_summary_zh: String?, executiveSummaryZh: String?
            let executive_summary_en: String?, executiveSummaryEn: String?
            let items: [RawItem]?
        }

        guard let decoded = try? JSONDecoder().decode(RawResponse.self, from: data),
              let rawItems = decoded.items, !rawItems.isEmpty else { return nil }

        let fallbackById = Dictionary(uniqueKeysWithValues: fallbackSnapshot.items.map { ($0.messageId, $0) })
        var mergedItems: [EisenhowerMatrixItem] = []
        var seenIds: Set<String> = []

        for raw in rawItems {
            guard let id = nonEmpty(raw.message_id) ?? nonEmpty(raw.messageId),
                  !seenIds.contains(id),
                  var base = fallbackById[id] else { continue }
            seenIds.insert(id)

            if let qRaw = nonEmpty(raw.quadrant) { base.quadrant = EisenhowerQuadrant.from(raw: qRaw) }
            if let eRaw = nonEmpty(raw.effort) { base.effort = EisenhowerEffortBucket.from(raw: eRaw) }
            if let u = raw.urgency_score ?? raw.urgencyScore { base.urgencyScore = min(100, max(0, u)) }
            if let imp = raw.importance_score ?? raw.importanceScore { base.importanceScore = min(100, max(0, imp)) }
            if let tSub = nonEmpty(raw.translated_subject) ?? nonEmpty(raw.translatedSubject),
               tSub.caseInsensitiveCompare(base.originalSubject) != .orderedSame {
                base.translatedSubject = tSub
            }
            if let rZh = nonEmpty(raw.reason_zh) ?? nonEmpty(raw.reasonZh) { base.reasonZh = rZh }
            if let rEn = nonEmpty(raw.reason_en) ?? nonEmpty(raw.reasonEn) { base.reasonEn = rEn }
            if let starter = nonEmpty(raw.suggested_reply_starter) ?? nonEmpty(raw.suggestedReplyStarter) {
                base.suggestedReplyStarter = starter
            }
            mergedItems.append(base)
        }

        guard !mergedItems.isEmpty else { return nil }
        for item in fallbackSnapshot.items where !seenIds.contains(item.messageId) {
            mergedItems.append(item)
        }

        let fallbackSummary = buildExecutiveSummary(
            items: mergedItems,
            focusPreset: fallbackSnapshot.focusPreset,
            customGoal: fallbackSnapshot.focusGoal,
            usedLiveAi: true
        )
        return EisenhowerMatrixSnapshot(
            items: mergedItems,
            focusPreset: fallbackSnapshot.focusPreset,
            focusGoal: fallbackSnapshot.focusGoal,
            executiveSummaryZh: nonEmpty(decoded.executive_summary_zh) ?? nonEmpty(decoded.executiveSummaryZh) ?? fallbackSummary.zh,
            executiveSummaryEn: nonEmpty(decoded.executive_summary_en) ?? nonEmpty(decoded.executiveSummaryEn) ?? fallbackSummary.en,
            usedLiveAi: true,
            isDemoPreview: false,
            generatedAtTs: Int64(Date().timeIntervalSince1970)
        )
    }

    // MARK: - Reassignment, Snooze Target & Markdown Export

    package static func reassign(
        messageId: String,
        to newQuadrant: EisenhowerQuadrant,
        in snapshot: EisenhowerMatrixSnapshot
    ) -> EisenhowerMatrixSnapshot {
        var updated = snapshot
        if let idx = updated.items.firstIndex(where: { $0.messageId == messageId }) {
            updated.items[idx].quadrant = newQuadrant
        }
        return updated
    }

    package static func nextMorningNineAm(from now: Date = Date(), calendar: Calendar = .current) -> Date {
        let startOfToday = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now.addingTimeInterval(86_400)
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    package static func buildMarkdownActionPlan(
        snapshot: EisenhowerMatrixSnapshot,
        localeCode: String,
        onlyQuadrant: EisenhowerQuadrant? = nil
    ) -> String {
        let isZh = InboxEisenhowerMatrixL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        var lines: [String] = []
        if let onlyQuadrant {
            lines.append("# \(onlyQuadrant.localizedTitle(localeCode: localeCode))")
        } else {
            lines.append(isZh ? "# 今日收件箱四象限行动清单" : "# Inbox Eisenhower Action Plan")
            let goalText = snapshot.focusGoal.isEmpty ? snapshot.focusPreset.localizedTitle(localeCode: localeCode) : snapshot.focusGoal
            lines.append("\(isZh ? "聚焦方向" : "Focus"): \(goalText)")
            lines.append("\(isZh ? "决策摘要" : "Executive Brief"): \(snapshot.executiveSummary(for: localeCode))")
        }

        let targetQuadrants = onlyQuadrant.map { [$0] } ?? EisenhowerQuadrant.allCases
        for quadrant in targetQuadrants {
            let qItems = snapshot.items(in: quadrant)
            let mins = snapshot.estimatedMinutes(in: quadrant)
            lines.append("")
            lines.append("## \(quadrant.localizedTitle(localeCode: localeCode)) (\(qItems.count) · ~\(mins)m)")
            if qItems.isEmpty {
                lines.append(isZh ? "- （空）" : "- (None)")
                continue
            }
            for item in qItems {
                let title = item.translatedSubject.map { "\(item.originalSubject) / \($0)" } ?? item.originalSubject
                let effort = item.effort.localizedLabel(localeCode: localeCode)
                lines.append("- [ ] [\(item.detectedLanguage)] [\(effort)] **\(item.senderName)**: \(title)")
                lines.append("  - \(item.reason(for: localeCode))")
                if let starter = item.suggestedReplyStarter, !starter.isEmpty {
                    lines.append("  - \(isZh ? "速回建议" : "Reply starter"): \(starter)")
                }
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Rich Bilingual Demo Snapshot (Mapped to Live store.messages IDs)

    package static func buildDemoSnapshot(
        messages: [MessageSummary],
        focusPreset: EisenhowerFocusPreset,
        customGoal: String,
        targetLanguage: String,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> EisenhowerMatrixSnapshot {
        let scoped = scopedMessages(from: messages)
        if scoped.isEmpty {
            return buildStandaloneDemoFallback(focusPreset: focusPreset, customGoal: customGoal, nowTs: nowTs)
        }

        let goalTokens = tokenizeGoal(customGoal)
        var enriched = scoped.map {
            enrichDemoItem(for: $0, focusPreset: focusPreset, customGoalTokens: goalTokens)
        }
        ensureBalancedDemoQuadrants(&enriched, focusPreset: focusPreset)

        let summary = buildExecutiveSummary(items: enriched, focusPreset: focusPreset, customGoal: customGoal, usedLiveAi: true)
        return EisenhowerMatrixSnapshot(
            items: enriched,
            focusPreset: focusPreset,
            focusGoal: customGoal.trimmingCharacters(in: .whitespacesAndNewlines),
            executiveSummaryZh: summary.zh,
            executiveSummaryEn: summary.en,
            usedLiveAi: true,
            isDemoPreview: true,
            generatedAtTs: nowTs
        )
    }

    // MARK: - Private Heuristic & Demo Helpers

    private static func scopedMessages(from messages: [MessageSummary]) -> [MessageSummary] {
        let nonDrafts = messages.filter { !$0.isDraft }
        let source = nonDrafts.isEmpty ? messages : nonDrafts
        return Array(source.prefix(maxMessagesToAnalyze))
    }

    private static func scoreMessageHeuristically(
        _ msg: MessageSummary,
        focusPreset: EisenhowerFocusPreset,
        customGoalTokens: [String]
    ) -> EisenhowerMatrixItem {
        let lang = detectLanguageBadge(subject: msg.subject, snippet: msg.snippet)
        let haystack = "\(msg.subject) \(msg.snippet) \(msg.from.displayLabel) \(msg.from.address)".lowercased()

        let hasUrgent = containsAny(haystack, [
            "urgent", "asap", "deadline", "eod", "today", "tonight", "overdue",
            "failed", "failure", "outage", "incident", "security", "unusual", "verify",
            "紧急", "截止", "今日", "今天", "阻断", "异常", "失败", "付款", "催", "至急", "本日中", "dringend", "frist", "rechnung",
        ])
        let hasImportant = containsAny(haystack, [
            "contract", "board", "ceo", "cfo", "client", "customer", "arr", "renewal",
            "invoice", "quote", "launch", "release", "architecture", "audit", "approval",
            "合同", "董事会", "客户", "营收", "续约", "发票", "发布", "架构", "评审", "审批",
        ])
        let isNoise = msg.category == .promotions || msg.category == .newsletters
            || containsAny(haystack, ["weekly", "digest", "newsletter", "sale", "discount", "promo", "大促", "折扣", "7 折", "周刊", "优惠"])
        let isQuickAck = containsAny(haystack, ["confirm", "rsvp", "slot", "schedule", "approve", "lgtm", "code", "otp", "确认", "收到", "预约", "时间", "验证码", "同意"])
            || msg.otpCode != nil

        var urgency = 34
        var importance = 36
        if !msg.isRead { urgency += 18; importance += 10 }
        if msg.isPinned { urgency += 22; importance += 20 }
        if msg.isStarred { importance += 22; urgency += 8 }
        if msg.isVip { urgency += 16; importance += 26 }
        if msg.needsReply { urgency += 16; importance += 14 }
        if hasUrgent { urgency += 30 }
        if hasImportant { importance += 28 }
        if isNoise { urgency -= 26; importance -= 28 }

        let bodyLen = msg.subject.count + msg.snippet.count
        let effort: EisenhowerEffortBucket = {
            if isNoise || (msg.category == .updates && !msg.needsReply && !hasImportant) { return .noReply }
            if isQuickAck || (bodyLen < 110 && !hasImportant) { return .twoMin }
            if hasImportant && bodyLen >= 130 { return .deepWork }
            return .short
        }()

        switch focusPreset {
        case .balanced: break
        case .fifteenMinSprint:
            if effort == .twoMin { urgency += 18 }
            if effort == .deepWork { urgency -= 16 }
        case .revenueAndClients:
            if msg.isVip || containsAny(haystack, ["client", "customer", "contract", "invoice", "stripe", "paypal", "renewal", "quote", "arr", "客户", "合同", "发票", "续约", "报价"]) {
                urgency += 20; importance += 24
            }
        case .engineeringAndOps:
            if containsAny(haystack, ["ci", "api", "webhook", "build", "failed", "outage", "github", "security", "architecture", "release", "架构", "客户端", "发布", "告警"]) {
                urgency += 22; importance += 22
            }
        }

        let matchedGoal = !customGoalTokens.isEmpty && customGoalTokens.contains { haystack.contains($0) }
        if !customGoalTokens.isEmpty {
            let hits = customGoalTokens.filter { haystack.contains($0) }.count
            if hits > 0 { urgency += min(28, hits * 14); importance += min(28, hits * 14) }
        }
        urgency = min(99, max(5, urgency))
        importance = min(99, max(5, importance))

        let quadrant: EisenhowerQuadrant
        if isNoise && urgency < 65 && importance < 60 {
            quadrant = .lowPrioritySweep
        } else if urgency >= 64 && importance >= 62 {
            quadrant = (focusPreset == .fifteenMinSprint && effort == .deepWork && !msg.isVip && !hasUrgent) ? .schedule : .doNow
        } else if importance >= 58 {
            quadrant = .schedule
        } else if urgency >= 52 || effort == .twoMin || msg.needsReply {
            quadrant = .quickDelegate
        } else {
            quadrant = .lowPrioritySweep
        }

        let reasons = heuristicReasons(msg: msg, quadrant: quadrant, effort: effort, hasUrgent: hasUrgent, hasImportant: hasImportant, isNoise: isNoise, matchedGoal: matchedGoal)
        return EisenhowerMatrixItem(
            messageId: msg.id,
            senderName: msg.from.displayLabel,
            senderAddress: msg.from.address,
            originalSubject: msg.subject,
            translatedSubject: nil,
            detectedLanguage: lang,
            quadrant: quadrant,
            effort: effort,
            urgencyScore: urgency,
            importanceScore: importance,
            reasonZh: reasons.zh,
            reasonEn: reasons.en,
            suggestedReplyStarter: suggestedReplyStarter(for: msg, quadrant: quadrant, lang: lang),
            hasDeadlineSignal: hasUrgent,
            isUnread: !msg.isRead,
            isStarred: msg.isStarred,
            isVip: msg.isVip,
            dateTs: msg.dateTs
        )
    }

    private static func enrichDemoItem(
        for msg: MessageSummary,
        focusPreset: EisenhowerFocusPreset,
        customGoalTokens: [String]
    ) -> EisenhowerMatrixItem {
        var item = scoreMessageHeuristically(msg, focusPreset: focusPreset, customGoalTokens: customGoalTokens)
        let lower = "\(msg.subject) \(msg.snippet)".lowercased()

        if lower.contains("press kit") || lower.contains("q1 launch") {
            item.translatedSubject = item.detectedLanguage == "EN" ? "Q1 发布新闻稿与对外口径终审（今日 18:00 截止）" : item.translatedSubject
            item.reasonZh = "命中今日 Q1 发布窗口硬截止时间，需与公关团队完成双语口径签核。"
            item.reasonEn = "Hits today's 18:00 Q1 launch press-kit sign-off deadline with high external impact."
            item.suggestedReplyStarter = "Confirmed — I've reviewed the bilingual Q1 press kit numbers and approve going live at 18:00."
        } else if lower.contains("api") || lower.contains("webhook") || lower.contains("rate-limit") {
            item.translatedSubject = item.detectedLanguage == "EN" ? "API 限流策略与 Webhook 重试契约评审" : item.translatedSubject
            item.reasonZh = "涉及核心接口稳定性与重试契约，决定客户端上线前联调是否阻塞。"
            item.reasonEn = "Core API rate-limit and webhook retry contract affecting pre-launch stability."
            item.suggestedReplyStarter = "Thanks — let's lock exponential backoff at 3 retries and publish the updated OpenAPI spec today."
        } else if lower.contains("ci - main") || lower.contains("failed") {
            item.translatedSubject = item.detectedLanguage == "EN" ? "主干 CI 构建失败告警（main 分支）" : item.translatedSubject
            item.reasonZh = "主干流水线阻塞信号，花 5–10 分钟定位失败用例即可恢复合并。"
            item.reasonEn = "Main branch CI failure blocking merges; quick triage prevents release slip."
            item.suggestedReplyStarter = "Checking the failing runner logs now and will push a fix or revert within 15 minutes."
        } else if lower.contains("unusual") || lower.contains("security") || lower.contains("paypal") {
            item.translatedSubject = item.detectedLanguage == "EN" ? "PayPal 异常登录安全核验通知" : item.translatedSubject
            item.reasonZh = "账户安全异常提醒，建议立即核实设备与登录地点，2 分钟完成确认。"
            item.reasonEn = "Security alert for unusual sign-in activity; verify session in under 2 minutes."
            item.suggestedReplyStarter = nil
        } else if lower.contains("invoice") || lower.contains("stripe") || lower.contains("receipt") {
            item.translatedSubject = item.detectedLanguage == "EN" ? "Stripe 月度账单与发票核对" : item.translatedSubject
            item.reasonZh = "财务账单留存与核销事项，无需即时回复，可延后或批量对账。"
            item.reasonEn = "Billing invoice for reconciliation; important for records, not urgent right now."
            item.suggestedReplyStarter = nil
        } else if lower.contains("客户端") || lower.contains("视觉") || lower.contains("架构") {
            item.translatedSubject = "Client Visual Polish & Architecture Sign-Off Review"
            item.reasonZh = "核心版本架构与界面终审邮件，需预留深度时间审阅批注。"
            item.reasonEn = "Core client UI & architecture sign-off thread requiring focused review time."
            item.suggestedReplyStarter = "已收到最新视觉定稿清单，我会在下午评审前逐项确认并同步反馈。"
        } else if lower.contains("flight") || lower.contains("hnd") || lower.contains("pvg") {
            item.translatedSubject = "PVG → HND 航班确认单与登机行程"
            item.reasonZh = "出行参考凭证，重要但不急于此刻处理，可延后至出发前夕。"
            item.reasonEn = "Confirmed travel itinerary (PVG → HND); keep handy for trip day without interrupting deep work."
            item.suggestedReplyStarter = nil
        } else if lower.contains("weekly") || lower.contains("craft") || lower.contains("sale") || lower.contains("大促") || lower.contains("7 折") {
            item.translatedSubject = item.detectedLanguage == "EN" ? "行业周刊与软件限时促销简报" : "Tech Digest & Seasonal Software Promo"
            item.reasonZh = "自动化周刊/营销推广邮件，无时效回复要求，可整象限一键归档。"
            item.reasonEn = "Automated newsletter or seasonal promotion with zero reply obligation; safe to archive."
            item.suggestedReplyStarter = nil
        }
        return item
    }

    private static func ensureBalancedDemoQuadrants(_ items: inout [EisenhowerMatrixItem], focusPreset: EisenhowerFocusPreset) {
        guard items.count >= 4 else { return }
        if !items.contains(where: { $0.quadrant == .quickDelegate }) {
            if let idx = items.lastIndex(where: { $0.quadrant == .doNow && !$0.isVip }) ?? items.firstIndex(where: { $0.quadrant == .schedule }) {
                items[idx].quadrant = .quickDelegate
                items[idx].effort = .twoMin
            }
        }
        if !items.contains(where: { $0.quadrant == .schedule }) {
            if let idx = items.lastIndex(where: { $0.quadrant == .doNow }),
               focusPreset == .fifteenMinSprint || items.filter({ $0.quadrant == .doNow }).count > 2 {
                items[idx].quadrant = .schedule
                items[idx].effort = .short
            }
        }
    }

    private static func buildStandaloneDemoFallback(
        focusPreset: EisenhowerFocusPreset,
        customGoal: String,
        nowTs: Int64
    ) -> EisenhowerMatrixSnapshot {
        let items: [EisenhowerMatrixItem] = [
            EisenhowerMatrixItem(
                messageId: "demo-matrix-q1-en", senderName: "Elena Vance (Acme Legal)", senderAddress: "elena.vance@acme-legal.io",
                originalSubject: "URGENT: Enterprise MSA Redlines & Q1 Sign-Off by 17:00",
                translatedSubject: "紧急：企业主服务协议（MSA）红线修订需于今日 17:00 前签核",
                detectedLanguage: "EN", quadrant: focusPreset == .fifteenMinSprint ? .schedule : .doNow,
                effort: .deepWork, urgencyScore: 95, importanceScore: 96,
                reasonZh: "高价值企业合同今日 17:00 截稿签核，直接影响 Q1 营收确认。",
                reasonEn: "High-value enterprise contract sign-off due 17:00 today; impacts Q1 revenue recognition.",
                suggestedReplyStarter: "Hi Elena — reviewing sections 4.2 and 7.1 now and will return signed redlines before 16:00.",
                hasDeadlineSignal: true, isUnread: true, isStarred: true, isVip: true, dateTs: nowTs - 1200
            ),
            EisenhowerMatrixItem(
                messageId: "demo-matrix-q1-ja", senderName: "高橋 健太 (Tokyo Ops)", senderAddress: "takahashi@tokyo-partner.jp",
                originalSubject: "【至急】決済Webhookタイムアウト障害の一次確認のお願い",
                translatedSubject: "【紧急】支付 Webhook 超时故障初步排查确认请求",
                detectedLanguage: "JA", quadrant: .doNow,
                effort: .short, urgencyScore: 92, importanceScore: 89,
                reasonZh: "日本区支付回调超时告警，需 10 分钟内给出一线排查结论。",
                reasonEn: "Tokyo payment webhook timeout incident requiring an initial engineering response within 10 min.",
                suggestedReplyStarter: "高橋様、ご連絡ありがとうございます。現在Webhookのリトライログを確認しており、15分以内に一次報告をお送りします。",
                hasDeadlineSignal: true, isUnread: true, isStarred: false, isVip: true, dateTs: nowTs - 2400
            ),
            EisenhowerMatrixItem(
                messageId: "demo-matrix-q2-de", senderName: "Lukas Weber (Munich Finance)", senderAddress: "l.weber@munich-finanz.de",
                originalSubject: "Re: Q2 Budgetplanung & Cloud-Infrastruktur Forecast",
                translatedSubject: "回复：Q2 预算规划与云基础设施成本预测",
                detectedLanguage: "DE", quadrant: .schedule,
                effort: .deepWork, urgencyScore: 48, importanceScore: 84,
                reasonZh: "下季度云成本战略预算评审，重要但无需打断当前冲刺，建议延后至明早深度处理。",
                reasonEn: "Strategic Q2 cloud budget forecast; high importance, safe to snooze to tomorrow morning.",
                suggestedReplyStarter: "Hallo Lukas, danke für die Aufstellung. Ich prüfe die Zahlen morgen früh um 9 Uhr im Detail.",
                hasDeadlineSignal: false, isUnread: true, isStarred: false, isVip: false, dateTs: nowTs - 7200
            ),
            EisenhowerMatrixItem(
                messageId: "demo-matrix-q3-zh", senderName: "林若汐 (Design Lead)", senderAddress: "ruoxi.lin@plume.local",
                originalSubject: "确认：周四下午 3 点设计评审会议室是否改到 A-402？",
                translatedSubject: "Confirm: Move Thursday 3 PM Design Review to Room A-402?",
                detectedLanguage: "ZH", quadrant: .quickDelegate,
                effort: .twoMin, urgencyScore: 71, importanceScore: 52,
                reasonZh: "会议室变更 1 句话即可确认，花不到 2 分钟就能彻底清零。",
                reasonEn: "Simple room confirmation taking under 2 minutes to resolve and clear.",
                suggestedReplyStarter: "收到，A-402 没问题，日历我已同步确认。",
                hasDeadlineSignal: false, isUnread: true, isStarred: false, isVip: false, dateTs: nowTs - 3600
            ),
            EisenhowerMatrixItem(
                messageId: "demo-matrix-q4-en", senderName: "Interface Craft Weekly", senderAddress: "digest@interfacecraft.dev",
                originalSubject: "Issue #142: Micro-interactions, glassmorphism & spring physics",
                translatedSubject: "第 142 期：微交互、玻璃拟态与弹簧物理动效精选",
                detectedLanguage: "EN", quadrant: .lowPrioritySweep,
                effort: .noReply, urgencyScore: 14, importanceScore: 22,
                reasonZh: "订阅技术周刊，无任何回复要求，适合整象限一键归档。",
                reasonEn: "Weekly design newsletter with zero reply obligation; safe to archive in bulk.",
                suggestedReplyStarter: nil,
                hasDeadlineSignal: false, isUnread: false, isStarred: false, isVip: false, dateTs: nowTs - 18000
            ),
        ]
        let summary = buildExecutiveSummary(items: items, focusPreset: focusPreset, customGoal: customGoal, usedLiveAi: true)
        return EisenhowerMatrixSnapshot(
            items: items, focusPreset: focusPreset,
            focusGoal: customGoal.trimmingCharacters(in: .whitespacesAndNewlines),
            executiveSummaryZh: summary.zh, executiveSummaryEn: summary.en,
            usedLiveAi: true, isDemoPreview: true, generatedAtTs: nowTs
        )
    }

    private static func heuristicReasons(
        msg: MessageSummary,
        quadrant: EisenhowerQuadrant,
        effort: EisenhowerEffortBucket,
        hasUrgent: Bool,
        hasImportant: Bool,
        isNoise: Bool,
        matchedGoal: Bool
    ) -> (zh: String, en: String) {
        if matchedGoal {
            return (
                "高度契合你设定的今日焦点目标，已自动提权至 \(quadrant.codeLabel)（预计 \(effort.estimatedMinutes) 分钟）。",
                "Matches your custom focus goal and prioritized into \(quadrant.codeLabel) (~\(effort.estimatedMinutes)m)."
            )
        }
        switch quadrant {
        case .doNow:
            if msg.isVip || hasImportant {
                return ("来自核心联系人或含关键业务截止信号，建议立即处理。", "From a VIP/key thread with urgent deadline or blocker signals; act now.")
            }
            return (
                hasUrgent ? "命中紧急时效关键词且处于未读状态，需优先响应。" : "紧要度评分最高，建议优先完成。",
                hasUrgent ? "Contains urgent timing cues while unread; handle immediately." : "Top urgency & importance score; prioritize now."
            )
        case .schedule:
            return ("高价值重要往来但非即刻阻塞，适合延后到明早或专注时段深读处理。", "High-importance thread without immediate fire; ideal to schedule or snooze to morning.")
        case .quickDelegate:
            return ("轻量确认或短回复事项，约 \(effort.estimatedMinutes) 分钟即可快速清零。", "Lightweight confirmation or quick reply that clears in ~\(effort.estimatedMinutes) min.")
        case .lowPrioritySweep:
            return (
                isNoise ? "订阅简报或促销推广噪音，可整象限一键归档。" : "低紧要度通知类邮件，安全归档即可保持收件箱清爽。",
                isNoise ? "Newsletter or promotional traffic with no reply needed; bulk-archive safely." : "Low-urgency notification; archive to keep inbox clear."
            )
        }
    }

    private static func suggestedReplyStarter(for msg: MessageSummary, quadrant: EisenhowerQuadrant, lang: String) -> String? {
        guard quadrant != .lowPrioritySweep, msg.category != .promotions, msg.category != .newsletters else { return nil }
        let firstName = msg.from.displayLabel.split(separator: " ").first.map(String.init) ?? msg.from.displayLabel
        switch lang {
        case "JA": return "\(firstName)様、ご連絡ありがとうございます。内容を確認のうえ、本日中にご返信いたします。"
        case "DE": return "Hallo \(firstName), vielen Dank für Ihre Nachricht. Ich schaue mir die Details direkt an und melde mich kurzfristig."
        case "FR": return "Bonjour \(firstName), merci pour votre message. Je vérifie cela et reviens vers vous rapidement."
        case "ZH": return "\(firstName) 你好，邮件已收到，我正在确认细节，稍后同步最终结论。"
        default:
            return quadrant == .quickDelegate
                ? "Hi \(firstName) — confirmed on my end, thanks for flagging!"
                : "Hi \(firstName), thanks for sending this over — reviewing now and will follow up shortly."
        }
    }

    private static func buildExecutiveSummary(
        items: [EisenhowerMatrixItem],
        focusPreset: EisenhowerFocusPreset,
        customGoal: String,
        usedLiveAi: Bool
    ) -> (zh: String, en: String) {
        let q1 = items.filter { $0.quadrant == .doNow }
        let q2 = items.filter { $0.quadrant == .schedule }
        let q3 = items.filter { $0.quadrant == .quickDelegate }
        let q4 = items.filter { $0.quadrant == .lowPrioritySweep }
        let q1q3Mins = (q1 + q3).reduce(0) { $0 + $1.effort.estimatedMinutes }
        let trimmedGoal = customGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        let goalZh = trimmedGoal.isEmpty ? "「\(focusPreset.localizedTitle(localeCode: "zh-Hans"))」" : "「\(trimmedGoal)」"
        let goalEn = trimmedGoal.isEmpty ? "\"\(focusPreset.localizedTitle(localeCode: "en"))\"" : "\"\(trimmedGoal)\""
        let modeZh = usedLiveAi ? "AI 跨语种矩阵" : "即时初排矩阵"
        let modeEn = usedLiveAi ? "AI Bilingual Matrix" : "Instant Matrix"

        let zh = "\(modeZh)已围绕\(goalZh)分拣 \(items.count) 封邮件：Q1 立即处理 \(q1.count) 封 + Q3 速回 \(q3.count) 封（合计约 \(q1q3Mins) 分钟可清零关键项），Q2 建议延后 \(q2.count) 封，Q4 可一键归档 \(q4.count) 封。"
        let en = "\(modeEn) triaged \(items.count) emails around \(goalEn): \(q1.count) Q1 Do Now + \(q3.count) Q3 Quick Replies (~\(q1q3Mins) min to clear urgent items), \(q2.count) Q2 Schedule, and \(q4.count) Q4 ready to sweep."
        return (zh, en)
    }

    private static func tokenizeGoal(_ goal: String) -> [String] {
        let trimmed = goal.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return [] }
        return trimmed
            .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }
    }

    private static func containsAny(_ haystack: String, _ keywords: [String]) -> Bool {
        keywords.contains { haystack.contains($0) }
    }

    private static func nonEmpty(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func extractOutermostJSON(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else { return nil }
        return String(text[start...end])
    }
}
