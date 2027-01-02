import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift engine for AI Semantic Redline auditing, local heuristic delta extraction,
/// cross-language sign-off/pushback drafting, factual preservation checking, and `--demo` fixtures.
public enum AttachmentDiffAiEngine: Sendable {
    // MARK: - Cache Key & Serialization

    public static func cacheKey(
        olderId: String,
        newerId: String,
        targetLanguage: TranslationTargetLanguage,
        report: AttachmentDiffReport
    ) -> String {
        let sig = "\(report.stats.addedLines)_\(report.stats.removedLines)_\(report.stats.modifiedLines)_\(report.csvChanges.count)"
        return "att_vdiff_ai:\(olderId):\(newerId):\(targetLanguage.rawValue):\(sig)"
    }

    public static func encodeReport(_ report: AttachmentDiffAiReport) -> String? {
        guard let data = try? JSONEncoder().encode(report) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeReport(_ json: String) -> AttachmentDiffAiReport? {
        guard let data = json.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(AttachmentDiffAiReport.self, from: data)
    }

    // MARK: - Language Detection

    public static func detectCounterpartyLanguage(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        report: AttachmentDiffReport
    ) -> TranslationTargetLanguage {
        let sampleLines = report.lines.filter(\.isChanged).prefix(12).map { $0.newText.isEmpty ? $0.oldText : $0.newText }
        let sample = ([newer.subject, older.subject] + sampleLines)
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return .en }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        guard let dominant = recognizer.dominantLanguage else { return .en }
        switch dominant {
        case .simplifiedChinese, .traditionalChinese: return .zhHans
        case .japanese: return .ja
        case .korean: return .ko
        case .french: return .fr
        case .german: return .de
        case .spanish: return .es
        default: return .en
        }
    }

    // MARK: - Compact Diff Digest & Prompts

    public static func buildCompactDiffDigest(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        report: AttachmentDiffReport,
        maxChars: Int = 6_500
    ) -> String {
        var parts: [String] = [
            "OLDER: \(older.filename) | Sender: \(older.displaySender) | Subject: \(older.subject)",
            "NEWER: \(newer.filename) | Sender: \(newer.displaySender) | Subject: \(newer.subject)",
            "STATS: similarity=\(Int((report.stats.similarityRatio * 100).rounded()))%, +\(report.stats.addedLines) -\(report.stats.removedLines) ~\(report.stats.modifiedLines), csv_changes=\(report.csvChanges.count)",
        ]

        if report.isCsvModeAvailable && !report.csvChanges.isEmpty {
            parts.append("CSV_CELL_DIFFS:")
            for cell in report.csvChanges.prefix(40) {
                parts.append("  row=\(cell.rowIndex) col=\"\(cell.columnHeader)\" status=\(cell.status.rawValue) old=\"\(cell.oldValue)\" new=\"\(cell.newValue)\"")
            }
        }

        let changedLines = report.lines.filter(\.isChanged)
        if !changedLines.isEmpty {
            parts.append("LINE_HUNKS:")
            for line in changedLines.prefix(70) {
                switch line.kind {
                case .added:
                    parts.append("  [line_id=\(line.id)] + \(line.newText)")
                case .removed:
                    parts.append("  [line_id=\(line.id)] - \(line.oldText)")
                case .modified:
                    parts.append("  [line_id=\(line.id)] - \(line.oldText)  ==>  + \(line.newText)")
                case .unchanged:
                    break
                }
            }
        }

        let joined = parts.joined(separator: "\n")
        if joined.count <= maxChars { return joined }
        return String(joined.prefix(maxChars - 16)) + "\n...[truncated]"
    }

    public static func buildRedlinePrompt(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        report: AttachmentDiffReport,
        targetLanguage: TranslationTargetLanguage
    ) -> String {
        let digest = buildCompactDiffDigest(older: older, newer: newer, report: report)
        return """
        You are an expert commercial contract, pricing, and legal redline auditor.
        Analyze the following attachment version diff and return STRICTLY ONE valid JSON object (no markdown fences, no commentary).
        Write all human-readable explanations, headlines, summaries, and recommended actions in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)).

        Required JSON schema:
        {
          "overall_risk": "low" | "medium" | "high" | "critical",
          "detected_source_language": "en" | "zh-Hans" | "ja" | "ko" | "fr" | "de" | "es",
          "executive_headline": "1 concise sentence headline",
          "executive_summary": "2-4 plain-language sentences summarizing commercial/legal impact",
          "numeric_deltas": [
            {
              "label": "short metric/term name",
              "before_value": "exact old value",
              "after_value": "exact new value",
              "delta_summary": "e.g. +19.4% or +15 days",
              "risk_level": "low" | "medium" | "high" | "critical"
            }
          ],
          "changes": [
            {
              "title": "concise clause/row title",
              "category": "pricing" | "liability" | "deadline" | "scope" | "compliance" | "editorial",
              "risk_level": "low" | "medium" | "high" | "critical",
              "old_excerpt": "exact old excerpt",
              "new_excerpt": "exact new excerpt",
              "bilingual_explanation": "why this matters commercially or legally",
              "recommended_action": "concrete next step or counter-proposal",
              "target_line_index": 0,
              "target_csv_row_index": null
            }
          ]
        }

        Rules:
        - Use exact `line_id` integers from LINE_HUNKS for `target_line_index` (or null), and exact `row` integers from CSV_CELL_DIFFS for `target_csv_row_index` (or null).
        - Preserve exact currency symbols, numbers, percentages, and dates.
        - Order `changes` from highest risk to lowest risk (max 8 items).

        DIFF DIGEST:
        \(digest)
        """
    }

