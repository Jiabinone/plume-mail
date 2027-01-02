import Foundation
import PlumeModels

/// Deterministic readability analyzer, Zero-Fact-Loss anchor guard, AI JSON codec,
/// `--demo` 4-tier synthesis engine, and Markdown brief exporter.
package enum ReaderPlainLanguageEngine {
    private static let maxSourceChars = 7_500

    // MARK: - Source Extraction & Density

    package static func extractSourceParagraphs(from detail: MessageDetail) -> [String] {
        let fallbackHtml = nonEmpty(detail.sanitizedHtml) ?? nonEmpty(detail.htmlBody)
        var paragraphs = EmailTranslationHelper.extractParagraphs(
            textBody: detail.textBody,
            fallbackHTML: fallbackHtml
        )
        if paragraphs.isEmpty {
            let subject = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            if !subject.isEmpty {
                paragraphs = [subject]
            }
        }
        return Array(paragraphs.prefix(18))
    }

    package static func quickDensityCheck(detail: MessageDetail) -> Bool {
        let paragraphs = extractSourceParagraphs(from: detail)
        let joined = paragraphs.joined(separator: "\n\n")
        let tokens = countTokens(in: joined)
        let avgLen = averageSentenceLength(in: joined)
        let clauseMarks = joined.filter { $0 == ";" || $0 == "(" || $0 == "—" }.count
        return tokens >= 160 || avgLen >= 22.0 || paragraphs.count >= 4 || clauseMarks >= 4
    }

    // MARK: - Readability Metrics

    package static func computeComplexityMetrics(
        originalText: String,
        simplifiedText: String,
        factChecks: [ReaderFactAnchorCheck] = []
    ) -> ReaderComplexityMetrics {
        let origTokens = countTokens(in: originalText)
        let simpTokens = countTokens(in: simplifiedText)
        let origAvg = averageSentenceLength(in: originalText)
        let simpAvg = averageSentenceLength(in: simplifiedText)

        let origSeconds = estimateReadingSeconds(for: originalText, tokenCount: origTokens)
        let simpSeconds = estimateReadingSeconds(for: simplifiedText, tokenCount: simpTokens)
        let saved = max(0, origSeconds - simpSeconds)

        let lengthDrop: Double = origAvg > 0 ? max(0, (origAvg - simpAvg) / origAvg) : 0
        let tokenDrop: Double = origTokens > 0 ? max(0, Double(origTokens - simpTokens) / Double(origTokens)) : 0
        let rawReduction = Int(((lengthDrop * 0.55 + tokenDrop * 0.45) * 100.0).rounded())
        let reduction = min(92, max(0, rawReduction))

        return ReaderComplexityMetrics(
            originalTokenCount: origTokens, simplifiedTokenCount: simpTokens,
            originalAvgSentenceLength: origAvg, simplifiedAvgSentenceLength: simpAvg,
            estimatedOriginalSeconds: origSeconds, estimatedSimplifiedSeconds: simpSeconds,
            secondsSaved: saved, complexityReductionPercent: reduction,
            preservedFactCount: factChecks.filter(\.isPreserved).count, totalFactCount: factChecks.count
        )
    }

    // MARK: - Zero-Fact-Loss Guard

    package static func extractFactAnchors(from text: String) -> [String] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let patterns: [String] = [
            // Currencies like $1,250.00, €450, ¥12,000, USD 45,000, CNY 300
            #"(?:US\$|CA\$|HK\$|NT\$|[$€£¥₹])\s?\d[\d,]*(?:\.\d+)?(?:\s?[kKmMbB])?"#,
            #"\b(?:USD|EUR|GBP|JPY|CNY|RMB|SGD|AUD|CAD|CHF|HKD)\s?\d[\d,]*(?:\.\d+)?(?:\s?[kKmMbB])?\b"#,
            // Percentages
            #"\d[\d,]*(?:\.\d+)?%"#,
            // ISO & slash dates
            #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b\d{1,2}/\d{1,2}/\d{2,4}\b"#,
            // CJK dates
            #"\d{4}年\d{1,2}月(?:\d{1,2}日)?|\d{1,2}月\d{1,2}日"#,
            // English month-day dates
            #"\b(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t(?:ember)?)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\s+\d{1,2}(?:st|nd|rd|th)?(?:,\s*\d{4})?\b"#,
            // Deadlines & time windows
            #"\b\d{1,2}:\d{2}(?:\s?(?:AM|PM|UTC|GMT|EST|PST|JST|CET|CST))?\b"#,
            #"\bQ[1-4]\s?\d{4}\b"#,
            #"\b\d+\s+(?:business\s+days?|days?|hours?|weeks?|months?|years?)\b"#,
            // Multi-digit standalone numbers or decimals
            #"\b\d[\d,]*(?:\.\d+)?\b"#,
        ]

        var collected: [String] = []
        var seenNorm = Set<String>()
        let nsText = text as NSString
        let fullRange = NSRange(location: 0, length: nsText.length)

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let matches = regex.matches(in: text, options: [], range: fullRange)
            for match in matches {
                let raw = nsText.substring(with: match.range)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !raw.isEmpty else { continue }
                let norm = normalizeAnchorForComparison(raw)
                // Skip trivial single-digit bare numbers (e.g., "1", "2") unless attached to units/currency/date
                if raw.allSatisfy(\.isNumber), raw.count < 2 { continue }
                guard !norm.isEmpty else { continue }
                let isSubsumed = seenNorm.contains { existing in
                    existing == norm || existing.contains(norm)
                }
                if !isSubsumed {
                    seenNorm.insert(norm)
                    collected.append(raw)
                }
                if collected.count >= 18 {
                    return collected
                }
            }
        }
        return collected
    }

    package static func verifyFactPreservation(
        anchors: [String],
        in simplifiedText: String
    ) -> [ReaderFactAnchorCheck] {
        let normalizedTarget = normalizeSearchSpace(simplifiedText)
        let compactTarget = normalizedTarget.replacingOccurrences(of: ",", with: "")

        return anchors.enumerated().map { idx, token in
            let category = classifyAnchor(token)
            let isPreserved = anchorIsPresent(token, category: category, normalizedTarget: normalizedTarget, compactTarget: compactTarget)
            return ReaderFactAnchorCheck(id: "\(idx)|\(category.rawValue)|\(token.lowercased())", token: token, category: category, isPreserved: isPreserved)
        }
    }

    // MARK: - Local Baseline Report

    package static func buildLocalBaselineReport(
        detail: MessageDetail,
        tier: ReaderReadingLevelTier,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String,
        localeCode: String
    ) -> ReaderPlainLanguageReport {
        let paragraphs = extractSourceParagraphs(from: detail)
        let originalJoined = paragraphs.joined(separator: "\n\n")
        let anchors = extractFactAnchors(from: originalJoined)
        let factChecks = anchors.enumerated().map { idx, token in
            ReaderFactAnchorCheck(
                id: "\(idx)|\(classifyAnchor(token).rawValue)|\(token.lowercased())",
                token: token,
                category: classifyAnchor(token),
                isPreserved: true
            )
        }
        let pairs = paragraphs.enumerated().map { idx, text in
            ReaderPlainParagraphPair(
                index: idx + 1,
                originalText: text,
                simplifiedText: text,
                bilingualGloss: "",
                clarificationNote: nil
            )
        }
        let metrics = computeComplexityMetrics(
            originalText: originalJoined,
            simplifiedText: originalJoined,
            factChecks: factChecks
        )
        let tierTitle = tier.localizedTitle(localeCode: localeCode)
        return ReaderPlainLanguageReport(
            messageId: detail.summary.id,
            tier: tier,
            targetLanguage: targetLanguage,
            glossaryFingerprint: glossaryFingerprint,
            origin: .local,
            modelLabel: ReaderPlainLanguageL10n.string("plain.origin.local", localeCode: localeCode),
            headline: ReaderPlainLanguageL10n.string("plain.local.headline", localeCode: localeCode),
            tldrBullets: paragraphs.prefix(3).map { String($0.prefix(140)) },
            decisionCallout: ReaderPlainLanguageL10n.format("plain.local.decision", localeCode: localeCode, tierTitle),
            readabilitySummary: ReaderPlainLanguageL10n.format(
                "plain.local.summary",
                localeCode: localeCode,
                Int64(metrics.originalTokenCount),
                Int64(paragraphs.count),
                Int64(anchors.count)
            ),
            paragraphs: pairs,
            vocabItems: [],
            factChecks: factChecks,
            metrics: metrics
        )
    }

    // MARK: - AI Prompt & Response Parsing

    package static func buildPrompt(
        detail: MessageDetail,
        paragraphs: [String],
        tier: ReaderReadingLevelTier,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossary: [TranslationGlossaryParam]
    ) -> (system: String, prompt: String) {
        let anchors = extractFactAnchors(from: paragraphs.joined(separator: "\n\n"))
        let glossaryLines: String = if glossary.isEmpty {
            "None provided."
        } else {
            glossary.prefix(24).map { entry in
                if entry.preserveOriginal == true || (entry.target ?? "").isEmpty {
                    return "- \(entry.source) => KEEP VERBATIM"
                }
                return "- \(entry.source) => \(entry.target ?? entry.source)"
            }.joined(separator: "\n")
        }

        let numberedParagraphs = paragraphs.enumerated().map { idx, text in
            "[\(idx + 1)] \(text)"
        }.joined(separator: "\n\n")
        let boundedBody = String(numberedParagraphs.prefix(maxSourceChars))
        let anchorList = anchors.isEmpty ? "None" : anchors.joined(separator: ", ")

        let system = """
        You are Plume Mail's Bilingual Plain-Language & Reading-Level Adapter Studio.
        Your job is to rewrite complex foreign emails into crystal-clear, tier-calibrated prose in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) with ZERO loss of factual anchors (numbers, currencies, percentages, dates, deadlines, party obligations).
        Return ONLY valid JSON matching the exact schema below—no markdown fences, no commentary.
        Schema:
        {
          "headline": "string (1 concise BLUF sentence in \(targetLanguage.nativeName))",
          "tldrBullets": ["3 to 5 crisp bullets in \(targetLanguage.nativeName)"],
          "decisionCallout": "string (specific decision, action owner, or deadline in \(targetLanguage.nativeName))",
          "readabilitySummary": "string (brief note on what complexity was removed, in UI locale \(uiLocale))",
          "paragraphs": [
            {
              "index": 1,
              "originalText": "string (short verbatim anchor or original paragraph)",
              "simplifiedText": "string (plain-language rewrite in \(targetLanguage.nativeName) preserving all facts)",
              "bilingualGloss": "string (concise source-language or cross-check gloss)",
              "clarificationNote": "string or null"
            }
          ],
          "vocabItems": [
            {
              "term": "string (source term or idiom)",
              "readingOrRegister": "string (e.g. Formal Legal / B2 Verb / Tech Acronym)",
              "plainMeaning": "string (plain explanation in \(targetLanguage.nativeName))",
              "nativeTranslation": "string (concise glossary-ready translation)",
              "exampleContext": "string (short phrase from source)"
            }
          ]
        }
        """

        let prompt = """
        Reading Tier Instruction:
        \(tier.promptInstruction(targetLanguage: targetLanguage))

        Required Fact Anchors to Preserve Verbatim (Zero-Fact-Loss Guard):
        \(anchorList)

        Active Glossary Rules:
        \(glossaryLines)

        Email Metadata:
        Subject: \(detail.summary.subject)
        From: \(detail.summary.from.displayLabel)

        Numbered Source Paragraphs:
        \(boundedBody)
        """
        return (system: system, prompt: prompt)
    }

    package static func parseAiResponse(
        _ rawText: String,
        detail: MessageDetail,
        paragraphs: [String],
        tier: ReaderReadingLevelTier,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String,
        modelLabel: String
    ) -> ReaderPlainLanguageReport? {
        guard let jsonData = extractJsonObjectData(from: rawText) else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let decoded = try? decoder.decode(RawStudioPayload.self, from: jsonData) else {
            return nil
        }

        let sourceJoined = paragraphs.joined(separator: "\n\n")
        let anchors = extractFactAnchors(from: sourceJoined)

        var mappedParagraphs: [ReaderPlainParagraphPair] = []
        if let rawPairs = decoded.paragraphs, !rawPairs.isEmpty {
            for (offset, item) in rawPairs.enumerated() {
                let idx = item.index ?? (offset + 1)
                let fallbackOriginal = (idx - 1 >= 0 && idx - 1 < paragraphs.count)
                    ? paragraphs[idx - 1]
                    : ""
                let orig = nonEmpty(item.originalText) ?? fallbackOriginal
                let simp = nonEmpty(item.simplifiedText) ?? orig
                mappedParagraphs.append(
                    ReaderPlainParagraphPair(
                        index: idx,
                        originalText: orig,
                        simplifiedText: simp,
                        bilingualGloss: item.bilingualGloss?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                        clarificationNote: nonEmpty(item.clarificationNote)
                    )
                )
            }
        } else {
            mappedParagraphs = paragraphs.enumerated().map { idx, text in
                ReaderPlainParagraphPair(
                    index: idx + 1,
                    originalText: text,
                    simplifiedText: text,
                    bilingualGloss: "",
                    clarificationNote: nil
                )
            }
        }

        let vocabItems: [ReaderLearnerVocabItem] = (decoded.vocabItems ?? []).compactMap { item in
            guard let term = nonEmpty(item.term),
                  let plain = nonEmpty(item.plainMeaning) else {
                return nil
            }
            return ReaderLearnerVocabItem(
                term: term,
                readingOrRegister: nonEmpty(item.readingOrRegister) ?? tier.rawValue,
                plainMeaning: plain,
                nativeTranslation: nonEmpty(item.nativeTranslation) ?? plain,
                exampleContext: nonEmpty(item.exampleContext) ?? ""
            )
        }

        let headline = nonEmpty(decoded.headline) ?? detail.summary.subject
        let bullets = (decoded.tldrBullets ?? [])
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let decision = nonEmpty(decoded.decisionCallout) ?? ""
        let summaryNote = nonEmpty(decoded.readabilitySummary) ?? ""

        let simplifiedCombined = ([headline, decision] + bullets + mappedParagraphs.map(\.simplifiedText))
            .joined(separator: "\n")
        let factChecks = verifyFactPreservation(anchors: anchors, in: simplifiedCombined)
        let metrics = computeComplexityMetrics(
            originalText: sourceJoined,
            simplifiedText: simplifiedCombined,
            factChecks: factChecks
        )

        return ReaderPlainLanguageReport(
            messageId: detail.summary.id,
            tier: tier,
            targetLanguage: targetLanguage,
            glossaryFingerprint: glossaryFingerprint,
            origin: .ai,
            modelLabel: modelLabel,
            headline: headline,
            tldrBullets: bullets,
            decisionCallout: decision,
            readabilitySummary: summaryNote,
            paragraphs: mappedParagraphs,
            vocabItems: vocabItems,
            factChecks: factChecks,
            metrics: metrics
        )
    }

    // MARK: - Demo Synthesis Engine

    package static func buildDemoReport(
        detail: MessageDetail,
        paragraphs: [String],
        tier: ReaderReadingLevelTier,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String,
        localeCode: String
    ) -> ReaderPlainLanguageReport {
        let sourceParagraphs = paragraphs.isEmpty ? [detail.summary.subject] : paragraphs
        let sourceJoined = sourceParagraphs.joined(separator: "\n\n")
        let anchors = extractFactAnchors(from: sourceJoined)
        let isTargetZh = targetLanguage == .zhHans
        let isUiZh = localeCode.lowercased().hasPrefix("zh")
        let anchorTail = anchors.isEmpty ? "" : " (\(anchors.prefix(4).joined(separator: " · ")))"
        let subject = detail.summary.subject
        let sender = detail.summary.from.displayLabel

        let copy = demoCopy(
            tier: tier,
            subject: subject,
            sender: sender,
            anchors: anchors,
            anchorTail: anchorTail,
            isTargetZh: isTargetZh,
            isUiZh: isUiZh
        )

        let pairList = sourceParagraphs.enumerated().map { idx, orig in
            let paraAnchors = extractFactAnchors(from: orig)
            let anchorSuffix = paraAnchors.isEmpty ? "" : " [\(paraAnchors.joined(separator: ", "))]"
            let concise = String(orig.prefix(150))
            let (simp, gloss, note) = demoParagraphStrings(
                tier: tier,
                index: idx + 1,
                concise: concise,
                anchorSuffix: anchorSuffix,
                hasAnchors: !paraAnchors.isEmpty,
                isTargetZh: isTargetZh
            )
            return ReaderPlainParagraphPair(
                index: idx + 1,
                originalText: orig,
                simplifiedText: simp,
                bilingualGloss: gloss,
                clarificationNote: note
            )
        }

        let vocab = demoVocabItems(isTargetZh: isTargetZh)
        let simplifiedCombined = ([copy.headline, copy.decision] + copy.bullets + pairList.map(\.simplifiedText))
            .joined(separator: "\n")
        let factChecks = verifyFactPreservation(anchors: anchors, in: simplifiedCombined)
        let metrics = computeComplexityMetrics(
            originalText: sourceJoined,
            simplifiedText: simplifiedCombined,
            factChecks: factChecks
        )

        return ReaderPlainLanguageReport(
            messageId: detail.summary.id,
            tier: tier,
            targetLanguage: targetLanguage,
            glossaryFingerprint: glossaryFingerprint,
            origin: .demo,
            modelLabel: ReaderPlainLanguageL10n.string("plain.origin.demo", localeCode: localeCode),
            headline: copy.headline,
            tldrBullets: copy.bullets,
            decisionCallout: copy.decision,
            readabilitySummary: copy.summaryNote,
            paragraphs: pairList,
            vocabItems: vocab,
            factChecks: factChecks,
            metrics: metrics
        )
    }

    // MARK: - Markdown Brief Exporter

    package static func exportMarkdown(
        report: ReaderPlainLanguageReport,
        detail: MessageDetail,
        localeCode: String
    ) -> String {
        func l(_ key: String) -> String {
            ReaderPlainLanguageL10n.string(key, localeCode: localeCode)
        }

        var lines: [String] = []
        lines.append("# \(l("plain.export.title"))")
        lines.append("")
        lines.append("- **\(l("plain.export.subject"))**: \(detail.summary.subject)")
        lines.append("- **\(l("plain.export.from"))**: \(detail.summary.from.displayLabel)")
        lines.append("- **\(l("plain.export.tier"))**: \(report.tier.localizedTitle(localeCode: localeCode))")
        lines.append("- **\(l("plain.export.target"))**: \(report.targetLanguage.nativeName)")
        lines.append("- **\(l("plain.export.metrics"))**: -\(report.metrics.complexityReductionPercent)% · \(report.metrics.secondsSaved)s saved · \(report.metrics.factPreservationPercent)% facts preserved")
        lines.append("")
        lines.append("## \(report.headline)")
        lines.append("")
        for bullet in report.tldrBullets {
            lines.append("- \(bullet)")
        }
        if !report.decisionCallout.isEmpty {
            lines.append("")
            lines.append("> **\(l("plain.exec.decision_label"))**: \(report.decisionCallout)")
        }
        if !report.factChecks.isEmpty {
            lines.append("")
            lines.append("## \(l("plain.export.facts"))")
            for check in report.factChecks {
                let mark = check.isPreserved ? "[x]" : "[ ]"
                lines.append("- \(mark) `\(check.token)` (\(check.category.localizedLabel(localeCode: localeCode)))")
            }
        }
        lines.append("")
        lines.append("## \(l("plain.export.paragraphs"))")
        for pair in report.paragraphs {
            lines.append("")
            lines.append("### §\(pair.index)")
            lines.append("- **\(l("plain.para.simplified_label"))**: \(pair.simplifiedText)")
            if !pair.bilingualGloss.isEmpty {
                lines.append("- **\(l("plain.para.gloss_label"))**: \(pair.bilingualGloss)")
            }
            lines.append("- **\(l("plain.para.original_label"))**: \(pair.originalText)")
        }
        if !report.vocabItems.isEmpty {
            lines.append("")
            lines.append("## \(l("plain.export.vocab"))")
            for item in report.vocabItems {
                lines.append("- **\(item.term)** (\(item.readingOrRegister)): \(item.plainMeaning) → `\(item.nativeTranslation)`")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private struct RawStudioPayload: Decodable {
        let headline: String?
        let tldrBullets: [String]?
        let decisionCallout: String?
        let readabilitySummary: String?
        let paragraphs: [RawParagraph]?
        let vocabItems: [RawVocab]?
    }

    private struct RawParagraph: Decodable {
        let index: Int?
        let originalText: String?
        let simplifiedText: String?
        let bilingualGloss: String?
        let clarificationNote: String?
    }

    private struct RawVocab: Decodable {
        let term: String?
        let readingOrRegister: String?
        let plainMeaning: String?
        let nativeTranslation: String?
        let exampleContext: String?
    }

    private static func demoCopy(
        tier: ReaderReadingLevelTier,
        subject: String,
        sender: String,
        anchors: [String],
        anchorTail: String,
        isTargetZh: Bool,
        isUiZh: Bool
    ) -> (headline: String, bullets: [String], decision: String, summaryNote: String) {
        let anchorLine = anchors.prefix(5).joined(separator: isTargetZh ? "、" : ", ")
        switch tier {
        case .executive30s:
            return (
                isTargetZh ? "核心结论：关于「\(subject)」需确认关键条款并回复\(anchorTail)。" : "Bottom Line: Action needed on “\(subject)” with key terms intact\(anchorTail).",
                isTargetZh
                    ? ["发件方（\(sender)）已同步最新约束条件与生效节点。", anchors.isEmpty ? "核心事项无额外费率变动，可直接推进评审。" : "关键指标与时间线：\(anchorLine)。", "建议由负责人确认边界后给出明确答复。"]
                    : ["Sender (\(sender)) outlined updated obligations and scope.", anchors.isEmpty ? "Core terms remain clear with no hidden escalation." : "Locked anchors: \(anchorLine).", "Confirm ownership and send a concise sign-off."],
                isTargetZh ? "决策建议：请在今日下班前核对数字锚点并确认是否批准执行。" : "Decision Required: Verify preserved figures and confirm approval before close of business.",
                isUiZh ? "已压缩冗长背景修饰，将核心数字、日期与决策人前置至 30 秒速览卡片。" : "Condensed nested background clauses into a 30-second BLUF brief."
            )
        case .plainEveryday:
            return (
                isTargetZh ? "白话摘要：对方希望我们就「\(subject)」尽快对齐细节\(anchorTail)。" : "Plain Summary: What “\(subject)” means in everyday language\(anchorTail).",
                isTargetZh
                    ? ["已将原本复杂的长难句拆解为直白短句。", "所有金额、百分比和截止日期均原样保留。", "可直接转发给非技术背景同事阅读。"]
                    : ["Long passive clauses were split into short active-voice sentences.", "Every figure, percentage, and date remains intact.", "Ready to share with non-specialist teammates."],
                isTargetZh ? "下一步：按下方逐段白话版本确认无误后回复即可。" : "Next Step: Review the everyday paragraphs below and reply to confirm.",
                isUiZh ? "去除了官僚套话与被动长从句，平均句长显著下降。" : "Replaced formal hedging with direct everyday sentences."
            )
        case .languageLearner:
            return (
                isTargetZh ? "分级精读（B1–B2）：清晰双语拆解「\(subject)」\(anchorTail)。" : "Graded Reader (B1–B2): Clear breakdown of “\(subject)”\(anchorTail).",
                isTargetZh
                    ? ["正文改写为 B1–B2 清晰表达，保留原意与关键数字。", "每段附带双语对照提示，方便记熟地道表达。", "生词卡片支持一键锁定至翻译术语表。"]
                    : ["Rewritten at CEFR B1–B2 clarity while preserving numeric precision.", "Each paragraph pairs simplified prose with a bilingual gloss.", "Use Lock to Glossary on any card to standardize translations."],
                isTargetZh ? "学习提示：对比原文正式语域与简明释义，并锁定核心术语。" : "Study Tip: Compare formal register against plain glosses and lock key terms.",
                isUiZh ? "已适配 CEFR B1–B2 分级梯度，并生成 4 张可锁定术语卡片。" : "Adapted to CEFR B1–B2 readability with 4 glossary-ready cards."
            )
        case .structuredTechnical:
            return (
                isTargetZh ? "结构化技术要点：「\(subject)」核心规格与约束清单\(anchorTail)。" : "Structured Clarity: Technical & contractual scope for “\(subject)”\(anchorTail).",
                isTargetZh
                    ? ["保留 SLA、API、合规口径等专业术语，不作模糊替换。", "将多条件从句拆分为有序条目，便于逐条核验。", anchors.isEmpty ? "关键约束已按编号列出。" : "强校验锚点：\(anchors.prefix(5).joined(separator: " | "))。"]
                    : ["Exact technical and legal terms remain verbatim.", "Multi-clause conditions are untangled into numbered points.", anchors.isEmpty ? "Key constraints are itemized below." : "Guarded anchors: \(anchors.prefix(5).joined(separator: " | "))."],
                isTargetZh ? "技术/法务核验：请逐条确认数字口径与生效窗口。" : "Technical Sign-Off: Confirm numbered scope items and numeric thresholds.",
                isUiZh ? "保留全部专有名词与数值锚点，重构句法层级以提升扫读效率。" : "Preserved exact technical terminology while untangling dense clauses."
            )
        }
    }

    private static func demoParagraphStrings(
        tier: ReaderReadingLevelTier,
        index: Int,
        concise: String,
        anchorSuffix: String,
        hasAnchors: Bool,
        isTargetZh: Bool
    ) -> (String, String, String?) {
        switch tier {
        case .executive30s:
            return (
                isTargetZh ? "要点 \(index)：\(concise)\(anchorSuffix)" : "Point \(index): \(concise)\(anchorSuffix)",
                isTargetZh ? "Executive gist — concise summary of section \(index)." : "高管速览 — 第 \(index) 段核心结论提炼。",
                nil
            )
        case .plainEveryday:
            return (
                isTargetZh ? "直白来说（第 \(index) 段）：\(concise)\(anchorSuffix)" : "In plain terms (§\(index)): \(concise)\(anchorSuffix)",
                isTargetZh ? "Plain everyday restatement preserving all facts." : "日常通俗表达，完整保留关键事实。",
                nil
            )
        case .languageLearner:
            return (
                isTargetZh ? "B1–B2 清晰表达（§\(index)）：\(concise)\(anchorSuffix)" : "Clear B1–B2 (§\(index)): \(concise)\(anchorSuffix)",
                isTargetZh ? "Bilingual study note: Notice how long clauses become short direct statements." : "双语精读提示：观察长定语如何拆分为更易理解的短句。",
                isTargetZh ? "语域：正式商务 → 清晰中性" : "Register: Formal → Clear Neutral"
            )
        case .structuredTechnical:
            return (
                isTargetZh ? "\(index). 规格/条款要求：\(concise)\(anchorSuffix)" : "\(index). Scope Item: \(concise)\(anchorSuffix)",
                isTargetZh ? "Structured technical clause preserving domain terms verbatim." : "结构化技术条款：专业术语保持原样不降维。",
                hasAnchors ? (isTargetZh ? "含校验锚点" : "Anchored") : nil
            )
        }
    }

    private static func demoVocabItems(isTargetZh: Bool) -> [ReaderLearnerVocabItem] {
        [
            ReaderLearnerVocabItem(term: "SLA", readingOrRegister: isTargetZh ? "专业缩略语 · 商务" : "Technical Acronym", plainMeaning: isTargetZh ? "双方约定的系统可用性与响应时效标准" : "Promised uptime and response-time commitment", nativeTranslation: isTargetZh ? "服务级别协议 (SLA)" : "Service Level Agreement (SLA)", exampleContext: "SLA / uptime commitment"),
            ReaderLearnerVocabItem(term: "Remediation", readingOrRegister: isTargetZh ? "正式书面语 · C1" : "Formal / C1 Noun", plainMeaning: isTargetZh ? "修复漏洞或纠正违规的具体补救措施" : "Concrete steps taken to fix an issue or gap", nativeTranslation: isTargetZh ? "整改 / 补救措施" : "Fix / Corrective Action", exampleContext: "remediation timeline"),
            ReaderLearnerVocabItem(term: "Indemnification", readingOrRegister: isTargetZh ? "法务条款 · 高难" : "Legal / Contract", plainMeaning: isTargetZh ? "一方承诺替另一方承担特定损失或赔偿责任" : "Promise to cover another party's legal loss", nativeTranslation: isTargetZh ? "赔偿保障条款" : "Loss-Coverage Clause", exampleContext: "mutual indemnification"),
            ReaderLearnerVocabItem(term: "ARR", readingOrRegister: isTargetZh ? "财务指标 · SaaS" : "SaaS Finance", plainMeaning: isTargetZh ? "按年折算的经常性订阅收入总额" : "Predictable yearly subscription revenue", nativeTranslation: isTargetZh ? "年度经常性收入 (ARR)" : "Annual Recurring Revenue (ARR)", exampleContext: "enterprise ARR impact"),
        ]
    }

    private static func extractJsonObjectData(from raw: String) -> Data? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let firstNewline = cleaned.firstIndex(of: "\n") {
                cleaned = String(cleaned[cleaned.index(after: firstNewline)...])
            }
            if let lastFence = cleaned.range(of: "```", options: .backwards) {
                cleaned = String(cleaned[..<lastFence.lowerBound])
            }
            cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = cleaned.firstIndex(of: "{"),
              let end = cleaned.lastIndex(of: "}"),
              start <= end else {
            return nil
        }
        return String(cleaned[start...end]).data(using: .utf8)
    }

    private static func countTokens(in text: String) -> Int {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }
        var cjkCount = 0
        var latinBuffer = String()
        latinBuffer.reserveCapacity(trimmed.count)

        for scalar in trimmed.unicodeScalars {
            let v = scalar.value
            if (0x4E00...0x9FFF).contains(v)
                || (0x3400...0x4DBF).contains(v)
                || (0x3040...0x30FF).contains(v)
                || (0xAC00...0xD7AF).contains(v) {
                cjkCount += 1
                latinBuffer.append(" ")
            } else {
                latinBuffer.unicodeScalars.append(scalar)
            }
        }
        let latinWords = latinBuffer
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .count
        return cjkCount + latinWords
    }

    private static func averageSentenceLength(in text: String) -> Double {
        let separators = CharacterSet(charactersIn: ".!?。！？\n")
        let sentences = text
            .components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !sentences.isEmpty else { return 0 }
        let totalTokens = sentences.reduce(0) { $0 + countTokens(in: $1) }
        return Double(totalTokens) / Double(sentences.count)
    }

    private static func estimateReadingSeconds(for text: String, tokenCount: Int) -> Int {
        guard tokenCount > 0 else { return 0 }
        let cjkScalarCount = text.unicodeScalars.filter {
            (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value)
        }.count
        let tokensPerSecond: Double = cjkScalarCount * 2 >= tokenCount ? 5.2 : 3.4
        return max(4, Int((Double(tokenCount) / tokensPerSecond).rounded()))
    }

    private static func classifyAnchor(_ token: String) -> ReaderFactAnchorCategory {
        let lower = token.lowercased()
        if lower.contains("%") {
            return .percentage
        }
        let currencyTokens = ["$", "€", "£", "¥", "₹", "usd", "eur", "gbp", "jpy", "cny", "rmb", "sgd", "aud", "cad", "chf", "hkd"]
        if currencyTokens.contains(where: { lower.contains($0) }) {
            return .currency
        }
        if lower.contains("-") || lower.contains("/") || lower.contains("年") || lower.contains("月")
            || lower.contains(":") || lower.hasPrefix("q")
            || lower.contains("day") || lower.contains("week") || lower.contains("month") || lower.contains("year")
            || ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
                .contains(where: { lower.contains($0) }) {
            return .date
        }
        return .number
    }

    private static func normalizeAnchorForComparison(_ token: String) -> String {
        token
            .lowercased()
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
    }

    private static func normalizeSearchSpace(_ text: String) -> String {
        text
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    private static func anchorIsPresent(
        _ token: String,
        category: ReaderFactAnchorCategory,
        normalizedTarget: String,
        compactTarget: String
    ) -> Bool {
        let normToken = normalizeSearchSpace(token)
        if normalizedTarget.contains(normToken) {
            return true
        }
        let noCommasToken = normToken.replacingOccurrences(of: ",", with: "")
        if compactTarget.contains(noCommasToken) {
            return true
        }
        // Extract numeric core (e.g. "45000" from "$45,000") for cross-language currency/date rendering
        let numericParts = token
            .replacingOccurrences(of: ",", with: "")
            .components(separatedBy: CharacterSet(charactersIn: "0123456789.").inverted)
            .filter { !$0.isEmpty }
        if !numericParts.isEmpty {
            let allDigitsMatched = numericParts.allSatisfy { part in
                compactTarget.contains(part)
            }
            if allDigitsMatched && (category == .currency || category == .percentage || category == .number) {
                return true
            }
            if category == .date && numericParts.count >= 2 && numericParts.allSatisfy({ compactTarget.contains($0) }) {
                return true
            }
        }
        return false
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
