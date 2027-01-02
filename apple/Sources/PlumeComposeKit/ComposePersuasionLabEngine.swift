import Foundation
import PlumeModels

/// Pure engine for zero-latency persuasion pre-scanning, cross-cultural persona prompt construction,
/// fence-tolerant JSON parsing, smart sign-off-aware clause merging, and `--demo` showcases.
package enum ComposePersuasionLabEngine: Sendable {
    // MARK: - Local Deterministic Pre-Scan

    package static func analyzeLocally(
        subject: String,
        editableBody: String,
        localeCode: String
    ) -> ComposePersuasionLocalMetrics {
        let trimmedBody = editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let combined = [trimmedSubject, trimmedBody].filter { !$0.isEmpty }.joined(separator: "\n")

        let detectedCode: String = {
            if !combined.isEmpty,
               let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: combined) {
                return TranslationTargetLanguage.from(code: detected).rawValue
            }
            return AppLanguage.from(code: localeCode) == .zhHans ? "zh-Hans" : "en"
        }()

        guard !trimmedBody.isEmpty else {
            return ComposePersuasionLocalMetrics(
                wordCount: 0,
                estimatedSkimSeconds: 0,
                askPositionLabel: ComposePersuasionLabL10n.string("persuasion.local.ask.empty", localeCode: localeCode),
                askBuriedWarning: false,
                hedgeCount: 0,
                hedgeExamples: [],
                evidenceSignalCount: 0,
                detectedLanguageCode: detectedCode
            )
        }

        let wordCount = estimateWordCount(trimmedBody)
        let skimSeconds = max(6, Int(round(Double(wordCount) / 3.2)))
        let (askLabel, askBuried) = detectAskPosition(in: trimmedBody, localeCode: localeCode)
        let hedges = detectHedges(in: trimmedBody)
        let evidenceCount = countEvidenceSignals(in: combined)

        return ComposePersuasionLocalMetrics(
            wordCount: wordCount,
            estimatedSkimSeconds: skimSeconds,
            askPositionLabel: askLabel,
            askBuriedWarning: askBuried,
            hedgeCount: hedges.count,
            hedgeExamples: hedges,
            evidenceSignalCount: evidenceCount,
            detectedLanguageCode: detectedCode
        )
    }

    private static func estimateWordCount(_ text: String) -> Int {
        var latinWordCount = 0
        var cjkCharCount = 0
        var inLatinWord = false

        for scalar in text.unicodeScalars {
            let v = scalar.value
            let isCJK = (0x4E00...0x9FFF).contains(v)
                || (0x3040...0x30FF).contains(v)
                || (0xAC00...0xD7AF).contains(v)
            if isCJK {
                cjkCharCount += 1
                if inLatinWord {
                    latinWordCount += 1
                    inLatinWord = false
                }
            } else if CharacterSet.alphanumerics.contains(scalar) || scalar == "'" || scalar == "-" {
                inLatinWord = true
            } else if inLatinWord {
                latinWordCount += 1
                inLatinWord = false
            }
        }
        if inLatinWord { latinWordCount += 1 }
        return latinWordCount + Int(ceil(Double(cjkCharCount) / 1.8))
    }

    private static func detectAskPosition(in body: String, localeCode: String) -> (label: String, isWarning: Bool) {
        let askPatterns = [
            "?", "？", "could you", "would you", "can we", "please confirm", "please approve",
            "please review", "let me know", "looking for your sign-off", "next step", "schedule a",
            "请问", "请确认", "能否", "可否", "是否方便", "希望您", "麻烦您", "请审批", "请于",
            "ご確認", "ご検討", "いただけ", "könnten sie", "bitte bestätigen"
        ]
        let lower = body.lowercased()
        let totalLen = max(1, lower.count)
        var earliestOffset: Int? = nil

        for token in askPatterns {
            if let range = lower.range(of: token) {
                let offset = lower.distance(from: lower.startIndex, to: range.lowerBound)
                if earliestOffset == nil || offset < earliestOffset! {
                    earliestOffset = offset
                }
            }
        }

        guard let offset = earliestOffset else {
            return (ComposePersuasionLabL10n.string("persuasion.local.ask.missing", localeCode: localeCode), true)
        }
        let ratio = Double(offset) / Double(totalLen)
        if ratio <= 0.35 || offset <= 110 {
            return (ComposePersuasionLabL10n.string("persuasion.local.ask.upfront", localeCode: localeCode), false)
        }
        return (ComposePersuasionLabL10n.string("persuasion.local.ask.buried", localeCode: localeCode), true)
    }

    private static func detectHedges(in body: String) -> [String] {
        let hedgePhrases = [
            "sorry to bother", "just checking", "just wanted to", "if you don't mind",
            "when you have a spare second", "hopefully", "maybe we could", "at your earliest convenience",
            "i guess", "sort of", "kind of", "no rush at all",
            "不好意思打扰", "打扰了", "随便看看", "有空的话", "如果方便的话", "可能的话", "麻烦抽空", "稍微看一下"
        ]
        let lower = body.lowercased()
        var found: [String] = []
        for phrase in hedgePhrases {
            if lower.contains(phrase) && !found.contains(phrase) {
                found.append(phrase)
            }
        }
        return found
    }

    private static func countEvidenceSignals(in text: String) -> Int {
        let patterns = [
            #"\b\d+(?:\.\d+)?%"#,
            #"[$€¥£]\s?\d[\d,]*(?:\.\d+)?"#,
            #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b\d{1,2}:\d{2}\b"#,
            #"\bQ[1-4]\b"#,
            #"https?://\S+"#,
            #"\b\d+\s?(?:days?|weeks?|months?|hours?|ms|s|users?|seats?)\b"#,
            #"\d+\s?(?:天|周|个月|小时|毫秒|秒|人|席位)"#
        ]
        var matches = 0
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(text.startIndex..<text.endIndex, in: text)
                matches += regex.numberOfMatches(in: text, range: range)
            }
        }
        return matches
    }

    // MARK: - AI Prompt Builder

    package static func resolveTargetLanguageCode(
        option: PersuasionTargetLanguageOption,
        metrics: ComposePersuasionLocalMetrics
    ) -> String {
        if let explicit = option.translationTarget {
            return explicit.rawValue
        }
        return metrics.detectedLanguageCode
    }

    package static func buildAiPrompt(
        subject: String,
        editableBody: String,
        recipientsSummary: String,
        persona: ComposeReaderPersona,
        targetLanguageOption: PersuasionTargetLanguageOption,
        localMetrics: ComposePersuasionLocalMetrics,
        uiLocaleCode: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> (system: String, prompt: String) {
        let isZhUi = AppLanguage.from(code: uiLocaleCode) == .zhHans
        let uiLangName = isZhUi ? "Simplified Chinese (简体中文)" : "English"
        let resolvedTargetCode = resolveTargetLanguageCode(option: targetLanguageOption, metrics: localMetrics)
        let targetLang = TranslationTargetLanguage.from(code: resolvedTargetCode)

        let activeGlossary = glossaryEntries.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let glossaryBlock = activeGlossary.isEmpty
            ? "None"
            : activeGlossary.prefix(20).map { entry in
                entry.effectivePreserveOriginal
                    ? "- Keep \"\(entry.source)\" verbatim"
                    : "- \"\(entry.source)\" -> \"\(entry.target)\""
            }.joined(separator: "\n")

        let system = """
        You are Plume Mail's Cross-Language Persuasion Simulator & Objection-Preemption Lab.
        Simulate the exact first-10-second mental reaction of the specified recipient persona, diagnose cultural/persuasion blind spots, predict the top 3 concrete objections with copy-ready preemption clauses in the target language, and deliver a strengthened full draft with faithful native back-translation.
        Output ONLY a single valid JSON object. Never fabricate numbers, prices, dates, or commitments absent from the draft. Never include a trailing email signature block ("-- ").
        """.trimmingCharacters(in: .whitespacesAndNewlines)

        let recipients = recipientsSummary.trimmingCharacters(in: .whitespacesAndNewlines)
        let subj = subject.trimmingCharacters(in: .whitespacesAndNewlines)

        let prompt = """
        Analyze and upgrade this draft from the perspective of the recipient persona below.

        Recipient Persona & Cultural Lens:
        \(persona.promptCulturalLens)

        Target Output Language: \(targetLang.nativeName) (\(targetLang.aiLanguageCode))
        Author UI / Back-Translation Language: \(uiLangName)
        Recipients (To/Cc): \(recipients.isEmpty ? "(unspecified)" : recipients)
        Local Pre-Scan Signals:
        - Word count: \(localMetrics.wordCount), Estimated skim: \(localMetrics.estimatedSkimSeconds)s
        - Ask position: \(localMetrics.askPositionLabel)
        - Weak hedges detected: \(localMetrics.hedgeCount) (\(localMetrics.hedgeExamples.joined(separator: ", ")))
        - Evidence/proof tokens detected: \(localMetrics.evidenceSignalCount)

        Active Glossary Rules:
        \(glossaryBlock)

        Strict Output Requirements:
        1. Write `first_impression_monologue`, `ask_clarity_diagnosis`, `objections[].title`, `objections[].recipient_thought`, `objections[].cultural_root_cause`, `objections[].preemption_clause_back_translation`, and `upgraded_body_back_translation` in \(uiLangName).
        2. Write `objections[].preemption_clause_target`, `upgraded_subject`, and `upgraded_body_target` idiomatically in \(targetLang.nativeName), calibrated for the selected persona's business culture.
        3. Return exactly 3 high-signal `objections` ordered from highest severity to lowest.
        4. Each `preemption_clause_target` must be a standalone 1–2 sentence paragraph ready to insert directly into the email body.
        5. Preserve all factual dates, currencies, percentages, and glossary terms verbatim. Do NOT append a signature block.

        Return ONLY valid JSON matching this schema:
        {
          "readiness_score": 0,
          "reply_likelihood": "high|medium|low",
          "first_impression_monologue": "string",
          "ask_clarity_diagnosis": "string",
          "objections": [
            {
              "title": "string",
              "severity": "high|medium|low",
              "recipient_thought": "string",
              "cultural_root_cause": "string",
              "preemption_clause_target": "string",
              "preemption_clause_back_translation": "string"
            }
          ],
          "upgraded_subject": "string",
          "upgraded_body_target": "string",
          "upgraded_body_back_translation": "string"
        }

        [ORIGINAL SUBJECT]
        \(subj.isEmpty ? "(no subject)" : subj)

        [ORIGINAL DRAFT BODY]
        \(editableBody)
        """
        return (system, prompt)
    }

    // MARK: - Fence-Tolerant JSON Parser

    package static func parseAiResponse(
        _ rawText: String,
        persona: ComposeReaderPersona,
        targetLanguageCode: String,
        latencyMs: Int = 0
    ) -> ComposePersuasionLabReport? {
        struct RawObjection: Decodable {
            let id: String?
            let title: String?
            let severity: String?
            let recipient_thought: String?
            let recipientThought: String?
            let cultural_root_cause: String?
            let culturalRootCause: String?
            let preemption_clause_target: String?
            let preemptionClauseTarget: String?
            let preemption_clause_back_translation: String?
            let preemptionClauseBackTranslation: String?
        }
        struct RawReport: Decodable {
            let readiness_score: Int?
            let readinessScore: Int?
            let reply_likelihood: String?
            let replyLikelihood: String?
            let first_impression_monologue: String?
            let firstImpressionMonologue: String?
            let ask_clarity_diagnosis: String?
            let askClarityDiagnosis: String?
            let objections: [RawObjection]?
            let upgraded_subject: String?
            let upgradedSubject: String?
            let upgraded_body_target: String?
            let upgradedBodyTarget: String?
            let upgraded_body_back_translation: String?
            let upgradedBodyBackTranslation: String?
        }

        guard let jsonString = extractOutermostJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawReport.self, from: data) else {
            return nil
        }

        let upgradedBody = firstNonEmpty(decoded.upgraded_body_target, decoded.upgradedBodyTarget)
        let monologue = firstNonEmpty(decoded.first_impression_monologue, decoded.firstImpressionMonologue)
        guard !upgradedBody.isEmpty || !monologue.isEmpty else {
            return nil
        }

        let parsedObjections: [PredictedRecipientObjection] = (decoded.objections ?? []).enumerated().compactMap { idx, item in
            let title = firstNonEmpty(item.title)
            let clause = firstNonEmpty(item.preemption_clause_target, item.preemptionClauseTarget)
            guard !title.isEmpty || !clause.isEmpty else { return nil }
            let back = firstNonEmpty(item.preemption_clause_back_translation, item.preemptionClauseBackTranslation)
            return PredictedRecipientObjection(
                id: firstNonEmpty(item.id).isEmpty ? "obj-\(idx + 1)" : firstNonEmpty(item.id),
                title: title.isEmpty ? "Objection \(idx + 1)" : title,
                severity: PersuasionObjectionSeverity(rawFlexible: item.severity),
                recipientThought: firstNonEmpty(item.recipient_thought, item.recipientThought),
                culturalRootCause: firstNonEmpty(item.cultural_root_cause, item.culturalRootCause),
                preemptionClauseTarget: clause,
                preemptionClauseBackTranslation: back.isEmpty ? clause : back
            )
        }

        let score = decoded.readiness_score ?? decoded.readinessScore ?? 68
        let likelihood = PersuasionReplyLikelihood(rawFlexible: decoded.reply_likelihood ?? decoded.replyLikelihood)
        let diagnosis = firstNonEmpty(decoded.ask_clarity_diagnosis, decoded.askClarityDiagnosis)
        let subjectOut = firstNonEmpty(decoded.upgraded_subject, decoded.upgradedSubject)
        let backBody = firstNonEmpty(decoded.upgraded_body_back_translation, decoded.upgradedBodyBackTranslation)

        return ComposePersuasionLabReport(
            persona: persona,
            targetLanguageCode: targetLanguageCode,
            readinessScore: score,
            replyLikelihood: likelihood,
            firstImpressionMonologue: monologue,
            askClarityDiagnosis: diagnosis,
            objections: Array(parsedObjections.prefix(3)),
            upgradedSubject: subjectOut,
            upgradedBodyTarget: upgradedBody,
            upgradedBodyBackTranslation: backBody.isEmpty ? upgradedBody : backBody,
            isAiEnriched: true,
            isDemoFallback: false,
            latencyMs: latencyMs
        )
    }

    private static func extractOutermostJsonObject(from raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: "\n")
            if lines.count >= 2 {
                let droppedFirst = lines.dropFirst()
                let droppedLast = (droppedFirst.last?.trimmingCharacters(in: .whitespacesAndNewlines) == "```")
                    ? Array(droppedFirst.dropLast())
                    : Array(droppedFirst)
                cleaned = droppedLast.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        guard let start = cleaned.firstIndex(of: "{"),
              let end = cleaned.lastIndex(of: "}"),
              start < end else {
            return nil
        }
        return String(cleaned[start...end])
    }

    private static func firstNonEmpty(_ candidates: String?...) -> String {
        for item in candidates {
            if let trimmed = item?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return ""
    }

    // MARK: - Smart Clause Assembly (Sign-Off Aware)

    /// Cleanly inserts selected preemption clauses into `editableBody`, placing them right before
    /// a trailing closing sign-off line if one exists, or appending cleanly at the end.
    package static func mergeSelectedClauses(into editableBody: String, clauses: [String]) -> String {
        let cleanClauses = clauses
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !cleanClauses.isEmpty else { return editableBody }

        let clauseBlock = cleanClauses.joined(separator: "\n\n")
        let normalized = editableBody
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .trimmingCharacters(in: .newlines)

        guard !normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return clauseBlock
        }

        let closingMarkers = [
            "best regards", "kind regards", "warm regards", "best,", "regards,", "sincerely,",
            "thanks,", "thank you,", "cheers,", "mit freundlichen grüßen", "vielen dank",
            "cordialement", "bien cordialement", "atentamente", "saludos",
            "よろしくお願い", "敬具", "감사합니다", "此致", "顺颂商祺", "祝好", "谨上", "谢谢"
        ]

        let lines = normalized.components(separatedBy: "\n")
        let scanStart = max(0, lines.count - 5)
        var closingLineIndex: Int? = nil

        for idx in scanStart..<lines.count {
            let trimmedLower = lines[idx].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if trimmedLower.isEmpty { continue }
            if closingMarkers.contains(where: { trimmedLower.hasPrefix($0) }) {
                closingLineIndex = idx
                break
            }
        }

        if let closingIdx = closingLineIndex {
            let before = lines[..<closingIdx].joined(separator: "\n").trimmingCharacters(in: .newlines)
            let after = lines[closingIdx...].joined(separator: "\n").trimmingCharacters(in: .newlines)
            if before.isEmpty {
                return clauseBlock + "\n\n" + after
            }
            return before + "\n\n" + clauseBlock + "\n\n" + after
        }

        return normalized + "\n\n" + clauseBlock
    }

    // MARK: - Sample Draft & Demo Persona Simulation Fallback

    package static func samplePitchDraft(
        persona: ComposeReaderPersona,
        localeCode: String
    ) -> (to: String, subject: String, body: String) {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch persona {
        case .busyExecutive:
            return (
                "vp-ops@northstar-enterprise.com",
                isZh ? "关于下季度合作方案的一点想法" : "Quick thoughts on our Q3 partnership",
                isZh
                ? "您好，不好意思打扰您宝贵时间。我们最近把 Plume Mail 企业网关做了一轮升级，支持更低的延迟和更好的多语言协同。最近不少客户都在用，我们也希望看看下季度有没有机会和贵司合作推进试点。如果您有空的话，可以回复告诉我您方便的时间。"
                : "Hi there,\n\nSorry to bother you, just wanted to quickly share that we recently upgraded our enterprise workflow platform with better performance and multi-language capabilities. Many teams are seeing great results, and hopefully we could explore a pilot together next quarter if you don't mind.\n\nWhen you have a spare second, let me know your thoughts.\n\nBest regards,"
            )
        case .procurementLegal:
            return (
                "procurement@meridian-global.com",
                isZh ? "Plume 企业版年度报价与部署说明" : "Enterprise annual pricing & rollout proposal",
                isZh
                ? "您好，随信附上今年的企业版方案。价格大概在 $48,000 左右，支持标准服务协议。如果这周能敲定，我们可以尽快安排下周上线。有空麻烦确认一下。"
                : "Hello,\n\nJust checking in on our annual enterprise package at $48,000/year. We provide high reliability and can start onboarding next week if you can approve soon.\n\nPlease let us know if we can move forward.\n\nBest,"
            )
        case .eastAsianEnterprise:
            return (
                "tanaka-bucho@kuroda-tech.co.jp",
                isZh ? "下周阶段交付计划调整通知" : "Schedule update for next week's milestone",
                isZh
                ? "田中部长您好，下周二的交付节点我们需要往后顺延一周，因为还要补做压力测试。请您确认下下周二是否可以验收，谢谢。"
                : "Tanaka-san,\n\nWe need to push next Tuesday's delivery milestone back by 7 days to finish extra load testing. Please confirm by Friday so our team can adjust the plan.\n\nThanks,"
            )
        case .dachDirectBuyer:
            return (
                "einkauf@alpenwerk-gmbh.de",
                isZh ? "行业领先 AI 邮件协同方案邀请试用" : "Revolutionary AI Workspace Proposal for Alpenwerk",
                isZh
                ? "您好，我们的系统是目前市面上最先进的智能邮件平台，能大幅提升 10 倍团队效率。只要花 15 分钟演示您就会看到惊人效果，欢迎随时联系安排。"
                : "Hello,\n\nOur revolutionary platform is the best-in-class solution to 10x your team's email productivity overnight! Just checking if we can hop on a quick 15-minute call this week to show you the magic.\n\nBest regards,"
            )
        case .engineeringLead:
            return (
                "staff-eng@vertexcloud.io",
                isZh ? "网关迁移至新接口方案建议" : "Proposal to migrate mail gateway API",
                isZh
                ? "你好，我们建议在下个迭代把现有的邮件通道全部切到新版接口，整体会快很多而且很安全。麻烦评估一下周五前能否排期。"
                : "Hi,\n\nWe recommend migrating your mail pipeline to our new API next sprint. It is much faster and completely secure. Could your team schedule this before Friday?\n\nRegards,"
            )
        }
    }

    package static func buildDemoReport(
        subject: String,
        editableBody: String,
        persona: ComposeReaderPersona,
        targetLanguageCode: String,
        localeCode: String,
        latencyMs: Int = 135
    ) -> ComposePersuasionLabReport {
        let isZhUi = AppLanguage.from(code: localeCode) == .zhHans
        let resolvedLang = TranslationTargetLanguage.from(code: targetLanguageCode)
        let metrics = analyzeLocally(subject: subject, editableBody: editableBody, localeCode: localeCode)
        let baseScore = metrics.askBuriedWarning ? 52 : 66
        let adjustedScore = max(38, min(78, baseScore - min(12, metrics.hedgeCount * 5) + min(8, metrics.evidenceSignalCount * 3)))
        switch persona {
        case .busyExecutive:
            return buildExecDemo(score: adjustedScore, targetLang: resolvedLang, isZhUi: isZhUi, latencyMs: latencyMs)
        case .procurementLegal:
            return buildProcurementDemo(score: adjustedScore, targetLang: resolvedLang, isZhUi: isZhUi, latencyMs: latencyMs)
        case .eastAsianEnterprise:
            return buildEastAsianDemo(score: adjustedScore, targetLang: resolvedLang, isZhUi: isZhUi, latencyMs: latencyMs)
        case .dachDirectBuyer:
            return buildDachDemo(score: adjustedScore, targetLang: resolvedLang, isZhUi: isZhUi, latencyMs: latencyMs)
        case .engineeringLead:
            return buildEngineeringDemo(score: adjustedScore, targetLang: resolvedLang, isZhUi: isZhUi, latencyMs: latencyMs)
        }
    }

    private static func makeObj(
        _ id: String, title: String, severity: PersuasionObjectionSeverity,
        thought: String, cause: String, clause: String, back: String
    ) -> PredictedRecipientObjection {
        PredictedRecipientObjection(
            id: id, title: title, severity: severity, recipientThought: thought,
            culturalRootCause: cause, preemptionClauseTarget: clause, preemptionClauseBackTranslation: back
        )
    }

    private static func buildExecDemo(
        score: Int, targetLang: TranslationTargetLanguage, isZhUi: Bool, latencyMs: Int
    ) -> ComposePersuasionLabReport {
        let isZhTarget = targetLang == .zhHans
        return ComposePersuasionLabReport(
            persona: .busyExecutive, targetLanguageCode: targetLang.rawValue, readinessScore: score,
            replyLikelihood: score >= 65 ? .medium : .low,
            firstImpressionMonologue: isZhUi
                ? "“又是客套开头……到底要我批什么？花多少钱、能省多少时间、谁来落地？3 秒内没看到重点，我直接划走标星以后再看。”"
                : "\"Another 'sorry to bother' opener… What decision do you actually need from me, what's the ROI, and how much of my team's bandwidth does it take? Skipped.\"",
            askClarityDiagnosis: isZhUi
                ? "核心诉求被软性客套语延后；高管需要首句直击决策收益、量化 SLA 与低摩擦二选一时间。"
                : "Your core decision ask is softened and buried. Lead with the outcome metric, capped scope, and a binary 15-min decision slot.",
            objections: [
                makeObj("exec-1", title: isZhUi ? "首句缺乏决策价值与量化收益" : "No Upfront ROI or Decision Hook", severity: .high,
                    thought: isZhUi ? "这封邮件值得我花 10 分钟看吗？" : "Why should I prioritize this over 40 other emails today?",
                    cause: isZhUi ? "北美/跨国高管信奉 BLUF（结论先行），Apologetic hedging 会显著拉低可信度。" : "Executive inbox triage relies on BLUF; apologetic openers signal low urgency and unclear value.",
                    clause: isZhTarget ? "核心请求：申请于 Q3 启动为期 4 周的 Plume Mail 跨语种网关试点，预计可缩短 35% 跨境响应周期且无需研发介入。" : "Decision request: approve a 4-week, zero-engineering pilot of Plume Mail to cut cross-border response turnaround by 35% in Q3.",
                    back: isZhUi ? "核心请求：申请批准 Q3 为期 4 周的零研发介入 Plume Mail 试点，预计缩短 35% 跨境响应周期。" : "Core ask: approve a 4-week zero-engineering Plume Mail pilot in Q3 to cut cross-border turnaround by 35%."),
                makeObj("exec-2", title: isZhUi ? "担心试点占用内部团队过多精力" : "Hidden Implementation Bandwidth Cost", severity: .medium,
                    thought: isZhUi ? "我手下现在满负荷，接这个要抽几个人？" : "My team is already overcommitted—how many hours will this eat?",
                    cause: isZhUi ? "高管不仅算预算账，更看重组织注意力成本。" : "VPs protect team bandwidth above software cost; unstated setup effort triggers silent rejection.",
                    clause: isZhTarget ? "试点仅需贵司 1 位业务接口人投入约 30 分钟完成沙箱授权，我方全程承担迁移与验收。" : "Onboarding requires only 30 minutes from one business owner on your side; our team handles setup and verification end-to-end.",
                    back: isZhUi ? "上线仅需贵司 1 位业务负责人投入 30 分钟，我方全程负责配置与验收。" : "Setup only needs 30 min from one business owner; we handle the entire rollout."),
                makeObj("exec-3", title: isZhUi ? "结束语开放式提问导致回复摩擦高" : "Open-Ended CTA Creates Reply Friction", severity: .low,
                    thought: isZhUi ? "还要我自己去查日历凑时间？算了。" : "I don't have time to propose meeting slots right now.",
                    cause: isZhUi ? "给出明确二选一选项或“回复 1 即可”能将高管回复率提升 2 倍以上。" : "Giving concrete binary options lets an executive reply in 5 seconds on mobile.",
                    clause: isZhTarget ? "如方向认可，只需回复“同意试点”，我将于本周四 10:00 或周五 14:00 发送轻量排期供您 15 分钟快速拍板。" : "If aligned, simply reply \"Go\" and I will lock either Thu 10:00 AM or Fri 2:00 PM for a 15-minute sign-off.",
                    back: isZhUi ? "若方向认可，只需回复“Go”，我将锁定周四 10:00 或周五 14:00 进行 15 分钟快速拍板。" : "If aligned, reply 'Go' and I will send either Thu 10:00 AM or Fri 2:00 PM for a 15-min sign-off.")
            ],
            upgradedSubject: isZhTarget ? "【决策请求】Q3 4 周零研发试点：缩短 35% 跨境邮件响应周期" : "Decision Request: 4-week Q3 pilot to cut cross-border reply time by 35%",
            upgradedBodyTarget: isZhTarget
                ? "您好，\n\n核心请求：申请于 Q3 启动为期 4 周的 Plume Mail 跨语种网关试点，预计可缩短 35% 跨境响应周期，且无需研发团队介入。\n\n试点仅需贵司 1 位业务接口人投入约 30 分钟完成沙箱授权，我方全程承担迁移与验收，预算封顶在标准试点包内且无自动续约绑定。\n\n如方向认可，只需回复“同意试点”，我将于本周四 10:00 或周五 14:00 发出 15 分钟快速确认日程。"
                : "Hi there,\n\nDecision request: approve a 4-week, zero-engineering Q3 pilot of Plume Mail to cut cross-border response turnaround by 35%.\n\nOnboarding requires only 30 minutes from one business owner on your side; our team handles setup and verification end-to-end with zero auto-renewal lock-in.\n\nIf aligned, simply reply \"Go\" and I will lock either Thu 10:00 AM or Fri 2:00 PM for a 15-minute sign-off.",
            upgradedBodyBackTranslation: isZhUi
                ? "您好，核心请求：申请批准 Q3 为期 4 周的零研发介入 Plume Mail 试点，预计缩短 35% 跨境响应周期；上线仅需贵司 1 位业务接口人投入约 30 分钟，我方全程负责且无自动续约绑定；回复“同意试点”即可锁定周四 10:00 或周五 14:00 快速拍板。"
                : "Hello, core ask: approve a 4-week zero-engineering Q3 pilot of Plume Mail to cut cross-border turnaround by 35%. Setup takes 30 min from one business owner with no auto-renewal lock-in. Reply 'Go' to lock Thu 10:00 AM or Fri 2:00 PM.",
            isAiEnriched: false, isDemoFallback: true, latencyMs: latencyMs
        )
    }

    private static func buildProcurementDemo(
        score: Int, targetLang: TranslationTargetLanguage, isZhUi: Bool, latencyMs: Int
    ) -> ComposePersuasionLabReport {
        let isZhTarget = targetLang == .zhHans
        return ComposePersuasionLabReport(
            persona: .procurementLegal, targetLanguageCode: targetLang.rawValue, readinessScore: score,
            replyLikelihood: .medium,
            firstImpressionMonologue: isZhUi
                ? "“只报了一个大概数字，却没写清报价有效期、SLA 违约赔付口径和 GDPR/DPA 归档状态——法务那关肯定打回来。”"
                : "\"You gave a ballpark fee with zero quote validity, SLA credit terms, or DPA/compliance status—Legal will kick this right back.\"",
            askClarityDiagnosis: isZhUi
                ? "采购与法务关注合同边界胜过口头承诺，需补充报价锁定周期、SLA 书面指标及隐私合规附件说明。"
                : "Procurement & Legal block approvals when commercial caps, SLA credits, and DPA terms are left implicit.",
            objections: [
                makeObj("proc-1", title: isZhUi ? "年度报价缺少税费口径与价格锁定条款" : "Ambiguous Fee Scope & Renewal Cap", severity: .high,
                    thought: isZhUi ? "明年续约会不会突然涨价 20%？" : "Is $48,000 all-in, and what stops a steep Year-2 uplift?",
                    cause: isZhUi ? "企业采购必须规避隐性增项与无上限自动续约风险。" : "Procurement buyers are audited on total committed spend and renewal price protection.",
                    clause: isZhTarget ? "$48,000 年度报价为全包固定费用（不含适用税费），有效期至 2027-02-15，并明确不设自动涨价与强制续约条款。" : "The $48,000 annual fee is all-inclusive (excluding applicable taxes), price-locked through 2027-02-15, with zero automatic uplift or forced renewal.",
                    back: isZhUi ? "$48,000 年费为全包固定价（不含适用税费），价格锁定至 2027-02-15，无自动涨价或强制续约。" : "The $48,000 annual fee is fixed all-in (excl. taxes), locked until 2027-02-15, with no auto-uplift."),
                makeObj("proc-2", title: isZhUi ? "“高可靠性”缺乏可审计的 SLA 数字" : "Vague 'High Reliability' Lacks SLA Metric", severity: .medium,
                    thought: isZhUi ? "高可用到底指 99.9% 还是 99.95%？故障怎么赔？" : "What exact uptime SLA and service-credit remedy apply?",
                    cause: isZhUi ? "法务审阅无法将形容词写入主服务协议（MSA）。" : "Legal counsel cannot sign off on adjectives; contracts require measurable uptime thresholds.",
                    clause: isZhTarget ? "本方案附带书面 99.95% 月度可用性 SLA 承诺及对应服务抵扣条款，完整条款已包含在附件 MSA 草案中。" : "This proposal includes a contractual 99.95% monthly uptime SLA with standard service credits, detailed in the attached MSA draft.",
                    back: isZhUi ? "包含书面 99.95% 月度可用性 SLA 及对应服务抵扣条款，详见所附 MSA 草案。" : "Includes written 99.95% monthly uptime SLA with service credits in the attached MSA draft."),
                makeObj("proc-3", title: isZhUi ? "数据合规与 DPA 审阅路径未说明" : "Missing GDPR / DPA & Security Pack", severity: .medium,
                    thought: isZhUi ? "又要来回催他们要 SOC 2 和 DPA，太拖周期了。" : "Will security review stall for 3 weeks waiting on DPA redlines?",
                    cause: isZhUi ? "提前递交标准 DPA 与安全白皮书可将采购审批周期缩短一半。" : "Pre-attaching signed DPA templates removes the #1 legal bottleneck.",
                    clause: isZhTarget ? "我们可立即提供标准数据处理协议（DPA）与本地数据驻留说明，支持贵司直接发起合规平行审阅。" : "Our standard DPA and regional data-residency summary are ready for immediate parallel legal review.",
                    back: isZhUi ? "可立即提供标准 DPA 与数据驻留说明，方便贵司法务同步并行审阅。" : "Standard DPA and data-residency pack ready for immediate parallel legal review.")
            ],
            upgradedSubject: isZhTarget ? "Plume 企业版固定报价方案（$48,000/年 · 含 99.95% SLA 与标准 DPA）" : "Enterprise Proposal: $48,000/yr Fixed Cap, 99.95% SLA & Standard DPA",
            upgradedBodyTarget: isZhTarget
                ? "您好，\n\n随信递交 Plume 企业版正式报价与合规文件包供审阅：$48,000 年度报价为全包固定费用（不含适用税费），有效期至 2027-02-15，且不设自动涨价与强制续约条款。\n\n本方案附带书面 99.95% 月度可用性 SLA 承诺及服务抵扣条款；同时我们已备妥标准数据处理协议（DPA）与数据驻留说明，支持贵司采购与法务同步平行审阅。\n\n如贵司需要补充红线批注版本，请告知法务对接人，我们可在 24 小时内反馈。"
                : "Hello,\n\nAttached is our commercial and compliance package for review. The $48,000 annual fee is all-inclusive (excluding applicable taxes), price-locked through 2027-02-15, with zero automatic uplift or forced renewal.\n\nThe package includes a contractual 99.95% monthly uptime SLA with service credits, alongside our standard DPA and data-residency summary for parallel legal review.\n\nPlease share your legal reviewer's contact if redlines are needed—we commit to a 24-hour turnaround.",
            upgradedBodyBackTranslation: isZhUi
                ? "您好，随信附上商业与合规审阅包：$48,000 年费全包固定（不含税），锁定至 2027-02-15，无自动涨价与强制续约；含书面 99.95% SLA 及标准 DPA，方便法务并行审阅，如有修改批注承诺 24 小时内回复。"
                : "Hello, attached is our commercial & compliance package: $48,000/yr fixed cap through 2027-02-15 with no auto-uplift, 99.95% SLA, and standard DPA ready for parallel legal review with 24-hour redline turnaround.",
            isAiEnriched: false, isDemoFallback: true, latencyMs: latencyMs
        )
    }

    private static func buildEastAsianDemo(
        score: Int, targetLang: TranslationTargetLanguage, isZhUi: Bool, latencyMs: Int
    ) -> ComposePersuasionLabReport {
        let isJa = targetLang == .ja
        return ComposePersuasionLabReport(
            persona: .eastAsianEnterprise, targetLanguageCode: targetLang.rawValue, readinessScore: score,
            replyLikelihood: .low,
            firstImpressionMonologue: isZhUi
                ? "“直接通知要顺延一周还让我周五前确认？完全没有对给内部禀议和上游排期造成的困扰致歉，这让我怎么向本部交代？”"
                : "\"Notifying me bluntly of a 7-day slip and demanding confirmation by Friday—with zero apology or internal escalation rationale? How am I supposed to explain this up the chain?\"",
            askClarityDiagnosis: isZhUi
                ? "单向通知+硬性截止日期在日韩企业文化中极易引发“不尊重与推卸责任”观感，须前置致歉、质量保障动机与双选替代方案。"
                : "Blunt unilateral schedule changes clash with ringi consensus culture. Buffer with sincere apology, quality rationale, and flexible options.",
            objections: [
                makeObj("ea-1", title: isZhUi ? "缺乏先行致歉与对下游影响的体察" : "Abrupt Delivery Notice Without Apology Buffer", severity: .high,
                    thought: isZhUi ? "你们单方面延期，把压力全甩给我内部协调。" : "They are pushing schedule risk onto me without acknowledging the disruption.",
                    cause: isZhUi ? "日韩商务沟通强调「お詫び」（诚恳致歉）与共同担责，缺少缓冲会直接伤及信任。" : "Japanese/Korean enterprise etiquette requires explicit acknowledgment of inconvenience before stating operational details.",
                    clause: isJa ? "このたびは来週火曜日に予定しておりましたマイルストーンにつきまして、多大なるご迷惑をおかけいたしますこと、心より深くお詫び申し上げます。" : "First, please accept our sincere apologies for the inconvenience caused by adjusting next Tuesday's milestone schedule.",
                    back: isZhUi ? "关于原定下周二推进的里程碑给贵司带来的诸多不便，谨致以最诚挚的歉意。" : "We sincerely apologize for the inconvenience caused regarding next Tuesday's scheduled milestone."),
                makeObj("ea-2", title: isZhUi ? "需提供可直接用于内部禀议的书面理由" : "Missing Ringi-Ready Quality Justification", severity: .medium,
                    thought: isZhUi ? "我向上级汇报延期时，总不能只说“还要做测试”。" : "I need a concrete technical justification to circulate internally for ringi sign-off.",
                    cause: isZhUi ? "收件人需要向主管解释为何延期能降低贵司上线风险，帮他保全颜面。" : "Giving the stakeholder a risk-mitigation rationale protects their internal credibility.",
                    clause: isJa ? "本番稼働後の品質と安定性を万全に期すため、追加の負荷検証（20%増の冗長テスト）を実施させていただきたく存じます。なお、本件に伴う追加費用は一切発生いたしません。" : "This 7-day buffer allows us to complete 20% additional load-testing redundancy to safeguard your production stability, at zero extra cost to your team.",
                    back: isZhUi ? "为确保正式上线后的品质与绝对稳定，我们需要追加 20% 冗余压力测试；由此产生的全部工作量不收取任何额外费用。" : "To safeguard production stability, we are running 20% extra load-test redundancy at zero additional cost."),
                makeObj("ea-3", title: isZhUi ? "单向截止日期应改为尊重对方日程的协商" : "Replace Unilateral Deadline With Courteous Options", severity: .low,
                    thought: isZhUi ? "能不能给我两个可协调的窗口？" : "Give me two gentle scheduling options rather than a rigid demand.",
                    cause: isZhUi ? "日韩企业偏好留有协商余地的敬语请求，避免「周五前必须回复」式的命令口吻。" : "Offering two candidate windows in polite keigo preserves harmony and speeds internal alignment.",
                    clause: isJa ? "恐れ入りますが、再来週火曜日または水曜日の午前にて、貴社のご都合の良い日程をご相談いただけますと幸いです。何卒よろしくお願い申し上げます。" : "Would either Tuesday or Wednesday morning the week after next work for your team's review? We truly appreciate your understanding and support.",
                    back: isZhUi ? "冒昧请问下下周二或周三上午哪一时段更方便贵司安排验收？恳请惠予理解与协助。" : "May we ask whether Tuesday or Wednesday morning the week after next suits your team better? Thank you for your kind understanding.")
            ],
            upgradedSubject: isJa ? "【お詫びとご相談】来週マイルストーン日程のご調整につきまして" : "Sincere Apology & Consultation: Adjusting Next Week's Milestone Schedule",
            upgradedBodyTarget: isJa
                ? "田中部長\n\nいつも大変お世話になっております。\n\nこのたびは来週火曜日に予定しておりましたマイルストーンにつきまして、多大なるご迷惑をおかけいたしますこと、心より深くお詫び申し上げます。\n\n本番稼働後の品質と安定性を万全に期すため、追加の負荷検証（20%増の冗長テスト）を実施させていただきたく存じます。なお、本件に伴う追加費用は一切発生いたしません。\n\n恐れ入りますが、再来週火曜日または水曜日の午前にて、貴社のご都合の良い日程をご相談いただけますと幸いです。何卒よろしくお願い申し上げます。"
                : "Dear Tanaka-san,\n\nFirst, please accept our sincere apologies for the inconvenience caused by adjusting next Tuesday's milestone schedule.\n\nThis 7-day buffer allows us to complete 20% additional load-testing redundancy to safeguard your production stability, at zero extra cost to your team.\n\nWould either Tuesday or Wednesday morning the week after next work for your team's review? We truly appreciate your understanding and partnership.",
            upgradedBodyBackTranslation: isZhUi
                ? "田中部长：承蒙关照。关于原定下周二的交付节点需做调整一事，给贵司造成困扰谨致以诚挚歉意。为确保正式上线品质万无一失，我们希望追加 20% 冗余压测（不产生任何额外费用）。冒昧请问下下周二或周三上午哪一时间更方便贵司验收？万望海涵与支持。"
                : "Dear Tanaka-san, please accept our sincere apologies for adjusting next Tuesday's milestone. To ensure production stability, we are adding 20% extra load-test redundancy at zero extra cost. Would Tuesday or Wednesday morning the week after next work for your team?",
            isAiEnriched: false, isDemoFallback: true, latencyMs: latencyMs
        )
    }

    private static func buildDachDemo(
        score: Int, targetLang: TranslationTargetLanguage, isZhUi: Bool, latencyMs: Int
    ) -> ComposePersuasionLabReport {
        let isDe = targetLang == .de
        return ComposePersuasionLabReport(
            persona: .dachDirectBuyer, targetLanguageCode: targetLang.rawValue, readinessScore: score,
            replyLikelihood: .low,
            firstImpressionMonologue: isZhUi
                ? "“‘革命性’、‘10 倍效率’、‘魔法效果’？典型的美式营销废话。没有基准数据、没有合规说明、没有明确 Sie 商务架构，直接删掉。”"
                : "\"'Revolutionary', '10x overnight', 'magic'? Pure marketing hype. Zero benchmarks, zero GDPR specifics, zero structured clarity. Deleted.\"",
            askClarityDiagnosis: isZhUi
                ? "德语区与欧洲买方极度反感空洞形容词，需立刻替换为可验证基准数据、DSGVO/GDPR 隐私声明及精准 15 分钟技术议程。"
                : "DACH buyers distrust sales superlatives. Replace hype with verifiable benchmarks, GDPR posture, and a factual agenda.",
            objections: [
                makeObj("dach-1", title: isZhUi ? "夸大营销词汇严重削弱专业可信度" : "Sales Hyperbole Erodes Buyer Credibility", severity: .high,
                    thought: isZhUi ? "没有实测数据支撑的“10倍提升”就是吹牛。" : "Claims like '10x overnight' without methodology sound unreliable.",
                    cause: isZhUi ? "德国商务文化（Sachlichkeit）崇尚客观事实与克制表达。" : "German business culture (Sachlichkeit) prizes sober, evidence-backed statements over superlatives.",
                    clause: isDe ? "In vergleichbaren DACH-Teams mit 50–150 Postfächern reduziert Plume Mail die manuelle Triage-Zeit dokumentiert um durchschnittlich 32 % pro Woche." : "Across comparable 50–150 seat European teams, Plume Mail measurably reduces manual email triage time by an average of 32% per week.",
                    back: isZhUi ? "在 50–150 席位的欧洲同类团队实测中，Plume Mail 平均每周可减少 32% 人工分拣耗时。" : "In comparable 50–150 seat European teams, Plume Mail reduces manual triage time by 32% weekly."),
                makeObj("dach-2", title: isZhUi ? "未主动说明 DSGVO / 本地处理合规立场" : "Omitted GDPR / Local-Only Processing Fact", severity: .high,
                    thought: isZhUi ? "AI 工具会把我们德语客户邮件传到海外云端吗？" : "Does this AI route confidential customer emails outside the EU?",
                    cause: isZhUi ? "欧洲采购第一道硬门槛即 GDPR/DSGVO 与数据驻留。" : "GDPR data minimization and local-endpoint support are mandatory preconditions in DACH procurement.",
                    clause: isDe ? "Alle KI-Analysen unterstützen strikten DSGVO-konformen Betrieb inklusive lokalem Endpunkt-Modus ohne Weitergabe vertraulicher Inhalte an Drittanbieter." : "All AI workflows support strict GDPR-compliant operation, including a local-only endpoint mode with zero third-party data retention.",
                    back: isZhUi ? "所有 AI 流程均支持严格符合 GDPR 的运行机制，包括纯本地端点模式，绝不向第三方留存机密内容。" : "All AI workflows support strict GDPR operation, including local-only endpoint mode with zero third-party retention."),
                makeObj("dach-3", title: isZhUi ? "邀约缺少明确议程与时间边界" : "Meeting Request Needs Concrete Agenda", severity: .low,
                    thought: isZhUi ? "这 15 分钟到底看什么？别浪费彼此时间。" : "State the exact 3 agenda points before asking for 15 minutes.",
                    cause: isZhUi ? "德语邮件习惯先列清结构化议程再约具体时段。" : "Structured bullet agendas respect the buyer's calendar and boost acceptance.",
                    clause: isDe ? "Für ein kurzes 15-minütiges Fachgespräch (Dienstag 10:30 CET oder Donnerstag 14:00 CET) schlage ich drei Punkte vor: TCO-Vergleich, DSGVO-Architektur und Pilot-Kriterien." : "For a focused 15-minute review (Tue 10:30 CET or Thu 14:00 CET), we can cover three items: TCO breakdown, GDPR architecture, and pilot success criteria.",
                    back: isZhUi ? "拟议周二 10:30 CET 或周四 14:00 CET 进行 15 分钟精准沟通，仅聚焦三项：TCO 核算、GDPR 架构与试点验收标准。" : "Proposed 15-min review (Tue 10:30 CET or Thu 14:00 CET) covering 3 items: TCO, GDPR architecture, and pilot criteria.")
            ],
            upgradedSubject: isDe ? "Sachlicher Überblick: 32 % weniger Triage-Aufwand & DSGVO-konforme Architektur" : "Factual Brief: 32% Less Triage Overhead & GDPR-Ready Architecture",
            upgradedBodyTarget: isDe
                ? "Sehr geehrte Damen und Herren,\n\nin vergleichbaren DACH-Teams mit 50–150 Postfächern reduziert Plume Mail die manuelle Triage-Zeit dokumentiert um durchschnittlich 32 % pro Woche.\n\nAlle KI-Analysen unterstützen strikten DSGVO-konformen Betrieb inklusive lokalem Endpunkt-Modus ohne Weitergabe vertraulicher Inhalte an Drittanbieter.\n\nFür ein kurzes 15-minütiges Fachgespräch (Dienstag 10:30 CET oder Donnerstag 14:00 CET) schlage ich drei Punkte vor: TCO-Vergleich, DSGVO-Architektur und Pilot-Kriterien.\n\nMit freundlichen Grüßen"
                : "Dear Procurement Team,\n\nAcross comparable 50–150 seat European teams, Plume Mail measurably reduces manual email triage time by an average of 32% per week.\n\nAll AI workflows support strict GDPR-compliant operation, including a local-only endpoint mode with zero third-party data retention.\n\nFor a focused 15-minute review (Tue 10:30 CET or Thu 14:00 CET), we can cover three items: TCO breakdown, GDPR architecture, and pilot success criteria.",
            upgradedBodyBackTranslation: isZhUi
                ? "尊敬的采购团队：在 50–150 席位的德语区/欧洲同类团队实测中，Plume Mail 平均每周可减少 32% 人工分拣耗时；所有 AI 流程均支持严格符合 GDPR 的运行机制（包含纯本地端点模式），绝不向第三方留存机密内容；建议于周二 10:30 CET 或周四 14:00 CET 安排 15 分钟沟通聚焦 TCO、GDPR 架构及试点验收标准。"
                : "Dear Team, in comparable 50-150 seat European teams Plume Mail reduces manual triage by 32%/wk. All AI supports strict GDPR local-only mode. Suggesting Tue 10:30 CET or Thu 14:00 CET (15 min) to review TCO, GDPR architecture, and pilot criteria.",
            isAiEnriched: false, isDemoFallback: true, latencyMs: latencyMs
        )
    }

    private static func buildEngineeringDemo(
        score: Int, targetLang: TranslationTargetLanguage, isZhUi: Bool, latencyMs: Int
    ) -> ComposePersuasionLabReport {
        let isZhTarget = targetLang == .zhHans
        return ComposePersuasionLabReport(
            persona: .engineeringLead, targetLanguageCode: targetLang.rawValue, readinessScore: score,
            replyLikelihood: .medium,
            firstImpressionMonologue: isZhUi
                ? "“‘快很多而且很安全’？P99 延迟是多少、向后兼容吗、出故障能不能一键回滚？直接要我周五排期，没有技术细节我没法接。”"
                : "\"'Much faster and completely secure'? What's the P99 delta, is the schema backwards-compatible, and how do we roll back? Cannot schedule without specs.\"",
            askClarityDiagnosis: isZhUi
                ? "对技术负责人不能只谈“更快更安全”，必须给出量化 P99 指标、灰度兼容方案与零停机回滚机制。"
                : "Engineering leads reject hand-wavy claims. Include P99 latency targets, schema compatibility, and instant rollback steps.",
            objections: [
                makeObj("eng-1", title: isZhUi ? "缺少量化 P99 延迟与吞吐基线" : "Unquantified Performance & Safety Claims", severity: .high,
                    thought: isZhUi ? "快很多指 P99 从多少降到多少？" : "Give me real P99 latency numbers and auth model details.",
                    cause: isZhUi ? "研发负责人对无基准数据的性能承诺天然持怀疑态度。" : "Staff engineers evaluate proposals by concrete benchmarks and threat-model specifics.",
                    clause: isZhTarget ? "基准压测显示新版接口将 P99 响应延迟由 420ms 降至 145ms，全程采用 TLS 1.3 与短期轮换令牌鉴权。" : "Load benchmarks cut P99 latency from 420ms to 145ms under TLS 1.3 with short-lived scoped tokens.",
                    back: isZhUi ? "压测显示 P99 延迟由 420ms 降至 145ms，采用 TLS 1.3 与短期作用域令牌鉴权。" : "Benchmarks drop P99 latency from 420ms to 145ms under TLS 1.3 with scoped tokens."),
                makeObj("eng-2", title: isZhUi ? "全量切换风险过高，缺少灰度与回滚路径" : "Big-Bang Cutover Lacks Rollback Guardrail", severity: .high,
                    thought: isZhUi ? "万一线上报错怎么瞬间切回旧通道？" : "Why cut over 100% at once without a feature flag fallback?",
                    cause: isZhUi ? "生产稳定性第一原则要求任何迁移都必须可灰度、可秒级回退。" : "Production reliability demands canary rollout and instant rollback.",
                    clause: isZhTarget ? "我们提供双写兼容层与配置开关，支持 5% 灰度验证并可在 30 秒内零停机回滚至旧通道。" : "We ship a backwards-compatible adapter behind a feature flag supporting 5% canary traffic and <30s zero-downtime rollback.",
                    back: isZhUi ? "提供向后兼容适配层与特性开关，支持 5% 灰度流量并在 30 秒内零停机回滚。" : "Includes backwards-compatible flag for 5% canary and <30s zero-downtime rollback."),
                makeObj("eng-3", title: isZhUi ? "接口变更文档与对口工程师未明确" : "Missing Spec Link & Technical Owner", severity: .low,
                    thought: isZhUi ? "Swagger/OpenAPI 链接在哪？有问题找谁直接拉群？" : "Where is the OpenAPI diff and who is on-call during cutover?",
                    cause: isZhUi ? "附上规格文档与值班接口人可免去多轮来回追问。" : "Linking the spec and naming the DRI eliminates back-and-forth.",
                    clause: isZhTarget ? "迁移 Diff 文档已备妥，我方核心架构师将在灰度窗口全程联合值守；如可，请指派 1 位对接人先做 10 分钟联调核对。" : "The OpenAPI diff is ready and our staff engineer will pair live during canary; please tag one engineer for a 10-minute spec sync.",
                    back: isZhUi ? "接口变更 Diff 已备妥，我方架构师将在灰度窗口联合值守；烦请指派 1 位研发对接做 10 分钟联调。" : "OpenAPI diff is ready and our staff engineer will pair during canary; tag one engineer for a 10-min sync.")
            ],
            upgradedSubject: isZhTarget ? "【技术评估】网关接口 5% 灰度迁移方案（P99 降至 145ms · 支持 30s 回滚）" : "Tech Proposal: 5% Canary Gateway Migration (145ms P99, <30s Rollback)",
            upgradedBodyTarget: isZhTarget
                ? "你好，\n\n建议评估在下个迭代通过 5% 灰度开关验证新版邮件通道。基准压测显示新版接口将 P99 响应延迟由 420ms 降至 145ms，全程采用 TLS 1.3 与短期轮换令牌鉴权。\n\n我们提供双写向后兼容层与配置开关，无需一次性全量切换，异常时可在 30 秒内零停机回滚至旧通道。\n\n迁移 Diff 文档已备妥，我方核心架构师将在灰度窗口联合值守；如方案可行，请指定 1 位对接工程师于周五前做 10 分钟规格核对。"
                : "Hi,\n\nWe propose a 5% canary evaluation of the new mail gateway adapter next sprint. Load benchmarks cut P99 latency from 420ms to 145ms under TLS 1.3 with short-lived scoped tokens.\n\nWe ship a backwards-compatible adapter behind a feature flag—no big-bang cutover required—with <30s zero-downtime rollback to the legacy route.\n\nThe OpenAPI diff is ready and our staff engineer will pair live during canary; please tag one engineer for a 10-minute spec sync before Friday.",
            upgradedBodyBackTranslation: isZhUi
                ? "你好，建议下个迭代先以 5% 灰度开关评估新版邮件通道：压测 P99 从 420ms 降至 145ms（TLS 1.3 + 短期令牌），支持向后兼容与 30 秒内零停机回滚；接口 Diff 已备好且我方架构师联合值守，烦请指派 1 位工程师周五前做 10 分钟核对。"
                : "Hi, proposing a 5% canary of the new gateway next sprint (420ms->145ms P99, TLS 1.3, backwards-compatible flag, <30s rollback). OpenAPI diff ready with live pairing; please tag one engineer for a 10-min sync before Friday.",
            isAiEnriched: false, isDemoFallback: true, latencyMs: latencyMs
        )
    }
}
