import Foundation
import PlumeModels

/// Deterministic local extractor, timezone/unit normalizer, translation drift auditor,
/// AI prompt/response parser, and rich demo report builder for the Reader Bilingual Metrics Studio.
package enum BilingualMetricsNormalizerEngine {

    // MARK: - Plain Source Extraction

    package static func extractPlainSourceText(from detail: MessageDetail) -> String {
        let raw = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !raw.isEmpty {
            return raw
        }
        return EmailTranslationHelper.extractParagraphs(
            textBody: detail.textBody,
            fallbackHTML: detail.sanitizedHtml ?? detail.htmlBody
        ).joined(separator: "\n")
    }

    package static func quickAmbiguityScan(
        detail: MessageDetail,
        activeTranslation: EmailTranslationResult?
    ) -> Bool {
        let source = extractPlainSourceText(from: detail)
        guard !source.isEmpty else { return false }
        let hasAmbiguousDate = !firstMatches(
            pattern: #"\b\d{1,2}[/\-.]\d{1,2}[/\-.]\d{2,4}\b"#,
            in: source
        ).isEmpty
        let hasTimeZone = !firstMatches(
            pattern: #"\b\d{1,2}(?::\d{2})?\s*(?:AM|PM|am|pm)?\s*(?:UTC|GMT|CET|CEST|EST|EDT|PST|PDT|CST|JST|KST|BST|SGT|IST)\b"#,
            in: source
        ).isEmpty
        if hasAmbiguousDate || hasTimeZone {
            return true
        }
        if let activeTranslation, activeTranslation.messageId == detail.summary.id {
            return !auditTranslationDrift(detail: detail, translation: activeTranslation, localeCode: "en").isEmpty
        }
        return false
    }

    // MARK: - Deterministic Local Pre-Scan

    package static func localPreScan(
        detail: MessageDetail,
        activeTranslation: EmailTranslationResult?,
        localeCode: String,
        localTimeZone: TimeZone = .current
    ) -> BilingualMetricsNormalizerReport {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let source = extractPlainSourceText(from: detail)
        let senderLocale = inferSenderLocale(from: detail.summary.from.address, text: source, isZh: isZh)

        var items: [NormalizedMetricItem] = []
        var seenExcerpts: Set<String> = []

        let extractors: [[NormalizedMetricItem]] = [
            extractDateItems(from: source, senderEmail: detail.summary.from.address, isZh: isZh),
            extractTimeZoneItems(from: source, localTimeZone: localTimeZone, isZh: isZh),
            extractFiscalAndCurrencyItems(from: source, isZh: isZh),
            extractUnitItems(from: source, isZh: isZh),
        ]
        for batch in extractors {
            for item in batch where seenExcerpts.insert("\(item.category.rawValue)|\(item.originalExcerpt.lowercased())").inserted {
                items.append(item)
            }
        }

        let matchedTranslation: EmailTranslationResult? = {
            if let activeTranslation, activeTranslation.messageId == detail.summary.id {
                return activeTranslation
            }
            return nil
        }()

        let driftFindings = matchedTranslation.map {
            auditTranslationDrift(detail: detail, translation: $0, localeCode: localeCode)
        } ?? []

        let draft = buildConfirmationDraft(
            detail: detail,
            items: items,
            localTimeZone: localTimeZone,
            localeCode: localeCode
        )

        let summaryBanner: String
        if items.isEmpty && driftFindings.isEmpty {
            summaryBanner = isZh
                ? "已完成本地扫描：暂未识别到高风险日期、跨区时间、多币种或译文数值漂移。"
                : "Local scan complete: no ambiguous regional dates, timezones, multi-currency figures, or numeric drift detected."
        } else {
            let ambig = items.filter(\.isAmbiguous).count
            summaryBanner = isZh
                ? "本地扫描已提取 \(items.count) 项关键指标（含 \(ambig) 项歧义提醒，\(driftFindings.count) 项译文数值核验）。"
                : "Local scan extracted \(items.count) key facts (\(ambig) ambiguity alerts, \(driftFindings.count) translation drift checks)."
        }

        return BilingualMetricsNormalizerReport(
            summaryBanner: summaryBanner,
            senderLocaleInference: senderLocale,
            localTimezoneIdentifier: localTimeZone.identifier,
            items: items,
            driftFindings: driftFindings,
            confirmationDraft: draft,
            isAiEnriched: false,
            isDemoData: false,
            generatedAt: Date()
        )
    }

    // MARK: - AI Prompt & Parser

    package static func buildAiPrompt(
        detail: MessageDetail,
        activeTranslation: EmailTranslationResult?,
        localReport: BilingualMetricsNormalizerReport,
        outputLocaleCode: String
    ) -> (system: String, prompt: String) {
        let isZh = outputLocaleCode.lowercased().hasPrefix("zh")
        let source = String(extractPlainSourceText(from: detail).prefix(4500))
        let translatedBlock: String = {
            guard let activeTranslation, activeTranslation.messageId == detail.summary.id else {
                return "(No active translation available)"
            }
            let joined = activeTranslation.paragraphs
                .map { "SRC: \($0.original)\nTR: \($0.translated)" }
                .joined(separator: "\n---\n")
            return String(joined.prefix(3200))
        }()
        let localSummary = localReport.items.prefix(12).map {
            "- [\($0.category.rawValue)] \"\($0.originalExcerpt)\" -> \($0.normalizedValue)"
        }.joined(separator: "\n")

        let system = """
        You are Plume Mail's Precision Bilingual Metrics, Currency, Date & Timezone Auditor.
        Output strictly valid JSON matching this schema with no markdown outside the JSON object:
        {
          "summaryBanner": "string",
          "senderLocaleInference": "string",
          "items": [
            {
              "category": "date_timezone | money_fiscal | unit_quantity | translation_drift",
              "originalExcerpt": "exact substring",
              "normalizedValue": "canonical ISO/local normalized string",
              "secondaryDisplay": "ISO-8601 or converted unit/offset reference",
              "bilingualExplanation": "concise explanation",
              "disambiguationNote": "why this convention was chosen or what remains ambiguous",
              "severity": "verified | warning | critical",
              "isAmbiguous": true
            }
          ],
          "driftFindings": [
            {
              "originalToken": "string",
              "translatedToken": "string",
              "issueSummary": "string",
              "suggestedFix": "string",
              "severity": "verified | warning | critical"
            }
          ],
          "confirmationDraft": {
            "targetLanguageCode": "en | ja | de | fr | zh-Hans | etc.",
            "targetLanguageText": "polite reply paragraph in sender's language confirming normalized dates/times/amounts",
            "nativeLanguageText": "equivalent confirmation in user's UI language"
          }
        }
        Rules:
        1. Never invent live FX rates; treat currency notes strictly as stated amounts or rough context with explicit disclaimer.
        2. Convert foreign times to user local timezone (\(localReport.localTimezoneIdentifier)).
        3. Respond in \(isZh ? "Simplified Chinese for explanations/nativeLanguageText, and sender's email language for targetLanguageText" : "English for explanations/nativeLanguageText, and sender's email language for targetLanguageText").
        """

        let prompt = """
        Subject: \(detail.summary.subject)
        From: \(detail.summary.from.displayLabel) <\(detail.summary.from.address)>
        Message Date: \(ISO8601DateFormatter().string(from: detail.summary.date))
        User Local Timezone: \(localReport.localTimezoneIdentifier)

        Email Body:
        \(source)

        Active Translation Segments (if any):
        \(translatedBlock)

        Deterministic Local Pre-Scan Hints:
        \(localSummary.isEmpty ? "(none)" : localSummary)
        """

        return (system: system, prompt: prompt)
    }

    package static func parseAiResponse(
        _ rawText: String,
        fallback: BilingualMetricsNormalizerReport,
        localeCode: String
    ) -> BilingualMetricsNormalizerReport? {
        guard let jsonString = extractJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8) else {
            return nil
        }

        struct RawItem: Decodable {
            let category, originalExcerpt, normalizedValue, secondaryDisplay, bilingualExplanation, disambiguationNote, severity: String?
            let isAmbiguous: Bool?
        }
        struct RawDrift: Decodable {
            let originalToken, translatedToken, issueSummary, suggestedFix, severity: String?
        }
        struct RawDraft: Decodable {
            let targetLanguageCode, targetLanguageText, nativeLanguageText: String?
        }
        struct RawPayload: Decodable {
            let summaryBanner, senderLocaleInference: String?
            let items: [RawItem]?
            let driftFindings: [RawDrift]?
            let confirmationDraft: RawDraft?
        }

        guard let decoded = try? JSONDecoder().decode(RawPayload.self, from: data) else { return nil }

        let mappedItems: [NormalizedMetricItem] = (decoded.items ?? []).compactMap { raw in
            let orig = raw.originalExcerpt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let norm = raw.normalizedValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !orig.isEmpty, !norm.isEmpty else { return nil }
            let sev = MetricDriftSeverity.from(raw: raw.severity)
            return NormalizedMetricItem(
                category: MetricNormalizerCategory.from(raw: raw.category),
                originalExcerpt: orig,
                normalizedValue: norm,
                secondaryDisplay: raw.secondaryDisplay?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                bilingualExplanation: raw.bilingualExplanation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                disambiguationNote: raw.disambiguationNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                severity: sev,
                isAmbiguous: raw.isAmbiguous ?? (sev != .verified),
                sourceOrigin: .ai
            )
        }

        let mappedDrift: [TranslationDriftFinding] = (decoded.driftFindings ?? []).compactMap { raw in
            let orig = raw.originalToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let issue = raw.issueSummary?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !orig.isEmpty, !issue.isEmpty else { return nil }
            return TranslationDriftFinding(
                originalToken: orig,
                translatedToken: raw.translatedToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "—",
                issueSummary: issue,
                suggestedFix: raw.suggestedFix?.trimmingCharacters(in: .whitespacesAndNewlines) ?? orig,
                severity: MetricDriftSeverity.from(raw: raw.severity)
            )
        }

        let draft: BilingualConfirmationDraft = {
            guard let rawDraft = decoded.confirmationDraft else { return fallback.confirmationDraft }
            let targetText = rawDraft.targetLanguageText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let nativeText = rawDraft.nativeLanguageText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !targetText.isEmpty || !nativeText.isEmpty else { return fallback.confirmationDraft }
            return BilingualConfirmationDraft(
                targetLanguageCode: rawDraft.targetLanguageCode ?? fallback.confirmationDraft.targetLanguageCode,
                targetLanguageText: targetText.isEmpty ? fallback.confirmationDraft.targetLanguageText : targetText,
                nativeLanguageText: nativeText.isEmpty ? fallback.confirmationDraft.nativeLanguageText : nativeText
            )
        }()

        let finalBanner = decoded.summaryBanner?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalLocale = decoded.senderLocaleInference?.trimmingCharacters(in: .whitespacesAndNewlines)
        return BilingualMetricsNormalizerReport(
            summaryBanner: (finalBanner?.isEmpty == false ? finalBanner : nil) ?? fallback.summaryBanner,
            senderLocaleInference: (finalLocale?.isEmpty == false ? finalLocale : nil) ?? fallback.senderLocaleInference,
            localTimezoneIdentifier: fallback.localTimezoneIdentifier,
            items: mappedItems.isEmpty ? fallback.items : mappedItems,
            driftFindings: mappedDrift.isEmpty ? fallback.driftFindings : mappedDrift,
            confirmationDraft: draft,
            isAiEnriched: true,
            isDemoData: false,
            generatedAt: Date()
        )
    }

    // MARK: - Rich Demo Report

    package static func buildDemoReport(
        detail: MessageDetail,
        localeCode: String,
        localTimeZone: TimeZone = .current
    ) -> BilingualMetricsNormalizerReport {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let localTzCode = localTimeZone.abbreviation() ?? localTimeZone.identifier
        let convertedCet = convertClockTime(hour: 15, minute: 0, sourceOffsetSeconds: 3600, localTimeZone: localTimeZone)

        let items: [NormalizedMetricItem] = [
            NormalizedMetricItem(
                category: .dateTimezone,
                originalExcerpt: "04/03/2026",
                normalizedValue: isZh ? "2026-03-04（2026年3月4日，欧洲/英国 DD/MM 惯例）" : "2026-03-04 (March 4, 2026 — EU/UK DD/MM)",
                secondaryDisplay: isZh ? "美式歧义候选：2026-04-03（4月3日）" : "US MM/DD candidate: 2026-04-03 (Apr 3)",
                bilingualExplanation: isZh
                    ? "发件人域名与正文同时出现 CET 时区，优先判定为 DD/MM/YYYY 格式，但仍存在跨区误读风险。"
                    : "Sender domain and CET timezone cue indicate DD/MM/YYYY ordering, though numeric slash dates remain ambiguous.",
                disambiguationNote: isZh ? "建议在回复中使用 ISO-8601 或英文月份全称二次确认" : "Confirm with explicit month name or ISO-8601 in reply",
                severity: .warning,
                isAmbiguous: true,
                sourceOrigin: .demo
            ),
            NormalizedMetricItem(
                category: .dateTimezone,
                originalExcerpt: "3:00 PM CET",
                normalizedValue: "\(convertedCet.localClock) \(localTzCode) (\(convertedCet.dayNote(isZh: isZh)))",
                secondaryDisplay: "UTC+01:00 -> \(localTimeZone.identifier)",
                bilingualExplanation: isZh
                    ? "欧洲中部冬令时（CET, UTC+1）已自动换算为您当前设备时区 \(localTzCode)。"
                    : "Central European Time (UTC+1) automatically shifted to your local device timezone (\(localTzCode)).",
                disambiguationNote: isZh ? "若会议跨夏令时切换（CEST），将变为 UTC+2" : "Verify if meeting crosses DST boundary into CEST (UTC+2)",
                severity: .verified,
                isAmbiguous: false,
                sourceOrigin: .demo
            ),
            NormalizedMetricItem(
                category: .moneyFiscal,
                originalExcerpt: "JPY 4,850,000 (Net 30 · Q3 FY26)",
                normalizedValue: isZh ? "485 万日元 · 账期 Net 30（开票后30天）" : "JPY 4,850,000 · Net 30 (due 30 days post-invoice)",
                secondaryDisplay: isZh ? "约合 4.85M JPY · 2026财年Q3" : "4.85M JPY · Fiscal Q3 FY26",
                bilingualExplanation: isZh
                    ? "Net 30 指收到合规发票后 30 个自然日内付款；不同企业 FY26 财年起始月份可能不同（1月或4月）。"
                    : "Net 30 means payment is due within 30 calendar days of invoice date; confirm whether FY26 starts Jan or Apr.",
                disambiguationNote: isZh ? "仅按原文币种核验，不作为实时外汇报价" : "Stated amount only — not a live FX rate quote",
                severity: .warning,
                isAmbiguous: true,
                sourceOrigin: .demo
            ),
            NormalizedMetricItem(
                category: .unitQuantity,
                originalExcerpt: "18.5 lbs @ 38°F",
                normalizedValue: isZh ? "8.39 kg · 3.3 °C（冷链温控）" : "8.39 kg · 3.3 °C (cold-chain)",
                secondaryDisplay: "18.5 lbs = 8.391 kg | 38°F = 3.33°C",
                bilingualExplanation: isZh
                    ? "英制重量与华氏温度已按国际标准系数精确换算为公制单位（千克 / 摄氏度）。"
                    : "Imperial weight and Fahrenheit temperature deterministically converted to metric kg and Celsius.",
                disambiguationNote: isZh ? "冷链区间 38°F 接近冰点（3.3°C），物流标签建议双标" : "3.3°C sits just above freezing; keep both °F and °C on labels",
                severity: .verified,
                isAmbiguous: false,
                sourceOrigin: .demo
            ),
        ]

        let driftFindings: [TranslationDriftFinding] = [
            TranslationDriftFinding(
                originalToken: "JPY 4,850,000",
                translatedToken: isZh ? "4,850 万日元（译文数量级漂移）" : "48.5M JPY (order-of-magnitude drift)",
                issueSummary: isZh
                    ? "检测到英文千分位与中文“万/亿”进制换算极易多出一位零（4,850,000 应为 485 万，而非 4,850 万）。"
                    : "Detected 10x scale mismatch across comma grouping vs East Asian myriad (万) units (4,850,000 = 4.85M, not 48.5M).",
                suggestedFix: isZh ? "485 万日元（JPY 4,850,000）" : "JPY 4,850,000 (4.85 million yen)",
                severity: .critical
            )
        ]

        let targetSnippet = """
        Thank you for the update. To confirm our alignment:
        - Target date: March 4, 2026 (2026-03-04)
        - Call time: 3:00 PM CET (\(convertedCet.localClock) \(localTzCode))
        - Commercial total: JPY 4,850,000 under Net 30 terms (cold-chain spec: 8.39 kg / 3.3 °C)
        """
        let nativeSnippet = isZh ? """
        感谢同步进展。为避免跨区歧义，确认以下核心数值与时间：
        - 交付日期：2026-03-04（2026年3月4日）
        - 会议时间：3:00 PM CET（本地时间 \(convertedCet.localClock) \(localTzCode)）
        - 结算金额：JPY 4,850,000（485 万日元，Net 30 账期；冷链规格 8.39 kg / 3.3 °C）
        """ : targetSnippet

        let draft = BilingualConfirmationDraft(
            targetLanguageCode: "en",
            targetLanguageText: targetSnippet,
            nativeLanguageText: nativeSnippet
        )

        return BilingualMetricsNormalizerReport(
            summaryBanner: isZh
                ? "演示核验：发现 1 处高危千分位/万位数值漂移、2 处地区日期与财年歧义，已生成本地时区换算与双语确认片段。"
                : "Demo audit: flagged 1 critical scale drift, 2 regional date/fiscal ambiguities, plus local timezone conversion & confirmation draft.",
            senderLocaleInference: isZh ? "欧洲 / 英国（DD/MM · CET）" : "EU / UK (DD/MM · CET)",
            localTimezoneIdentifier: localTimeZone.identifier,
            items: items,
            driftFindings: driftFindings,
            confirmationDraft: draft,
            isAiEnriched: false,
            isDemoData: true,
            generatedAt: Date()
        )
    }

    // MARK: - Private Deterministic Parsers

    private static func inferSenderLocale(from email: String, text: String, isZh: Bool) -> String {
        let e = email.lowercased(), t = text.lowercased()
        if e.hasSuffix(".jp") || t.contains("jst") || t.contains("jpy") { return isZh ? "日本惯例 (YYYY/MM/DD · JST)" : "Japan (YYYY/MM/DD · JST)" }
        if e.hasSuffix(".uk") || e.hasSuffix(".de") || e.hasSuffix(".fr") || t.contains("cet") || t.contains("cest") || t.contains("bst") {
            return isZh ? "欧洲 / 英国惯例 (DD/MM · CET/BST)" : "EU / UK (DD/MM · CET/BST)"
        }
        if e.hasSuffix(".cn") || t.contains("rmb") || t.contains("cny") { return isZh ? "中国惯例 (YYYY-MM-DD · CST)" : "China (YYYY-MM-DD · UTC+8)" }
        if t.contains("pst") || t.contains("pdt") || t.contains("est") || t.contains("edt") { return isZh ? "北美惯例 (MM/DD · PT/ET)" : "North America (MM/DD · PT/ET)" }
        return isZh ? "国际混合惯例（需结合上下文）" : "International / Mixed Locale"
    }

    private static func extractDateItems(from text: String, senderEmail: String, isZh: Bool) -> [NormalizedMetricItem] {
        let matches = firstMatches(pattern: #"\b(\d{1,2})[/\-.](\d{1,2})[/\-.](\d{2,4})\b"#, in: text, maxCount: 8)
        let e = senderEmail.lowercased(), t = text.lowercased()
        let preferDayFirst = e.hasSuffix(".uk") || e.hasSuffix(".de") || e.hasSuffix(".fr") || e.hasSuffix(".au") || t.contains("cet") || t.contains("bst")

        return matches.compactMap { match in
            guard match.groups.count >= 4, let a = Int(match.groups[1]), let b = Int(match.groups[2]), var year = Int(match.groups[3]) else { return nil }
            if year < 100 { year += 2000 }
            guard (1...31).contains(a), (1...31).contains(b) else { return nil }

            if a <= 12 && b <= 12 && a != b {
                let primaryIso = String(format: "%04d-%02d-%02d", year, preferDayFirst ? b : a, preferDayFirst ? a : b)
                let altIso = String(format: "%04d-%02d-%02d", year, preferDayFirst ? a : b, preferDayFirst ? b : a)
                return NormalizedMetricItem(
                    category: .dateTimezone, originalExcerpt: match.full,
                    normalizedValue: isZh ? "\(primaryIso)（推定优先）" : "\(primaryIso) (preferred inference)",
                    secondaryDisplay: isZh ? "另一候选：\(altIso)" : "Alternate candidate: \(altIso)",
                    bilingualExplanation: isZh ? "月/日数值均 ≤ 12，存在美式 (MM/DD) 与欧式 (DD/MM) 双重解读可能。" : "Both components are ≤ 12, creating US (MM/DD) vs EU/UK (DD/MM) ambiguity.",
                    disambiguationNote: isZh ? "建议在确认邮件中使用 YYYY-MM-DD 锁定日期" : "Confirm exact ISO-8601 date in reply",
                    severity: .warning, isAmbiguous: true, sourceOrigin: .local
                )
            } else if a > 12 && b <= 12 {
                return NormalizedMetricItem(
                    category: .dateTimezone, originalExcerpt: match.full,
                    normalizedValue: String(format: "%04d-%02d-%02d", year, b, a), secondaryDisplay: "DD/MM/YYYY",
                    bilingualExplanation: isZh ? "首段大于 12，确定为日/月/年格式。" : "First field > 12; unambiguously DD/MM/YYYY.",
                    severity: .verified, isAmbiguous: false, sourceOrigin: .local
                )
            } else if b > 12 && a <= 12 {
                return NormalizedMetricItem(
                    category: .dateTimezone, originalExcerpt: match.full,
                    normalizedValue: String(format: "%04d-%02d-%02d", year, a, b), secondaryDisplay: "MM/DD/YYYY",
                    bilingualExplanation: isZh ? "次段大于 12，确定为月/日/年格式。" : "Second field > 12; unambiguously MM/DD/YYYY.",
                    severity: .verified, isAmbiguous: false, sourceOrigin: .local
                )
            }
            return nil
        }
    }

    private static func extractTimeZoneItems(
        from text: String,
        localTimeZone: TimeZone,
        isZh: Bool
    ) -> [NormalizedMetricItem] {
        let pattern = #"\b(\d{1,2})(?::(\d{2}))?\s*(AM|PM|am|pm)?\s*(UTC|GMT|CET|CEST|EST|EDT|PST|PDT|CST|JST|KST|BST|SGT|IST)\b"#
        let matches = firstMatches(pattern: pattern, in: text, maxCount: 8)
        let localCode = localTimeZone.abbreviation() ?? localTimeZone.identifier

        return matches.compactMap { match in
            guard match.groups.count >= 5,
                  var hour = Int(match.groups[1]) else { return nil }
            let minute = Int(match.groups[2]) ?? 0
            let ampm = match.groups[3].uppercased()
            let tzAbbr = match.groups[4].uppercased()

            if ampm == "PM" && hour < 12 { hour += 12 }
            if ampm == "AM" && hour == 12 { hour = 0 }
            guard (0...23).contains(hour), (0...59).contains(minute) else { return nil }

            let offset = timezoneOffsetSeconds(for: tzAbbr)
            let converted = convertClockTime(hour: hour, minute: minute, sourceOffsetSeconds: offset, localTimeZone: localTimeZone)
            let isAmbiguousCst = (tzAbbr == "CST")
            let note = isAmbiguousCst
                ? (isZh ? "注意：CST 可指中国标准时间 (UTC+8) 或北美中部时间 (UTC-6)，当前按 UTC+8 估算" : "Note: CST can mean China Standard Time (UTC+8) or US Central (UTC-6); confirm with sender")
                : (isZh ? "已按 \(tzAbbr) 偏移换算为设备当前时区 \(localCode)" : "Converted from \(tzAbbr) to your device timezone \(localCode)")

            return NormalizedMetricItem(
                category: .dateTimezone,
                originalExcerpt: match.full,
                normalizedValue: "\(converted.localClock) \(localCode) (\(converted.dayNote(isZh: isZh)))",
                secondaryDisplay: "\(tzAbbr) -> \(localTimeZone.identifier)",
                bilingualExplanation: note,
                disambiguationNote: isAmbiguousCst ? (isZh ? "CST 存在跨洲重名歧义" : "CST abbreviation is globally ambiguous") : "",
                severity: isAmbiguousCst ? .warning : .verified,
                isAmbiguous: isAmbiguousCst,
                sourceOrigin: .local
            )
        }
    }

    private static func extractFiscalAndCurrencyItems(from text: String, isZh: Bool) -> [NormalizedMetricItem] {
        var results: [NormalizedMetricItem] = []

        let currencyMatches = firstMatches(
            pattern: #"((?:USD|EUR|GBP|JPY|CNY|RMB|CHF|AUD|CAD|SGD|HKD)\s?[\d,]+(?:\.\d+)?[kKmMbB]?|[$€£¥]\s?[\d,]+(?:\.\d+)?[kKmMbB]?)"#,
            in: text,
            maxCount: 8
        )
        for match in currencyMatches {
            results.append(NormalizedMetricItem(
                category: .moneyFiscal,
                originalExcerpt: match.full,
                normalizedValue: expandAbbreviatedAmount(match.full),
                secondaryDisplay: isZh ? "原文面额核验（非实时汇率报价）" : "Stated currency figure (no live FX quote)",
                bilingualExplanation: isZh
                    ? "已规整缩写后缀与千分位格式，避免中英文大数单位换算误差。"
                    : "Normalized compact suffixes and grouping separators to prevent scale confusion.",
                severity: .verified,
                isAmbiguous: false,
                sourceOrigin: .local
            ))
        }

        let fiscalMatches = firstMatches(pattern: #"\b(Q[1-4]\s*FY\d{2,4}|Net\s+\d+|EOD|EOQ)\b"#, in: text, maxCount: 6)
        for match in fiscalMatches {
            let upper = match.full.uppercased()
            let explanation: String
            if upper.hasPrefix("NET") {
                explanation = isZh ? "商业付款账期：自发票开具日起对应自然日内结算。" : "Invoice payment window measured in calendar days from invoice date."
            } else if upper.contains("FY") {
                explanation = isZh ? "财年季度表述：不同公司财年起点可能为 1 月、4 月或 7 月，需核对。" : "Fiscal quarter reference; FY start month varies by organization (Jan/Apr/Jul)."
            } else {
                explanation = isZh ? "截止时点简称，跨时区协作时建议明确具体截止时钟与时区。" : "End-of-period shorthand; clarify exact cutoff clock and timezone across regions."
            }
            results.append(NormalizedMetricItem(
                category: .moneyFiscal,
                originalExcerpt: match.full,
                normalizedValue: isZh ? "\(match.full)（商务/财年条款）" : "\(match.full) (Fiscal / Payment Term)",
                secondaryDisplay: isZh ? "需结合发件方财年与时区定义" : "Verify sender FY calendar / cutoff TZ",
                bilingualExplanation: explanation,
                severity: .warning,
                isAmbiguous: true,
                sourceOrigin: .local
            ))
        }

        return results
    }

    private static func extractUnitItems(from text: String, isZh: Bool) -> [NormalizedMetricItem] {
        let linearFactors: [String: (unit: String, factor: Double, format: String)] = [
            "lb": ("kg", 0.45359237, "%.2f"), "lbs": ("kg", 0.45359237, "%.2f"),
            "oz": ("g", 28.349523, "%.1f"), "in": ("cm", 2.54, "%.2f"),
            "ft": ("m", 0.3048, "%.2f"), "mi": ("km", 1.609344, "%.2f"),
            "mile": ("km", 1.609344, "%.2f"), "miles": ("km", 1.609344, "%.2f"),
            "kg": ("lbs", 1.0 / 0.45359237, "%.2f"), "km": ("mi", 1.0 / 1.609344, "%.2f"),
            "cm": ("in", 1.0 / 2.54, "%.2f"),
        ]
        let matches = firstMatches(pattern: #"(-?\d+(?:\.\d+)?)\s*(lbs?|oz|°F|°C|miles?|mi|ft|in|kg|km|cm)\b"#, in: text, maxCount: 8)
        return matches.compactMap { match in
            guard match.groups.count >= 3, let val = Double(match.groups[1]) else { return nil }
            let unit = match.groups[2].lowercased()
            let converted: String
            if unit == "°f" {
                converted = String(format: "%.1f °C", (val - 32.0) * 5.0 / 9.0)
            } else if unit == "°c" {
                converted = String(format: "%.1f °F", val * 9.0 / 5.0 + 32.0)
            } else if let spec = linearFactors[unit] {
                converted = "\(String(format: spec.format, val * spec.factor)) \(spec.unit)"
            } else {
                return nil
            }
            return NormalizedMetricItem(
                category: .unitQuantity,
                originalExcerpt: match.full,
                normalizedValue: converted,
                secondaryDisplay: "\(match.full) ≈ \(converted)",
                bilingualExplanation: isZh ? "已按国际标准换算系数完成公制/英制双向转换。" : "Deterministically converted using standard metric/imperial factors.",
                severity: .verified,
                isAmbiguous: false,
                sourceOrigin: .local
            )
        }
    }

    private static func auditTranslationDrift(
        detail: MessageDetail,
        translation: EmailTranslationResult,
        localeCode: String
    ) -> [TranslationDriftFinding] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        var findings: [TranslationDriftFinding] = []
        let currencyCodes = ["USD", "EUR", "GBP", "JPY", "CNY", "RMB"]

        for para in translation.paragraphs {
            let origNums = extractNumericLiterals(from: para.original)
            let trNums = extractNumericLiterals(from: para.translated)
            for num in origNums where num.count >= 2 && !trNums.contains(num) && !para.translated.contains(num.replacingOccurrences(of: ",", with: "")) {
                findings.append(TranslationDriftFinding(
                    originalToken: num,
                    translatedToken: trNums.first ?? (isZh ? "（译文中未保留原数值）" : "(missing in translation)"),
                    issueSummary: isZh
                        ? "原文数字 “\(num)” 在对应译文段落中缺失或被改写，请人工核对千分位与万/亿进制。"
                        : "Numeric literal \"\(num)\" from source paragraph is missing or altered in translated text.",
                    suggestedFix: num,
                    severity: .critical
                ))
            }
            for code in currencyCodes where para.original.contains(code) && !para.translated.contains(code) {
                findings.append(TranslationDriftFinding(
                    originalToken: code,
                    translatedToken: isZh ? "（币种代码未直出）" : "(currency code omitted)",
                    issueSummary: isZh
                        ? "原文包含币种代码 \(code)，但译文未显式保留，可能与其他货币符号混淆。"
                        : "Source currency code \(code) is not explicitly preserved in the translated segment.",
                    suggestedFix: code,
                    severity: .warning
                ))
            }
        }
        return Array(findings.prefix(8))
    }

    private static func buildConfirmationDraft(
        detail: MessageDetail,
        items: [NormalizedMetricItem],
        localTimeZone: TimeZone,
        localeCode: String
    ) -> BilingualConfirmationDraft {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let keyFacts = items.prefix(4)
        let targetBulletLines = keyFacts.map { "- \($0.originalExcerpt) -> \($0.normalizedValue)" }.joined(separator: "\n")
        let targetBody: String
        let nativeBody: String

        if keyFacts.isEmpty {
            targetBody = "Thank you for your email regarding \"\(detail.summary.subject)\". Please confirm the exact dates, timezone, and figures so we stay fully aligned."
            nativeBody = isZh
                ? "感谢来信（主题：\(detail.summary.subject)）。烦请再次确认具体日期、时区及核心数值，以便双方保持一致。"
                : targetBody
        } else {
            targetBody = """
            Thank you for the details. To confirm we are aligned on all figures and timing (local reference: \(localTimeZone.identifier)):
            \(targetBulletLines)
            Please let me know if any adjustments are needed.
            """
            nativeBody = isZh ? """
            感谢提供详细信息。为确保双方在日期、时区与数值口径上完全一致（本地参考时区：\(localTimeZone.identifier)），现确认如下：
            \(targetBulletLines)
            如有需要调整之处，请随时告知。
            """ : targetBody
        }

        return BilingualConfirmationDraft(
            targetLanguageCode: "en",
            targetLanguageText: targetBody,
            nativeLanguageText: nativeBody
        )
    }

    // MARK: - Helpers

    private struct RegexMatch {
        let full: String
        let groups: [String]
    }

    private struct ConvertedClock {
        let localClock: String
        let dayDelta: Int

        func dayNote(isZh: Bool) -> String {
            if dayDelta > 0 { return isZh ? "次日" : "+1 day" }
            if dayDelta < 0 { return isZh ? "前一日" : "-1 day" }
            return isZh ? "当日" : "same day"
        }
    }

    private static func convertClockTime(
        hour: Int,
        minute: Int,
        sourceOffsetSeconds: Int,
        localTimeZone: TimeZone
    ) -> ConvertedClock {
        let localOffset = localTimeZone.secondsFromGMT(for: Date())
        let totalSourceMinutes = hour * 60 + minute
        let deltaMinutes = (localOffset - sourceOffsetSeconds) / 60
        let shifted = totalSourceMinutes + deltaMinutes
        let dayDelta: Int
        let normalizedMinutes: Int
        if shifted >= 1440 {
            dayDelta = 1
            normalizedMinutes = shifted - 1440
        } else if shifted < 0 {
            dayDelta = -1
            normalizedMinutes = shifted + 1440
        } else {
            dayDelta = 0
            normalizedMinutes = shifted
        }
        let h = normalizedMinutes / 60
        let m = normalizedMinutes % 60
        return ConvertedClock(localClock: String(format: "%02d:%02d", h, m), dayDelta: dayDelta)
    }

    private static func timezoneOffsetSeconds(for abbr: String) -> Int {
        let map: [String: Int] = [
            "UTC": 0, "GMT": 0, "BST": 3600, "CET": 3600, "CEST": 7200,
            "IST": 19800, "SGT": 28800, "CST": 28800, "JST": 32400, "KST": 32400,
            "EST": -18000, "EDT": -14400, "PST": -28800, "PDT": -25200,
        ]
        return map[abbr] ?? 0
    }

    private static func expandAbbreviatedAmount(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        guard let last = lower.last, ["k", "m", "b"].contains(last) else {
            return trimmed
        }
        let numericChars = trimmed.dropLast().filter { $0.isNumber || $0 == "." }
        guard let base = Double(String(numericChars)) else { return trimmed }
        let multiplier: Double = switch last {
        case "k": 1_000
        case "m": 1_000_000
        case "b": 1_000_000_000
        default: 1
        }
        let expanded = base * multiplier
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        let formatted = formatter.string(from: NSNumber(value: expanded)) ?? String(format: "%.0f", expanded)
        let prefix = trimmed.prefix { !$0.isNumber }
        return "\(prefix)\(formatted) (\(trimmed))"
    }

    private static func extractNumericLiterals(from text: String) -> [String] {
        firstMatches(pattern: #"\b\d[\d,]*(?:\.\d+)?\b"#, in: text, maxCount: 20).map(\.full)
    }

    private static func firstMatches(pattern: String, in text: String, maxCount: Int = 12) -> [RegexMatch] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, options: [], range: range).prefix(maxCount)
        return matches.compactMap { match in
            guard let fullRange = Range(match.range, in: text) else { return nil }
            var groups: [String] = []
            for idx in 0..<match.numberOfRanges {
                let nsRange = match.range(at: idx)
                if nsRange.location != NSNotFound, let r = Range(nsRange, in: text) {
                    groups.append(String(text[r]))
                } else {
                    groups.append("")
                }
            }
            return RegexMatch(full: String(text[fullRange]), groups: groups)
        }
    }

    private static func extractJsonObject(from raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            let stripped = lines.dropFirst().dropLast(lines.last?.trimmingCharacters(in: .whitespaces).hasPrefix("```") == true ? 1 : 0)
            cleaned = stripped.joined(separator: "\n")
        }
        guard let start = cleaned.firstIndex(of: "{"),
              let end = cleaned.lastIndex(of: "}") else {
            return nil
        }
        return String(cleaned[start...end])
    }
}
