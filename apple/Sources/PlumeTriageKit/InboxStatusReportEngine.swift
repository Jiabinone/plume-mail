import Foundation
import PlumeModels

/// Deterministic scope filtering, local baseline compiler, Responses API prompt/parser,
/// Markdown/email renderers, and live-ID-grounded demo report builder.
public enum InboxStatusReportEngine: Sendable {
    public static let maxPromptMessages = 30

    // MARK: - Scope Filtering & Statistics

    public static func filterScopedMessages(
        messages: [MessageSummary],
        window: StatusReportTimeWindow,
        keyword: String,
        now: Date = Date()
    ) -> [MessageSummary] {
        let trimmedKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cutoffTs: Int64? = window.dayCount.map { days in
            Int64(now.timeIntervalSince1970) - Int64(days) * 86_400
        }

        let filtered = messages.filter { msg in
            if let cutoffTs, msg.dateTs < cutoffTs {
                return false
            }
            if !trimmedKeyword.isEmpty {
                let labelNames = msg.labels.map(\.name).joined(separator: " ")
                let haystack = "\(msg.subject) \(msg.from.displayLabel) \(msg.from.address) \(msg.snippet) \(labelNames)".lowercased()
                if !haystack.contains(trimmedKeyword) {
                    return false
                }
            }
            return true
        }
        return filtered.sorted { $0.dateTs > $1.dateTs }
    }

    public static func computeScopeStats(messages: [MessageSummary]) -> StatusReportScopeStats {
        var uniqueSenders: Set<String> = []
        var needsReplyCount = 0
        var starredCount = 0
        var scriptCounts: [String: Int] = [:]
        var scriptOrder: [String] = []

        for msg in messages {
            let senderKey = msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if !senderKey.isEmpty {
                uniqueSenders.insert(senderKey)
            } else if !msg.from.displayLabel.isEmpty {
                uniqueSenders.insert(msg.from.displayLabel.lowercased())
            }
            if msg.needsReply { needsReplyCount += 1 }
            if msg.isStarred { starredCount += 1 }

            let badge = detectLanguageBadge(subject: msg.subject, snippet: msg.snippet)
            let expanded = badge == "MULTI" ? ["ZH", "EN"] : [badge]
            for tag in expanded {
                if scriptCounts[tag] == nil { scriptOrder.append(tag) }
                scriptCounts[tag, default: 0] += 1
            }
        }

        let orderedScripts = scriptOrder.sorted { (scriptCounts[$0] ?? 0) > (scriptCounts[$1] ?? 0) }
        return StatusReportScopeStats(
            messageCount: messages.count,
            uniqueSenderCount: uniqueSenders.count,
            needsReplyCount: needsReplyCount,
            starredCount: starredCount,
            scriptTags: orderedScripts
        )
    }

    // MARK: - AI Prompts & Tolerant JSON Parser