    public static func buildSignOffPrompt(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        aiReport: AttachmentDiffAiReport,
        selectedChanges: [AttachmentDiffSemanticChange],
        intent: AttachmentDiffSignOffIntent,
        tone: AttachmentDiffSignOffTone,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage
    ) -> String {
        let changeLines = selectedChanges.enumerated().map { idx, ch in
            "\(idx + 1). [\(ch.category.rawValue)/\(ch.riskLevel.rawValue)] \(ch.title): Before=\"\(ch.oldExcerpt)\" | After=\"\(ch.newExcerpt)\" | Note=\(ch.bilingualExplanation) | Action=\(ch.recommendedAction)"
        }.joined(separator: "\n")

        return """
        You are a senior cross-border commercial negotiator.
        Draft an email response regarding the version update from "\(older.filename)" to "\(newer.filename)".
        Return STRICTLY ONE valid JSON object (no markdown fences, no prose).

        Parameters:
        - Intent: \(intent.rawValue)
        - Tone: \(tone.rawValue)
        - Target Email Language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        - Back-Translation Language (user's native verification): \(nativeLanguage.nativeName) (\(nativeLanguage.rawValue))
        - Overall Audit Headline: \(aiReport.executiveHeadline)

        Cited Changes to address accurately:
        \(changeLines.isEmpty ? "Reference overall comparison between \(older.filename) and \(newer.filename)." : changeLines)

        Required JSON schema:
        {
          "subject": "email subject in \(targetLanguage.nativeName)",
          "body": "polite, clear, ready-to-send email body in \(targetLanguage.nativeName) (without placeholder brackets unless truly unknown)",
          "back_translation_subject": "faithful translation of subject in \(nativeLanguage.nativeName)",
          "back_translation_body": "faithful translation of body in \(nativeLanguage.nativeName)"
        }

        CRITICAL: Preserve all currency amounts, percentages, dates, Net terms, and version names verbatim in both the draft and back-translation.
        """
    }

    // MARK: - Tolerant JSON Parsers

    public static func parseRedlineResponse(
        _ rawText: String,
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        report: AttachmentDiffReport,
        targetLanguage: TranslationTargetLanguage
    ) -> AttachmentDiffAiReport? {
        guard let obj = extractJsonObject(from: rawText) else { return nil }

        let overallRisk = parseRisk(stringValue(obj, keys: ["overall_risk", "overallRisk"]) ?? "medium")
        let detectedLang = stringValue(obj, keys: ["detected_source_language", "detectedSourceLanguage"]) ?? "en"
        let headline = stringValue(obj, keys: ["executive_headline", "executiveHeadline"]) ?? ""
        let summary = stringValue(obj, keys: ["executive_summary", "executiveSummary"]) ?? ""
        guard !headline.isEmpty || !summary.isEmpty else { return nil }

        let deltas: [AttachmentDiffNumericDelta] = (arrayValue(obj, keys: ["numeric_deltas", "numericDeltas"]) ?? [])
            .enumerated().compactMap { idx, item in
                guard let label = stringValue(item, keys: ["label", "name"]) else { return nil }
                return AttachmentDiffNumericDelta(
                    id: "delta-\(idx)", label: label,
                    beforeValue: stringValue(item, keys: ["before_value", "beforeValue", "old"]) ?? "—",
                    afterValue: stringValue(item, keys: ["after_value", "afterValue", "new"]) ?? "—",
                    deltaSummary: stringValue(item, keys: ["delta_summary", "deltaSummary", "delta"]) ?? "",
                    riskLevel: parseRisk(stringValue(item, keys: ["risk_level", "riskLevel"]) ?? "medium")
                )
            }

        var changes: [AttachmentDiffSemanticChange] = (arrayValue(obj, keys: ["changes", "clauses", "findings"]) ?? [])
            .enumerated().compactMap { idx, item in
                guard let title = stringValue(item, keys: ["title", "name"]) else { return nil }
                let oldExcerpt = stringValue(item, keys: ["old_excerpt", "oldExcerpt", "before"]) ?? ""
                let newExcerpt = stringValue(item, keys: ["new_excerpt", "newExcerpt", "after"]) ?? ""
                var lineIdx = intValue(item, keys: ["target_line_index", "targetLineIndex", "line_id"])
                if let l = lineIdx, l < 0 || l >= report.lines.count { lineIdx = nil }
                if lineIdx == nil && !newExcerpt.isEmpty { lineIdx = bestMatchingLineId(excerpt: newExcerpt, in: report.lines) }
                var csvRow = intValue(item, keys: ["target_csv_row_index", "targetCsvRowIndex", "row_index"])
                if let r = csvRow, !report.csvChanges.contains(where: { $0.rowIndex == r }) { csvRow = nil }
                return AttachmentDiffSemanticChange(
                    id: "ai-change-\(idx)", title: title,
                    category: parseCategory(stringValue(item, keys: ["category"]) ?? "editorial"),
                    riskLevel: parseRisk(stringValue(item, keys: ["risk_level", "riskLevel"]) ?? "medium"),
                    oldExcerpt: oldExcerpt, newExcerpt: newExcerpt,
                    bilingualExplanation: stringValue(item, keys: ["bilingual_explanation", "bilingualExplanation", "explanation"]) ?? "",
                    recommendedAction: stringValue(item, keys: ["recommended_action", "recommendedAction", "action"]) ?? "",
                    targetLineIndex: lineIdx, targetCsvRowIndex: csvRow
                )
            }
        changes.sort { $0.riskLevel.sortRank > $1.riskLevel.sortRank }

        return AttachmentDiffAiReport(
            olderId: older.id, newerId: newer.id, targetLanguageCode: targetLanguage.rawValue,
            detectedSourceLanguage: detectedLang, overallRisk: overallRisk,
            executiveHeadline: headline.isEmpty ? summary : headline,
            executiveSummary: summary.isEmpty ? headline : summary,
            numericDeltas: deltas, changes: changes, isHeuristicFallback: false
        )
    }

