import Foundation
import NaturalLanguage
import PlumeModels

/// Core engine for cross-inbox multilingual recall, Responses API streaming matrix prompt
/// construction, tolerant JSON/Markdown parsing, Markdown/CSV/Compose export, and `--demo` showcase.
public enum CrossInboxMatrixEngine {
    /// Supported output languages exposed by the studio toolbar.
    public static let supportedTargetLanguages: [TranslationTargetLanguage] = [
        .zhHans, .en, .ja, .de, .fr,
    ]

    // MARK: - Language Detection

    /// Detects a compact uppercase ISO language badge (`EN`, `ZH`, `JA`, `DE`, `FR`, `KO`, `ES`).
    public static func detectLanguageCode(for text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "EN" }

        var hasKana = false, hasHangul = false, hasCjk = false, hasDe = false, hasFr = false
        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) { hasKana = true }
            else if (0xAC00...0xD7AF).contains(v) || (0x1100...0x11FF).contains(v) { hasHangul = true }
            else if (0x4E00...0x9FFF).contains(v) { hasCjk = true }
            else if "äöüßÄÖÜ".unicodeScalars.contains(scalar) { hasDe = true }
            else if "éèêëàâùûôîïçœæÉÈÊËÀÂÙÛÔÎÏÇ".unicodeScalars.contains(scalar) { hasFr = true }
        }
        if hasKana { return "JA" }
        if hasHangul { return "KO" }
        if hasCjk { return "ZH" }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(trimmed)
        if let dominant = recognizer.dominantLanguage {
            switch dominant {
            case .simplifiedChinese, .traditionalChinese: return "ZH"
            case .japanese: return "JA"
            case .korean: return "KO"
            case .german: return "DE"
            case .french: return "FR"
            case .spanish: return "ES"
            case .english: return "EN"
            default: break
            }
        }
        if hasDe { return "DE" }
        if hasFr { return "FR" }
        return "EN"
    }

    // MARK: - Candidate Recall

    /// Scores and recalls up to `limit` relevant inbox messages for cross-language comparison.
    public static func selectCandidates(
        from messages: [MessageSummary],
        query: String,
        preset: CrossInboxMatrixPreset,
        limit: Int = 6,
        isDemoMode: Bool = false,
        localeCode: String = "en"
    ) -> [CrossInboxMatrixCandidate] {
        let clampedLimit = max(1, min(limit, 8))
        let queryTokens = tokenize(query)
        let presetTokens = tokenize(preset.keywords.joined(separator: " "))

        let unmutedNonDraft = messages.filter { !$0.isDraft && !$0.isMuted }
        let pool = unmutedNonDraft.isEmpty ? messages.filter { !$0.isDraft } : unmutedNonDraft

        let scoredReal: [(msg: MessageSummary, score: Int)] = pool.map { msg in
            let haystack = "\(msg.subject) \(msg.snippet) \(msg.from.displayLabel) \(msg.from.address)".lowercased()
            var score = 0
            for token in queryTokens where haystack.contains(token) { score += 18 }
            for token in presetTokens where haystack.contains(token) { score += 7 }
            if msg.isVip { score += 9 }
            if msg.hasAttachments { score += 6 }
            if msg.needsReply { score += 5 }
            if msg.isStarred { score += 4 }
            return (msg, score)
        }.sorted { lhs, rhs in
            lhs.score != rhs.score ? lhs.score > rhs.score : lhs.msg.dateTs > rhs.msg.dateTs
        }

        var result: [CrossInboxMatrixCandidate] = isDemoMode ? demoCandidates(localeCode: localeCode) : []
        let remainingSlots = max(0, clampedLimit - result.count)
        let existingIds = Set(result.map(\.messageId))
        var realAdded = 0
        for item in scoredReal where realAdded < remainingSlots {
            guard !existingIds.contains(item.msg.id) else { continue }
            let lang = detectLanguageCode(for: "\(item.msg.subject) \(item.msg.snippet)")
            result.append(
                CrossInboxMatrixCandidate(
                    messageId: item.msg.id,
                    citationIndex: result.count + 1,
                    subject: item.msg.subject,
                    senderLabel: item.msg.from.displayLabel,
                    senderAddress: item.msg.from.address,
                    snippet: item.msg.snippet,
                    dateTs: item.msg.dateTs,
                    dateLabel: formatShortDate(item.msg.date, localeCode: localeCode),
                    sourceLanguageCode: lang,
                    relevanceScore: item.score,
                    isVip: item.msg.isVip,
                    hasAttachments: item.msg.hasAttachments,
                    isSelected: isDemoMode ? false : (result.count < 4),
                    isSyntheticDemo: false
                )
            )
            realAdded += 1
        }
        if result.isEmpty && isDemoMode { return demoCandidates(localeCode: localeCode) }
        return reindexCandidates(result)
    }

    public static func reindexCandidates(_ candidates: [CrossInboxMatrixCandidate]) -> [CrossInboxMatrixCandidate] {
        candidates.enumerated().map { idx, item in
            var copy = item; copy.citationIndex = idx + 1; return copy
        }
    }

    public static func demoCandidates(localeCode: String) -> [CrossInboxMatrixCandidate] {
        let nowTs = Int64(Date().timeIntervalSince1970)
        return [
            CrossInboxMatrixCandidate(
                messageId: "demo-matrix-aws-en", citationIndex: 1,
                subject: "AWS Cloud Infrastructure Enterprise Quote — Q2 Renewal (USD 148K/yr)",
                senderLabel: "AWS Enterprise Desk", senderAddress: "enterprise-quotes@aws-partner.example",
                snippet: "Committed 1-yr Enterprise Plan: $148,000/yr ($12,333/mo), 99.95% Compute SLA, 3-week migration onboarding, 15% burst overage fee if traffic exceeds 120 TB.",
                dateTs: nowTs - 7_200,
                dateLabel: formatShortDate(Date(timeIntervalSince1970: TimeInterval(nowTs - 7_200)), localeCode: localeCode),
                sourceLanguageCode: "EN", relevanceScore: 98, isVip: true, hasAttachments: true, isSelected: true, isSyntheticDemo: true
            ),
            CrossInboxMatrixCandidate(
                messageId: "demo-matrix-tokyo-ja", citationIndex: 2,
                subject: "【ご提案】東京リージョン専用ノード SLA・導入スケジュール案",
                senderLabel: "Kenji Takahashi (NTT Cloud)", senderAddress: "k.takahashi@ntt-cloud-jp.example",
                snippet: "東京ノード専有プラン：月額 ¥1,680,000（年額 ¥20.16M / 約$134K）、稼働率保証 99.99% SLA（15分以内一次応答）、最短10営業日で開通可能。ただし契約解除は60日前通知が必要。",
                dateTs: nowTs - 18_000,
                dateLabel: formatShortDate(Date(timeIntervalSince1970: TimeInterval(nowTs - 18_000)), localeCode: localeCode),
                sourceLanguageCode: "JA", relevanceScore: 95, isVip: true, hasAttachments: true, isSelected: true, isSyntheticDemo: true
            ),
            CrossInboxMatrixCandidate(
                messageId: "demo-matrix-compliance-zh", citationIndex: 3,
                subject: "亚太云迁移方案合规审计与总拥有成本（TCO）评估",
                senderLabel: "林微 (法务与安全合规组)", senderAddress: "wei.lin@corp-security.example",
                snippet: "合规审计结论：国产混合云备选方案年费 ¥920,000（约 $128K），已通过等保三级与 ISO 27001，但 99.9% SLA 赔付上限仅 5%，且需 6 周双活改造周期；未明确跨境日志留存地点。",
                dateTs: nowTs - 32_400,
                dateLabel: formatShortDate(Date(timeIntervalSince1970: TimeInterval(nowTs - 32_400)), localeCode: localeCode),
                sourceLanguageCode: "ZH", relevanceScore: 92, isVip: false, hasAttachments: true, isSelected: true, isSyntheticDemo: true
            ),
        ]
    }

    // MARK: - Responses API Prompt Builder

    public static func buildStreamingMatrixPrompt(
        query: String,
        preset: CrossInboxMatrixPreset,
        candidates: [CrossInboxMatrixCandidate],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> (system: String, prompt: String) {
        let selected = candidates.filter(\.isSelected)
        let effectiveCandidates = selected.isEmpty ? Array(candidates.prefix(3)) : selected
        let targetName = targetLanguage.nativeName
        let targetCode = targetLanguage.aiLanguageCode

        let system = """
        You are Plume Mail's Bilingual Executive Intelligence Analyst.
        Compare the provided multilingual emails and normalize every fact into a bilingual comparison matrix in \(targetName) (\(targetCode)).
        OUTPUT PROTOCOL:
        1) First write a 2-3 sentence streaming executive summary in \(targetName) citing [#N].
        2) Then emit a single ```json ... ``` fenced block with keys:
           title, executive_recommendation, winner_summary, highest_risk_summary, open_questions ([String]),
           columns ([{citation_index, message_id, entity_label, sender_label, source_language_code, date_label}]),
           rows ([{criterion, criterion_original, cells: [{citation_index, translated_value, original_value, status ("best"|"risk"|"missing"|"neutral"), note}]}]).
        Include 4-6 high-signal comparison rows, preserve exact figures/currencies/dates, and mark unmentioned items as "missing".
        """

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveQuery = trimmedQuery.isEmpty ? preset.defaultQuery(localeCode: localeCode) : trimmedQuery
        let sourcesBlock = effectiveCandidates.map { item in
            "[#\(item.citationIndex)] message_id=\(item.messageId) | lang=\(item.sourceLanguageCode) | date=\(item.dateLabel) | from=\(item.senderLabel) <\(item.senderAddress)>\nsubject: \(item.subject)\nexcerpt: \(item.snippet)"
        }.joined(separator: "\n\n")

        let prompt = """
        Research Goal (\(preset.localizedTitle(localeCode: localeCode))): \(effectiveQuery)
        Target Output Language: \(targetName) (\(targetCode))

        Recalled Multilingual Email Sources (\(effectiveCandidates.count)):
        \(sourcesBlock)
        """
        return (system, prompt)
    }

    // MARK: - Tolerant Matrix Parser

    public static func parseMatrixReport(
        rawText: String,
        reasoningTrace: String,
        candidates: [CrossInboxMatrixCandidate],
        query: String,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        isDemo: Bool = false
    ) -> CrossInboxMatrixReport {
        let selected = candidates.filter(\.isSelected)
        let activeCandidates = selected.isEmpty ? Array(candidates.prefix(3)) : selected
        let candidateByIndex = Dictionary(uniqueKeysWithValues: activeCandidates.map { ($0.citationIndex, $0) })
        let candidateById = Dictionary(uniqueKeysWithValues: activeCandidates.map { ($0.messageId, $0) })

        let (prosePrefix, jsonString) = splitProseAndJson(from: rawText)
        if let jsonString,
           let data = jsonString.data(using: .utf8),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let title = nonEmpty(str(root, ["title", "report_title"])) ?? fallbackTitle(query: query, localeCode: localeCode)
            let recommendation = nonEmpty(str(root, ["executive_recommendation", "executiveRecommendation", "recommendation", "summary"]))
                ?? nonEmpty(prosePrefix) ?? fallbackSummary(candidates: activeCandidates, localeCode: localeCode)
            let winnerSummary = str(root, ["winner_summary", "winnerSummary", "recommended"]) ?? ""
            let riskSummary = str(root, ["highest_risk_summary", "highestRiskSummary", "highest_risk"]) ?? ""
            let openQuestions = strArray(root, ["open_questions", "openQuestions", "questions"])

            var columns = parseColumns(root["columns"] as? [[String: Any]], activeCandidates: activeCandidates, byId: candidateById, byIndex: candidateByIndex)
            if columns.isEmpty { columns = defaultColumns(from: activeCandidates) }
            let rows = parseRows(root["rows"] as? [[String: Any]], columns: columns)

            if !rows.isEmpty {
                return CrossInboxMatrixReport(
                    title: title, executiveRecommendation: recommendation, winnerSummary: winnerSummary,
                    highestRiskSummary: riskSummary, openQuestions: openQuestions, columns: columns, rows: rows,
                    reasoningTrace: reasoningTrace, isDemo: isDemo, targetLanguage: targetLanguage
                )
            }
        }

        return fallbackReport(
            proseText: prosePrefix.isEmpty ? rawText : prosePrefix,
            reasoningTrace: reasoningTrace,
            candidates: activeCandidates,
            query: query,
            targetLanguage: targetLanguage,
            localeCode: localeCode,
            isDemo: isDemo
        )
    }

    // MARK: - Exporters

    public static func exportMarkdown(
        report: CrossInboxMatrixReport,
        displayMode: CrossInboxMatrixCellDisplayMode,
        localeCode: String
    ) -> String {
        var lines: [String] = [
            "# \(report.title)", "",
            "> **\(CrossInboxMatrixL10n.string("cross_matrix.table.recommendation_title", localeCode: localeCode))**: \(report.executiveRecommendation)",
        ]
        if !report.winnerSummary.isEmpty {
            lines.append("- **\(CrossInboxMatrixL10n.string("cross_matrix.table.winner_label", localeCode: localeCode))**: \(report.winnerSummary)")
        }
        if !report.highestRiskSummary.isEmpty {
            lines.append("- **\(CrossInboxMatrixL10n.string("cross_matrix.table.risk_label", localeCode: localeCode))**: \(report.highestRiskSummary)")
        }
        lines.append("")

        let headerDimension = CrossInboxMatrixL10n.string("cross_matrix.table.criterion_header", localeCode: localeCode)
        let colHeaders = report.columns.map { "[#\($0.citationIndex)] \($0.entityLabel) (\($0.sourceLanguageCode))" }
        lines.append("| \(escapeMd(headerDimension)) | \(colHeaders.map(escapeMd).joined(separator: " | ")) |")
        lines.append("| --- | \(report.columns.map { _ in "---" }.joined(separator: " | ")) |")

        for row in report.rows {
            let dim = (displayMode == .bilingual && !row.criterionOriginal.isEmpty && row.criterionOriginal != row.criterion)
                ? "\(row.criterion) (\(row.criterionOriginal))" : row.criterion
            let cells = report.columns.map { col -> String in
                guard let cell = row.cell(for: col.id) else { return "—" }
                var text = "[\(cell.status.localizedBadge(localeCode: localeCode))] \(cell.translatedValue)"
                if displayMode == .bilingual, !cell.originalValue.isEmpty, cell.originalValue != cell.translatedValue {
                    text += " — *\(cell.originalValue)*"
                }
                return escapeMd(text)
            }
            lines.append("| \(escapeMd(dim)) | \(cells.joined(separator: " | ")) |")
        }

        if !report.openQuestions.isEmpty {
            lines.append("")
            lines.append("## \(CrossInboxMatrixL10n.format("cross_matrix.table.open_questions_title", localeCode: localeCode, Int64(report.openQuestions.count)))")
            lines.append(contentsOf: report.openQuestions.map { "- \($0)" })
        }
        return lines.joined(separator: "\n")
    }

    public static func exportCsv(report: CrossInboxMatrixReport) -> String {
        var header = ["Dimension", "Dimension (Original)"]
        for col in report.columns {
            header.append(contentsOf: [
                "[#\(col.citationIndex)] \(col.entityLabel) (\(col.sourceLanguageCode))",
                "[#\(col.citationIndex)] Original Excerpt",
                "[#\(col.citationIndex)] Status",
            ])
        }
        var lines = [header.map(escapeCsv).joined(separator: ",")]
        for row in report.rows {
            var fields = [row.criterion, row.criterionOriginal]
            for col in report.columns {
                if let cell = row.cell(for: col.id) {
                    fields.append(contentsOf: [cell.translatedValue, cell.originalValue, cell.status.rawValue])
                } else {
                    fields.append(contentsOf: ["—", "", "missing"])
                }
            }
            lines.append(fields.map(escapeCsv).joined(separator: ","))
        }
        return lines.joined(separator: "\n")
    }

    public static func composeBriefDraft(
        report: CrossInboxMatrixReport,
        displayMode: CrossInboxMatrixCellDisplayMode,
        localeCode: String
    ) -> (subject: String, body: String) {
        let prefix = CrossInboxMatrixL10n.string("cross_matrix.compose.subject_prefix", localeCode: localeCode)
        var sections = [
            CrossInboxMatrixL10n.string("cross_matrix.compose.section_summary", localeCode: localeCode),
            report.executiveRecommendation,
        ]
        if !report.winnerSummary.isEmpty {
            sections.append("• \(CrossInboxMatrixL10n.string("cross_matrix.table.winner_label", localeCode: localeCode)): \(report.winnerSummary)")
        }
        if !report.highestRiskSummary.isEmpty {
            sections.append("• \(CrossInboxMatrixL10n.string("cross_matrix.table.risk_label", localeCode: localeCode)): \(report.highestRiskSummary)")
        }
        sections.append(contentsOf: [
            "",
            CrossInboxMatrixL10n.string("cross_matrix.compose.section_matrix", localeCode: localeCode),
            exportMarkdown(report: report, displayMode: displayMode, localeCode: localeCode),
        ])
        if !report.openQuestions.isEmpty {
            sections.append("")
            sections.append(CrossInboxMatrixL10n.string("cross_matrix.compose.section_questions", localeCode: localeCode))
            for (idx, q) in report.openQuestions.enumerated() { sections.append("\(idx + 1). \(q)") }
        }
        sections.append("")
        sections.append(CrossInboxMatrixL10n.string("cross_matrix.compose.section_sources", localeCode: localeCode))
        for col in report.columns {
            sections.append("[#\(col.citationIndex)] \(col.entityLabel) — \(col.senderLabel) (\(col.sourceLanguageCode), \(col.dateLabel))")
        }
        return ("\(prefix) \(report.title)", sections.joined(separator: "\n"))
    }

    // MARK: - Demo Streaming Showcase

    public static func demoStreamingChunks(
        preset: CrossInboxMatrixPreset,
        query: String,
        candidates: [CrossInboxMatrixCandidate],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> (reasoningSteps: [String], summaryChunks: [String], report: CrossInboxMatrixReport) {
        let report = demoReport(preset: preset, query: query, candidates: candidates, targetLanguage: targetLanguage, localeCode: localeCode)
        let isZh = targetLanguage == .zhHans
        let reasoningSteps: [String] = isZh
            ? [
                "1. 检测到 3 封跨语种候选邮件：[#1] 英文 AWS 报价、[#2] 日文东京节点 SLA、[#3] 中文合规与 TCO 评估。\n",
                "2. 汇率与计费周期归一化：AWS $148,000/yr；NTT 東京ノード ¥20.16M/yr ≈ $134,000/yr；国内混合云 ¥920,000/yr ≈ $128,000/yr。\n",
                "3. 识别条款盲区与风险：[#1] 120 TB 超额按 15% 加价；[#2] 需提前 60 天书面解约；[#3] 等保三级完备但缺少跨境日志留存说明。\n",
                "4. 生成双语对照矩阵与 3 条高管待追问清单。\n",
            ]
            : [
                "1. Normalized 3 multilingual threads: [#1] EN AWS Quote, [#2] JA Tokyo Node SLA, [#3] ZH Compliance & TCO.\n",
                "2. Currency normalization: AWS $148K/yr; NTT Tokyo ¥20.16M/yr (~$134K/yr); Hybrid CN ¥920K/yr (~$128K/yr).\n",
                "3. Flagged risk clauses: [#1] +15% overage >120TB; [#2] 60-day termination notice; [#3] 99.9% SLA cap + unclear log residency.\n",
                "4. Assembling bilingual side-by-side matrix and follow-up questions.\n",
            ]

        let fullSummary = report.executiveRecommendation + "\n\n```json\n{ \"status\": \"streaming_structured_matrix\" }\n```"
        let summaryChunks = stride(from: 0, to: fullSummary.count, by: 16).map { start -> String in
            let sIdx = fullSummary.index(fullSummary.startIndex, offsetBy: start)
            let eIdx = fullSummary.index(sIdx, offsetBy: min(16, fullSummary.distance(from: sIdx, to: fullSummary.endIndex)))
            return String(fullSummary[sIdx..<eIdx])
        }
        return (reasoningSteps, summaryChunks, report)
    }

    public static func demoReport(
        preset: CrossInboxMatrixPreset,
        query: String,
        candidates: [CrossInboxMatrixCandidate],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> CrossInboxMatrixReport {
        let selected = candidates.filter(\.isSelected)
        let active = selected.isEmpty ? demoCandidates(localeCode: localeCode) : selected
        let defaults = demoCandidates(localeCode: localeCode)
        let col1 = active.indices.contains(0) ? active[0] : defaults[0]
        let col2 = active.indices.contains(1) ? active[1] : defaults[1]
        let col3 = active.indices.contains(2) ? active[2] : defaults[2]

        let isZh = targetLanguage == .zhHans
        let isJa = targetLanguage == .ja
        let isDe = targetLanguage == .de
        let isFr = targetLanguage == .fr

        let columns = [
            CrossInboxMatrixColumn(id: col1.messageId, citationIndex: col1.citationIndex, messageId: col1.messageId, entityLabel: "AWS Enterprise", senderLabel: col1.senderLabel, sourceLanguageCode: col1.sourceLanguageCode, dateLabel: col1.dateLabel),
            CrossInboxMatrixColumn(id: col2.messageId, citationIndex: col2.citationIndex, messageId: col2.messageId, entityLabel: isZh ? "NTT 东京节点" : "NTT Tokyo Node", senderLabel: col2.senderLabel, sourceLanguageCode: col2.sourceLanguageCode, dateLabel: col2.dateLabel),
            CrossInboxMatrixColumn(id: col3.messageId, citationIndex: col3.citationIndex, messageId: col3.messageId, entityLabel: isZh ? "合规混合云评估" : "APAC Hybrid Cloud", senderLabel: col3.senderLabel, sourceLanguageCode: col3.sourceLanguageCode, dateLabel: col3.dateLabel),
        ]

        let title = isZh ? "跨语种云节点方案与 SLA 双语对比矩阵"
            : (isJa ? "多言語クラウド提案・SLA 比較マトリクス"
            : (isDe ? "Mehrsprachige Cloud-Angebots- & SLA-Matrix"
            : (isFr ? "Matrice multilingue Offres Cloud & SLA" : "Multilingual Cloud Vendor & SLA Comparison Matrix")))

        let recommendation = isZh
            ? "综合性价比与高可用性，建议优先推进 [#2] NTT 东京节点（99.99% SLA、10 个工作日交付、年化约 $134K），但须在签约前将 60 天解约通知期缩短至 30 天；[#1] AWS 方案可作备选，但需锁定 120 TB 超额流量费率上限。"
            : (isJa ? "[#2] 東京ノード専有プラン（99.99% SLA・約10営業日開通・年額約$134K）が最有力です。契約前に60日前解約通知の短縮交渉を推奨します。"
            : "Recommend advancing [#2] NTT Tokyo Node (99.99% SLA, 10-business-day provisioning, ~$134K/yr) while negotiating its 60-day termination notice to 30 days. [#1] AWS Enterprise ($148K/yr) is a strong fallback once burst overage (>120 TB) is capped.")

        typealias DemoCellSpec = (tr: String, orig: String, status: CrossInboxMatrixCellStatus, note: String)
        let specs: [(id: String, crit: String, origCrit: String, c1: DemoCellSpec, c2: DemoCellSpec, c3: DemoCellSpec)] = [
            (
                "cost", isZh ? "年度总成本（USD 归一）" : (isJa ? "年間総コスト (USD換算)" : "Annual TCO (Normalized)"), "Annual TCO",
                (isZh ? "$148,000 / 年（月付 $12,333）" : "$148,000 / yr ($12,333/mo)", "$148,000/yr ($12,333/mo) Enterprise Plan", .neutral, isZh ? "较基准高 15.6%" : "+15.6% vs lowest"),
                (isZh ? "约 $134,000 / 年（¥1,680,000 / 月）" : "~$134,000 / yr (¥1,680,000/mo)", "月額 ¥1,680,000（年額 ¥20.16M）", .neutral, isZh ? "含专属节点硬件" : "Dedicated Tokyo node"),
                (isZh ? "约 $128,000 / 年（¥920,000 / 年）" : "~$128,000 / yr (¥920,000/yr)", "国产混合云备选方案年费 ¥920,000", .best, isZh ? "账面年费最低" : "Lowest headline fee")
            ),
            (
                "sla", isZh ? "可用性 SLA 与响应时效" : (isJa ? "稼働率 SLA・一次応答" : "Uptime SLA & Response"), "SLA & Support",
                (isZh ? "99.95% 计算 SLA" : "99.95% Compute SLA", "99.95% Compute SLA", .neutral, isZh ? "标准企业支持" : "Standard tier"),
                (isZh ? "99.99% SLA · 15 分钟一次响应" : "99.99% SLA · <15 min response", "稼働率保証 99.99% SLA（15分以内一次応答）", .best, isZh ? "三方中最高保障" : "Highest uptime"),
                (isZh ? "99.9% SLA（赔付上限 5%）" : "99.9% SLA (5% credit cap)", "99.9% SLA 赔付上限仅 5%", .risk, isZh ? "赔付力度偏弱" : "Low credit cap")
            ),
            (
                "leadtime", isZh ? "上线与迁移交付周期" : (isJa ? "導入・開通リードタイム" : "Onboarding Lead Time"), "Delivery Timeline",
                (isZh ? "3 周完成迁移上线" : "3-week migration onboarding", "3-week migration onboarding", .neutral, ""),
                (isZh ? "最快 10 个工作日开通" : "10 business days provisioning", "最短10営業日で開通可能", .best, isZh ? "交付最快" : "Fastest go-live"),
                (isZh ? "需 6 周双活改造周期" : "6-week active-active refactor", "需 6 周双活改造周期", .risk, isZh ? "工期较长" : "Longest ramp")
            ),
            (
                "compliance", isZh ? "安全合规与数据驻留" : (isJa ? "セキュリティ・データ越境" : "Compliance & Residency"), "Security & Compliance",
                (isZh ? "未在报价中提及等保/区域驻留" : "Not specified in quote email", "Not mentioned in Q2 quote thread", .missing, isZh ? "需补充 DPA 附录" : "Needs DPA check"),
                (isZh ? "东京本地物理专有节点" : "Dedicated Tokyo local residency", "東京ノード専有プラン", .neutral, isZh ? "符合 APPI 数据本地化" : "APPI aligned"),
                (isZh ? "已过等保三级 + ISO 27001" : "MLPS Level 3 + ISO 27001", "已通过等保三级与 ISO 27001", .best, isZh ? "跨境日志地点未明" : "Log region unclear")
            ),
            (
                "clauses", isZh ? "隐藏条款与商务风险" : (isJa ? "契約リスク・制約事項" : "Commercial Risks & Clauses"), "Contract Risks",
                (isZh ? "超 120 TB 流量加收 15% 溢价" : "+15% burst overage > 120 TB", "15% burst overage fee if traffic exceeds 120 TB", .risk, isZh ? "峰值账单风险" : "Peak cost exposure"),
                (isZh ? "解约需提前 60 天书面通知" : "60-day prior termination notice", "契約解除は60日前通知が必要", .risk, isZh ? "建议谈至 30 天" : "Negotiate to 30d"),
                (isZh ? "未明确跨境审计日志留存地" : "Cross-border log region omitted", "未明确跨境日志留存地点", .missing, isZh ? "需法务书面澄清" : "Legal follow-up")
            ),
        ]

        let rows = specs.map { spec in
            CrossInboxMatrixRow(
                id: spec.id,
                criterion: spec.crit,
                criterionOriginal: spec.origCrit,
                cells: [
                    CrossInboxMatrixCell(columnId: col1.messageId, translatedValue: spec.c1.tr, originalValue: spec.c1.orig, status: spec.c1.status, note: spec.c1.note),
                    CrossInboxMatrixCell(columnId: col2.messageId, translatedValue: spec.c2.tr, originalValue: spec.c2.orig, status: spec.c2.status, note: spec.c2.note),
                    CrossInboxMatrixCell(columnId: col3.messageId, translatedValue: spec.c3.tr, originalValue: spec.c3.orig, status: spec.c3.status, note: spec.c3.note),
                ]
            )
        }

        let openQuestions = isZh
            ? [
                "向 [#1] AWS 确认 120 TB 超额流量费是否可按年度总量池化或设置 5% 上限。",
                "与 [#2] NTT 东京节点确认 60 天解约通知期能否缩短至 30 天，并明确日元汇率锁定机制。",
                "向 [#3] 法务合规组追问：跨境访问审计日志是否强制留在境内还是支持日本节点脱敏副本。",
            ]
            : [
                "Ask [#1] AWS whether the 120 TB threshold can be pooled annually with a burst fee cap.",
                "Negotiate with [#2] NTT Tokyo Node to shorten the 60-day cancellation window to 30 days.",
                "Clarify with [#3] Security Compliance where cross-border audit logs are stored and retained.",
            ]

        return CrossInboxMatrixReport(
            title: title,
            executiveRecommendation: recommendation,
            winnerSummary: isZh ? "[#2] NTT 东京节点：99.99% 最高 SLA 与 10 日最快交付" : "[#2] NTT Tokyo Node: 99.99% top SLA & 10-day go-live",
            highestRiskSummary: isZh ? "[#3] 合规混合云：SLA 仅 99.9% 且跨境日志归属未写明" : "[#3] APAC Hybrid: 99.9% SLA & unclear cross-border log residency",
            openQuestions: openQuestions,
            columns: columns,
            rows: rows,
            reasoningTrace: isZh
                ? "已对 3 封多语种邮件完成货币单位（USD）与 SLA 指标对齐，并标注优胜项与隐性合同风险。"
                : "Normalized 3 multilingual proposals to annual USD TCO and aligned SLA, lead time, and contract risk clauses.",
            isDemo: true,
            targetLanguage: targetLanguage
        )
    }

    // MARK: - Private Parsing & Formatting Helpers

    private static func parseColumns(
        _ rawCols: [[String: Any]]?,
        activeCandidates: [CrossInboxMatrixCandidate],
        byId: [String: CrossInboxMatrixCandidate],
        byIndex: [Int: CrossInboxMatrixCandidate]
    ) -> [CrossInboxMatrixColumn] {
        guard let rawCols else { return [] }
        return rawCols.enumerated().map { idx, obj in
            let citIdx = intVal(obj, ["citation_index", "citationIndex", "index"]) ?? (idx + 1)
            let msgId = str(obj, ["message_id", "messageId"]) ?? ""
            let matched = byId[msgId] ?? byIndex[citIdx] ?? (idx < activeCandidates.count ? activeCandidates[idx] : nil)
            let resolvedIndex = matched?.citationIndex ?? citIdx
            let resolvedId = matched?.messageId ?? (msgId.isEmpty ? "col-\(resolvedIndex)" : msgId)
            let entity = nonEmpty(str(obj, ["entity_label", "entityLabel", "label", "name"])) ?? matched?.senderLabel ?? "#\(resolvedIndex)"
            let sender = nonEmpty(str(obj, ["sender_label", "senderLabel", "sender"])) ?? matched?.senderLabel ?? entity
            let lang = nonEmpty(str(obj, ["source_language_code", "sourceLanguageCode", "lang"]))?.uppercased() ?? matched?.sourceLanguageCode ?? "EN"
            let dateLabel = nonEmpty(str(obj, ["date_label", "dateLabel", "date"])) ?? matched?.dateLabel ?? ""
            return CrossInboxMatrixColumn(id: resolvedId, citationIndex: resolvedIndex, messageId: resolvedId, entityLabel: entity, senderLabel: sender, sourceLanguageCode: lang, dateLabel: dateLabel)
        }
    }

    private static func parseRows(_ rawRows: [[String: Any]]?, columns: [CrossInboxMatrixColumn]) -> [CrossInboxMatrixRow] {
        guard let rawRows else { return [] }
        let colByIndex = Dictionary(uniqueKeysWithValues: columns.map { ($0.citationIndex, $0) })
        return rawRows.enumerated().map { rowIdx, obj in
            let criterion = nonEmpty(str(obj, ["criterion", "dimension", "name"])) ?? "Dimension \(rowIdx + 1)"
            let criterionOriginal = str(obj, ["criterion_original", "criterionOriginal"]) ?? ""
            var parsedCells: [CrossInboxMatrixCell] = []
            if let rawCells = obj["cells"] as? [[String: Any]] {
                for (cellIdx, cellObj) in rawCells.enumerated() {
                    let citIdx = intVal(cellObj, ["citation_index", "citationIndex"]) ?? (cellIdx + 1)
                    let colIdRaw = str(cellObj, ["column_id", "columnId", "message_id", "messageId"])
                    let matchedCol = colIdRaw.flatMap { id in columns.first(where: { $0.id == id || $0.messageId == id }) }
                        ?? colByIndex[citIdx] ?? (cellIdx < columns.count ? columns[cellIdx] : nil)
                    guard let col = matchedCol else { continue }
                    parsedCells.append(
                        CrossInboxMatrixCell(
                            columnId: col.id,
                            translatedValue: nonEmpty(str(cellObj, ["translated_value", "translatedValue", "value"])) ?? "—",
                            originalValue: str(cellObj, ["original_value", "originalValue", "source"]) ?? "",
                            status: CrossInboxMatrixCellStatus.from(raw: str(cellObj, ["status"]) ?? "neutral"),
                            note: str(cellObj, ["note"]) ?? ""
                        )
                    )
                }
            }
            let filled = columns.map { col in
                parsedCells.first(where: { $0.columnId == col.id })
                    ?? CrossInboxMatrixCell(columnId: col.id, translatedValue: "—", originalValue: "", status: .missing)
            }
            return CrossInboxMatrixRow(id: "row-\(rowIdx)", criterion: criterion, criterionOriginal: criterionOriginal, cells: filled)
        }
    }

    private static func tokenize(_ text: String) -> [String] {
        var seen = Set<String>()
        var tokens: [String] = []
        for w in text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted) where w.count >= 2 {
            if seen.insert(w).inserted { tokens.append(w) }
        }
        return tokens
    }

    private static func formatShortDate(_ date: Date, localeCode: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: localeCode)
        formatter.dateFormat = localeCode.lowercased().hasPrefix("zh") ? "MM/dd" : "MMM d"
        return formatter.string(from: date)
    }

    private static func splitProseAndJson(from raw: String) -> (prose: String, json: String?) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", nil) }
        if let fenceStart = trimmed.range(of: "```json") ?? trimmed.range(of: "```") {
            let prose = String(trimmed[..<fenceStart.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let afterTag = trimmed[fenceStart.upperBound...]
            let json = (afterTag.range(of: "```").map { String(afterTag[..<$0.lowerBound]) } ?? String(afterTag))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (prose, json)
        }
        if let first = trimmed.firstIndex(of: "{"), let last = trimmed.lastIndex(of: "}"), first < last {
            return (String(trimmed[..<first]).trimmingCharacters(in: .whitespacesAndNewlines), String(trimmed[first...last]))
        }
        return (trimmed, nil)
    }

    private static func defaultColumns(from candidates: [CrossInboxMatrixCandidate]) -> [CrossInboxMatrixColumn] {
        candidates.map {
            CrossInboxMatrixColumn(id: $0.messageId, citationIndex: $0.citationIndex, messageId: $0.messageId, entityLabel: $0.senderLabel, senderLabel: $0.senderLabel, sourceLanguageCode: $0.sourceLanguageCode, dateLabel: $0.dateLabel)
        }
    }

    private static func fallbackTitle(query: String, localeCode: String) -> String {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return String(trimmed.prefix(72)) }
        return localeCode.lowercased().hasPrefix("zh") ? "跨邮件双语对比矩阵" : "Cross-Inbox Bilingual Matrix"
    }

    private static func fallbackSummary(candidates: [CrossInboxMatrixCandidate], localeCode: String) -> String {
        let refs = candidates.map { "[#\($0.citationIndex)] \($0.senderLabel)" }.joined(separator: " / ")
        return localeCode.lowercased().hasPrefix("zh")
            ? "已完成对 \(candidates.count) 封多语种邮件（\(refs)）的摘要对比整理。"
            : "Synthesized comparison snapshot across \(candidates.count) multilingual emails (\(refs))."
    }

    private static func fallbackReport(
        proseText: String, reasoningTrace: String, candidates: [CrossInboxMatrixCandidate],
        query: String, targetLanguage: TranslationTargetLanguage, localeCode: String, isDemo: Bool
    ) -> CrossInboxMatrixReport {
        let isZh = targetLanguage == .zhHans || localeCode.lowercased().hasPrefix("zh")
        let rows = [
            CrossInboxMatrixRow(
                id: "fallback-subject", criterion: isZh ? "邮件主题" : "Email Subject", criterionOriginal: "Subject",
                cells: candidates.map { CrossInboxMatrixCell(columnId: $0.messageId, translatedValue: $0.subject, originalValue: $0.subject, status: .neutral, note: $0.sourceLanguageCode) }
            ),
            CrossInboxMatrixRow(
                id: "fallback-excerpt", criterion: isZh ? "关键摘要" : "Key Excerpt", criterionOriginal: "Snippet",
                cells: candidates.map { CrossInboxMatrixCell(columnId: $0.messageId, translatedValue: $0.snippet.isEmpty ? "—" : $0.snippet, originalValue: $0.snippet, status: $0.snippet.isEmpty ? .missing : .neutral, note: $0.dateLabel) }
            ),
        ]
        return CrossInboxMatrixReport(
            title: fallbackTitle(query: query, localeCode: localeCode),
            executiveRecommendation: nonEmpty(proseText) ?? fallbackSummary(candidates: candidates, localeCode: localeCode),
            columns: defaultColumns(from: candidates), rows: rows, reasoningTrace: reasoningTrace, isDemo: isDemo, targetLanguage: targetLanguage
        )
    }

    private static func str(_ dict: [String: Any], _ keys: [String]) -> String? {
        for k in keys { if let s = dict[k] as? String { return s } }
        return nil
    }

    private static func intVal(_ dict: [String: Any], _ keys: [String]) -> Int? {
        for k in keys {
            if let i = dict[k] as? Int { return i }
            if let s = dict[k] as? String, let i = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return i }
        }
        return nil
    }

    private static func strArray(_ dict: [String: Any], _ keys: [String]) -> [String] {
        for k in keys {
            if let arr = dict[k] as? [String] {
                return arr.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            }
        }
        return []
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let t = value?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }

    private static func escapeMd(_ value: String) -> String {
        value.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
    }

    private static func escapeCsv(_ value: String) -> String {
        "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\""
    }
}