    public static func buildPrompts(
        messages: [MessageSummary],
        template: StatusReportTemplate,
        outputMode: StatusReportOutputMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        keyword: String
    ) -> (system: String, prompt: String) {
        let scoped = Array(messages.prefix(maxPromptMessages))
        let targetName = targetLanguage.nativeName
        let isBilingual = outputMode == .bilingualParallel
        let secondaryName: String = targetLanguage == .en
            ? "Simplified Chinese (简体中文)"
            : "English"

        let templateDirective: String = switch template {
        case .weeklyExecutive:
            "Frame as an executive weekly status update highlighting concrete wins, active workstreams, blockers/risks, key decisions, and next week's priorities."
        case .clientMemo:
            "Frame as a polished external client progress memo highlighting delivered milestones, upcoming deliverables, and decisions/sign-offs needed from stakeholders."
        case .teamHandover:
            "Frame as a crisp internal team handover brief highlighting active threads in flight, pending approvals, and escalation watchlist items."
        }

        let bilingualRule = isBilingual
            ? "Include `executive_summary_secondary` and `bilingual_subtitle` on every bullet in \(secondaryName) so bilingual executives can skim side-by-side."
            : "Leave `executive_summary_secondary` and `bilingual_subtitle` as empty strings \"\" since Single Target Language mode is selected."

        let system = """
        You are Plume Mail's Executive Status Report & Bilingual Memo Compiler.
        Synthesize the provided multilingual inbox digest entries ([M1]..[Mn]) into a crisp, factual, citation-backed status report.

        Rules:
        1. Output STRICT JSON only (no markdown fences, no extra prose).
        2. Primary narrative (`report_title`, `report_subtitle`, `executive_summary`, `headline`, `status_label`) MUST be written in \(targetName).
        3. \(templateDirective)
        4. \(bilingualRule)
        5. Ground every bullet strictly in the provided messages and cite exact tags like ["M1", "M3"] in `cited_message_tags`. Never invent tags outside [M1]..[M\(scoped.count)].
        6. Group items into sections: `completedWins`, `inProgress`, `blockersAndRisks`, `decisionsMade`, `nextActions`. Omit empty arrays or keep concise (1-4 bullets per active section).

        JSON Schema:
        {
          "report_title": "Concise report title in \(targetName)",
          "report_subtitle": "Date window / focus subtitle in \(targetName)",
          "executive_summary": "2-3 sentence executive synthesis in \(targetName)",
          "executive_summary_secondary": "\(isBilingual ? "Parallel summary in \(secondaryName)" : "")",
          "sections": {
            "completedWins": [
              {
                "headline": "Specific achievement grounded in email(s)",
                "bilingual_subtitle": "\(isBilingual ? "Parallel line in \(secondaryName)" : "")",
                "owner_or_sender": "Person or team",
                "status_tag": "Done / Shipped",
                "cited_message_tags": ["M1"]
              }
            ],
            "inProgress": [],
            "blockersAndRisks": [],
            "decisionsMade": [],
            "nextActions": []
          }
        }
        """

        let citations = buildCitations(from: scoped)
        let lines: [String] = zip(citations, scoped).map { citation, msg in
            let flags = [
                msg.needsReply ? "NEEDS_REPLY" : nil,
                msg.isStarred ? "STARRED" : nil,
                msg.isVip ? "VIP" : nil,
                msg.isPinned ? "PINNED" : nil,
                !msg.isRead ? "UNREAD" : nil,
            ].compactMap { $0 }.joined(separator: ",")
            let cleanSnippet = String(msg.snippet.replacingOccurrences(of: "\n", with: " ").prefix(180))
            return "[\(citation.id)] (\(citation.languageBadge)) From: \(citation.senderName) | Subject: \(String(citation.subject.prefix(140))) | Flags: \(flags.isEmpty ? "NORMAL" : flags) | Snippet: \(cleanSnippet)"
        }

        let trimmedKeyword = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        let focusLine = trimmedKeyword.isEmpty ? "None (All scoped threads)" : trimmedKeyword
        let prompt = """
        UI Locale: \(uiLocaleCode)
        Template: \(template.rawValue)
        Output Mode: \(outputMode.rawValue)
        Target Language: \(targetName) (\(targetLanguage.rawValue))
        Focus Keyword: \(focusLine)
        Messages (\(scoped.count)):
        \(lines.joined(separator: "\n"))
        """
        return (system, prompt)
    }