    public static func parseSignOffResponse(
        _ rawText: String,
        fallbackSubject: String,
        selectedChanges: [AttachmentDiffSemanticChange],
        intent: AttachmentDiffSignOffIntent,
        tone: AttachmentDiffSignOffTone,
        targetLanguage: TranslationTargetLanguage,
        sourceTexts: [String]
    ) -> AttachmentDiffSignOffDraft? {
        guard let obj = extractJsonObject(from: rawText) else { return nil }
        let subject = stringValue(obj, keys: ["subject"]) ?? ""
        guard let body = stringValue(obj, keys: ["body"]) else { return nil }
        let resolvedSubject = subject.isEmpty ? fallbackSubject : subject
        let backSubj = stringValue(obj, keys: ["back_translation_subject", "backTranslationSubject"]) ?? resolvedSubject
        let backBody = stringValue(obj, keys: ["back_translation_body", "backTranslationBody"]) ?? body
        let checks = verifyFactualPreservation(sourceTexts: sourceTexts, draftText: "\(resolvedSubject)\n\(body)")
        return AttachmentDiffSignOffDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage,
            subject: resolvedSubject, body: body,
            backTranslationSubject: backSubj, backTranslationBody: backBody,
            factualChecks: checks, citedChangeIds: selectedChanges.map(\.id)
        )
    }

    // MARK: - Deterministic Local Heuristic Fallback

    public static func heuristicFallbackReport(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        report: AttachmentDiffReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> AttachmentDiffAiReport {
        let isZh = targetLanguage == .zhHans || localeCode.lowercased().hasPrefix("zh")
        let detected = detectCounterpartyLanguage(older: older, newer: newer, report: report)

        var deltas: [AttachmentDiffNumericDelta] = []
        var changes: [AttachmentDiffSemanticChange] = []

        if report.isCsvModeAvailable && !report.csvChanges.isEmpty {
            let numericCols = report.csvChanges.filter {
                parseNumericScalar($0.oldValue) != nil || parseNumericScalar($0.newValue) != nil
            }
            for (idx, cell) in numericCols.prefix(6).enumerated() {
                let oldVal = cell.oldValue.isEmpty ? "0" : cell.oldValue
                let newVal = cell.newValue.isEmpty ? "0" : cell.newValue
                let oldNum = parseNumericScalar(cell.oldValue)
                let newNum = parseNumericScalar(cell.newValue)
                var deltaText = cell.status.rawValue.capitalized
                var risk: AttachmentDiffRiskLevel = .medium
                if let o = oldNum, let n = newNum, o != 0 {
                    let pct = ((n - o) / abs(o)) * 100.0
                    let sign = pct >= 0 ? "+" : ""
                    deltaText = String(format: "%@%.1f%%", sign, pct)
                    risk = abs(pct) >= 15.0 ? .high : .medium
                } else if cell.status == .added || cell.status == .removed {
                    risk = .high
                }
                deltas.append(AttachmentDiffNumericDelta(
                    id: "h-csv-\(idx)", label: "\(cell.columnHeader) (Row \(cell.rowIndex))",
                    beforeValue: oldVal, afterValue: newVal, deltaSummary: deltaText, riskLevel: risk
                ))
            }
        }

        let changedLines = report.lines.filter(\.isChanged)
        for (idx, line) in changedLines.prefix(10).enumerated() {
            let oldText = line.oldText.trimmingCharacters(in: .whitespacesAndNewlines)
            let newText = line.newText.trimmingCharacters(in: .whitespacesAndNewlines)
            let combined = "\(oldText) \(newText)".lowercased()
            let category = classifyLineCategory(combined)
            let risk = classifyLineRisk(combined, category: category)

            if deltas.count < 6, let firstOld = extractKeyFactTokens(oldText).first,
               let firstNew = extractKeyFactTokens(newText).first, firstOld.token != firstNew.token {
                deltas.append(AttachmentDiffNumericDelta(
                    id: "h-line-delta-\(idx)",
                    label: AttachmentDiffAiL10n.string(category.l10nKey, localeCode: targetLanguage.rawValue),
                    beforeValue: firstOld.token, afterValue: firstNew.token,
                    deltaSummary: isZh ? "条款数值变化" : "Clause change", riskLevel: risk
                ))
            }

            if changes.count < 6 {
                let lineNum = line.newLineNumber ?? line.oldLineNumber ?? (idx + 1)
                let explanation = isZh ? "第 \(lineNum) 行内容发生变更，建议人工复核商务与履约影响。" : "Line \(lineNum) was revised; review commercial and legal obligations."
                let action = isZh ? "核对前后文本数值及责任归属，必要时在签署前发起确认。" : "Verify exact figures and confirm acceptability before sign-off."
                changes.append(AttachmentDiffSemanticChange(
                    id: "h-change-\(idx)", title: heuristicTitle(category: category, line: line, isZh: isZh),
                    category: category, riskLevel: risk,
                    oldExcerpt: oldText.isEmpty ? "—" : oldText, newExcerpt: newText.isEmpty ? "—" : newText,
                    bilingualExplanation: explanation, recommendedAction: action,
                    targetLineIndex: line.id,
                    targetCsvRowIndex: report.csvChanges.first(where: { !$0.newValue.isEmpty && newText.contains($0.newValue) })?.rowIndex
                ))
            }
        }

        changes.sort { $0.riskLevel.sortRank > $1.riskLevel.sortRank }
        let maxChangeRisk: AttachmentDiffRiskLevel? = changes.map(\.riskLevel).max { $0.sortRank < $1.sortRank }
        let maxDeltaRisk: AttachmentDiffRiskLevel? = deltas.map(\.riskLevel).max { $0.sortRank < $1.sortRank }
        let overallRisk: AttachmentDiffRiskLevel = maxChangeRisk ?? maxDeltaRisk ?? .low

        let headline = isZh
            ? "本地扫描发现 \(changes.count) 处重点变动与 \(deltas.count) 项关键数值差异。"
            : "Local scan flagged \(changes.count) key revisions and \(deltas.count) numeric deltas."
        let simPct = Int((report.stats.similarityRatio * 100).rounded())
        let summary = isZh
            ? "对比 \(older.filename) 与 \(newer.filename)（相似度 \(simPct)%），共识别 +\(report.stats.addedLines) 新增、-\(report.stats.removedLines) 删除、~\(report.stats.modifiedLines) 修改行。"
            : "Compared \(older.filename) to \(newer.filename) (\(simPct)% similar) with +\(report.stats.addedLines) added, -\(report.stats.removedLines) removed, and ~\(report.stats.modifiedLines) modified lines."

        return AttachmentDiffAiReport(
            olderId: older.id, newerId: newer.id, targetLanguageCode: targetLanguage.rawValue,
            detectedSourceLanguage: detected.rawValue, overallRisk: overallRisk,
            executiveHeadline: headline, executiveSummary: summary,
            numericDeltas: deltas, changes: changes, isHeuristicFallback: true
        )
    }

    // MARK: - Factual Preservation Guard

    public static func verifyFactualPreservation(
        sourceTexts: [String],
        draftText: String
    ) -> [AttachmentDiffFactualCheckItem] {
        var seen = Set<String>()
        var extracted: [(token: String, category: AttachmentDiffFactualCategory)] = []
        for text in sourceTexts {
            for item in extractKeyFactTokens(text) {
                let norm = normalizeFactToken(item.token)
                guard !norm.isEmpty, seen.insert("\(item.category.rawValue):\(norm)").inserted else { continue }
                extracted.append(item)
            }
        }

        let normalizedDraft = normalizeDraftForFactSearch(draftText)
        return extracted.prefix(12).map { item in
            let normToken = normalizeFactToken(item.token)
            let preserved = normalizedDraft.contains(normToken)
                || (item.category == .currency && normalizedDraft.contains(normToken.trimmingCharacters(in: CharacterSet(charactersIn: "$¥€£"))))
            return AttachmentDiffFactualCheckItem(
                token: item.token,
                category: item.category,
                isPreserved: preserved
            )
        }
    }

    // MARK: - Markdown Export

    public static func exportBilingualRedlineMarkdown(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        aiReport: AttachmentDiffAiReport,
        localeCode: String
    ) -> String {
        let riskLabel = AttachmentDiffAiL10n.string(aiReport.overallRisk.l10nKey, localeCode: localeCode)
        var lines: [String] = [
            AttachmentDiffAiL10n.string("diff_ai.md.title", localeCode: localeCode),
            "",
            AttachmentDiffAiL10n.format("diff_ai.md.pair", localeCode: localeCode, older.filename, newer.filename),
            AttachmentDiffAiL10n.format("diff_ai.md.overall_risk", localeCode: localeCode, riskLabel, aiReport.overallRisk.rawValue.uppercased()),
            "",
            AttachmentDiffAiL10n.string("diff_ai.md.summary_heading", localeCode: localeCode),
            "",
            "**\(aiReport.executiveHeadline)**",
            "",
            aiReport.executiveSummary,
            "",
        ]

        if !aiReport.numericDeltas.isEmpty {
            lines.append(AttachmentDiffAiL10n.string("diff_ai.md.deltas_heading", localeCode: localeCode))
            lines.append("")
            for d in aiReport.numericDeltas {
                lines.append("- **\(d.label):** `\(d.beforeValue)` → `\(d.afterValue)` (\(d.deltaSummary))")
            }
            lines.append("")
        }

        if !aiReport.changes.isEmpty {
            lines.append(AttachmentDiffAiL10n.string("diff_ai.md.changes_heading", localeCode: localeCode))
            lines.append("")
            for (idx, ch) in aiReport.changes.enumerated() {
                let riskText = AttachmentDiffAiL10n.string(ch.riskLevel.l10nKey, localeCode: localeCode)
                lines.append("### \(idx + 1). \(ch.title) [\(riskText)]")
                if !ch.oldExcerpt.isEmpty { lines.append("- **Before:** `\(ch.oldExcerpt)`") }
                if !ch.newExcerpt.isEmpty { lines.append("- **After:** `\(ch.newExcerpt)`") }
                lines.append("- \(ch.bilingualExplanation)")
                if !ch.recommendedAction.isEmpty {
                    lines.append("- \(AttachmentDiffAiL10n.format("diff_ai.md.recommended", localeCode: localeCode, ch.recommendedAction))")
                }
                lines.append("")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Fixtures

    public static func demoReport(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        report: AttachmentDiffReport,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> AttachmentDiffAiReport {
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && localeCode.lowercased().hasPrefix("zh"))
        let lowerNames = "\(older.filename) \(newer.filename)".lowercased()

        if lowerNames.contains("msa") {
            let linePay = bestMatchingLineId(excerpt: "Net 45", in: report.lines) ?? 6
            let lineLiab = bestMatchingLineId(excerpt: "$250,000", in: report.lines) ?? 9
            let lineTerm = bestMatchingLineId(excerpt: "60 days", in: report.lines) ?? 11
            let lineConf = bestMatchingLineId(excerpt: "SOC 2 Type II", in: report.lines) ?? 13

            let deltas: [AttachmentDiffNumericDelta] = [
                .init(id: "demo-delta-1", label: isZh ? "付款账期" : "Payment Terms", beforeValue: "Net 30", afterValue: "Net 45", deltaSummary: isZh ? "+15 天回款" : "+15 days", riskLevel: .high),
                .init(id: "demo-delta-2", label: isZh ? "滞纳金利率" : "Late Interest", beforeValue: "1.0%/mo", afterValue: "1.5%/mo", deltaSummary: isZh ? "+50% 罚息" : "+0.5% / 10d grace", riskLevel: .medium),
                .init(id: "demo-delta-3", label: isZh ? "责任赔付上限" : "Liability Cap", beforeValue: "$100,000", afterValue: "$250,000", deltaSummary: "+150%", riskLevel: .critical),
                .init(id: "demo-delta-4", label: isZh ? "解约通知期" : "Termination Notice", beforeValue: "30 days", afterValue: "60 days", deltaSummary: "+30 days", riskLevel: .medium),
            ]
            let changes: [AttachmentDiffSemanticChange] = [
                .init(
                    id: "demo-msa-liability",
                    title: isZh ? "总责任赔付上限上调 2.5 倍" : "Aggregate Liability Cap Raised 2.5×",
                    category: .liability, riskLevel: .critical,
                    oldExcerpt: "Aggregate liability shall not exceed $100,000 USD under this Agreement.",
                    newExcerpt: "Aggregate liability shall not exceed $250,000 USD under this Agreement.",
                    bilingualExplanation: isZh ? "赔偿责任上限从 $100,000 提高至 $250,000，显著扩大了服务方单方风险敞口。" : "Raises maximum aggregate exposure from $100,000 USD to $250,000 USD (+150%).",
                    recommendedAction: isZh ? "建议还价至 $150,000 或锚定为过去 12 个月已付服务费总额。" : "Counter at $150,000 USD or cap at 12 months of fees paid.",
                    targetLineIndex: lineLiab
                ),
                .init(
                    id: "demo-msa-payment",
                    title: isZh ? "付款账期延后至 Net 45 且上调滞纳金" : "Payment Extended to Net 45 & Late Fee Raised",
                    category: .pricing, riskLevel: .high,
                    oldExcerpt: "Net 30 days of receipt. Late balances accrue interest at 1.0% per month.",
                    newExcerpt: "Net 45 days of receipt. Late balances accrue interest at 1.5% per month after a 10-day grace period.",
                    bilingualExplanation: isZh ? "回款周期拉长 15 天影响现金流，同时逾期利率升至 1.5%/月（附带 10 天宽限期）。" : "Delays cash collection by 15 days while raising late interest to 1.5%/mo after a 10-day grace period.",
                    recommendedAction: isZh ? "争取保留 Net 30，或接受 Net 45 但要求首笔里程碑预付款。" : "Push back to Net 30 or require upfront milestone billing if accepting Net 45.",
                    targetLineIndex: linePay
                ),
                .init(
                    id: "demo-msa-termination",
                    title: isZh ? "无因解约提前通知期翻倍至 60 天" : "Convenience Termination Notice Doubled to 60 Days",
                    category: .deadline, riskLevel: .medium,
                    oldExcerpt: "Either party may terminate upon 30 days prior written notice.",
                    newExcerpt: "Either party may terminate upon 60 days prior written notice.",
                    bilingualExplanation: isZh ? "双向提前通知期从 30 天增至 60 天，退出灵活性下降但收入可预测性更高。" : "Extends exit notice window from 30 to 60 days; increases commitment lock-in.",
                    recommendedAction: isZh ? "若条款双向对等，可作为交换账期的让步筹码。" : "Acceptable if mutual; use as leverage to retain Net 30.",
                    targetLineIndex: lineTerm
                ),
                .init(
                    id: "demo-msa-compliance",
                    title: isZh ? "保密期限延至 3 年并新增 SOC 2 Type II 审计" : "3-Year Confidentiality & SOC 2 Type II Audit Obligation",
                    category: .compliance, riskLevel: .medium,
                    oldExcerpt: "双方应对商业机密与客户数据承担 2 年保密义务。",
                    newExcerpt: "双方应对商业机密与客户数据承担 3 年保密义务，并支持 SOC 2 Type II 审计。",
                    bilingualExplanation: isZh ? "保密义务由 2 年延至 3 年，并强制要求配合 SOC 2 Type II 合规审计。" : "Extends confidentiality from 2 to 3 years and adds mandatory SOC 2 Type II audit support.",
                    recommendedAction: isZh ? "明确审计每年最多一次且需提前 15 个工作日书面通知。" : "Limit SOC 2 audit support to once annually with 15 business days' prior notice.",
                    targetLineIndex: lineConf
                ),
            ]
            return AttachmentDiffAiReport(
                olderId: older.id, newerId: newer.id, targetLanguageCode: targetLanguage.rawValue,
                detectedSourceLanguage: "en", overallRisk: .high,
                executiveHeadline: isZh ? "高风险修订：赔付上限激增至 $250,000，账期延后至 Net 45" : "High-Risk Redline: Liability Cap Jumped to $250,000 & Payment Delayed to Net 45",
                executiveSummary: isZh
                    ? "新版 MSA 在责任赔付、回款账期与合规审计方面均出现显著向客户倾斜的修改：赔偿上限提升 150% 至 $250,000，账期由 Net 30 延至 Net 45，并新增 SOC 2 Type II 审计义务。建议先针对赔付上限与账期提出对等修改后再签署。"
                    : "MSA v2 introduces material commercial and legal shifts favoring the counterparty: aggregate liability rises 150% to $250,000, invoice payment stretches from Net 30 to Net 45, and SOC 2 Type II audit support is newly mandated. Recommend countering on cap and payment terms prior to sign-off.",
                numericDeltas: deltas, changes: changes, isHeuristicFallback: false
            )
        }

        if lowerNames.contains("budget") {
            let deltas: [AttachmentDiffNumericDelta] = [
                .init(id: "demo-b-1", label: "Cloudflare CDN", beforeValue: "$12,400", afterValue: "$14,800", deltaSummary: "+19.4%", riskLevel: .high),
                .init(id: "demo-b-2", label: "AWS Production", beforeValue: "$28,500", afterValue: "$26,900", deltaSummary: "-5.6%", riskLevel: .low),
                .init(id: "demo-b-3", label: "Acme Partners Legal", beforeValue: "$6,500", afterValue: "$8,200", deltaSummary: "+26.2%", riskLevel: .high),
                .init(id: "demo-b-4", label: isZh ? "新增 Vanta 合规项" : "New: Vanta SOC 2", beforeValue: "$0", afterValue: "$11,500", deltaSummary: isZh ? "新增支出" : "New Line", riskLevel: .critical),
            ]
            let changes: [AttachmentDiffSemanticChange] = [
                .init(
                    id: "demo-budget-vanta",
                    title: isZh ? "第 4 行新增 $11,500 安全合规预算（Vanta Compliance）" : "Row 4 Added $11,500 Security Line (Vanta Compliance)",
                    category: .scope, riskLevel: .critical, oldExcerpt: "—",
                    newExcerpt: "Security | Vanta Compliance | SOC 2 Audit | 11500 | Approved",
                    bilingualExplanation: isZh ? "新版预算表直接以 Approved 状态新增 $11,500 SOC 2 审计费用，使季度总预算净增 $10,800（+21.3%）。" : "Adds a pre-approved $11,500 SOC 2 audit vendor line, pushing Q4 spend up +21.3% overall.",
                    recommendedAction: isZh ? "向财务确认该 $11,500 是否已获独立安全立项审批。" : "Confirm whether the $11,500 SOC 2 spend was separately approved by Finance.",
                    targetLineIndex: bestMatchingLineId(excerpt: "Vanta Compliance", in: report.lines) ?? 4, targetCsvRowIndex: 4
                ),
                .init(
                    id: "demo-budget-legal",
                    title: isZh ? "第 3 行法务合同审阅费用上调 +26.2%" : "Row 3 Legal Review Fee Increased +26.2%",
                    category: .pricing, riskLevel: .high,
                    oldExcerpt: "Legal | Acme Partners | Contract Review | 6500",
                    newExcerpt: "Legal | Acme Partners | Contract Review | 8200",
                    bilingualExplanation: isZh ? "Acme Partners 法务费用由 $6,500 上调至 $8,200，且原第 3 行 Marketing ($3,200) 被移除。" : "Acme Partners fee rose from $6,500 to $8,200 while Marketing design tools ($3,200) was removed.",
                    recommendedAction: isZh ? "核对法务增量是否与 MSA v2 谈判对应，并确认 Linear/Figma 费用归属。" : "Verify legal fee overrun aligns with MSA v2 review and confirm Marketing removal.",
                    targetLineIndex: bestMatchingLineId(excerpt: "8200", in: report.lines) ?? 3, targetCsvRowIndex: 3
                ),
                .init(
                    id: "demo-budget-cdn",
                    title: isZh ? "第 1 行 Cloudflare CDN 费用上浮 +19.4%" : "Row 1 Cloudflare CDN Cost Up +19.4%",
                    category: .pricing, riskLevel: .medium,
                    oldExcerpt: "Cloudflare, Inc. | 12400", newExcerpt: "Cloudflare, Inc. | 14800",
                    bilingualExplanation: isZh ? "CDN 与 WAF 支出从 $12,400 增至 $14,800（+$2,400），部分被 AWS 降本 -$1,600 对冲。" : "CDN & WAF rose from $12,400 to $14,800 (+$2,400), partially offset by -$1,600 AWS savings.",
                    recommendedAction: isZh ? "复核 Q4 带宽峰值预测。" : "Confirm Q4 traffic spike assumptions with Infra.",
                    targetLineIndex: bestMatchingLineId(excerpt: "14800", in: report.lines) ?? 1, targetCsvRowIndex: 1
                ),
            ]
            return AttachmentDiffAiReport(
                olderId: older.id, newerId: newer.id, targetLanguageCode: targetLanguage.rawValue,
                detectedSourceLanguage: "en", overallRisk: .high,
                executiveHeadline: isZh ? "Q4 预算净增 +21.3%（+$10,800）：新增 $11,500 SOC 2 审计项" : "Q4 Budget Up +21.3% (+$10,800 Net) Due to $11,500 Vanta SOC 2 Line",
                executiveSummary: isZh
                    ? "对比 Q4_Budget_v1.csv 与 Revised 版本，总预算从 $50,600 上升至 $61,400：新增 Vanta Compliance ($11,500)，Cloudflare (+19.4%) 与 Acme 法务 (+26.2%) 上调，同时移除了 Marketing $3,200 预算项。"
                    : "Total Q4 budget rises from $50,600 to $61,400 across 4 row diffs: a new $11,500 Vanta SOC 2 line, higher Cloudflare (+19.4%) and Acme Legal (+26.2%) allocations, and removal of the $3,200 Marketing tools line.",
                numericDeltas: deltas, changes: changes, isHeuristicFallback: false
            )
        }

        return heuristicFallbackReport(older: older, newer: newer, report: report, targetLanguage: targetLanguage, localeCode: localeCode)
    }

    public static func demoSignOffDraft(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        aiReport: AttachmentDiffAiReport,
        selectedChanges: [AttachmentDiffSemanticChange],
        intent: AttachmentDiffSignOffIntent,
        tone: AttachmentDiffSignOffTone,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage
    ) -> AttachmentDiffSignOffDraft {
        let senderFirst = newer.displaySender.split(separator: " ").first.map(String.init) ?? "Team"
        let bulletsTarget = selectedChanges.enumerated().map { "\($0 + 1). \($1.title): \($1.oldExcerpt) -> \($1.newExcerpt) (\($1.recommendedAction))" }.joined(separator: "\n")
        let bulletsBack = selectedChanges.enumerated().map { "\($0 + 1). \($1.title)：\($1.bilingualExplanation)" }.joined(separator: "\n")
        let summaryFallback = bulletsTarget.isEmpty ? aiReport.executiveSummary : bulletsTarget
        let isTargetZh = targetLanguage == .zhHans
        let isNativeZh = nativeLanguage == .zhHans

        let (subject, body): (String, String) = switch (intent, isTargetZh) {
        case (.approveAsRevised, false):
            ("Sign-Off Confirmation: \(newer.filename)", "Hi \(senderFirst),\n\nThank you for sharing \(newer.filename) (updating \(older.filename)). We have reviewed the redlined changes and confirm our approval to proceed as revised.\(bulletsTarget.isEmpty ? "" : "\n\nConfirmed key updates:\n\(bulletsTarget)")\n\nPlease circulate the execution copy for signature when ready.\n\nBest regards,")
        case (.approveAsRevised, true):
            ("确认签署推进：\(newer.filename)", "\(senderFirst) 您好：\n\n感谢发来更新版本 \(newer.filename)（对比 \(older.filename)）。我们已完成全部修订核对，确认按新版条款签署推进。\(bulletsTarget.isEmpty ? "" : "\n\n已确认的核心更新如下：\n\(bulletsTarget)")\n\n请发送正式签署版以便安排用印。\n\n祝好，")
        case (.requestEdits, false):
            ("Redline Feedback & Proposed Adjustments: \(newer.filename)", "Hi \(senderFirst),\n\nThank you for sending \(newer.filename) (superseding \(older.filename)). Before we finalize sign-off, we would like to propose adjustments on the following items:\n\n\(summaryFallback)\n\nOnce these points are aligned, we are ready to move directly to execution.\n\nBest regards,")
        case (.requestEdits, true):
            ("条款修订反馈与修改建议：\(newer.filename)", "\(senderFirst) 您好：\n\n感谢发来 \(newer.filename)（替换 \(older.filename)）。在正式签署前，针对以下关键修订希望进一步协商调整：\n\n\(summaryFallback)\n\n以上几点确认调整后，我们即可推进签署流程。\n\n祝好，")
        case (.askClarification, false):
            ("Clarification Questions on \(newer.filename)", "Hi \(senderFirst),\n\nWe reviewed the changes between \(older.filename) and \(newer.filename) and had a few clarification questions before routing for approval:\n\n\(summaryFallback)\n\nCould you share the background on these updates so we can complete our review promptly?\n\nThanks,")
        case (.askClarification, true):
            ("关于 \(newer.filename) 修订条款的确认问题", "\(senderFirst) 您好：\n\n我们已核对 \(older.filename) 与 \(newer.filename) 的变更，在提交内部审批前有几处细节希望向您确认：\n\n\(summaryFallback)\n\n烦请补充相关说明，便于我们尽快完成审批。\n\n谢谢，")
        case (.internalEscalation, false):
            ("[Internal Escalation] Risk Review: \(older.filename) -> \(newer.filename)", "Hi Legal & Finance Team,\n\nPlease review the material deltas between \(older.filename) and \(newer.filename) (\(aiReport.overallRisk.rawValue.uppercased()) risk):\n\n\(aiReport.executiveHeadline)\n\n\(summaryFallback)\n\nPlease confirm whether to accept or push back before replying to \(newer.displaySender).")
        case (.internalEscalation, true):
            ("【内部审批升级】版本风险摘要：\(older.filename) → \(newer.filename)", "法务及财务团队同事：\n\n以下为 \(older.filename) 升级至 \(newer.filename) 的核心风险与数值变动摘要（风险等级：\(aiReport.overallRisk.rawValue.uppercased())）：\n\n\(aiReport.executiveHeadline)\n\n\(summaryFallback)\n\n请确认是否同意按上述建议口径对外回复 \(newer.displaySender)。")
        }

        let (backSubj, backBody): (String, String) = if isNativeZh == isTargetZh {
            (subject, body)
        } else if isNativeZh {
            ("【母语核对】\(subject)", "意图：\(AttachmentDiffAiL10n.string(intent.l10nKey, localeCode: "zh-Hans"))（语气：\(AttachmentDiffAiL10n.string(tone.l10nKey, localeCode: "zh-Hans"))）\n对比文件：\(older.filename) → \(newer.filename)\n\n\(bulletsBack.isEmpty ? aiReport.executiveSummary : bulletsBack)")
        } else {
            ("[Back-Translation] \(subject)", "Intent: \(AttachmentDiffAiL10n.string(intent.l10nKey, localeCode: "en")) (Tone: \(AttachmentDiffAiL10n.string(tone.l10nKey, localeCode: "en")))\nFiles: \(older.filename) -> \(newer.filename)\n\n\(summaryFallback)")
        }

        let sourceTexts = selectedChanges.flatMap { [$0.oldExcerpt, $0.newExcerpt, $0.recommendedAction] }
        let checks = verifyFactualPreservation(sourceTexts: sourceTexts, draftText: "\(subject)\n\(body)")
        return AttachmentDiffSignOffDraft(
            intent: intent, tone: tone, targetLanguage: targetLanguage,
            subject: subject, body: body,
            backTranslationSubject: backSubj, backTranslationBody: backBody,
            factualChecks: checks, citedChangeIds: selectedChanges.map(\.id)
        )
    }

    // MARK: - Private JSON & Regex Helpers

    private static func extractJsonObject(from rawText: String) -> [String: Any]? {
        var cleaned = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let firstNewline = cleaned.firstIndex(of: "\n") {
                cleaned = String(cleaned[cleaned.index(after: firstNewline)...])
            }
            if cleaned.hasSuffix("```") {
                cleaned = String(cleaned.dropLast(3))
            }
            cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}") , start <= end else {
            return nil
        }
        let slice = String(cleaned[start...end])
        guard let data = slice.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        return obj
    }

    private static func stringValue(_ dict: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let s = dict[key] as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }

    private static func intValue(_ dict: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            if let i = dict[key] as? Int { return i }
            if let d = dict[key] as? Double { return Int(d) }
            if let s = dict[key] as? String, let i = Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) { return i }
        }
        return nil
    }

    private static func arrayValue(_ dict: [String: Any], keys: [String]) -> [[String: Any]]? {
        for key in keys {
            if let arr = dict[key] as? [[String: Any]] { return arr }
        }
        return nil
    }

    private static func parseRisk(_ raw: String) -> AttachmentDiffRiskLevel {
        AttachmentDiffRiskLevel(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .medium
    }

    private static func parseCategory(_ raw: String) -> AttachmentDiffChangeCategory {
        AttachmentDiffChangeCategory(rawValue: raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .editorial
    }

    private static func bestMatchingLineId(excerpt: String, in lines: [AttachmentDiffLine]) -> Int? {
        let needle = excerpt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return nil }
        let shortNeedle = String(needle.prefix(36))
        return lines.first(where: {
            $0.isChanged && ($0.newText.lowercased().contains(shortNeedle) || $0.oldText.lowercased().contains(shortNeedle))
        })?.id
    }

    private static func parseNumericScalar(_ raw: String) -> Double? {
        let stripped = raw.replacingOccurrences(of: #"[^0-9.\-]"#, with: "", options: .regularExpression)
        guard !stripped.isEmpty else { return nil }
        return Double(stripped)
    }

    private static func classifyLineCategory(_ lower: String) -> AttachmentDiffChangeCategory {
        if lower.contains("liability") || lower.contains("indemn") || lower.contains("damages") || lower.contains("赔") || lower.contains("责任") {
            return .liability
        }
        if lower.contains("$") || lower.contains("¥") || lower.contains("€") || lower.contains("fee") || lower.contains("price") || lower.contains("payment") || lower.contains("net ") || lower.contains("invoice") || lower.contains("付款") || lower.contains("金额") {
            return .pricing
        }
        if lower.contains("day") || lower.contains("date") || lower.contains("deadline") || lower.contains("terminat") || lower.contains("notice") || lower.contains("期限") || lower.contains("日期") {
            return .deadline
        }
        if lower.contains("soc 2") || lower.contains("gdpr") || lower.contains("audit") || lower.contains("confidential") || lower.contains("保密") || lower.contains("审计") || lower.contains("合规") {
            return .compliance
        }
        if lower.contains("scope") || lower.contains("deliver") || lower.contains("service") || lower.contains("范围") || lower.contains("服务") {
            return .scope
        }
        return .editorial
    }

    private static func classifyLineRisk(_ lower: String, category: AttachmentDiffChangeCategory) -> AttachmentDiffRiskLevel {
        if category == .liability || lower.contains("unlimited") { return .high }
        if category == .pricing || category == .compliance { return .high }
        if category == .deadline || category == .scope { return .medium }
        return .low
    }

    private static func heuristicTitle(category: AttachmentDiffChangeCategory, line: AttachmentDiffLine, isZh: Bool) -> String {
        let catLabel = AttachmentDiffAiL10n.string(category.l10nKey, localeCode: isZh ? "zh-Hans" : "en")
        let snippet = (line.newText.isEmpty ? line.oldText : line.newText).trimmingCharacters(in: .whitespacesAndNewlines)
        let short = snippet.count > 44 ? String(snippet.prefix(44)) + "…" : snippet
        return "\(catLabel): \(short)"
    }

    private static func extractKeyFactTokens(_ text: String) -> [(token: String, category: AttachmentDiffFactualCategory)] {
        let patterns: [(String, AttachmentDiffFactualCategory)] = [
            (#"(?i)(?:US\$|\$|¥|€|£|USD\s*|EUR\s*|RMB\s*)\d[\d,]*(?:\.\d+)?"#, .currency),
            (#"\b\d+(?:\.\d+)?%"#, .percent),
            (#"(?i)\b(?:Net\s+\d+|20\d{2}[-/]\d{1,2}[-/]\d{1,2}|(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2},?\s+20\d{2}|\d+\s+(?:days?|years?|months?))\b"#, .date),
            (#"(?i)\b(?:v\d+(?:\.\d+)?|SOC\s*2(?:\s*Type\s*II)?)\b"#, .identifier),
            (#"\b\d{1,3}(?:,\d{3})+(?:\.\d+)?\b"#, .number),
        ]
        var results: [(String, AttachmentDiffFactualCategory)] = []
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        for (pattern, category) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: text, range: nsRange) {
                if let range = Range(match.range, in: text) {
                    results.append((String(text[range]), category))
                }
            }
        }
        return results
    }

    private static func normalizeFactToken(_ token: String) -> String {
        token.lowercased()
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "usd", with: "")
            .replacingOccurrences(of: "eur", with: "")
            .replacingOccurrences(of: "rmb", with: "")
    }

    private static func normalizeDraftForFactSearch(_ text: String) -> String {
        text.lowercased()
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
    }
}
