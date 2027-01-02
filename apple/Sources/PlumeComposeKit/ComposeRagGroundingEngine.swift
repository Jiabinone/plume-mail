import Foundation
import NaturalLanguage
import PlumeModels

/// Pure, deterministic engine for Compose Cross-Inbox Bilingual RAG Grounding:
/// query chip derivation, cross-source evidence ranking & deduplication, reference quote formatting,
/// consistency audit / grounded draft prompt building, output parsing, and `--demo` fixtures.
public enum ComposeRagGroundingEngine: Sendable {
    public static let maxPinnedEvidenceCount: Int = 5

    // MARK: - Query Derivation

    /// Derives 3–4 one-click cross-language search chips from the current compose draft.
    public static func deriveQueryChips(
        from draft: ComposeRagDraftSnapshot,
        localeCode: String
    ) -> [ComposeRagQueryChip] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        var chips: [ComposeRagQueryChip] = []

        if let recipient = primaryRecipientInfo(from: draft) {
            let query = recipient.domain.isEmpty ? recipient.address : "\(recipient.shortLabel) \(recipient.domain)"
            chips.append(ComposeRagQueryChip(
                id: "recipient",
                label: ComposeRagGroundingL10n.format("rag.chip.recipient_fmt", localeCode: localeCode, recipient.shortLabel),
                query: query.trimmingCharacters(in: .whitespacesAndNewlines),
                systemImage: "person.2.wave.2"
            ))
        }

        let cleanedSubject = stripSubjectPrefixes(draft.subject)
        if !cleanedSubject.isEmpty {
            chips.append(ComposeRagQueryChip(
                id: "topic",
                label: ComposeRagGroundingL10n.format("rag.chip.topic_fmt", localeCode: localeCode, String(cleanedSubject.prefix(24))),
                query: cleanedSubject,
                systemImage: "text.magnifyingglass"
            ))
        }

        chips.append(ComposeRagQueryChip(
            id: "pricing",
            label: ComposeRagGroundingL10n.string("rag.chip.pricing", localeCode: localeCode),
            query: isZh ? "报价 金额 发票 USD JPY 折扣" : "quote pricing invoice USD JPY discount",
            systemImage: "dollarsign.circle"
        ))

        chips.append(ComposeRagQueryChip(
            id: "deadlines",
            label: ComposeRagGroundingL10n.string("rag.chip.deadlines", localeCode: localeCode),
            query: isZh ? "交付 截止 日期 里程碑 SLA UAT" : "delivery deadline milestone SLA UAT schedule",
            systemImage: "calendar.badge.clock"
        ))

