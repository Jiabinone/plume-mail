import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift deterministic pre-send attachment package auditor, multilingual missing-reference guard,
/// filename internationalizer, `<thinking>` stream parser, FNV-1a 6-hour cache codec, fact guard,
/// and deterministic fallback cover-note synthesizer.
public enum ComposeAttachmentAiAuditorEngine: Sendable {
    private static let attachmentIntentCues: [String] = [
        "见附件", "详见附件", "附件中", "附件为", "随信附", "随邮件附", "请查收附件", "附上", "附件如下",
        "please find attached", "see attached", "attached please find", "attached below", "is attached",
        "are attached", "i've attached", "i have attached", "attachment", "attachments", "enclosed",
        "添付ファイル", "添付いたし", "添付の", "別添",
        "siehe anhang", "im anhang", "beigefügt", "anbei",
        "ci-joint", "pièce jointe", "pièces jointes", "veuillez trouver ci-joint",
        "첨부파일", "첨부된", "첨부해",
        "adjunto", "archivo adjunto", "se adjunta"
    ]

    private struct DeliverableRule: Sendable {
        let labelEn: String
        let labelZh: String
        let bodyTokens: [String]
        let filenameTokens: [String]
        let filenameExts: Set<String>
    }

    private static let deliverableRules: [DeliverableRule] = [
        DeliverableRule(
            labelEn: "invoice", labelZh: "发票/账单",
            bodyTokens: ["invoice", "invoices", "billing statement", "发票", "账单", "請求書", "rechnung", "facture"],
            filenameTokens: ["invoice", "inv", "bill", "receipt", "statement", "fapiao", "发票", "账单", "請求書", "rechnung", "facture"],
            filenameExts: ["pdf", "xlsx", "csv"]
        ),
        DeliverableRule(
            labelEn: "contract", labelZh: "合同/协议",
            bodyTokens: ["contract", "agreement", "nda", "msa", "合同", "协议", "契約書", "vertrag", "contrat"],
            filenameTokens: ["contract", "agreement", "nda", "msa", "sow", "terms", "合同", "协议", "契約", "vertrag", "contrat"],
            filenameExts: ["pdf", "docx", "doc"]
        ),
        DeliverableRule(
            labelEn: "proposal / quote", labelZh: "报价单/方案",
            bodyTokens: ["quotation", "quote", "proposal", "pricing sheet", "报价单", "报价", "方案", "見積書", "angebot", "devis"],
            filenameTokens: ["quote", "quotation", "proposal", "pricing", "offer", "rfp", "报价", "方案", "見積", "angebot", "devis"],
            filenameExts: ["pdf", "xlsx", "pptx", "docx"]
        ),
        DeliverableRule(
            labelEn: "presentation deck", labelZh: "演示文稿",
            bodyTokens: ["slide deck", "slides", "presentation", "powerpoint", "ppt", "演示文稿", "幻灯片", "プレゼン"],
            filenameTokens: ["deck", "slide", "slides", "presentation", "pitch", "keynote", "演示", "幻灯", "资料", "プレゼン"],
            filenameExts: ["pptx", "ppt", "key", "pdf"]
        ),
        DeliverableRule(
            labelEn: "spreadsheet", labelZh: "数据表格",
            bodyTokens: ["spreadsheet", "excel", "workbook", "表格", "明细表", "清单", "スプレッドシート"],
            filenameTokens: ["sheet", "table", "budget", "ledger", "summary", "data", "表格", "明细", "清单"],
            filenameExts: ["xlsx", "xls", "csv", "numbers"]
        ),
        DeliverableRule(
            labelEn: "schedule / agenda", labelZh: "日程/排期",
            bodyTokens: ["schedule", "itinerary", "agenda", "timeline", "日程", "排期", "议程", "スケジュール"],
            filenameTokens: ["schedule", "itinerary", "agenda", "timeline", "calendar", "plan", "日程", "排期", "议程"],
            filenameExts: ["ics", "pdf", "xlsx", "docx"]
        ),
    ]

    private static let internalMarkerTokens: [String] = [
        "draft", "final_final", "final2", "temp", "tmp", "copy", "internal", "wip",
        "confidential", "do_not_send", "donotsend", "v2_new", "v3_new",
        "草稿", "内部", "修改", "副本", "最终版", "定稿", "勿发", "待确认", "测试版"
    ]

    private static let confidentialTriggerTokens: [String] = [
        "confidential", "contract", "agreement", "nda", "invoice", "salary", "payroll",
        "passport", "id card", "报价", "合同", "协议", "机密", "保密", "发票", "薪资"
    ]

    private static let zhFilenameGlossary: [(String, String)] = [
        ("报价单", "Quotation"), ("报价", "Quote"), ("合同", "Contract"), ("协议", "Agreement"),
        ("方案", "Proposal"), ("发票", "Invoice"), ("清单", "Checklist"), ("明细", "Breakdown"),
        ("报告", "Report"), ("日程", "Schedule"), ("议程", "Agenda"), ("资料", "Materials"),
        ("演示", "Presentation"), ("附件", "Attachment"), ("产品", "Product"), ("项目", "Project"),
        ("客户", "Client"), ("财务", "Finance"), ("测试", "Test"), ("简介", "Overview"),
        ("最终版", ""), ("定稿", ""), ("修改", ""), ("草稿", ""), ("内部", ""), ("副本", "")
    ]

