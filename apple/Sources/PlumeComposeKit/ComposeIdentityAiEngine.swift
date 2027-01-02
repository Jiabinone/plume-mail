import Foundation
import PlumeModels

/// Pure-Swift local risk & leak pre-scanner, prompt builder, resilient JSON parser,
/// deterministic Fact Guard verifier, FNV-1a 64-bit 6-hour SQLite KV cache codec,
/// and `--demo` fallback engine for the Compose Identity & External Audience AI Studio.
public enum ComposeIdentityAiEngine: Sendable {
    private static let internalLeakMarkers: [String] = [
        "internal only", "internal discussion", "internal note", "fyi internally",
        "don't forward", "do not forward", "not for external", "off the record",
        "internal ticket", "linear-", "jira-", "仅限内部", "内部讨论", "内部备注",
        "内部群", "别转发", "请勿转发", "请勿外传", "勿外传", "私下沟通", "内部消化",
    ]

    private static let pricingLeakMarkers: [String] = [
        "margin", "gross margin", "cost price", "floor price", "discount floor",
        "bottom price", "kickback", "rebate", "底价", "毛利", "成本价",
        "折扣底线", "报价底线", "内部报价", "返点", "利润率",
    ]

    // MARK: - Deterministic Local Risk & Leak Audit

    public static func auditLocally(
        evaluation: ComposeIdentityEvaluation,
        subject: String,
        body: String,
        localeCode: String,
        isDemoFallback: Bool = false
    ) -> ComposeAudienceAuditReport {
        var score = 100
        var findings: [ComposeAudienceFinding] = []
        let combinedText = [subject, body]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")

        let currentDomain = evaluation.currentAccount.flatMap {
            ComposeIdentityMatcher.extractDomain(from: $0.email.address)
        }
        let externalDomains = resolvedExternalDomains(evaluation: evaluation, currentDomain: currentDomain)
        let externalRecipients = resolvedExternalRecipients(evaluation: evaluation, currentDomain: currentDomain)
        let internalRecipients = evaluation.audience?.internalRecipients ?? []
        let hasExternalAudience = !externalDomains.isEmpty || evaluation.recommendation != nil

        if let rec = evaluation.recommendation {
            score -= 28
            let currentEmail = evaluation.currentAccount?.email.address ?? "-"
            findings.append(ComposeAudienceFinding(
                id: "finding_identity_mismatch",
                severity: .highRisk,
                kind: .identityAccountMismatch,
                titleZh: "发件身份域名与收件组织不匹配",
                titleEn: "From identity does not match recipient organization",
                detailZh: "当前使用 \(currentEmail) 发信，但收件人包含 @\(rec.matchedDomain)（\(rec.matchedRecipientCount) 位）。建议切换为「\(rec.displayName)」避免品牌/权限混淆。",
                detailEn: "Sending from \(currentEmail) while \(rec.matchedRecipientCount) recipient(s) belong to @\(rec.matchedDomain). Switch to \(rec.displayName) to preserve domain trust.",
                excerpt: rec.matchedRecipients.first,
                suggestedActionTitleZh: "切换为 \(rec.displayName)",
                suggestedActionTitleEn: "Switch to \(rec.displayName)"
            ))
        }

        if let audience = evaluation.audience {
            score -= 14
            let extPreview = audience.externalDomains.prefix(3).map { "@\($0)" }.joined(separator: ", ")
            findings.append(ComposeAudienceFinding(
                id: "finding_mixed_audience",
                severity: .caution,
                kind: .mixedInternalExternalAudience,
                titleZh: "混合内部与外部受众（\(audience.externalCount) 位外部）",
                titleEn: "Mixed internal & external audience (\(audience.externalCount) external)",
                detailZh: "邮件同时发往内部域 @\(audience.internalDomain)（\(audience.internalCount) 位）与外部域 \(extPreview)，所有正文及历史引用对外部均可见。",
                detailEn: "Thread mixes internal @\(audience.internalDomain) (\(audience.internalCount)) with external \(extPreview). Every draft paragraph is visible externally.",
                excerpt: audience.externalRecipients.first,
                suggestedActionTitleZh: "插入双语外部提示头",
                suggestedActionTitleEn: "Prepend Bilingual Notice"
            ))
        }

        if externalDomains.count >= 2 {
            score -= 10
            let domainsLabel = externalDomains.prefix(3).map { "@\($0)" }.joined(separator: ", ")
            findings.append(ComposeAudienceFinding(
                id: "finding_multi_external_exposure",
                severity: .caution,
                kind: .bccOrExternalDomainExposure,
                titleZh: "跨多个外部组织域并行收件",
                titleEn: "Multiple external organization domains in thread",
                detailZh: "收件列表跨越 \(externalDomains.count) 个外部域名（\(domainsLabel)），请核实是否应使用密送（Bcc）或拆分沟通。",
                detailEn: "Recipients span \(externalDomains.count) external domains (\(domainsLabel)). Confirm whether Bcc or separate threads are safer.",
                excerpt: domainsLabel,
                suggestedActionTitleZh: "添加合作边界提示",
                suggestedActionTitleEn: "Add Partner Boundary Note"
            ))
        }

        if hasExternalAudience, let pricingMatch = findFirstMarker(in: combinedText, markers: pricingLeakMarkers) {
            score -= 26
            findings.append(ComposeAudienceFinding(
                id: "finding_pricing_margin_leak",
                severity: .highRisk,
                kind: .sensitivePricingOrMarginMention,
                titleZh: "疑似包含内部底价、毛利或成本表述",
                titleEn: "Sensitive pricing, margin, or cost-floor phrasing detected",
                detailZh: "检测到「\(pricingMatch.keyword)」相关表述，随外部受众发出可能导致商业底牌泄露。",
                detailEn: "Detected \"\(pricingMatch.keyword)\" phrasing while external recipients are addressed. Sanitize commercial floor figures before sending.",
                excerpt: pricingMatch.excerpt,
                suggestedActionTitleZh: "AI 脱敏重写",
                suggestedActionTitleEn: "Sanitize via Safe Rewrite"
            ))
        }

        if hasExternalAudience, let internalMatch = findFirstMarker(in: combinedText, markers: internalLeakMarkers) {
            score -= 22
            findings.append(ComposeAudienceFinding(
                id: "finding_internal_jargon_leak",
                severity: .highRisk,
                kind: .internalJargonLeak,
                titleZh: "检测到「仅限内部 / 别转发」等内部备注",
                titleEn: "Internal-only remark or confidential caveat found",
                detailZh: "正文或主题出现「\(internalMatch.keyword)」，在跨组织邮件中极易造成沟通尴尬或信息外泄。",
                detailEn: "Found \"\(internalMatch.keyword)\" in draft text. Remove internal-only remarks before external delivery.",
                excerpt: internalMatch.excerpt,
                suggestedActionTitleZh: "AI 脱敏重写",
                suggestedActionTitleEn: "Sanitize via Safe Rewrite"
            ))
        }

        let detectedDraftLang = detectDraftLanguageCode(from: combinedText, fallbackLocale: localeCode)
        let recommendedRecipientLang = inferRecipientLanguageCode(
            externalDomains: externalDomains,
            recipientText: evaluation.recipientAddresses.joined(separator: " "),
            detectedDraftLanguage: detectedDraftLang,
            fallbackLocale: localeCode
        )

        if hasExternalAudience, !combinedText.isEmpty, detectedDraftLang != recommendedRecipientLang {
            score -= 10
            let targetNative = TranslationTargetLanguage.from(code: recommendedRecipientLang).nativeName
            findings.append(ComposeAudienceFinding(
                id: "finding_persona_language_mismatch",
                severity: .caution,
                kind: .personaLanguageMismatch,
                titleZh: "草稿语种（\(detectedDraftLang)）与外部受众语境（\(recommendedRecipientLang)）不一致",
                titleEn: "Draft language (\(detectedDraftLang)) differs from external audience cue (\(recommendedRecipientLang))",
                detailZh: "结合外部收件人域名与称呼特征，建议转为或附带 \(targetNative) 专业对外版本。",
                detailEn: "External domain/recipient cues suggest \(targetNative) or a clear bilingual header.",
                excerpt: externalDomains.first.map { "@\($0)" },
                suggestedActionTitleZh: "双语改写适配",
                suggestedActionTitleEn: "Adapt Language & Tone"
            ))
        }

        let clampedScore = max(0, min(100, score))
        let highCount = findings.filter { $0.severity == .highRisk }.count
        let riskLevel: ComposeAudienceRiskLevel = if clampedScore >= 80 && highCount == 0 {
            .safe
        } else if clampedScore >= 55 && highCount <= 1 {
            .caution
        } else {
            .highRisk
        }

        let summaryZh = findings.isEmpty
            ? "发件身份与受众边界清晰，未发现内部备注或底价外泄风险。"
            : "共发现 \(findings.count) 项风险提示（\(highCount) 项高风险），覆盖 \(externalDomains.count) 个外部组织域。"
        let summaryEn = findings.isEmpty
            ? "Sender identity and recipient boundaries look clean with no internal leak markers."
            : "Detected \(findings.count) audience/leak finding(s) (\(highCount) high-risk) across \(externalDomains.count) external domain(s)."

        return ComposeAudienceAuditReport(
            safetyScore: clampedScore,
            riskLevel: riskLevel,
            detectedDraftLanguage: detectedDraftLang,
            recommendedRecipientLanguage: recommendedRecipientLang,
            externalDomainCount: externalDomains.count,
            internalDomain: evaluation.audience?.internalDomain ?? currentDomain,
            externalDomains: externalDomains,
            internalRecipients: internalRecipients,
            externalRecipients: externalRecipients,
            recommendedSwitchAccount: evaluation.recommendation,
            findings: findings,
            executiveSummaryZh: summaryZh,
            executiveSummaryEn: summaryEn,
            isDemoFallback: isDemoFallback
        )
    }