    public static func parseAiResponse(
        _ rawText: String,
        messages: [MessageSummary],
        template: StatusReportTemplate,
        outputMode: StatusReportOutputMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> InboxStatusReportResult? {
        guard let jsonString = extractOutermostJSON(from: rawText),
              let data = jsonString.data(using: .utf8),
              let rootObj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return nil
        }

        let scoped = Array(messages.prefix(maxPromptMessages))
        let allCitations = buildCitations(from: scoped)
        let citationByTag = Dictionary(uniqueKeysWithValues: allCitations.map { ($0.id, $0) })

        var parsedBuckets: [StatusReportSectionKind: [StatusReportBulletItem]] = [:]
        var usedTags: Set<String> = []

        func parseItems(_ array: [[String: Any]], kind: StatusReportSectionKind) {
            for (idx, item) in array.enumerated() {
                let headline = nonEmptyString(item["headline"] as? String)
                    ?? nonEmptyString(item["title"] as? String)
                    ?? nonEmptyString(item["summary"] as? String)
                guard let headline else { continue }

                let bilingual = outputMode == .bilingualParallel
                    ? (nonEmptyString(item["bilingual_subtitle"] as? String)
                        ?? nonEmptyString(item["bilingualSubtitle"] as? String)
                        ?? nonEmptyString(item["secondary"] as? String)
                        ?? "")
                    : ""

                let owner = nonEmptyString(item["owner_or_sender"] as? String)
                    ?? nonEmptyString(item["ownerOrSender"] as? String)
                    ?? nonEmptyString(item["owner"] as? String)
                    ?? "Team"

                let status = nonEmptyString(item["status_tag"] as? String)
                    ?? nonEmptyString(item["statusLabel"] as? String)
                    ?? nonEmptyString(item["status"] as? String)
                    ?? defaultStatusLabel(for: kind, targetLanguage: targetLanguage)

                let rawTags = (item["cited_message_tags"] as? [Any])
                    ?? (item["citedMessageTags"] as? [Any])
                    ?? (item["citations"] as? [Any])
                    ?? []

                var validTags: [String] = []
                for rawTag in rawTags {
                    if let normalized = normalizeCitationTag("\(rawTag)"),
                       citationByTag[normalized] != nil,
                       !validTags.contains(normalized) {
                        validTags.append(normalized)
                        usedTags.insert(normalized)
                    }
                }
                if validTags.isEmpty, let fallbackTag = allCitations.first?.id {
                    validTags.append(fallbackTag)
                    usedTags.insert(fallbackTag)
                }

                parsedBuckets[kind, default: []].append(
                    StatusReportBulletItem(
                        id: "ai-\(kind.rawValue)-\(idx)",
                        headline: headline,
                        bilingualSubtitle: bilingual,
                        ownerOrSender: owner,
                        statusLabel: status,
                        citationTags: validTags
                    )
                )
            }
        }

        if let sectionsDict = rootObj["sections"] as? [String: Any] {
            for (key, value) in sectionsDict {
                if let items = value as? [[String: Any]] {
                    parseItems(items, kind: StatusReportSectionKind.from(raw: key))
                }
            }
        } else if let sectionsArray = rootObj["sections"] as? [[String: Any]] {
            for entry in sectionsArray {
                let kindRaw = (entry["kind"] as? String) ?? (entry["section"] as? String) ?? "inProgress"
                if let items = entry["items"] as? [[String: Any]] {
                    parseItems(items, kind: StatusReportSectionKind.from(raw: kindRaw))
                }
            }
        } else {
            for kind in StatusReportSectionKind.allCases {
                if let items = rootObj[kind.rawValue] as? [[String: Any]] {
                    parseItems(items, kind: kind)
                }
            }
        }

        let orderedSections: [StatusReportSection] = template.defaultSectionOrder.compactMap { kind in
            guard let items = parsedBuckets[kind], !items.isEmpty else { return nil }
            return StatusReportSection(kind: kind, items: items)
        }
        guard !orderedSections.isEmpty else { return nil }

        let activeCitations = allCitations.filter { usedTags.contains($0.id) }
        let title = nonEmptyString(rootObj["report_title"] as? String)
            ?? nonEmptyString(rootObj["reportTitle"] as? String)
            ?? defaultReportTitle(template: template, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode)
        let subtitle = nonEmptyString(rootObj["report_subtitle"] as? String)
            ?? nonEmptyString(rootObj["reportSubtitle"] as? String)
            ?? defaultReportSubtitle(count: scoped.count, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode)
        let summary = nonEmptyString(rootObj["executive_summary"] as? String)
            ?? nonEmptyString(rootObj["executiveSummary"] as? String)
            ?? subtitle
        let summarySecondary = outputMode == .bilingualParallel
            ? (nonEmptyString(rootObj["executive_summary_secondary"] as? String)
                ?? nonEmptyString(rootObj["executiveSummarySecondary"] as? String)
                ?? "")
            : ""

        return InboxStatusReportResult(
            reportTitle: title,
            reportSubtitle: subtitle,
            executiveSummary: summary,
            executiveSummarySecondary: summarySecondary,
            template: template,
            outputMode: outputMode,
            targetLanguageCode: targetLanguage.rawValue,
            sections: orderedSections,
            citations: activeCitations.isEmpty ? allCitations : activeCitations,
            analyzedMessageCount: scoped.count,
            isAiGenerated: true,
            isDemoData: false
        )
    }