    // MARK: - Language Detection & Target Recommendation

    public static func detectDraftLanguage(subject: String, body: String, fallbackLocale: String) -> TranslationTargetLanguage {
        let combined = [subject, body].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: "\n")
        guard !combined.isEmpty else {
            return AppLanguage.from(code: fallbackLocale) == .zhHans ? .zhHans : .en
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(combined)
        if let dominant = recognizer.dominantLanguage, dominant != .undetermined {
            return TranslationTargetLanguage.from(code: dominant.rawValue)
        }
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: combined) {
            return TranslationTargetLanguage.from(code: detected)
        }
        if combined.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) || (0x3400...0x4DBF).contains($0.value) }) { return .zhHans }
        if combined.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) { return .ja }
        if combined.unicodeScalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) { return .ko }
        return .en
    }

    public static func recommendTargetLanguage(
        draftLanguage: TranslationTargetLanguage, recipientHint: String? = nil,
        suggestedTarget: TranslationTargetLanguage? = nil, uiLocale: String = "en"
    ) -> TranslationTargetLanguage {
        if let suggestedTarget { return suggestedTarget }
        if let hint = recipientHint?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !hint.isEmpty {
            if hint.hasSuffix(".jp") || hint.contains(".co.jp") { return .ja }
            if hint.hasSuffix(".kr") || hint.contains(".co.kr") { return .ko }
            if hint.hasSuffix(".de") { return .de }
            if hint.hasSuffix(".fr") { return .fr }
            if hint.hasSuffix(".es") { return .es }
            if hint.hasSuffix(".cn") || hint.contains("qq.com") || hint.contains("163.com") { return .zhHans }
        }
        if draftLanguage == .zhHans { return .en }
        if AppLanguage.from(code: uiLocale) == .zhHans && draftLanguage != .en { return .en }
        return draftLanguage
    }

    // MARK: - Deterministic Pre-Send Package Audit

    public static func auditPackage(
        attachments: [ComposeAttachment], composeSubject: String, composeBody: String,
        recipientHint: String? = nil, budgetReport: ComposeAttachmentBudgetReport,
        securityContext: ComposeAttachmentAiSecurityContext = ComposeAttachmentAiSecurityContext(),
        localeCode: String, suggestedTargetLanguage: TranslationTargetLanguage? = nil
    ) -> ComposeAttachmentAiAuditReport {
        let draftLang = detectDraftLanguage(subject: composeSubject, body: composeBody, fallbackLocale: localeCode)
        let targetLang = recommendTargetLanguage(
            draftLanguage: draftLang, recipientHint: recipientHint,
            suggestedTarget: suggestedTargetLanguage, uiLocale: localeCode
        )
        let loweredBody = "\(composeSubject)\n\(composeBody)".lowercased()
        let activeAttachments = attachments.filter { $0.error == nil }
        var findings: [ComposeAttachmentAiFinding] = []

        func l(_ key: String) -> String { ComposeAttachmentAiAuditorL10n.string(key, localeCode: localeCode) }
        func lf(_ key: String, _ args: CVarArg...) -> String {
            String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
        }

        for failed in attachments where failed.error != nil {
            findings.append(ComposeAttachmentAiFinding(
                kind: .missingReference, severity: .high, attachmentFilename: failed.filename,
                title: lf("attach_ai.find.upload_failed.title_fmt", failed.filename),
                detail: l("attach_ai.find.upload_failed.detail"), suggestedFix: l("attach_ai.find.upload_failed.fix")
            ))
        }

        let hasAttachmentCue = attachmentIntentCues.contains { loweredBody.contains($0) }
        if hasAttachmentCue && activeAttachments.isEmpty {
            findings.append(ComposeAttachmentAiFinding(
                kind: .missingReference, severity: .high,
                title: l("attach_ai.find.missing_intent.title"),
                detail: l("attach_ai.find.missing_intent.detail"), suggestedFix: l("attach_ai.find.missing_intent.fix")
            ))
        }

        if hasAttachmentCue || !activeAttachments.isEmpty {
            for rule in deliverableRules {
                guard let matchedCue = rule.bodyTokens.first(where: { containsToken(loweredBody, token: $0) }) else { continue }
                let hasMatch = activeAttachments.contains { att in
                    let lowerName = att.filename.lowercased()
                    let ext = (lowerName as NSString).pathExtension
                    return rule.filenameTokens.contains { lowerName.contains($0) }
                        || (rule.filenameExts.contains(ext) && activeAttachments.count == 1)
                }
                if !hasMatch {
                    let label = AppLanguage.from(code: localeCode) == .zhHans ? rule.labelZh : rule.labelEn
                    findings.append(ComposeAttachmentAiFinding(
                        kind: .missingReference, severity: .high,
                        title: lf("attach_ai.find.missing_deliverable.title_fmt", label),
                        detail: lf("attach_ai.find.missing_deliverable.detail_fmt", matchedCue),
                        suggestedFix: lf("attach_ai.find.missing_deliverable.fix_fmt", label)
                    ))
                }
            }
        }

        if let stated = extractStatedAttachmentCount(from: loweredBody), stated > 0, stated != activeAttachments.count {
            findings.append(ComposeAttachmentAiFinding(
                kind: .missingReference, severity: .high,
                title: lf("attach_ai.find.count_mismatch.title_fmt", Int64(stated), Int64(activeAttachments.count)),
                detail: l("attach_ai.find.count_mismatch.detail"), suggestedFix: l("attach_ai.find.count_mismatch.fix")
            ))
        }

        var stemCounts: [String: Int] = [:]
        for att in activeAttachments {
            let stem = normalizedStem(for: att.filename)
            if !stem.isEmpty { stemCounts[stem, default: 0] += 1 }
        }
        var reportedStems: Set<String> = []
        let targetIsLatin = [.en, .fr, .de, .es].contains(targetLang)
        let isSensitiveContext = confidentialTriggerTokens.contains { loweredBody.contains($0) }

        for att in activeAttachments {
            let lowerName = att.filename.lowercased()
            let cleanSuggestion = suggestInternationalFilename(for: att.filename, targetLanguage: targetLang)

            if internalMarkerTokens.contains(where: { lowerName.contains($0) }) {
                let isConf = lowerName.contains("confidential") || lowerName.contains("勿发") || lowerName.contains("内部")
                findings.append(ComposeAttachmentAiFinding(
                    kind: .internalDraftFilename, severity: isConf ? .high : .medium, attachmentFilename: att.filename,
                    title: lf("attach_ai.find.internal_name.title_fmt", att.filename),
                    detail: l("attach_ai.find.internal_name.detail"),
                    suggestedFix: lf("attach_ai.find.internal_name.fix_fmt", cleanSuggestion)
                ))
            }

            let hasNonAscii = att.filename.unicodeScalars.contains { $0.value > 127 }
            if (targetIsLatin && hasNonAscii) || att.filename.contains("  ") {
                findings.append(ComposeAttachmentAiFinding(
                    kind: .nonAsciiFilename, severity: .medium, attachmentFilename: att.filename,
                    title: lf("attach_ai.find.non_ascii.title_fmt", att.filename),
                    detail: l("attach_ai.find.non_ascii.detail"),
                    suggestedFix: lf("attach_ai.find.non_ascii.fix_fmt", cleanSuggestion)
                ))
            }

            let stem = normalizedStem(for: att.filename)
            if (stemCounts[stem] ?? 0) >= 2 && !reportedStems.contains(stem) {
                reportedStems.insert(stem)
                findings.append(ComposeAttachmentAiFinding(
                    kind: .duplicateStem, severity: .medium, attachmentFilename: att.filename,
                    title: lf("attach_ai.find.duplicate_stem.title_fmt", att.filename),
                    detail: l("attach_ai.find.duplicate_stem.detail"), suggestedFix: l("attach_ai.find.duplicate_stem.fix")
                ))
            }

            let fileRisks = budgetReport.risksByAttachmentId[att.id] ?? []
            if fileRisks.contains(.sensitiveCredential) || fileRisks.contains(.executableOrScript) {
                findings.append(ComposeAttachmentAiFinding(
                    kind: .privacyPending, severity: .high, attachmentFilename: att.filename,
                    title: lf("attach_ai.find.sensitive.title_fmt", att.filename),
                    detail: l("attach_ai.find.sensitive.detail"), suggestedFix: l("attach_ai.find.sensitive.fix")
                ))
            }
            if securityContext.uncleanedImageIds.contains(att.id) {
                findings.append(ComposeAttachmentAiFinding(
                    kind: .privacyPending, severity: .medium, attachmentFilename: att.filename,
                    title: lf("attach_ai.find.exif.title_fmt", att.filename),
                    detail: l("attach_ai.find.exif.detail"), suggestedFix: l("attach_ai.find.exif.fix")
                ))
            }
            if securityContext.unencryptedPdfIds.contains(att.id)
                && (isSensitiveContext || confidentialTriggerTokens.contains(where: { lowerName.contains($0) })) {
                findings.append(ComposeAttachmentAiFinding(
                    kind: .privacyPending, severity: .medium, attachmentFilename: att.filename,
                    title: lf("attach_ai.find.unencrypted_pdf.title_fmt", att.filename),
                    detail: l("attach_ai.find.unencrypted_pdf.detail"), suggestedFix: l("attach_ai.find.unencrypted_pdf.fix")
                ))
            } else if securityContext.unwatermarkedIds.contains(att.id) && !securityContext.watermarkedIds.contains(att.id)
                && (lowerName.contains("proposal") || lowerName.contains("quote") || lowerName.contains("方案") || lowerName.contains("报价")) {
                findings.append(ComposeAttachmentAiFinding(
                    kind: .privacyPending, severity: .info, attachmentFilename: att.filename,
                    title: lf("attach_ai.find.unwatermarked.title_fmt", att.filename),
                    detail: l("attach_ai.find.unwatermarked.detail"), suggestedFix: l("attach_ai.find.unwatermarked.fix")
                ))
            }
        }

        if budgetReport.tier == .exceeded {
            findings.append(ComposeAttachmentAiFinding(
                kind: .sizeLimitRisk, severity: .high,
                title: l("attach_ai.find.size_exceeded.title"),
                detail: l("attach_ai.find.size_exceeded.detail"), suggestedFix: l("attach_ai.find.size_exceeded.fix")
            ))
        } else if budgetReport.exceedsStrictProviderAdvisory || budgetReport.tier == .warning {
            findings.append(ComposeAttachmentAiFinding(
                kind: .sizeLimitRisk, severity: .medium,
                title: l("attach_ai.find.size_strict.title"),
                detail: l("attach_ai.find.size_strict.detail"), suggestedFix: l("attach_ai.find.size_strict.fix")
            ))
        }

        findings.sort { $0.severity != $1.severity ? $0.severity < $1.severity : $0.title < $1.title }

        let score = min(100, max(0, findings.reduce(100) { acc, item in
            acc - (item.severity == .high ? 22 : (item.severity == .medium ? 10 : 3))
        }))
        let highCount = findings.filter { $0.severity == .high }.count
        let mediumCount = findings.filter { $0.severity == .medium }.count
        let status: ComposeAttachmentAiStatus = (highCount > 0 || score < 65) ? .actionRequired
            : ((mediumCount > 0 || score < 90) ? .polishRecommended : .ready)
        let summaryText = switch status {
        case .actionRequired: lf("attach_ai.audit.summary_action_fmt", Int64(max(1, highCount)))
        case .polishRecommended: lf("attach_ai.audit.summary_polish_fmt", Int64(max(1, findings.count)))
        case .ready: l("attach_ai.audit.summary_ready")
        }

        return ComposeAttachmentAiAuditReport(
            readinessScore: score, status: status, statusBadge: status.localizedTitle(localeCode: localeCode),
            detectedDraftLanguage: draftLang.rawValue, recommendedTargetLanguage: targetLang.rawValue,
            findings: findings, summaryText: summaryText
        )
    }

    // MARK: - Filename Internationalization

    public static func suggestInternationalFilename(for original: String, targetLanguage: TranslationTargetLanguage) -> String {
        let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Attachment.bin" }
        let ns = trimmed as NSString
        let ext = ns.pathExtension
        var stem = ext.isEmpty ? trimmed : ns.deletingPathExtension

        for pattern in [
            "(?i)[_\\-\\s]*(final_final|final2|final|draft|temp|tmp|copy|internal|confidential|wip|v\\d+_new)",
            "(最终版|定稿|修改\\d*|草稿|内部|副本|勿发|待确认|测试版)"
        ] {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                stem = regex.stringByReplacingMatches(in: stem, range: NSRange(stem.startIndex..<stem.endIndex, in: stem), withTemplate: "")
            }
        }
        if [.en, .fr, .de, .es].contains(targetLanguage) {
            for (zh, en) in zhFilenameGlossary where stem.contains(zh) {
                stem = stem.replacingOccurrences(of: zh, with: en.isEmpty ? "" : "-\(en)-")
            }
            let asciiStr = String(stem.unicodeScalars.filter { $0.isASCII }.map(Character.init))
            if asciiStr.contains(where: { $0.isLetter || $0.isNumber }) { stem = asciiStr }
        }
        stem = stem.replacingOccurrences(of: " ", with: "-").replacingOccurrences(of: "_", with: "-")
        while stem.contains("--") { stem = stem.replacingOccurrences(of: "--", with: "-") }
        stem = stem.trimmingCharacters(in: CharacterSet(charactersIn: "-_. "))
        if stem.isEmpty { stem = targetLanguage == .zhHans ? "交付文件" : "Deliverable-File" }
        return ext.isEmpty ? stem : "\(stem).\(ext)"
    }

    // MARK: - `<thinking>` Stream Parser & Prompts

    public static func extractThinkingAndContent(from raw: String) -> (thinking: String?, content: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (nil, "") }
        guard let openRange = trimmed.range(of: "<thinking>", options: .caseInsensitive) else {
            return (nil, trimmed)
        }
        if let closeRange = trimmed.range(of: "</thinking>", options: .caseInsensitive, range: openRange.upperBound..<trimmed.endIndex) {
            let trace = String(trimmed[openRange.upperBound..<closeRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let content = (String(trimmed[..<openRange.lowerBound]) + "\n" + String(trimmed[closeRange.upperBound...]))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return (trace.isEmpty ? nil : trace, content)
        }
        let partial = String(trimmed[openRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let before = String(trimmed[..<openRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (partial.isEmpty ? nil : partial, before)
    }

    public static func buildStudioPrompt(
        attachments: [ComposeAttachment], composeSubject: String, composeBody: String,
        auditReport: ComposeAttachmentAiAuditReport, targetLanguage: TranslationTargetLanguage,
        tone: ComposeAttachmentAiTone, glossary: [TranslationGlossaryEntry], uiLocale: String
    ) -> String {
        let senderBackLangName = AppLanguage.from(code: uiLocale) == .zhHans ? "Simplified Chinese (简体中文)" : "English"
        let activeFiles = attachments.filter { $0.error == nil }
        let fileListText = activeFiles.enumerated().map { idx, att in
            let sug = suggestInternationalFilename(for: att.filename, targetLanguage: targetLanguage)
            return "\(idx + 1). filename=\"\(att.filename)\" size=\"\(att.formattedSize)\" suggested_clean_name=\"\(sug)\""
        }.joined(separator: "\n")
        let glossarySection = glossary.isEmpty ? "None" : glossary.prefix(20).map {
            $0.preserveOriginal ? "- Keep \"\($0.source)\" verbatim" : "- Translate \"\($0.source)\" as \"\($0.target)\""
        }.joined(separator: "\n")
        let findingsText = auditReport.findings.isEmpty ? "None"
            : auditReport.findings.prefix(6).map { "- [\($0.severity.rawValue)] \($0.title)" }.joined(separator: "\n")

        return """
        You are Plume Mail's Bilingual Attachment Package Auditor & Executive Cover-Note Architect.
        First write a concise 2-4 line audit reasoning inside <thinking>...</thinking>, then output ONLY a single valid JSON object (no markdown fences).
        REQUIREMENTS:
        1. Target language for "cover_note_target" & "file_briefs[].target_summary": \(targetLanguage.nativeName) (\(targetLanguage.rawValue)).
        2. Sender back-translation language for "cover_note_back_translation" & "file_briefs[].back_translation_summary": \(senderBackLangName).
        3. Tone: \(tone.rawValue). Reference EVERY active attachment filename verbatim and exact count (\(activeFiles.count)).
        4. Glossary rules:
        \(glossarySection)
        JSON Schema:
        {"cover_note_target":"...","cover_note_back_translation":"...","file_briefs":[{"original_filename":"...","suggested_international_filename":"...","target_summary":"...","back_translation_summary":"..."}]}
        [SUBJECT] \(composeSubject)
        [BODY EXCERPT] \(String(composeBody.prefix(1200)))
        [AUDIT FINDINGS]
        \(findingsText)
        [ATTACHMENTS (\(activeFiles.count))]
        \(fileListText)
        """
    }

    // MARK: - Resilient Response Parser & Fact Guard

    public static func parseStudioResponse(
        _ rawText: String, attachments: [ComposeAttachment], composeSubject: String, composeBody: String,
        targetLanguage: TranslationTargetLanguage, tone: ComposeAttachmentAiTone, glossaryCount: Int,
        securityContext: ComposeAttachmentAiSecurityContext, uiLocale: String
    ) -> ComposeAttachmentAiStudioResult {
        let extracted = extractThinkingAndContent(from: rawText)
        let fallback = buildFallbackResult(
            attachments: attachments, composeSubject: composeSubject, composeBody: composeBody,
            targetLanguage: targetLanguage, tone: tone, glossaryCount: glossaryCount,
            securityContext: securityContext, uiLocale: uiLocale, isDemoFallback: false
        )
        struct RawFileBrief: Decodable {
            let original_filename: String?; let suggested_international_filename: String?
            let target_summary: String?; let back_translation_summary: String?
        }
        struct RawResult: Decodable {
            let cover_note_target: String?; let cover_note_back_translation: String?; let file_briefs: [RawFileBrief]?
        }

        guard let jsonStr = extractJsonObjectString(from: extracted.content),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawResult.self, from: data) else {
            return ComposeAttachmentAiStudioResult(
                targetLanguage: fallback.targetLanguage, tone: tone,
                coverNoteTarget: fallback.coverNoteTarget, coverNoteBackTranslation: fallback.coverNoteBackTranslation,
                fileBriefs: fallback.fileBriefs, factGuard: fallback.factGuard,
                reasoningTrace: extracted.thinking ?? fallback.reasoningTrace,
                glossaryAppliedCount: glossaryCount, isDemoFallback: false, isFromCache: false
            )
        }

        let targetCover = (decoded.cover_note_target ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTargetCover = targetCover.isEmpty ? fallback.coverNoteTarget : targetCover
        let backCover = (decoded.cover_note_back_translation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let finalBackCover = backCover.isEmpty ? fallback.coverNoteBackTranslation : backCover

        let rawByFilename = Dictionary((decoded.file_briefs ?? []).compactMap { item -> (String, RawFileBrief)? in
            guard let name = item.original_filename?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty else { return nil }
            return (name.lowercased(), item)
        }, uniquingKeysWith: { first, _ in first })

        let mergedBriefs = fallback.fileBriefs.map { base -> ComposeAttachmentAiFileBrief in
            guard let item = rawByFilename[base.originalFilename.lowercased()] else { return base }
            let sug = (item.suggested_international_filename ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let tSum = (item.target_summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let bSum = (item.back_translation_summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return ComposeAttachmentAiFileBrief(
                id: base.id, originalFilename: base.originalFilename,
                suggestedInternationalFilename: sug.isEmpty ? base.suggestedInternationalFilename : sug,
                targetSummary: tSum.isEmpty ? base.targetSummary : tSum,
                backTranslationSummary: bSum.isEmpty ? base.backTranslationSummary : bSum,
                sizeDisplay: base.sizeDisplay, securityBadges: base.securityBadges
            )
        }

        let factGuard = verifyFactGuard(attachments: attachments, coverNote: finalTargetCover, fileBriefs: mergedBriefs)
        return ComposeAttachmentAiStudioResult(
            targetLanguage: targetLanguage.rawValue, tone: tone,
            coverNoteTarget: finalTargetCover, coverNoteBackTranslation: finalBackCover,
            fileBriefs: mergedBriefs, factGuard: factGuard,
            reasoningTrace: extracted.thinking ?? fallback.reasoningTrace,
            glossaryAppliedCount: glossaryCount, isDemoFallback: false, isFromCache: false
        )
    }

    public static func verifyFactGuard(
        attachments: [ComposeAttachment], coverNote: String, fileBriefs: [ComposeAttachmentAiFileBrief]
    ) -> ComposeAttachmentAiFactGuard {
        let active = attachments.filter { $0.error == nil }
        let lowerNote = coverNote.lowercased()
        let briefMap = Dictionary(fileBriefs.map { ($0.originalFilename.lowercased(), $0) }, uniquingKeysWith: { first, _ in first })
        var missing: [String] = []
        var referenced = 0
        for att in active {
            let origLower = att.filename.lowercased()
            let sugLower = briefMap[origLower]?.suggestedInternationalFilename.lowercased() ?? ""
            if lowerNote.contains(origLower) || (!sugLower.isEmpty && lowerNote.contains(sugLower)) { referenced += 1 }
            else { missing.append(att.filename) }
        }
        var unmatchedNumbers: [String] = []
        if let stated = extractStatedAttachmentCount(from: lowerNote), stated != active.count {
            unmatchedNumbers.append("\(stated) != \(active.count)")
        }
        return ComposeAttachmentAiFactGuard(
            expectedCount: active.count, referencedCount: referenced, missingFilenames: missing,
            unmatchedNumbers: unmatchedNumbers, isVerified: missing.isEmpty && unmatchedNumbers.isEmpty
        )
    }

    // MARK: - 6-Hour FNV-1a Cache & Formatting Helpers

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 { hash ^= UInt64(byte); hash = hash &* 0x00000100000001b3 }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        attachments: [ComposeAttachment], subject: String, body: String,
        targetLanguage: TranslationTargetLanguage, tone: ComposeAttachmentAiTone,
        glossaryFingerprint: String, uiLocale: String
    ) -> String {
        let filesSig = attachments.map { "\($0.filename):\($0.sizeBytes):\($0.error ?? "")" }.joined(separator: "|")
        let material = [
            AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en",
            targetLanguage.rawValue, tone.rawValue, glossaryFingerprint,
            subject, String(body.prefix(1200)), filesSig
        ].joined(separator: "\u{0000}")
        return "compose_attachment_ai_v1:\(fnv1a64Hex(material))"
    }

    public static func encodeCacheEnvelope(_ result: ComposeAttachmentAiStudioResult) -> String? {
        guard !result.isDemoFallback else { return nil }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ComposeAttachmentAiCacheEnvelope(result: result)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String, now: Date = Date()) -> ComposeAttachmentAiStudioResult? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ComposeAttachmentAiCacheEnvelope.self, from: data),
              !envelope.isExpired(now: now), !envelope.result.isDemoFallback else { return nil }
        var res = envelope.result; res.isFromCache = true; return res
    }

    public static func insertCoverNote(_ snippet: String, into body: String, signature: String? = nil) -> String {
        let trimmed = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return body }
        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: signature)
        var editable = split.editableBody
        while editable.hasSuffix("\n") { editable.removeLast() }
        let updated = editable.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? trimmed : editable + "\n\n" + trimmed
        return ComposeSignatureHelper.rejoin(editableBody: updated, trailingSignatureBlock: split.trailingSignatureBlock)
    }

    public static func formatMarkdownManifest(result: ComposeAttachmentAiStudioResult, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        var lines: [String] = [
            isZh ? "## 附件交付说明 (\(result.fileBriefs.count) 份)" : "## Attachment Deliverable Manifest (\(result.fileBriefs.count) files)",
            "", result.coverNoteTarget, "",
            isZh ? "### 命名与安全核对清单" : "### Filename & Readiness Checklist"
        ]
        for brief in result.fileBriefs {
            let renameNote = brief.hasRenameSuggestion ? " → `\(brief.suggestedInternationalFilename)`" : ""
            let secNote = brief.securityBadges.isEmpty ? "" : " [\(brief.securityBadges.joined(separator: ", "))]"
            lines.append("- [ ] `\(brief.originalFilename)` (\(brief.sizeDisplay))\(renameNote)\(secNote) — \(brief.targetSummary)")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Deterministic Offline / Demo Synthesis

    public static func buildFallbackResult(
        attachments: [ComposeAttachment], composeSubject: String, composeBody: String,
        targetLanguage: TranslationTargetLanguage, tone: ComposeAttachmentAiTone,
        glossaryCount: Int, securityContext: ComposeAttachmentAiSecurityContext,
        uiLocale: String, isDemoFallback: Bool = true
    ) -> ComposeAttachmentAiStudioResult {
        let active = attachments.filter { $0.error == nil }
        let uiLang: TranslationTargetLanguage = AppLanguage.from(code: uiLocale) == .zhHans ? .zhHans : .en
        let briefs = active.map { att in
            ComposeAttachmentAiFileBrief(
                originalFilename: att.filename,
                suggestedInternationalFilename: suggestInternationalFilename(for: att.filename, targetLanguage: targetLanguage),
                targetSummary: describeAttachmentRole(filename: att.filename, language: targetLanguage),
                backTranslationSummary: describeAttachmentRole(filename: att.filename, language: uiLang),
                sizeDisplay: att.formattedSize,
                securityBadges: securityBadges(for: att, context: securityContext, localeCode: uiLocale)
            )
        }
        let targetCover = synthesizeCoverNote(briefs: briefs, language: targetLanguage, tone: tone)
        let backCover = synthesizeCoverNote(briefs: briefs, language: uiLang, tone: tone)
        let factGuard = verifyFactGuard(attachments: attachments, coverNote: targetCover, fileBriefs: briefs)
        let trace = uiLang == .zhHans
            ? "已核对 \(active.count) 份有效附件及正文引用；主题“\(composeSubject.isEmpty ? "未命名草稿" : composeSubject)”已对齐 \(targetLanguage.nativeName)（\(tone.localizedTitle(localeCode: uiLocale))）交付清单，并生成中文回译核验。"
            : "Verified \(active.count) active attachments against draft references; aligned cover manifest in \(targetLanguage.nativeName) (\(tone.localizedTitle(localeCode: uiLocale)) tone) with sender-language back-translation."

        return ComposeAttachmentAiStudioResult(
            targetLanguage: targetLanguage.rawValue, tone: tone,
            coverNoteTarget: targetCover, coverNoteBackTranslation: backCover,
            fileBriefs: briefs, factGuard: factGuard, reasoningTrace: trace,
            glossaryAppliedCount: glossaryCount, isDemoFallback: isDemoFallback, isFromCache: false
        )
    }

    // MARK: - Private Helpers

    public static func extractJsonObjectString(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let closing = text.range(of: "```", options: .backwards) { text = String(text[..<closing.lowerBound]) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escaped = false, idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if escaped { escaped = false }
            else if ch == "\\" && inString { escaped = true }
            else if ch == "\"" { inString.toggle() }
            else if !inString {
                if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(text[start...idx]) } }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private static func containsToken(_ loweredText: String, token: String) -> Bool {
        if token.unicodeScalars.contains(where: { $0.value > 127 }) { return loweredText.contains(token) }
        return loweredText.range(of: "\\b" + NSRegularExpression.escapedPattern(for: token) + "\\b", options: .regularExpression) != nil
    }

    private static func extractStatedAttachmentCount(from loweredText: String) -> Int? {
        let patterns = [
            "(\\d+)\\s*(?:attachments?|files?|documents?)\\s*(?:attached|enclosed)",
            "(?:attached|enclosed)\\s*(?:are|the)?\\s*(\\d+)\\s*(?:files?|attachments?|documents?)",
            "(\\d+)\\s*[个份项]\\s*附件", "附件\\s*(?:共|含)?\\s*(\\d+)\\s*[个份项]"
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: loweredText, range: NSRange(loweredText.startIndex..<loweredText.endIndex, in: loweredText)),
                  match.numberOfRanges >= 2, let numRange = Range(match.range(at: 1), in: loweredText),
                  let value = Int(loweredText[numRange]), value > 0, value <= 50 else { continue }
            return value
        }
        return nil
    }

    private static func normalizedStem(for filename: String) -> String {
        (filename.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).deletingPathExtension
            .lowercased().replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
    }

    private static func securityBadges(
        for att: ComposeAttachment, context: ComposeAttachmentAiSecurityContext, localeCode: String
    ) -> [String] {
        var badges: [String] = []
        if att.error != nil { badges.append(ComposeAttachmentAiAuditorL10n.string("attach_ai.sec.upload_failed", localeCode: localeCode)) }
        if context.encryptedPdfIds.contains(att.id) { badges.append(ComposeAttachmentAiAuditorL10n.string("attach_ai.sec.encrypted_pdf", localeCode: localeCode)) }
        else if context.unencryptedPdfIds.contains(att.id) { badges.append(ComposeAttachmentAiAuditorL10n.string("attach_ai.sec.unencrypted_pdf", localeCode: localeCode)) }
        if context.watermarkedIds.contains(att.id) { badges.append(ComposeAttachmentAiAuditorL10n.string("attach_ai.sec.watermarked", localeCode: localeCode)) }
        if context.cleanedImageIds.contains(att.id) { badges.append(ComposeAttachmentAiAuditorL10n.string("attach_ai.sec.exif_cleaned", localeCode: localeCode)) }
        else if context.uncleanedImageIds.contains(att.id) { badges.append(ComposeAttachmentAiAuditorL10n.string("attach_ai.sec.exif_pending", localeCode: localeCode)) }
        return badges
    }

    private static func describeAttachmentRole(filename: String, language: TranslationTargetLanguage) -> String {
        let lower = filename.lowercased()
        let ext = (lower as NSString).pathExtension
        let role: (en: String, zh: String, ja: String, ko: String, fr: String, de: String, es: String)
        if lower.contains("contract") || lower.contains("agreement") || lower.contains("nda") || lower.contains("合同") || lower.contains("协议") {
            role = ("Contract / agreement document for review & sign-off", "合同/协议文件，供审阅与签署", "契約関連書類（ご確認・ご署名用）", "검토 및 서명용 계약 문서", "Document contractuel pour relecture et signature", "Vertragsdokument zur Prüfung und Freigabe", "Documento contractual para revisión y firma")
        } else if lower.contains("quote") || lower.contains("proposal") || lower.contains("pricing") || lower.contains("报价") || lower.contains("方案") {
            role = ("Commercial proposal & pricing schedule", "商务报价与合作方案", "お見積書およびご提案資料", "상업 제안서 및 견적 자료", "Proposition commerciale et grille tarifaire", "Kommerzielles Angebot und Preisübersicht", "Propuesta comercial y detalle de precios")
        } else if lower.contains("invoice") || lower.contains("receipt") || lower.contains("发票") {
            role = ("Billing invoice & payment reference", "发票与付款凭证", "ご請求書およびお支払い参照資料", "청구서 및 결제 참고 자료", "Facture et référence de paiement", "Rechnung und Zahlungsreferenz", "Factura y referencia de pago")
        } else if ["png", "jpg", "jpeg", "webp", "heic"].contains(ext) {
            role = ("Visual reference image", "参考图片素材", "参照用画像ファイル", "참고 이미지 자료", "Image de référence visuelle", "Visuelles Referenzbild", "Imagen de referencia visual")
        } else if ["zip", "gz", "tar"].contains(ext) {
            role = ("Compressed release assets archive", "打包交付压缩归档", "圧縮アーカイブ資料", "압축된 배포 자산 패키지", "Archive compressée des livrables", "Komprimiertes Lieferpaket-Archiv", "Archivo comprimido de entregables")
        } else if ["mov", "mp4"].contains(ext) {
            role = ("Product walkthrough video", "产品演示视频", "製品デモ動画", "제품 시연 영상", "Vidéo de démonstration produit", "Produkt-Walkthrough-Video", "Video demostrativo del producto")
        } else if ["pem", "key", "sh"].contains(ext) {
            role = ("Technical configuration / script (verify security policy)", "技术配置或脚本（请确认传输安全）", "技術設定・スクリプト（送信可否をご確認ください）", "기술 설정 또는 스크립트(보안 정책 확인 필요)", "Configuration technique / script (vérifier la sécurité)", "Technische Konfiguration / Skript (Sicherheit prüfen)", "Configuración técnica / script (verificar seguridad)")
        } else {
            role = ("Supporting deliverable document", "配套交付文档", "関連添付資料", "참고 첨부 문서", "Document d'accompagnement", "Begleitendes Lieferdokument", "Documento de respaldo")
        }
        return switch language {
        case .zhHans: role.zh; case .ja: role.ja; case .ko: role.ko
        case .fr: role.fr; case .de: role.de; case .es: role.es; case .en: role.en
        }
    }

    private static func synthesizeCoverNote(
        briefs: [ComposeAttachmentAiFileBrief], language: TranslationTargetLanguage, tone: ComposeAttachmentAiTone
    ) -> String {
        let count = briefs.count
        let intro: String; let outro: String
        switch language {
        case .zhHans:
            intro = switch tone {
            case .executive: "随信附上以下 \(count) 份核心交付文件，供审阅决策："
            case .clientFriendly: "您好，已为您整理并附上以下 \(count) 份文件，请查收："
            case .legalFormal: "兹随函附呈下列 \(count) 份正式文件，敬请核阅："
            case .concise: "附件清单（共 \(count) 份）："
            }
            outro = tone == .concise ? "" : "\n\n如任何文件打开或版本核对有疑问，请随时告知。"
        case .ja:
            intro = "以下の \(count) 点の添付ファイルをお送りいたします。ご確認のほどよろしくお願いいたします。"
            outro = "\n\nご不明な点がございましたらお気軽にお知らせください。"
        case .ko:
            intro = "아래 \(count)개의 첨부 파일을 전달드립니다. 검토 부탁드립니다."
            outro = "\n\n문의 사항이 있으시면 언제든 말씀해 주세요."
        case .fr:
            intro = "Veuillez trouver ci-joint les \(count) documents suivants pour examen :"
            outro = "\n\nN'hésitez pas à nous contacter pour toute précision."
        case .de:
            intro = "Anbei erhalten Sie die folgenden \(count) Dokumente zur Durchsicht:"
            outro = "\n\nFür Rückfragen stehen wir Ihnen gerne zur Verfügung."
        case .es:
            intro = "Adjunto encontrará los siguientes \(count) archivos para su revisión:"
            outro = "\n\nQuedamos a su disposición ante cualquier consulta."
        case .en:
            intro = switch tone {
            case .executive: "Please find the \(count) deliverables attached below for executive review:"
            case .clientFriendly: "I've attached the \(count) files below for your review:"
            case .legalFormal: "Enclosed herewith are the \(count) formal documents listed below:"
            case .concise: "Attached deliverables (\(count)):"
            }
            outro = tone == .concise ? "" : "\n\nPlease let me know if any file requires clarification or an updated format."
        }
        let lines = briefs.enumerated().map { "\($0 + 1). \($1.originalFilename) (\($1.sizeDisplay)) — \($1.targetSummary)" }
        return ([intro] + lines).joined(separator: "\n") + outro
    }
}