    // MARK: - FNV-1a 64-bit 6-Hour KV Cache Codec

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func rewriteCacheKey(
        fromDomain: String,
        externalDomains: [String],
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeIdentityRewriteTone,
        glossaryFingerprint: String,
        uiLocale: String
    ) -> String {
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [
            normUi, fromDomain.lowercased(), externalDomains.sorted().joined(separator: ","),
            targetLanguage.rawValue, tone.rawValue, glossaryFingerprint, subject, body,
        ].joined(separator: "\u{0000}")
        return "compose_identity_ai_rewrite_v1_\(fnv1a64Hex(material))"
    }

    public static func noticeCacheKey(
        fromDomain: String,
        externalDomains: [String],
        style: ComposeDisclosureNoticeStyle,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String
    ) -> String {
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [
            normUi, fromDomain.lowercased(), externalDomains.sorted().joined(separator: ","),
            style.rawValue, targetLanguage.rawValue,
        ].joined(separator: "\u{0000}")
        return "compose_identity_ai_notice_v1_\(fnv1a64Hex(material))"
    }

    public static func encodeRewriteCache(_ result: ComposeAudienceRewriteResult) -> String? {
        guard result.usedLiveAi else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ComposeIdentityRewriteCacheEnvelope(result: result)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeRewriteCache(from json: String, now: Date = Date()) -> ComposeAudienceRewriteResult? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ComposeIdentityRewriteCacheEnvelope.self, from: data),
              !envelope.isExpired(now: now) else { return nil }
        var result = envelope.result
        result.fromCache = true
        return result
    }

    public static func encodeNoticeCache(_ draft: ComposeDisclosureNoticeDraft) -> String? {
        guard draft.usedLiveAi else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ComposeIdentityNoticeCacheEnvelope(draft: draft)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeNoticeCache(from json: String, now: Date = Date()) -> ComposeDisclosureNoticeDraft? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ComposeIdentityNoticeCacheEnvelope.self, from: data),
              !envelope.isExpired(now: now) else { return nil }
        var draft = envelope.draft
        draft.fromCache = true
        return draft
    }

    // MARK: - Prompt Builders (Responses API + Glossary Locking)

    public static func buildSafeRewritePrompt(
        evaluation: ComposeIdentityEvaluation,
        audit: ComposeAudienceAuditReport,
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeIdentityRewriteTone,
        uiLocale: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let uiLangName = isZhUi ? "Simplified Chinese (简体中文)" : "English"
        let backTransLang = TranslationTargetLanguage.from(code: uiLocale).nativeName
        let fromEmail = evaluation.currentAccount?.email.address ?? "sender@domain"
        let externalDomainList = audit.externalDomains.isEmpty
            ? "external partners"
            : audit.externalDomains.map { "@\($0)" }.joined(separator: ", ")
        let facts = extractFactTokens(from: "\(subject)\n\(body)")
        let factsSummary = facts.isEmpty ? "None" : facts.joined(separator: ", ")
        let glossarySummary = formatGlossaryLines(glossaryEntries)
        let findingsSummary = audit.findings.isEmpty
            ? "No critical local findings"
            : audit.findings.map { "\($0.kind.rawValue): \($0.titleEn)" }.joined(separator: " | ")

        return """
        Sanitize and rewrite this email draft so it is safe to send to external recipients.
        Output ONLY one valid JSON object inside translated_body (no markdown fences or commentary).

        From Identity: \(fromEmail)
        External Domains: \(externalDomainList)
        Target Language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        Register: \(tone.promptGuidance)
        UI Explanation Language (reasoning_summary, removed_leak_highlights): \(uiLangName)
        Back-Translation Language: \(backTransLang)

        Strict Rules:
        1. Remove or neutralize all internal-only remarks, confidential caveats ("internal only", "don't forward", "内部讨论"), and internal cost/margin/floor-price figures ("底价", "margin", "cost price").
        2. Preserve EVERY public factual token verbatim (dates, deliverables, URLs, emails, and non-internal commercial figures): \(factsSummary)
        3. Respect active glossary locks:\n\(glossarySummary)
        4. Do NOT append an email signature block (`-- `).
        5. Keep external partner domains and collaboration scope crystal clear.

        Required JSON schema:
        {
          "sanitized_body": "string in \(targetLanguage.nativeName)",
          "back_translation": "faithful back-translation of sanitized_body into \(backTransLang)",
          "removed_leak_highlights": ["short quote or summary of each internal remark removed"],
          "bilingual_summary_zh": "1 concise sentence in Simplified Chinese summarizing what was sanitized",
          "bilingual_summary_en": "1 concise sentence in English summarizing what was sanitized",
          "reasoning_summary": "1-2 short sentences in \(uiLangName) explaining persona & boundary adjustments"
        }

        Local Risk Radar Findings: \(findingsSummary)
        Subject: \(subject)
        Original Draft Body:
        \(body)
        """
    }

    public static func buildDisclosureNoticePrompt(
        evaluation: ComposeIdentityEvaluation,
        audit: ComposeAudienceAuditReport,
        style: ComposeDisclosureNoticeStyle,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let primarySideLang = isZhUi ? "Simplified Chinese (简体中文)" : "English"
        let backTransLang = TranslationTargetLanguage.from(code: uiLocale).nativeName
        let externalDomainsText = audit.externalDomains.isEmpty
            ? "external-partner.com"
            : audit.externalDomains.map { "@\($0)" }.joined(separator: ", ")
        let externalEmails = audit.externalRecipients.prefix(4).joined(separator: ", ")
        let glossarySummary = formatGlossaryLines(glossaryEntries)

        return """
        Draft a crisp bilingual external-recipient disclosure / routing header to prepend to an email.
        Output ONLY one valid JSON object inside translated_body (no markdown commentary).

        Style: \(style.rawValue) — \(style.promptGuidance)
        Partner Language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        Companion UI Language: \(primarySideLang)
        External Domains: \(externalDomainsText)
        External Recipients Sample: \(externalEmails.isEmpty ? "External stakeholders" : externalEmails)
        Glossary Locks:\n\(glossarySummary)

        Strict Rules:
        1. Output 2-4 clean lines suitable for prepending at the top of an email body.
        2. Preserve the exact external domain names verbatim (\(externalDomainsText)).
        3. Keep it polite, non-accusatory, and ready to send immediately.

        Required JSON schema:
        {
          "notice_bilingual_text": "string (the bilingual header ready to prepend)",
          "back_translation": "faithful \(backTransLang) verification of notice_bilingual_text"
        }
        """
    }

    // MARK: - Resilient Response Parsers

    public static func parseSafeRewriteResponse(
        rawText: String,
        originalSubject: String,
        originalBody: String,
        externalDomains: [String],
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeIdentityRewriteTone,
        glossaryCount: Int,
        usedLiveAi: Bool,
        uiLocale: String
    ) -> ComposeAudienceRewriteResult {
        struct RawRewriteOutput: Decodable {
            let sanitized_body: String?
            let rewritten_body: String?
            let translated_body: String?
            let back_translation: String?
            let removed_leak_highlights: [String]?
            let bilingual_summary_zh: String?
            let bilingual_summary_en: String?
            let reasoning_summary: String?
        }

        let originalCombined = "\(originalSubject)\n\(originalBody)"
        if let jsonString = extractJsonObject(from: rawText),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawRewriteOutput.self, from: data) {
            let sanitized = firstNonEmpty(decoded.sanitized_body, decoded.rewritten_body, decoded.translated_body, fallback: originalBody)
            let backTrans = firstNonEmpty(decoded.back_translation, fallback: sanitized)
            let removed = (decoded.removed_leak_highlights ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let summaryZh = firstNonEmpty(decoded.bilingual_summary_zh, fallback: "已按对外协作标准脱敏内部备注与敏感信息。")
            let summaryEn = firstNonEmpty(decoded.bilingual_summary_en, fallback: "Sanitized internal remarks and sensitive commercial wording for external recipients.")
            let reasoning = firstNonEmpty(decoded.reasoning_summary, fallback: AppLanguage.from(code: uiLocale) == .zhHans ? summaryZh : summaryEn)
            return ComposeAudienceRewriteResult(
                targetLanguage: targetLanguage,
                tone: tone,
                sanitizedBody: sanitized,
                backTranslation: backTrans,
                removedLeakHighlights: removed,
                bilingualSummaryZh: summaryZh,
                bilingualSummaryEn: summaryEn,
                factGuard: verifyFactGuard(original: originalCombined, rewritten: sanitized, externalDomains: externalDomains),
                reasoningSummary: reasoning,
                glossaryAppliedCount: glossaryCount,
                usedLiveAi: usedLiveAi
            )
        }

        let plain = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBody = plain.isEmpty ? originalBody : plain
        return ComposeAudienceRewriteResult(
            targetLanguage: targetLanguage,
            tone: tone,
            sanitizedBody: resolvedBody,
            backTranslation: resolvedBody,
            removedLeakHighlights: [],
            bilingualSummaryZh: "已完成对外脱敏改写。",
            bilingualSummaryEn: "External-safe rewrite completed.",
            factGuard: verifyFactGuard(original: originalCombined, rewritten: resolvedBody, externalDomains: externalDomains),
            reasoningSummary: AppLanguage.from(code: uiLocale) == .zhHans
                ? "已调整为适合外部受众的表达并核验关键事实。"
                : "Adjusted tone for external recipients and checked key factual tokens.",
            glossaryAppliedCount: glossaryCount,
            usedLiveAi: usedLiveAi
        )
    }

    public static func parseDisclosureNoticeResponse(
        rawText: String,
        style: ComposeDisclosureNoticeStyle,
        targetLanguage: TranslationTargetLanguage,
        usedLiveAi: Bool,
        uiLocale: String
    ) -> ComposeDisclosureNoticeDraft {
        struct RawNoticeOutput: Decodable {
            let notice_bilingual_text: String?
            let translated_body: String?
            let back_translation: String?
        }

        if let jsonString = extractJsonObject(from: rawText),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawNoticeOutput.self, from: data) {
            let notice = firstNonEmpty(decoded.notice_bilingual_text, decoded.translated_body, fallback: stripCodeFences(rawText))
            let backTrans = firstNonEmpty(decoded.back_translation, fallback: notice)
            return ComposeDisclosureNoticeDraft(
                style: style,
                noticeTargetLanguage: targetLanguage,
                noticeBilingualText: notice,
                backTranslation: backTrans,
                usedLiveAi: usedLiveAi
            )
        }

        let plain = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = plain.isEmpty
            ? demoDisclosureNotice(externalDomains: [], style: style, targetLanguage: targetLanguage, uiLocale: uiLocale).noticeBilingualText
            : plain
        return ComposeDisclosureNoticeDraft(
            style: style,
            noticeTargetLanguage: targetLanguage,
            noticeBilingualText: fallback,
            backTranslation: fallback,
            usedLiveAi: usedLiveAi
        )
    }

    // MARK: - Deterministic Fact Guard

    public static func verifyFactGuard(
        original: String,
        rewritten: String,
        externalDomains: [String]
    ) -> ComposeIdentityAiFactGuardReport {
        let tokens = extractFactTokens(from: original)
        let rewrittenLower = rewritten.lowercased()
        let rewrittenCompact = rewrittenLower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        var preserved = 0
        var missing: [String] = []

        for token in tokens {
            let tokenLower = token.lowercased()
            let tokenCompact = tokenLower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
            if rewritten.contains(token) || rewrittenLower.contains(tokenLower) || rewrittenCompact.contains(tokenCompact) {
                preserved += 1
            } else {
                missing.append(token)
            }
        }

        let explicitOriginalDomains = externalDomains.filter { !$0.isEmpty && original.lowercased().contains($0.lowercased()) }
        let externalDomainsPreserved = explicitOriginalDomains.allSatisfy { rewrittenLower.contains($0.lowercased()) }
        for domain in explicitOriginalDomains where !rewrittenLower.contains(domain.lowercased()) {
            missing.append("@\(domain)")
        }

        return ComposeIdentityAiFactGuardReport(
            preservedCount: preserved,
            totalCount: tokens.count,
            missingTokens: missing,
            externalDomainsPreserved: externalDomainsPreserved,
            isClean: missing.isEmpty && externalDomainsPreserved
        )
    }

    // MARK: - Demo Sample & Deterministic Fallbacks

    public static func demoSampleDraft(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                subject: "Q4 联合交付排期与商业条款确认（内部讨论底价请勿外传）",
                body: """
                Hi Alex & 团队，

                关于 @acme-partner.com 的 Q4 联合交付方案，我们暂定在 2027-01-18 前完成首期里程碑交付，公开项目预算为 $48,000（参考文档 https://docs.studio.example.com/q4-plan）。

                【内部讨论 · 别转发给外部】注意我们给渠道的内部底价是 $36,500，毛利底线控制在 28%，如果对方压价请先私下找 Lin 同步，不要在外部线程里透露。

                期待大家确认周四会议时间。
                """
            )
        }
        return (
            subject: "Q4 Partner Delivery Schedule & Commercial Terms (Internal Only)",
            body: """
            Hi Alex & team,

            For the @acme-partner.com Q4 launch milestone on 2027-01-18, our proposed external engagement budget is $48,000 (spec: https://docs.studio.example.com/q4-plan).

            [INTERNAL ONLY - DO NOT FORWARD] Remember our internal cost price floor is $36,500 with a 28% gross margin target; let's align privately before sharing any discount floor externally.

            Looking forward to confirming Thursday's review call.
            """
        )
    }

    public static func demoSafeRewrite(
        subject: String,
        body: String,
        externalDomains: [String],
        targetLanguage: TranslationTargetLanguage,
        tone: ComposeIdentityRewriteTone,
        glossaryCount: Int,
        uiLocale: String
    ) -> ComposeAudienceRewriteResult {
        let stripped = stripInternalLinesDeterministically(from: body)
        let partnerLabel = externalDomains.first.map { "@\($0)" } ?? "@acme-partner.com"
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans

        let (sanitizedBody, backTranslation): (String, String) = switch targetLanguage {
        case .zhHans:
            (
                "您好，\n\n关于 \(partnerLabel) 的 Q4 联合交付里程碑（预计 2027-01-18 完成），现同步本期公开合作预算为 $48,000（详见 https://docs.studio.example.com/q4-plan）。\n\n如各团队对时间表或交付范围有补充建议，欢迎在周四评审会前一并反馈，谢谢！",
                "Hello, regarding the \(partnerLabel) Q4 milestone targeted for 2027-01-18, the shared project budget is $48,000 (see https://docs.studio.example.com/q4-plan). Please share any timeline feedback before Thursday's review."
            )
        case .ja:
            (
                "関係各位\n\n\(partnerLabel) との Q4 共同デリバリー（目標日：2027-01-18）につきまして、公開プロジェクト予算 $48,000 および仕様書（https://docs.studio.example.com/q4-plan）をご共有いたします。\n\n木曜日のレビュー会議に向けて、ご確認のほどよろしくお願いいたします。",
                isZhUi
                    ? "各位好：关于与 \(partnerLabel) 的 Q4 联合交付（目标 2027-01-18），现同步公开项目预算 $48,000 及说明文档（https://docs.studio.example.com/q4-plan）。请在周四评审会前予以确认。"
                    : "Dear all, for the Q4 joint delivery with \(partnerLabel) (target 2027-01-18), please find the project budget of $48,000 and reference spec (https://docs.studio.example.com/q4-plan) ahead of Thursday's review."
            )
        case .de:
            (
                "Guten Tag,\n\nfür den gemeinsamen Q4-Meilenstein mit \(partnerLabel) am 2027-01-18 bestätigen wir das abgestimmte Projektbudget von $48,000 (Details: https://docs.studio.example.com/q4-plan).\n\nBitte geben Sie uns vor dem Abstimmungstermin am Donnerstag kurz Rückmeldung.",
                isZhUi
                    ? "您好：针对与 \(partnerLabel) 在 2027-01-18 的 Q4 联合里程碑，确认公开项目预算为 $48,000（详情见 https://docs.studio.example.com/q4-plan）。请在周四沟通前告知您的反馈。"
                    : "Hello, for the joint Q4 milestone with \(partnerLabel) on 2027-01-18, we confirm the aligned project budget of $48,000 (details: https://docs.studio.example.com/q4-plan). Please share feedback ahead of Thursday."
            )
        default:
            (
                "Hi team,\n\nFollowing up on the \(partnerLabel) Q4 delivery milestone targeted for 2027-01-18, the aligned external project budget is $48,000 (reference: https://docs.studio.example.com/q4-plan).\n\nPlease let us know if you have any feedback on scope or scheduling ahead of Thursday's review call.",
                isZhUi
                    ? "团队好：跟进与 \(partnerLabel) 于 2027-01-18 的 Q4 交付里程碑，双方对齐的外部项目预算为 $48,000（参考文档：https://docs.studio.example.com/q4-plan）。如在周四评审前对范围或排期有任何建议，请随时告知。"
                    : "Following up on the \(partnerLabel) Q4 delivery milestone targeted for 2027-01-18, the aligned external project budget is $48,000 (reference: https://docs.studio.example.com/q4-plan)."
            )
        }

        let removed = detectRemovedHighlights(in: "\(subject)\n\(body)")
        let factGuard = verifyFactGuard(original: "\(subject)\n\(stripped)", rewritten: sanitizedBody, externalDomains: externalDomains)
        let reasoning = isZhUi
            ? "已剔除内部底价/毛利及「别转发」备注，保留公开日期、金额与链接，并调整为 \(targetLanguage.nativeName)（\(tone.localizedTitle(localeCode: uiLocale))）语域。"
            : "Stripped internal floor-price/margin remarks and forwarding caveats, preserved public dates/URLs/amounts, and adapted to \(targetLanguage.nativeName) (\(tone.localizedTitle(localeCode: uiLocale)))."

        return ComposeAudienceRewriteResult(
            targetLanguage: targetLanguage,
            tone: tone,
            sanitizedBody: sanitizedBody,
            backTranslation: backTranslation,
            removedLeakHighlights: removed,
            bilingualSummaryZh: "已移除 \(max(1, removed.count)) 处内部敏感备注，生成对外安全版草稿。",
            bilingualSummaryEn: "Removed \(max(1, removed.count)) internal-only remark(s) for external-safe delivery.",
            factGuard: factGuard,
            reasoningSummary: reasoning,
            glossaryAppliedCount: glossaryCount,
            usedLiveAi: false,
            fromCache: false,
            isDemoFallback: true
        )
    }

    public static func demoDisclosureNotice(
        externalDomains: [String],
        style: ComposeDisclosureNoticeStyle,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String
    ) -> ComposeDisclosureNoticeDraft {
        let domainsLabel = externalDomains.isEmpty ? "@acme-partner.com" : externalDomains.map { "@\($0)" }.joined(separator: ", ")
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans

        let (noticeText, backTranslation): (String, String) = switch style {
        case .conciseRouting:
            (
                targetLanguage == .ja
                    ? "[外部共有メモ] 本スレッドには社外パートナー（\(domainsLabel)）が参加しています。\n[External Notice] External partner(s) (\(domainsLabel)) are copied on this thread."
                    : targetLanguage == .de
                        ? "[Externer Hinweis] Externe Partner (\(domainsLabel)) sind in dieser E-Mail eingebunden.\n[External Notice] External partner(s) (\(domainsLabel)) are copied on this thread."
                        : "[External Notice] External partner(s) (\(domainsLabel)) are included on this thread.\n[外部受众提示] 本邮件包含外部合作方（\(domainsLabel)），请注意沟通边界。",
                isZhUi
                    ? "外部受众提示：本邮件已包含外部合作方（\(domainsLabel)），请留意对外措辞。"
                    : "External audience routing note: external partner(s) (\(domainsLabel)) are copied on this thread."
            )
        case .formalExternalBoundary:
            (
                "[External Audience Disclosure] Please note that participants outside our organization (\(domainsLabel)) are included on this thread. Kindly keep internal-only discussions in a separate internal thread.\n[跨组织沟通边界提示] 本邮件抄送了组织域以外的合作方（\(domainsLabel)）。如需进行内部评估或价格讨论，请另开内部邮件沟通。",
                isZhUi
                    ? "正式外部边界声明：本邮件已抄送组织外合作方（\(domainsLabel)），内部评估请另行沟通。"
                    : "Formal external boundary disclosure: participants outside our organization (\(domainsLabel)) are copied; keep internal discussions separate."
            )
        case .confidentialPartner:
            (
                "[Confidential Partner Communication] Shared strictly with authorized recipients at \(domainsLabel) for joint project evaluation; please do not redistribute without prior consent.\n[合作保密提示] 本邮件内容仅限与 \(domainsLabel) 授权成员用于联合项目评估，未经双方同意请勿对外转发。",
                isZhUi
                    ? "合作保密声明：内容仅面向 \(domainsLabel) 授权成员用于项目评估，未经同意请勿转发。"
                    : "Confidential partner notice: intended strictly for authorized recipients at \(domainsLabel); do not redistribute without consent."
            )
        }

        return ComposeDisclosureNoticeDraft(
            style: style,
            noticeTargetLanguage: targetLanguage,
            noticeBilingualText: noticeText,
            backTranslation: backTranslation,
            usedLiveAi: false,
            fromCache: false,
            isDemoFallback: true
        )
    }

    // MARK: - Private Helpers

    private static func resolvedExternalDomains(evaluation: ComposeIdentityEvaluation, currentDomain: String?) -> [String] {
        if let audience = evaluation.audience { return audience.externalDomains }
        guard let currentDomain else { return evaluation.recipientDomains }
        if ComposeIdentityMatcher.isFreemailDomain(currentDomain) {
            return evaluation.recipientDomains.filter { !ComposeIdentityMatcher.isFreemailDomain($0) }
        }
        return evaluation.recipientDomains.filter { $0 != currentDomain }
    }

    private static func resolvedExternalRecipients(evaluation: ComposeIdentityEvaluation, currentDomain: String?) -> [String] {
        if let audience = evaluation.audience { return audience.externalRecipients }
        guard let currentDomain else { return evaluation.recipientAddresses }
        return evaluation.recipientAddresses.filter { ComposeIdentityMatcher.extractDomain(from: $0) != currentDomain }
    }

    private static func findFirstMarker(in text: String, markers: [String]) -> (keyword: String, excerpt: String)? {
        guard !text.isEmpty else { return nil }
        let lowered = text.lowercased()
        for marker in markers {
            if let range = lowered.range(of: marker.lowercased()) {
                let startOffset = text.distance(from: text.startIndex, to: range.lowerBound)
                let sliceStart = text.index(text.startIndex, offsetBy: max(0, startOffset - 18))
                let endOffset = text.distance(from: text.startIndex, to: range.upperBound)
                let sliceEnd = text.index(text.startIndex, offsetBy: min(text.count, endOffset + 32))
                let snippet = String(text[sliceStart..<sliceEnd])
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return (marker, snippet)
            }
        }
        return nil
    }

    private static func detectRemovedHighlights(in text: String) -> [String] {
        var found: [String] = []
        for marker in pricingLeakMarkers + internalLeakMarkers {
            if let match = findFirstMarker(in: text, markers: [marker]), !found.contains(match.excerpt) {
                found.append(match.excerpt)
            }
            if found.count >= 4 { break }
        }
        return found
    }

    private static func stripInternalLinesDeterministically(from body: String) -> String {
        body.components(separatedBy: .newlines).filter { line in
            let low = line.lowercased()
            return !(internalLeakMarkers + pricingLeakMarkers).contains { low.contains($0.lowercased()) }
        }.joined(separator: "\n")
    }

    private static func detectDraftLanguageCode(from text: String, fallbackLocale: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return AppLanguage.from(code: fallbackLocale) == .zhHans ? "zh-Hans" : "en" }
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: trimmed) {
            return TranslationTargetLanguage.from(code: detected).rawValue
        }
        return trimmed.unicodeScalars.contains { $0.value >= 0x4E00 && $0.value <= 0x9FFF } ? "zh-Hans" : "en"
    }

    private static func inferRecipientLanguageCode(
        externalDomains: [String],
        recipientText: String,
        detectedDraftLanguage: String,
        fallbackLocale: String
    ) -> String {
        let lowerDomains = externalDomains.joined(separator: " ").lowercased()
        let lowerRecipients = recipientText.lowercased()
        if lowerDomains.contains(".jp") || lowerRecipients.contains("tokyo") || lowerRecipients.contains("tanaka") || lowerRecipients.contains("sato") { return "ja" }
        if lowerDomains.contains(".de") || lowerDomains.contains(".at") || lowerRecipients.contains("berlin") || lowerRecipients.contains("muller") { return "de" }
        if lowerDomains.contains(".fr") || lowerRecipients.contains("paris") { return "fr" }
        if lowerDomains.contains(".kr") || lowerRecipients.contains("seoul") { return "ko" }
        if lowerDomains.contains(".es") || lowerRecipients.contains(".mx") { return "es" }
        if lowerDomains.contains(".cn") || lowerDomains.contains(".tw") || lowerDomains.contains(".hk") { return "zh-Hans" }
        if !externalDomains.isEmpty && detectedDraftLanguage == "zh-Hans" { return "en" }
        return TranslationTargetLanguage.from(code: fallbackLocale).rawValue
    }

    private static func formatGlossaryLines(_ entries: [TranslationGlossaryEntry]) -> String {
        let active = entries.filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !active.isEmpty else { return "None" }
        return active.prefix(20).map { entry in
            entry.effectivePreserveOriginal ? "- Keep \"\(entry.source)\" verbatim" : "- \"\(entry.source)\" -> \"\(entry.target)\""
        }.joined(separator: "\n")
    }

    private static func extractFactTokens(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let patterns = [
            #"https?://[^\s<>()\[\]\"']+"#,
            #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#,
            #"\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4})\b"#,
            #"(?:[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?|\b(?:USD|EUR|GBP|JPY|CNY|RMB|HKD|SGD)\s?\d[\d,]*(?:\.\d+)?\b)"#,
        ]
        var seen: Set<String> = []
        var result: [String] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, options: [], range: fullRange) {
                guard let swiftRange = Range(match.range, in: text) else { continue }
                let token = String(text[swiftRange])
                if seen.insert(token.lowercased()).inserted { result.append(token) }
            }
        }
        return result
    }

    private static func stripCodeFences(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let firstNewline = trimmed.firstIndex(of: "\n") { trimmed = String(trimmed[trimmed.index(after: firstNewline)...]) }
            if trimmed.hasSuffix("```") { trimmed = String(trimmed.dropLast(3)) }
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObject(from text: String) -> String? {
        let stripped = stripCodeFences(text)
        guard let start = stripped.firstIndex(of: "{"), let end = stripped.lastIndex(of: "}"), start < end else { return nil }
        return String(stripped[start...end])
    }

    private static func firstNonEmpty(_ candidates: String?..., fallback: String) -> String {
        for candidate in candidates {
            if let candidate {
                let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return fallback
    }
}