    // MARK: - Local Baseline & Demo Reports

    public static func localBaselineReport(
        messages: [MessageSummary],
        template: StatusReportTemplate,
        outputMode: StatusReportOutputMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> InboxStatusReportResult {
        let scoped = Array(messages.prefix(maxPromptMessages))
        let citations = buildCitations(from: scoped)
        let isZhTarget = targetLanguage == .zhHans || (targetLanguage != .en && InboxStatusReportL10n.resolvedLocaleCode(from: uiLocaleCode) == "zh-Hans")
        let isBilingual = outputMode == .bilingualParallel

        guard !scoped.isEmpty else {
            return InboxStatusReportResult(
                reportTitle: defaultReportTitle(template: template, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode),
                reportSubtitle: defaultReportSubtitle(count: 0, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode),
                executiveSummary: isZhTarget ? "当前范围暂无邮件可汇总。" : "No messages in current scope.",
                executiveSummarySecondary: "",
                template: template,
                outputMode: outputMode,
                targetLanguageCode: targetLanguage.rawValue,
                sections: [],
                citations: [],
                analyzedMessageCount: 0,
                isAiGenerated: false,
                isDemoData: false
            )
        }

        var buckets: [StatusReportSectionKind: [StatusReportBulletItem]] = [:]
        var usedTags: Set<String> = []

        for (index, msg) in scoped.enumerated() {
            let tag = citations[index].id
            let kind = classifyBaselineSection(for: msg)
            if (buckets[kind]?.count ?? 0) >= 4 { continue }
            usedTags.insert(tag)

            let snippetLine = msg.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
            let headline = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let bilingual = isBilingual
                ? (snippetLine.isEmpty ? "[\(citations[index].languageBadge)] \(msg.from.displayLabel)" : String(snippetLine.prefix(120)))
                : ""

            buckets[kind, default: []].append(
                StatusReportBulletItem(
                    id: "local-\(kind.rawValue)-\(index)",
                    headline: headline.isEmpty ? msg.from.displayLabel : headline,
                    bilingualSubtitle: bilingual,
                    ownerOrSender: msg.from.displayLabel,
                    statusLabel: defaultStatusLabel(for: kind, targetLanguage: targetLanguage),
                    citationTags: [tag]
                )
            )
        }

        let sections: [StatusReportSection] = template.defaultSectionOrder.compactMap { kind in
            guard let items = buckets[kind], !items.isEmpty else { return nil }
            return StatusReportSection(kind: kind, items: items)
        }

        let stats = computeScopeStats(messages: scoped)
        let summaryPrimary = isZhTarget
            ? "本地基线已扫描 \(scoped.count) 封邮件（涉及 \(stats.uniqueSenderCount) 位联系人，其中 \(stats.needsReplyCount) 封待回复、\(stats.starredCount) 封星标），按线程优先级归入 \(sections.count) 个进展板块。"
            : "Local baseline scanned \(scoped.count) email(s) across \(stats.uniqueSenderCount) sender(s) (\(stats.needsReplyCount) needing reply, \(stats.starredCount) starred) into \(sections.count) structured sections."
        let summarySecondary = isBilingual
            ? (isZhTarget
                ? "Scanned \(scoped.count) emails across \(stats.uniqueSenderCount) senders • \(stats.needsReplyCount) need reply."
                : "已扫描 \(scoped.count) 封邮件（\(stats.uniqueSenderCount) 位发件人）• \(stats.needsReplyCount) 封待回复。")
            : ""

        return InboxStatusReportResult(
            reportTitle: defaultReportTitle(template: template, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode),
            reportSubtitle: defaultReportSubtitle(count: scoped.count, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode),
            executiveSummary: summaryPrimary,
            executiveSummarySecondary: summarySecondary,
            template: template,
            outputMode: outputMode,
            targetLanguageCode: targetLanguage.rawValue,
            sections: sections,
            citations: citations.filter { usedTags.contains($0.id) },
            analyzedMessageCount: scoped.count,
            isAiGenerated: false,
            isDemoData: false
        )
    }

    public static func demoReport(
        messages: [MessageSummary],
        template: StatusReportTemplate,
        outputMode: StatusReportOutputMode,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> InboxStatusReportResult {
        let scoped = Array(messages.prefix(maxPromptMessages))
        guard !scoped.isEmpty else {
            return localBaselineReport(
                messages: [],
                template: template,
                outputMode: outputMode,
                targetLanguage: targetLanguage,
                uiLocaleCode: uiLocaleCode
            )
        }

        let citations = buildCitations(from: scoped)
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && InboxStatusReportL10n.resolvedLocaleCode(from: uiLocaleCode) == "zh-Hans")
        let isBilingual = outputMode == .bilingualParallel

        func pickTags(_ keywords: [String], fallbackIndex: Int) -> [String] {
            var matched: [String] = []
            for (idx, msg) in scoped.enumerated() {
                let text = "\(msg.subject) \(msg.snippet) \(msg.from.displayLabel)".lowercased()
                if keywords.contains(where: { text.contains($0) }) {
                    matched.append(citations[idx].id)
                    if matched.count >= 2 { break }
                }
            }
            if matched.isEmpty {
                let safeIdx = min(fallbackIndex, citations.count - 1)
                matched.append(citations[safeIdx].id)
            }
            return matched
        }

        let winsTags = pickTags(["shipped", "approved", "receipt", "flight", "确认", "完成", "发布"], fallbackIndex: 0)
        let progressTags = pickTags(["plume", "q1", "design", "client", "客户端", "架构", "milestone"], fallbackIndex: min(1, citations.count - 1))
        let riskTags = pickTags(["unusual", "failed", "ci", "security", "urgent", "异常", "阻断"], fallbackIndex: min(2, citations.count - 1))
        let decisionTags = pickTags(["api", "webhook", "contract", "press", "评审", "协议", "quote"], fallbackIndex: min(3, citations.count - 1))
        let nextTags = pickTags(["reply", "follow", "standup", "hnd", "回复", "跟进", "下周"], fallbackIndex: min(4, citations.count - 1))

        let bucketMap: [StatusReportSectionKind: [StatusReportBulletItem]] = [
            .completedWins: [
                StatusReportBulletItem(
                    id: "demo-win-1",
                    headline: isZh
                        ? "完成跨区客户硬件与云服务结算核验，并锁定东京差旅航班与到货节点"
                        : "Reconciled cloud billing renewals and confirmed Tokyo travel & hardware delivery schedule",
                    bilingualSubtitle: isBilingual
                        ? (isZh ? "Completed cloud billing audit & locked PVG→HND logistics timeline" : "完成云端账单核验并锁定东京航班与硬件到货时间线")
                        : "",
                    ownerOrSender: ownerLabel(for: winsTags, citations: citations),
                    statusLabel: isZh ? "已闭环" : "Done",
                    citationTags: winsTags
                )
            ],
            .inProgress: [
                StatusReportBulletItem(
                    id: "demo-prog-1",
                    headline: isZh
                        ? "Q1 客户端视觉定稿与双语新闻稿套件正在进行最终跨团队联调"
                        : "Q1 client visual sign-off and bilingual launch press kit entering final cross-team polish",
                    bilingualSubtitle: isBilingual
                        ? (isZh ? "Q1 client UI polish & bilingual press kit approaching final sign-off" : "Q1 客户端视觉收口与双语发布套件正推进最终联调签核")
                        : "",
                    ownerOrSender: ownerLabel(for: progressTags, citations: citations),
                    statusLabel: isZh ? "推进中" : "In Progress",
                    citationTags: progressTags
                )
            ],
            .blockersAndRisks: [
                StatusReportBulletItem(
                    id: "demo-risk-1",
                    headline: isZh
                        ? "需优先排查 CI 主干构建告警及账户异常登录安全提示，避免卡住发布窗口"
                        : "Investigate main-branch CI failure and verify unusual sign-in security alert before release freeze",
                    bilingualSubtitle: isBilingual
                        ? (isZh ? "Triage CI main failure & verify security alert ahead of freeze" : "发布冻结前优先处理 CI 主干异常并核验账号安全提醒")
                        : "",
                    ownerOrSender: ownerLabel(for: riskTags, citations: citations),
                    statusLabel: isZh ? "需关注" : "At Risk",
                    citationTags: riskTags
                )
            ],
            .decisionsMade: [
                StatusReportBulletItem(
                    id: "demo-dec-1",
                    headline: isZh
                        ? "已明确 API Webhook 重试契约与合规术语口径，待今日 18:00 架构评审最终拍板"
                        : "Aligned API webhook retry contract and compliance terminology pending 18:00 architecture sign-off",
                    bilingualSubtitle: isBilingual
                        ? (isZh ? "Webhook retry contract & terminology aligned; final sign-off at 18:00" : "已对齐 Webhook 重试契约与术语口径，待 18:00 最终确认")
                        : "",
                    ownerOrSender: ownerLabel(for: decisionTags, citations: citations),
                    statusLabel: isZh ? "待拍板" : "Pending Sign-Off",
                    citationTags: decisionTags
                )
            ],
            .nextActions: [
                StatusReportBulletItem(
                    id: "demo-next-1",
                    headline: isZh
                        ? "向合作方发送中英双语周报摘要，并跟进所有标记为「待回复」的客户邮件"
                        : "Dispatch bilingual executive summary to stakeholders and clear all open needs-reply partner threads",
                    bilingualSubtitle: isBilingual
                        ? (isZh ? "Send bilingual summary & resolve all open partner reply threads" : "向干系人发送双语进展纪要并清空所有待回复外部往来")
                        : "",
                    ownerOrSender: ownerLabel(for: nextTags, citations: citations),
                    statusLabel: isZh ? "下周计划" : "Next Up",
                    citationTags: nextTags
                )
            ]
        ]

        let orderedSections = template.defaultSectionOrder.compactMap { kind in
            bucketMap[kind].map { StatusReportSection(kind: kind, items: $0) }
        }
        let usedTagSet = Set(orderedSections.flatMap { $0.items.flatMap(\.citationTags) })

        let execSummary = isZh
            ? "本周跨语种收件箱共聚焦 \(scoped.count) 封核心往来：Q1 客户端定稿与发布材料整体按计划推进，唯需在今日发布冻结前关闭 CI 构建与安全核验风险，并完成 API 重试契约的最终签核。"
            : "Across \(scoped.count) scoped multilingual emails, Q1 client polish and launch preparations remain on track; clearing one CI failure, verifying a security alert, and finalizing the API webhook sign-off before freeze are the top executive priorities."
        let execSecondary = isBilingual
            ? (isZh
                ? "Across \(scoped.count) multilingual threads: Q1 release prep is on track; focus on closing CI/security checks and 18:00 API contract sign-off."
                : "本周汇总 \(scoped.count) 封多语种往来：Q1 发布整体稳步推进，重点需在发布前闭环 CI/安全核验并完成 18:00 API 契约签核。")
            : ""

        return InboxStatusReportResult(
            reportTitle: defaultReportTitle(template: template, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode),
            reportSubtitle: defaultReportSubtitle(count: scoped.count, targetLanguage: targetLanguage, uiLocaleCode: uiLocaleCode),
            executiveSummary: execSummary,
            executiveSummarySecondary: execSecondary,
            template: template,
            outputMode: outputMode,
            targetLanguageCode: targetLanguage.rawValue,
            sections: orderedSections,
            citations: citations.filter { usedTagSet.contains($0.id) },
            analyzedMessageCount: scoped.count,
            isAiGenerated: true,
            isDemoData: true
        )
    }

    // MARK: - Markdown & Email Renderers

    public static func renderMarkdown(
        report: InboxStatusReportResult,
        includedSections: Set<StatusReportSectionKind>,
        localeCode: String
    ) -> String {
        let isZh = InboxStatusReportL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        var lines: [String] = [
            "# \(report.reportTitle)",
            "> \(report.reportSubtitle)",
            "",
            "## \(InboxStatusReportL10n.string("status_report.card.exec_summary", localeCode: localeCode))",
            report.executiveSummary,
        ]
        if report.outputMode == .bilingualParallel, !report.executiveSummarySecondary.isEmpty {
            lines.append("")
            lines.append("_\(report.executiveSummarySecondary)_")
        }

        for section in report.sections where includedSections.contains(section.kind) && !section.items.isEmpty {
            lines.append("")
            lines.append("## \(section.kind.localizedTitle(localeCode: localeCode, template: report.template))")
            for item in section.items {
                let tags = item.citationTags.map { "[\($0)]" }.joined(separator: " ")
                let tagSuffix = tags.isEmpty ? "" : " \(tags)"
                lines.append("- **[\(item.statusLabel)]** \(item.headline) — *\(item.ownerOrSender)*\(tagSuffix)")
                if report.outputMode == .bilingualParallel, !item.bilingualSubtitle.isEmpty {
                    lines.append("  - \(item.bilingualSubtitle)")
                }
            }
        }

        if !report.citations.isEmpty {
            lines.append("")
            lines.append("## \(isZh ? "引用邮件溯源" : "Grounded Sources")")
            for c in report.citations {
                lines.append("- **[\(c.id)]** (\(c.languageBadge)) \(c.senderName) — \(c.subject)")
            }
        }

        return lines.joined(separator: "\n")
    }

    public static func renderEmailBody(
        report: InboxStatusReportResult,
        includedSections: Set<StatusReportSectionKind>,
        localeCode: String
    ) -> String {
        let isZh = InboxStatusReportL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        var lines: [String] = [
            report.reportTitle,
            report.reportSubtitle,
            "",
            "[\(InboxStatusReportL10n.string("status_report.card.exec_summary", localeCode: localeCode))]",
            report.executiveSummary,
        ]
        if report.outputMode == .bilingualParallel, !report.executiveSummarySecondary.isEmpty {
            lines.append(report.executiveSummarySecondary)
        }

        for section in report.sections where includedSections.contains(section.kind) && !section.items.isEmpty {
            lines.append("")
            lines.append("== \(section.kind.localizedTitle(localeCode: localeCode, template: report.template)) ==")
            for item in section.items {
                let tags = item.citationTags.map { "[\($0)]" }.joined(separator: " ")
                let tagSuffix = tags.isEmpty ? "" : " \(tags)"
                lines.append("• [\(item.statusLabel)] \(item.headline) (\(item.ownerOrSender))\(tagSuffix)")
                if report.outputMode == .bilingualParallel, !item.bilingualSubtitle.isEmpty {
                    lines.append("  \(item.bilingualSubtitle)")
                }
            }
        }

        if !report.citations.isEmpty {
            lines.append("")
            lines.append(isZh ? "参考邮件来源：" : "Referenced Emails:")
            for c in report.citations {
                lines.append("[\(c.id)] \(c.senderName) — \(c.subject)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func buildCitations(from messages: [MessageSummary]) -> [StatusReportCitation] {
        messages.enumerated().map { idx, msg in
            StatusReportCitation(
                id: "M\(idx + 1)",
                messageId: msg.id,
                senderName: msg.from.displayLabel,
                subject: msg.subject,
                languageBadge: detectLanguageBadge(subject: msg.subject, snippet: msg.snippet),
                dateTs: msg.dateTs
            )
        }
    }

    private static func ownerLabel(for tags: [String], citations: [StatusReportCitation]) -> String {
        let lookup = Dictionary(uniqueKeysWithValues: citations.map { ($0.id, $0.senderName) })
        let names = tags.compactMap { lookup[$0] }.filter { !$0.isEmpty }
        var unique: [String] = []
        for name in names where !unique.contains(name) {
            unique.append(name)
        }
        return unique.isEmpty ? "Team" : unique.prefix(2).joined(separator: " · ")
    }

    private static func classifyBaselineSection(for msg: MessageSummary) -> StatusReportSectionKind {
        let lower = "\(msg.subject) \(msg.snippet)".lowercased()
        if msg.isPinned || containsAny(lower, ["urgent", "failed", "unusual", "critical", "blocker", "risk", "异常", "阻断", "紧急", "失败"]) {
            return .blockersAndRisks
        }
        if msg.needsReply {
            return .nextActions
        }
        if containsAny(lower, ["approved", "decision", "sign-off", "contract", "agreement", "terms", "评审", "审批", "签核", "协议"]) {
            return .decisionsMade
        }
        if msg.isRead && !msg.isStarred {
            return .completedWins
        }
        return .inProgress
    }

    private static func defaultStatusLabel(
        for kind: StatusReportSectionKind,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let isZh = targetLanguage == .zhHans
        switch kind {
        case .completedWins: return isZh ? "已完成" : "Done"
        case .inProgress: return isZh ? "推进中" : "In Progress"
        case .blockersAndRisks: return isZh ? "风险/阻塞" : "At Risk"
        case .decisionsMade: return isZh ? "关键决策" : "Decision"
        case .nextActions: return isZh ? "待跟进" : "Next Up"
        }
    }

    private static func defaultReportTitle(
        template: StatusReportTemplate,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> String {
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && InboxStatusReportL10n.resolvedLocaleCode(from: uiLocaleCode) == "zh-Hans")
        switch template {
        case .weeklyExecutive: return isZh ? "项目周报与高管进展备忘录" : "Weekly Project Status & Executive Memo"
        case .clientMemo: return isZh ? "客户项目进展双语备忘录" : "Client Progress & Milestone Memo"
        case .teamHandover: return isZh ? "跨团队交接与重点跟进简报" : "Team Handover & Active Threads Brief"
        }
    }

    private static func defaultReportSubtitle(
        count: Int,
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String
    ) -> String {
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && InboxStatusReportL10n.resolvedLocaleCode(from: uiLocaleCode) == "zh-Hans")
        return isZh
            ? "基于收件箱 \(count) 封往来邮件自动编译"
            : "Compiled from \(count) scoped inbox message(s)"
    }

    private static func detectLanguageBadge(subject: String, snippet: String) -> String {
        let combined = "\(subject)\n\(snippet)"
        var kana = 0
        var hangul = 0
        var cjk = 0
        var latin = 0
        var de = 0
        var fr = 0
        var es = 0

        for scalar in combined.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) { kana += 1 }
            else if (0xAC00...0xD7AF).contains(v) { hangul += 1 }
            else if (0x4E00...0x9FFF).contains(v) { cjk += 1 }
            else if (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v) { latin += 1 }
            else if "äöüßÄÖÜ".unicodeScalars.contains(scalar) { de += 1; latin += 1 }
            else if "éèêëàâçîïôùûœæÉÈÊËÀÂÇÎÏÔÙÛŒÆ".unicodeScalars.contains(scalar) { fr += 1; latin += 1 }
            else if "ñáíóúü¿¡ÑÁÍÓÚÜ".unicodeScalars.contains(scalar) { es += 1; latin += 1 }
        }

        if kana >= 2 { return "JA" }
        if hangul >= 2 { return "KO" }
        if cjk >= 3 && latin >= 28 { return "MULTI" }
        if cjk >= 2 { return "ZH" }
        if de > 0 { return "DE" }
        if fr > 0 { return "FR" }
        if es > 0 { return "ES" }
        if cjk > 0 { return "ZH" }
        return "EN"
    }

    private static func normalizeCitationTag(_ raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        cleaned = cleaned.replacingOccurrences(of: "[", with: "").replacingOccurrences(of: "]", with: "")
        if cleaned.hasPrefix("M"), let num = Int(cleaned.dropFirst()), num > 0 {
            return "M\(num)"
        }
        if let num = Int(cleaned), num > 0 {
            return "M\(num)"
        }
        return nil
    }

    private static func containsAny(_ haystack: String, _ keywords: [String]) -> Bool {
        keywords.contains { haystack.contains($0) }
    }

    private static func nonEmptyString(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func extractOutermostJSON(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: nl)...])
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