        if chips.count < 3 {
            chips.insert(ComposeRagQueryChip(
                id: "recent",
                label: ComposeRagGroundingL10n.string("rag.chip.recent", localeCode: localeCode),
                query: isZh ? "确认 承诺 报价 交付" : "confirm commitment quote delivery",
                systemImage: "clock.arrow.circlepath"
            ), at: 0)
        }
        return Array(chips.prefix(4))
    }

    /// Computes the best initial search query to execute automatically when opening the studio.
    public static func defaultSearchQuery(from draft: ComposeRagDraftSnapshot, localeCode: String) -> String {
        let cleanedSubject = stripSubjectPrefixes(draft.subject)
        if let recipient = primaryRecipientInfo(from: draft), !cleanedSubject.isEmpty {
            return "\(recipient.shortLabel) \(cleanedSubject)"
        }
        if !cleanedSubject.isEmpty { return cleanedSubject }
        if let recipient = primaryRecipientInfo(from: draft) { return recipient.address }
        let bodyKeywords = extractTopKeywords(from: draft.body, limit: 4)
        if !bodyKeywords.isEmpty { return bodyKeywords.joined(separator: " ") }
        return deriveQueryChips(from: draft, localeCode: localeCode).first?.query
            ?? (AppLanguage.from(code: localeCode) == .zhHans ? "报价 交付 承诺" : "quote delivery commitment")
    }

    public static func primaryRecipientAddress(from draft: ComposeRagDraftSnapshot) -> String? {
        primaryRecipientInfo(from: draft)?.address
    }

    // MARK: - Evidence Merging, Deduplication & Ranking

    /// Merges citations from `ai.ask_inbox` with hits from `messages.search`, deduplicating by
    /// `messageId` and ranking by recipient match, fact density, semantic hit, and recency.
    public static func mergeAndRankEvidence(
        askCitations: [InboxCitation],
        searchHits: [MessageSummary],
        draft: ComposeRagDraftSnapshot,
        existingPinnedIds: Set<String>,
        localeCode: String = "en"
    ) -> [ComposeRagEvidenceItem] {
        struct Candidate {
            var messageId: String
            var senderName: String
            var senderAddress: String
            var subject: String
            var dateTs: Int64
            var excerpt: String
            var fromSemanticAsk: Bool
        }

        var map: [String: Candidate] = [:]
        for citation in askCitations {
            let id = citation.messageId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else { continue }
            map[id] = Candidate(
                messageId: id, senderName: citation.senderName, senderAddress: "",
                subject: citation.subject, dateTs: citation.dateTs,
                excerpt: citation.snippet, fromSemanticAsk: true
            )
        }

        for hit in searchHits {
            let id = hit.id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !id.isEmpty else { continue }
            if var existing = map[id] {
                if existing.senderAddress.isEmpty { existing.senderAddress = hit.from.address }
                if existing.senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    existing.senderName = hit.from.displayLabel
                }
                if existing.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    existing.subject = hit.subject
                }
                if existing.dateTs <= 0 { existing.dateTs = hit.dateTs }
                if hit.snippet.count > existing.excerpt.count { existing.excerpt = hit.snippet }
                map[id] = existing
            } else {
                map[id] = Candidate(
                    messageId: id, senderName: hit.from.displayLabel, senderAddress: hit.from.address,
                    subject: hit.subject, dateTs: hit.dateTs,
                    excerpt: hit.snippet, fromSemanticAsk: false
                )
            }
        }

        let recipients = AccountOnboardingHelper.parseRecipientAddresses("\(draft.to), \(draft.cc)")
        let recipientAddresses = Set(recipients.map { $0.address.lowercased() })
        let recipientDomains = Set(recipients.compactMap { extractDomain(from: $0.address) })
        let subjectTokens = Set(extractTopKeywords(from: stripSubjectPrefixes(draft.subject), limit: 6))
        let nowTs = Int64(Date().timeIntervalSince1970)

        let scored: [(item: ComposeRagEvidenceItem, score: Int)] = map.values.map { cand in
            var score = 0
            var reasonKey = "rag.evidence.reason_recent"

            let addrLower = cand.senderAddress.lowercased()
            let senderDomain = extractDomain(from: addrLower)
            let nameLower = cand.senderName.lowercased()
            let recipientMatched = (!addrLower.isEmpty && recipientAddresses.contains(addrLower))
                || (senderDomain != nil && recipientDomains.contains(senderDomain!))
                || recipients.contains { rec in
                    let n = (rec.name ?? "").lowercased()
                    return !n.isEmpty && nameLower.contains(n)
                }

            if recipientMatched {
                score += recipientAddresses.contains(addrLower) ? 52 : 34
                reasonKey = "rag.evidence.reason_recipient"
            }

            let combinedText = "\(cand.subject) \(cand.excerpt)"
            let factDensity = computeFactDensityScore(in: combinedText)
            if factDensity > 0 {
                score += factDensity
                if !recipientMatched { reasonKey = "rag.evidence.reason_facts" }
            }

            if cand.fromSemanticAsk {
                score += 22
                if !recipientMatched && factDensity == 0 { reasonKey = "rag.evidence.reason_semantic" }
            }

            if !subjectTokens.isEmpty {
                let overlap = subjectTokens.intersection(Set(extractTopKeywords(from: cand.subject, limit: 8))).count
                if overlap > 0 {
                    score += overlap * 10
                    if !recipientMatched && factDensity == 0 && !cand.fromSemanticAsk {
                        reasonKey = "rag.evidence.reason_subject"
                    }
                }
            }

            let ageDays = max(0, Int((nowTs - cand.dateTs) / 86_400))
            if ageDays <= 14 { score += 14 } else if ageDays <= 60 { score += 8 } else if ageDays <= 180 { score += 3 }

            let isPinned = existingPinnedIds.contains(cand.messageId)
            if isPinned { score += 100 }

            let item = ComposeRagEvidenceItem(
                messageId: cand.messageId,
                senderName: cand.senderName,
                senderAddress: cand.senderAddress,
                subject: cand.subject,
                dateTs: cand.dateTs,
                excerpt: cand.excerpt.trimmingCharacters(in: .whitespacesAndNewlines),
                detectedLanguage: detectLanguageCode(for: combinedText),
                relevanceReason: ComposeRagGroundingL10n.string(reasonKey, localeCode: localeCode),
                isPinned: isPinned
            )
            return (item, score)
        }

        var ordered = scored.sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score > rhs.score }
            if lhs.item.dateTs != rhs.item.dateTs { return lhs.item.dateTs > rhs.item.dateTs }
            return lhs.item.messageId < rhs.item.messageId
        }.map(\.item)

        if existingPinnedIds.isEmpty && !ordered.isEmpty {
            for idx in 0..<min(2, ordered.count) { ordered[idx].isPinned = true }
        }
        return Array(ordered.prefix(12))
    }

    // MARK: - Reference Quote Formatting

    public static func formatReferenceQuote(
        for item: ComposeRagEvidenceItem,
        includeTranslation: Bool,
        localeCode: String
    ) -> String {
        let header = ComposeRagGroundingL10n.format(
            "rag.quote.header_fmt",
            localeCode: localeCode,
            item.formattedDate.isEmpty ? "—" : item.formattedDate,
            item.displaySender,
            item.subject.isEmpty ? "Email" : item.subject
        )
        let quoteLines = item.excerpt
            .replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { "> \($0)" }
            .joined(separator: "\n")

        var result = "> \(header)\n\(quoteLines)"
        if includeTranslation,
           let translated = item.translatedExcerpt?.trimmingCharacters(in: .whitespacesAndNewlines),
           !translated.isEmpty {
            let prefix = ComposeRagGroundingL10n.string("rag.quote.translation_prefix", localeCode: localeCode)
            let translatedLines = translated
                .replacingOccurrences(of: "\r\n", with: "\n")
                .split(separator: "\n", omittingEmptySubsequences: false)
                .enumerated()
                .map { idx, line in idx == 0 ? "> \(prefix)\(line)" : "> \(line)" }
                .joined(separator: "\n")
            result += "\n>\n\(translatedLines)"
        }
        return result
    }

    // MARK: - Prompt Builders

    public static func buildConsistencyAuditPrompts(
        draft: ComposeRagDraftSnapshot,
        pinnedEvidence: [ComposeRagEvidenceItem],
        uiLocaleCode: String
    ) -> (system: String, prompt: String) {
        let responseLang = AppLanguage.from(code: uiLocaleCode) == .zhHans
            ? "Simplified Chinese (简体中文)" : "English"

        let system = """
        You are Plume Mail's Cross-Inbox Prior-Commitment Consistency Auditor.
        Compare the user's outgoing email draft against the pinned historical emails (English, Japanese, Chinese, or other languages).
        Never invent facts outside the draft and pinned evidence. Always cite exact dates, senders, and message IDs.
        Write your analysis in \(responseLang), keeping suggested replacement sentences in the same language as the outgoing draft.
        Use exactly these three Markdown sections:
        ### 1. Conflicts & Discrepancies
        ### 2. Unaddressed Prior Commitments
        ### 3. Suggested Correction
        In section 3, provide one concise, ready-to-paste corrected paragraph inside a fenced ```text block.
        """

        let prompt = """
        [CURRENT OUTGOING DRAFT]
        To: \(draft.to.isEmpty ? "(unspecified)" : draft.to)
        CC: \(draft.cc.isEmpty ? "(none)" : draft.cc)
        Subject: \(draft.subject.isEmpty ? "(no subject)" : draft.subject)
        Body:
        \(draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(empty draft)" : draft.body)

        [PINNED HISTORICAL EVIDENCE (\(pinnedEvidence.count) emails)]
        \(formatEvidenceForPrompt(pinnedEvidence))

        Audit every price, currency, discount, date, deadline, invoice number, SLA metric, and promised follow-up.
        """
        return (system, prompt)
    }

    public static func buildGroundedDraftPrompts(
        draft: ComposeRagDraftSnapshot,
        pinnedEvidence: [ComposeRagEvidenceItem],
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeRagDraftTone,
        intent: ComposeRagDraftIntent,
        customNote: String,
        includeBackTranslation: Bool,
        uiLocaleCode: String
    ) -> (system: String, prompt: String) {
        let nativeLangName = AppLanguage.from(code: uiLocaleCode) == .zhHans
            ? "Simplified Chinese (简体中文)" : "English"
        let backSection = includeBackTranslation
            ? "\nBACK_TRANSLATION:\n<faithful verification in \(nativeLangName)>" : ""

        let system = """
        You are Plume Mail's Cross-Inbox Bilingual Citation Co-Writer.
        Draft one idiomatic email paragraph (or 2 short paragraphs) in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) grounded in the pinned historical emails.
        Tone: \(tone.promptDirective)
        Intent: \(intent.promptDirective)
        Preserve every verified figure, currency, date, invoice number, and SLA term accurately. Never fabricate facts.
        Output strictly using these plain markers:
        TARGET_DRAFT:
        <ready-to-send paragraph in \(targetLanguage.nativeName)>\(backSection)
        CITED_IDS:
        <comma-separated message_ids referenced>
        """

        let trimmedNote = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = """
        [CURRENT DRAFT CONTEXT]
        To: \(draft.to.isEmpty ? "(unspecified)" : draft.to)
        Subject: \(draft.subject.isEmpty ? "(no subject)" : draft.subject)
        Current Body:
        \(draft.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(empty draft)" : draft.body)

        [USER EXTRA INSTRUCTION]
        \(trimmedNote.isEmpty ? "(none)" : trimmedNote)

        [PINNED HISTORICAL EVIDENCE (\(pinnedEvidence.count) emails)]
        \(formatEvidenceForPrompt(pinnedEvidence))
        """
        return (system, prompt)
    }

    // MARK: - Output Parsers & Language Resolution

    public static func parseGroundedDraftOutput(_ raw: String) -> ComposeRagExtractedDraft {
        let cleaned = stripOuterCodeFences(raw)
        guard !cleaned.isEmpty else { return ComposeRagExtractedDraft(targetParagraph: "") }

        let targetRange = cleaned.range(of: "TARGET_DRAFT:", options: [.caseInsensitive])
        let backRange = cleaned.range(of: "BACK_TRANSLATION:", options: [.caseInsensitive])
        let citedRange = cleaned.range(of: "CITED_IDS:", options: [.caseInsensitive])

        var targetText = ""
        var backText = ""
        var citedIds: [String] = []

        if let tRange = targetRange {
            let end = minIndex(backRange?.lowerBound, citedRange?.lowerBound) ?? cleaned.endIndex
            if tRange.upperBound <= end {
                targetText = String(cleaned[tRange.upperBound..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        } else if backRange == nil && citedRange == nil {
            targetText = cleaned
        }

        if let bRange = backRange {
            let end = citedRange?.lowerBound ?? cleaned.endIndex
            if bRange.upperBound <= end {
                backText = String(cleaned[bRange.upperBound..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if let cRange = citedRange {
            let rawIds = String(cleaned[cRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            citedIds = rawIds
                .replacingOccurrences(of: "\n", with: ",")
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "[]`-"))) }
                .filter { !$0.isEmpty }
        }
        return ComposeRagExtractedDraft(targetParagraph: targetText, backTranslation: backText, citedMessageIds: citedIds)
    }

    public static func extractAuditCorrectionSnippet(from auditMarkdown: String) -> String? {
        let trimmed = auditMarkdown.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let openFence = trimmed.range(of: "```") {
            let afterOpen = trimmed[openFence.upperBound...]
            if let nl = afterOpen.firstIndex(of: "\n") {
                let start = afterOpen.index(after: nl)
                if let closeFence = trimmed[start...].range(of: "```") {
                    let snippet = String(trimmed[start..<closeFence.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !snippet.isEmpty { return snippet }
                }
            }
        }
        return trimmed
    }

    public static func resolveDefaultTargetLanguage(
        draft: ComposeRagDraftSnapshot,
        localeCode: String
    ) -> TranslationTargetLanguage {
        if let suggested = draft.suggestedTargetLanguage { return suggested }
        if let domain = primaryRecipientInfo(from: draft)?.domain.lowercased() {
            if domain.hasSuffix(".jp") { return .ja }
            if domain.hasSuffix(".kr") { return .ko }
            if domain.hasSuffix(".fr") { return .fr }
            if domain.hasSuffix(".de") { return .de }
            if domain.hasSuffix(".es") { return .es }
            if domain.hasSuffix(".cn") { return .zhHans }
        }
        let sample = "\(draft.subject) \(draft.body)".trimmingCharacters(in: .whitespacesAndNewlines)
        if !sample.isEmpty {
            let detected = detectLanguageCode(for: sample)
            if detected == "ja" { return .ja }
            if detected == "en" { return .en }
        }
        return AppLanguage.from(code: localeCode) == .zhHans ? .en : .zhHans
    }

    // MARK: - Demo Fixtures (`--demo` mode)

    public static func demoEvidenceItems(
        for draft: ComposeRagDraftSnapshot,
        localeCode: String
    ) -> [ComposeRagEvidenceItem] {
        let now = Int64(Date().timeIntervalSince1970)
        let day: Int64 = 86_400
        let items: [ComposeRagEvidenceItem] = [
            ComposeRagEvidenceItem(
                messageId: "demo-rag-jp-quote-01", senderName: "Kenji Takahashi",
                senderAddress: "kenji.takahashi@kuroda-sys.jp",
                subject: "Re: Q1 Enterprise Licensing Quote & UAT Schedule",
                dateTs: now - 15 * day,
                excerpt: "ご提示いただいた年間ライセンス見積 $11,500（複数年10%割引適用後）にて社内稟議を通しました。東京リージョンUAT環境は1月15日までに凍結（Freeze）いただければ幸いです。",
                detectedLanguage: "ja",
                relevanceReason: ComposeRagGroundingL10n.string("rag.evidence.reason_recipient", localeCode: localeCode),
                isPinned: true
            ),
            ComposeRagEvidenceItem(
                messageId: "demo-rag-en-sla-02", senderName: "Kenji Takahashi",
                senderAddress: "kenji.takahashi@kuroda-sys.jp",
                subject: "SOC2 Addendum & 99.95% SLA Confirmation",
                dateTs: now - 11 * day,
                excerpt: "Before issuing PO-2027-019, our procurement team needs written confirmation of the 99.95% uptime SLA, 4-hour P1 response window, and the signed SOC2 Type II addendum.",
                detectedLanguage: "en",
                relevanceReason: ComposeRagGroundingL10n.string("rag.evidence.reason_facts", localeCode: localeCode),
                isPinned: true
            ),
            ComposeRagEvidenceItem(
                messageId: "demo-rag-zh-delivery-03", senderName: "Wang Wei",
                senderAddress: "wei.wang@plume-corp.com",
                subject: "内部对齐：Kuroda Systems 东京节点上线与底价审批",
                dateTs: now - 7 * day,
                excerpt: "技术团队已确认 SSO 与东京节点部署可在 1 月 12 日前就绪（提前 UAT 冻结 3 天）；财务已批准 $11,500 优惠底价及 Net-30 账期，请对外报价保持口径一致。",
                detectedLanguage: "zh",
                relevanceReason: ComposeRagGroundingL10n.string("rag.evidence.reason_facts", localeCode: localeCode),
                isPinned: false
            ),
            ComposeRagEvidenceItem(
                messageId: "demo-rag-en-invoice-04", senderName: "Sarah Lin",
                senderAddress: "sarah.lin@plume-corp.com",
                subject: "Invoice #INV-2026-8841 & Wire Fee Waiver",
                dateTs: now - 5 * day,
                excerpt: "Confirmed Net-30 billing terms for Kuroda Systems under reference #INV-2026-8841, with international wire settlement fees waived for both USD and JPY transfers.",
                detectedLanguage: "en",
                relevanceReason: ComposeRagGroundingL10n.string("rag.evidence.reason_recent", localeCode: localeCode),
                isPinned: false
            ),
        ]
        let hint = "\(draft.to) \(draft.subject) \(draft.body)".lowercased()
        if hint.contains("sarah") || hint.contains("invoice") || hint.contains("inv-") {
            return items.sorted { lhs, _ in lhs.messageId == "demo-rag-en-invoice-04" }
        }
        return items
    }

    public static func demoSampleDraft(localeCode: String) -> ComposeRagDraftSnapshot {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let body = isZh
            ? "Kenji 您好，\n\n感谢您的推进。本次 Q1 企业版年度授权费用为 $12,000，我们预计可在 1 月 20 日完成东京节点 UAT 冻结。请您确认后尽快安排 PO，谢谢！"
            : "Hi Kenji,\n\nThanks for moving this forward. We can finalize the Q1 enterprise annual license at $12,000, and our engineering team expects to complete the Tokyo UAT freeze by January 20. Please go ahead and issue the PO at your earliest convenience."
        return ComposeRagDraftSnapshot(
            to: "Kenji Takahashi <kenji.takahashi@kuroda-sys.jp>",
            cc: "wei.wang@plume-corp.com",
            subject: "Re: Q1 Enterprise Licensing Quote & UAT Schedule",
            body: body,
            suggestedTargetLanguage: isZh ? .ja : .en
        )
    }

    public static func demoTranslatedExcerpt(for item: ComposeRagEvidenceItem, targetLocaleCode: String) -> String {
        let isZh = AppLanguage.from(code: targetLocaleCode) == .zhHans
        switch item.messageId {
        case "demo-rag-jp-quote-01":
            return isZh
                ? "我方已按贵司提出的年度授权报价 $11,500（含多年 10% 折扣）通过内部审批。希望东京区域 UAT 环境能在 1 月 15 日前完成冻结（Freeze）。"
                : "We completed internal approval based on your annual license quote of $11,500 (after the 10% multi-year discount). Please freeze the Tokyo UAT environment by January 15."
        case "demo-rag-en-sla-02":
            return isZh
                ? "在签发 PO-2027-019 前，我方采购团队需要贵司书面确认 99.95% 可用性 SLA、4 小时 P1 响应时效以及已签署的 SOC2 Type II 补充协议。"
                : "Before issuing PO-2027-019, procurement requires written confirmation of the 99.95% uptime SLA, 4-hour P1 response window, and signed SOC2 Type II addendum."
        case "demo-rag-zh-delivery-03":
            return isZh
                ? "【中文原文已核验】技术团队确认 1 月 12 日前可就绪 SSO 与东京节点（提前 3 天），财务已批准 $11,500 底价及 Net-30 账期。"
                : "Engineering confirmed SSO and Tokyo deployment will be ready by Jan 12 (3 days before UAT freeze); finance approved the $11,500 floor price and Net-30 terms."
        case "demo-rag-en-invoice-04":
            return isZh
                ? "已确认 Kuroda Systems 在发票号 #INV-2026-8841 下的 Net-30 付款条款，美元及日元跨境电汇手续费均予免除。"
                : "Confirmed Net-30 terms for Kuroda Systems under #INV-2026-8841, waiving wire settlement fees for both USD and JPY transfers."
        default:
            return isZh ? "【演示译文】\(item.excerpt)" : "[Demo Translation] \(item.excerpt)"
        }
    }

    public static func demoAuditReasoningSteps(localeCode: String) -> [String] {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return [
                "1. 解析当前写信草稿：识别收件人 kenji.takahashi@kuroda-sys.jp，提取草稿金额 $12,000 与日期 1 月 20 日。",
                "2. 交叉核验日文邮件（demo-rag-jp-quote-01）：客户已按 $11,500（10% 折扣）过审，并约定 1 月 15 日 UAT 冻结。",
                "3. 交叉核验英文 SLA 邮件（demo-rag-en-sla-02）：发现草稿漏提 99.95% SLA、4h P1 响应及 SOC2 Type II 附页。",
                "4. 汇总冲突清单并生成可直接追加的修正建议句..."
            ]
        }
        return [
            "1. Parsing draft for kenji.takahashi@kuroda-sys.jp: extracted $12,000 quote and Jan 20 UAT date.",
            "2. Cross-checking Japanese thread (demo-rag-jp-quote-01): approved at $11,500 with Jan 15 UAT freeze.",
            "3. Cross-checking English SLA email (demo-rag-en-sla-02): missing 99.95% SLA, 4h P1 response, and SOC2 addendum.",
            "4. Structuring discrepancy report and one-click correction snippet..."
        ]
    }

    public static func demoConsistencyAuditText(
        draft: ComposeRagDraftSnapshot,
        pinnedEvidence: [ComposeRagEvidenceItem],
        localeCode: String
    ) -> String {
        let count = pinnedEvidence.count
        if AppLanguage.from(code: localeCode) == .zhHans {
            return """
            ### 1. 数值与日期冲突（已比对 \(count) 条固定证据）
            - **报价金额冲突**：Kenji Takahashi 在 **2026-12-18** 的日文邮件（`demo-rag-jp-quote-01`）中已按 **$11,500（含 10% 多年折扣）**过审，财务亦确认底价 **$11,500**；若草稿报 `$12,000` 将导致采购驳回。
            - **UAT 冻结日期冲突**：历史约定为 **1 月 15 日前**冻结东京 UAT（工程确认 1 月 12 日就绪），草稿写 `1 月 20 日` 晚于节点 5 天。

            ### 2. 遗漏未回应的历史承诺
            - 尚未书面确认 **PO-2027-019** 前置项：**99.95% 可用性 SLA**、**4 小时 P1 响应**、随信附上已签署 **SOC2 Type II 补充协议**（`demo-rag-en-sla-02`），以及 **Net-30 / 免电汇费**（`#INV-2026-8841`）。

            ### 3. 建议修正句
            ```text
            依据我们 12 月 18 日确认的报价，本次 Q1 企业版年度授权仍维持 $11,500（含 10% 多年折扣）与 Net-30 账期；东京节点 UAT 环境将于 1 月 12 日就绪，确保在 1 月 15 日前完成冻结。同时确认提供 99.95% 可用性 SLA、4 小时 P1 响应保障，并附上已签署的 SOC2 Type II 补充协议供贵司签发 PO-2027-019。
            ```
            """
        }
        return """
        ### 1. Conflicts & Discrepancies (Audited against \(count) pinned emails)
        - **Pricing Mismatch**: Your draft diverges from the **$11,500** discounted annual quote already approved by Kenji Takahashi on **2026-12-18** (`demo-rag-jp-quote-01`) and cleared by finance (`demo-rag-zh-delivery-03`). Quoting `$12,000` risks reopening procurement review.
        - **Milestone Date Drift**: Historical emails commit to a **January 15** Tokyo UAT freeze (engineering ready Jan 12), whereas `January 20` slips 5 days past the agreed cutoff.

        ### 2. Unaddressed Prior Commitments
        - Missing written confirmation required before **PO-2027-019** (`demo-rag-en-sla-02`): **99.95% uptime SLA**, **4-hour P1 response**, signed **SOC2 Type II addendum**, and **Net-30 wire-fee waiver** (`#INV-2026-8841`).

        ### 3. Suggested Correction
        ```text
        Per our December 18 confirmation, we are honoring the $11,500 annual enterprise quote (including the 10% multi-year discount) on Net-30 terms, and our Tokyo UAT environment will be ready by January 12 ahead of the January 15 freeze. We also confirm our 99.95% uptime SLA with a 4-hour P1 response window and have attached the signed SOC2 Type II addendum so your team can release PO-2027-019.
        ```
        """
    }

    public static func demoDraftReasoningSteps(targetLanguage: TranslationTargetLanguage, localeCode: String) -> [String] {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return [
                "1. 抽取已固定证据核心事实：$11,500（10% 折扣）、1 月 15 日 UAT 冻结、99.95% SLA、4h P1、SOC2 Type II、PO-2027-019。",
                "2. 对齐目标语言（\(targetLanguage.nativeName)）与商务礼仪，注入 SQLite 锁定术语。",
                "3. 生成可溯源目标语段落与母语回译核验..."
            ]
        }
        return [
            "1. Grounding verified facts: $11,500 (10% discount), Jan 15 UAT freeze, 99.95% SLA, 4h P1, SOC2 Type II, PO-2027-019.",
            "2. Calibrating register for \(targetLanguage.nativeName) with active SQLite glossary locks.",
            "3. Streaming cited draft paragraph and native back-translation check..."
        ]
    }

    public static func demoGroundedDraftText(
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeRagDraftTone,
        intent: ComposeRagDraftIntent,
        customNote: String,
        includeBackTranslation: Bool,
        pinnedEvidence: [ComposeRagEvidenceItem],
        localeCode: String
    ) -> String {
        let cited = pinnedEvidence.map(\.messageId).joined(separator: ", ")
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let noteTag = customNote.trimmingCharacters(in: .whitespacesAndNewlines)

        let target: String
        switch targetLanguage {
        case .ja:
            target = "12月18日付メールにてご承認いただいた通り、Q1エンタープライズ年間ライセンスは$11,500（複数年10%割引適用・Net-30条件）にて確定いたします。東京リージョンのUAT環境は1月12日までに構築を完了し、1月15日の凍結期限に間に合うよう手配しております。あわせて、99.95%稼働率SLAおよび4時間以内のP1対応を正式に確約し、署名済みSOC2 Type II補遺を添付いたしましたので、PO-2027-019の発行手続きをお願い申し上げます。"
        case .zhHans:
            target = "依照我们 12 月 18 日邮件确认的方案，本次 Q1 企业版年度授权仍按 $11,500（含多年 10% 折扣及 Net-30 账期）执行。东京区域 UAT 环境将于 1 月 12 日前准备就绪，确保在 1 月 15 日前完成冻结。同时我们书面确认提供 99.95% 可用性 SLA 及 4 小时 P1 响应保障，并附上已签署的 SOC2 Type II 补充协议，方便贵司顺利签发 PO-2027-019。"
        default:
            let lead = tone == .warm ? "Thank you again for your smooth coordination." : "Following up on our December 18 agreement,"
            let extra = noteTag.isEmpty ? "" : " (\(noteTag))"
            target = "\(lead) we confirm the Q1 enterprise annual license at $11,500 (including the 10% multi-year discount) on Net-30 terms. Our engineering team will have the Tokyo UAT environment ready by January 12, well ahead of the January 15 freeze.\(extra) We also formally confirm our 99.95% uptime SLA with a 4-hour P1 response window and have attached the signed SOC2 Type II addendum to support issuance of PO-2027-019."
        }

        let intentTitle = intent.localizedTitle(localeCode: localeCode)
        let back = isZh
            ? "【回译核验 · \(intentTitle)】依照 12 月 18 日确认邮件，Q1 企业版年度授权维持 $11,500（含 10% 折扣、Net-30 账期）；东京 UAT 环境 1 月 12 日就绪、确保 1 月 15 日前冻结；正式确认 99.95% 可用性 SLA 与 4 小时 P1 响应，并附上已签署 SOC2 Type II 补充协议以推进 PO-2027-019 签发。"
            : "[Back-Translation Check · \(intentTitle)] Per Dec 18 email, confirms $11,500 annual enterprise quote (10% discount, Net-30), Tokyo UAT readiness by Jan 12 ahead of Jan 15 freeze, 99.95% SLA + 4h P1 response, and attached signed SOC2 Type II addendum for PO-2027-019."
        let citedLine = cited.isEmpty ? "demo-rag-jp-quote-01, demo-rag-en-sla-02" : cited
        if includeBackTranslation {
            return "TARGET_DRAFT:\n\(target)\n\nBACK_TRANSLATION:\n\(back)\n\nCITED_IDS:\n\(citedLine)"
        }
        return "TARGET_DRAFT:\n\(target)\n\nCITED_IDS:\n\(citedLine)"
    }

    // MARK: - Private Helpers

    private struct RecipientInfo {
        let shortLabel: String
        let address: String
        let domain: String
    }

    private static func primaryRecipientInfo(from draft: ComposeRagDraftSnapshot) -> RecipientInfo? {
        guard let first = AccountOnboardingHelper.parseRecipientAddresses("\(draft.to), \(draft.cc)").first else {
            return nil
        }
        let address = first.address.trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = extractDomain(from: address) ?? ""
        let trimmedName = first.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let shortLabel: String
        if !trimmedName.isEmpty {
            shortLabel = trimmedName
        } else if let atIdx = address.firstIndex(of: "@") {
            shortLabel = String(address[..<atIdx])
        } else {
            shortLabel = address
        }
        return RecipientInfo(shortLabel: shortLabel, address: address, domain: domain)
    }

    private static func extractDomain(from email: String) -> String? {
        let parts = email.lowercased().split(separator: "@")
        guard parts.count == 2 else { return nil }
        let domain = String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
        return domain.isEmpty ? nil : domain
    }

    private static func stripSubjectPrefixes(_ subject: String) -> String {
        var current = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["re:", "fwd:", "fw:", "回复:", "回复：", "转发:", "转发："]
        var changed = true
        while changed {
            changed = false
            let lower = current.lowercased()
            for p in prefixes where lower.hasPrefix(p) {
                current = String(current.dropFirst(p.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
                break
            }
        }
        return current
    }

    private static func extractTopKeywords(from text: String, limit: Int) -> [String] {
        let stopWords: Set<String> = [
            "the", "and", "for", "with", "that", "this", "from", "your", "have", "will",
            "please", "thanks", "thank", "hello", "dear", "best", "regards", "about"
        ]
        let tokens = text.lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 && !stopWords.contains($0) }
        var seen: Set<String> = []
        var unique: [String] = []
        for token in tokens where seen.insert(token).inserted {
            unique.append(token)
            if unique.count >= limit { break }
        }
        return unique
    }

    private static func computeFactDensityScore(in text: String) -> Int {
        var score = 0
        let lower = text.lowercased()
        if ["$", "¥", "€", "usd", "jpy", "cny", "rmb", "eur", "报价", "見積"].contains(where: { lower.contains($0) }) {
            score += 14
        }
        if ["sla", "po-", "inv-", "invoice", "deadline", "uat", "net-30", "soc2", "截止", "冻结", "账期", "期限"].contains(where: { lower.contains($0) }) {
            score += 12
        }
        if text.unicodeScalars.filter({ CharacterSet.decimalDigits.contains($0) }).count >= 3 {
            score += 6
        }
        return score
    }

    public static func detectLanguageCode(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "en" }
        let hasKana = trimmed.unicodeScalars.contains {
            (0x3040...0x309F).contains($0.value) || (0x30A0...0x30FF).contains($0.value)
        }
        if hasKana { return "ja" }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        if let dominant = recognizer.dominantLanguage {
            switch dominant {
            case .simplifiedChinese, .traditionalChinese: return "zh"
            case .japanese: return "ja"
            case .korean: return "ko"
            case .french: return "fr"
            case .german: return "de"
            case .spanish: return "es"
            case .english: return "en"
            default: return dominant.rawValue
            }
        }
        return "en"
    }

    private static func formatEvidenceForPrompt(_ items: [ComposeRagEvidenceItem]) -> String {
        items.enumerated().map { idx, item in
            var block = "[\(idx + 1)] message_id=\(item.messageId) | date=\(item.formattedDate) | from=\(item.displaySender) <\(item.senderAddress)> | lang=\(item.languageBadgeCode)\nSubject: \(item.subject)\nExcerpt: \(item.excerpt)"
            if let tr = item.translatedExcerpt?.trimmingCharacters(in: .whitespacesAndNewlines), !tr.isEmpty {
                block += "\nVerified Translation: \(tr)"
            }
            return block
        }.joined(separator: "\n\n")
    }

    private static func stripOuterCodeFences(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") {
                trimmed = String(trimmed[trimmed.index(after: nl)...])
            }
            if trimmed.hasSuffix("```") { trimmed = String(trimmed.dropLast(3)) }
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return trimmed
    }

    private static func minIndex(_ a: String.Index?, _ b: String.Index?) -> String.Index? {
        switch (a, b) {
        case let (.some(x), .some(y)): return x < y ? x : y
        case let (.some(x), .none): return x
        case let (.none, .some(y)): return y
        case (.none, .none): return nil
        }
    }
}
