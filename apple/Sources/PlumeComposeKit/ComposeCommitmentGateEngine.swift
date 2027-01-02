import Foundation
import NaturalLanguage
import PlumeModels

/// Deterministic pre-send commitment & commercial risk scanner, safe-conditioning rewriter,
/// AI audit prompt/parser, and `--demo` fixtures for Compose.
package enum ComposeCommitmentGateEngine: Sendable {
    private struct DeterministicRule {
        let id: String
        let category: CommitmentRiskCategory
        let severity: CommitmentRiskSeverity
        let pattern: String
        let isWordBounded: Bool
        let requiresMissingTimezone: Bool
        let enTitle: String
        let zhTitle: String
        let enRationale: String
        let zhRationale: String
        let saferReplacement: String
        let enBackTranslation: String
        let zhBackTranslation: String
    }

    private static let rules: [DeterministicRule] = [
        .init(
            id: "guarantee-uptime-or-result", category: .liabilityWarranty, severity: .high,
            pattern: "100% uptime", isWordBounded: false, requiresMissingTimezone: false,
            enTitle: "Absolute 100% Uptime Warranty", zhTitle: "绝对 100% 可用性担保",
            enRationale: "Promising '100% uptime' creates uncapped SLA breach liability for even a 1-second outage.",
            zhRationale: "承诺「100% uptime」属于无上限可用性担保，任何短暂维护或抖动都可能构成违约。",
            saferReplacement: "target 99.95% monthly uptime per our standard SLA",
            enBackTranslation: "Target 99.95% monthly uptime in accordance with our standard SLA.",
            zhBackTranslation: "按我方标准 SLA 目标提供 99.95% 月度可用性（非绝对无故障担保）。"
        ),
        .init(
            id: "guarantee-phrase", category: .liabilityWarranty, severity: .high,
            pattern: "we guarantee", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Unqualified 'We Guarantee' Promise", zhTitle: "无前置条件的绝对保证（we guarantee）",
            enRationale: "'We guarantee' can be construed as an express legal warranty rather than a good-faith estimate.",
            zhRationale: "英文商业语境中「we guarantee」易被认定为明示法律担保，建议改为基于合理努力的目标表述。",
            saferReplacement: "we will use commercially reasonable efforts to ensure",
            enBackTranslation: "We will make commercially reasonable efforts to ensure this outcome.",
            zhBackTranslation: "我方将尽商业合理努力推进确保达成该目标。"
        ),
        .init(
            id: "unconditional-wording", category: .liabilityWarranty, severity: .high,
            pattern: "unconditionally", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Unconditional Liability Exposure", zhTitle: "无条件承担义务（unconditionally）",
            enRationale: "Removing all preconditions strips away force majeure, customer-dependency, and scope safeguards.",
            zhRationale: "「unconditionally」会放弃不可抗力、客户配合前提与合同前置约束。",
            saferReplacement: "subject to the conditions in our signed agreement",
            enBackTranslation: "Subject to the agreed terms and conditions in the signed contract.",
            zhBackTranslation: "在双方签署协议约定条件的前提下执行。"
        ),
        .init(
            id: "indemnify-wording", category: .liabilityWarranty, severity: .high,
            pattern: "indemnify", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Broad Indemnification Commitment", zhTitle: "宽泛赔偿/兜底承诺（indemnify）",
            enRationale: "Open-ended indemnity in email without a liability cap should be deferred to formal legal counsel.",
            zhRationale: "邮件中未经法务审核直接提及「indemnify」可能导致无上限赔偿责任。",
            saferReplacement: "address remedies within the liability cap set in our master agreement",
            enBackTranslation: "Handle remedies strictly within the agreed liability cap in the master agreement.",
            zhBackTranslation: "在主协议约定的责任上限范围内协商处理救济措施。"
        ),
        .init(
            id: "binding-wording", category: .liabilityWarranty, severity: .medium,
            pattern: "binding", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Premature 'Binding' Offer Language", zhTitle: "过早赋予邮件「法律约束力」（binding）",
            enRationale: "Calling an email quote 'binding' may form an enforceable contract before formal MSA execution.",
            zhRationale: "在正式合同签署前使用「binding」可能使报价邮件产生法律约束力。",
            saferReplacement: "indicative and non-binding until formal written execution",
            enBackTranslation: "Indicative and non-binding prior to formal written contract execution.",
            zhBackTranslation: "在正式书面合同签署前仅供参考，不构成约束性要约。"
        ),
        .init(
            id: "zh-guarantee-promise", category: .liabilityWarranty, severity: .high,
            pattern: "无条件保证", isWordBounded: false, requiresMissingTimezone: false,
            enTitle: "Unconditional Chinese Guarantee", zhTitle: "「无条件保证」刚性法律担保",
            enRationale: "'无条件保证' creates strict absolute liability without contractual preconditions.",
            zhRationale: "「无条件保证」属于极强单方刚性承诺，极易被视为放弃抗辩权与责任上限。",
            saferReplacement: "在双方书面确认范围与前提下尽合理努力保障",
            enBackTranslation: "Make reasonable efforts to safeguard within mutually confirmed scope and preconditions.",
            zhBackTranslation: "在双方书面确认范围与前提下尽合理努力保障。"
        ),
        .init(
            id: "free-of-charge", category: .pricingScope, severity: .high,
            pattern: "free of charge", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Uncapped 'Free of Charge' Scope", zhTitle: "无范围上限的「免费」（free of charge）",
            enRationale: "Promising work 'free of charge' without defining scope or hours invites open-ended scope creep.",
            zhRationale: "未限定工时与适用阶段的「free of charge」容易导致后续需求无限蔓延。",
            saferReplacement: "included at no additional fee for the initial Phase 1 scope (up to 4 hours)",
            enBackTranslation: "Included without extra charge strictly for Phase 1 onboarding up to 4 hours.",
            zhBackTranslation: "仅针对一期约定范围（上限 4 小时）免收额外费用，超出部分另行报价。"
        ),
        .init(
            id: "all-inclusive", category: .pricingScope, severity: .medium,
            pattern: "all-inclusive", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Ambiguous 'All-Inclusive' Pricing", zhTitle: "边界模糊的「全包价」（all-inclusive）",
            enRationale: "'All-inclusive' leaves taxes, travel, third-party licenses, and out-of-scope requests unprotected.",
            zhRationale: "「all-inclusive」未明确是否含税、第三方许可或变更费用，极易引发结算争议。",
            saferReplacement: "covering the items listed in Section 1 (excluding applicable taxes and out-of-scope requests)",
            enBackTranslation: "Covers Section 1 deliverables only; excludes taxes and out-of-scope changes.",
            zhBackTranslation: "仅包含第 1 节所列交付项（不含适用税费及范围外定制需求）。"
        ),
        .init(
            id: "fixed-forever", category: .pricingScope, severity: .medium,
            pattern: "fixed forever", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Perpetual Price Lock ('Fixed Forever')", zhTitle: "永久锁价承诺（fixed forever）",
            enRationale: "Locking pricing indefinitely removes renewal adjustment rights against inflation or cost shifts.",
            zhRationale: "永久锁价会丧失续约调价权，建议限定在首个合同周期内有效。",
            saferReplacement: "locked for the initial 12-month term, subject to standard renewal review",
            enBackTranslation: "Fixed for the initial 12-month term and subject to renewal review thereafter.",
            zhBackTranslation: "价格在首个 12 个月合同期内固定，续约周期按届时标准复核。"
        ),
        .init(
            id: "zh-all-inclusive", category: .pricingScope, severity: .medium,
            pattern: "免费全包", isWordBounded: false, requiresMissingTimezone: false,
            enTitle: "Uncapped Free All-Inclusive Scope", zhTitle: "「免费全包」无边界承诺",
            enRationale: "'免费全包' exposes your team to unlimited unpaid customization and tax/expense absorption.",
            zhRationale: "「免费全包」未剥离税费与二期定制需求，极易被客户理解为所有衍生工作均免费。",
            saferReplacement: "首期标准清单内免费支持（不含税费及范围外定制开发）",
            enBackTranslation: "Supported free within the Phase 1 standard checklist (excluding taxes and custom dev).",
            zhBackTranslation: "首期标准清单内免费支持（不含税费及范围外定制开发）。"
        ),
        .init(
            id: "deadline-by-friday", category: .deadlineTimezone, severity: .medium,
            pattern: "by friday", isWordBounded: true, requiresMissingTimezone: true,
            enTitle: "Timezone-less Deadline ('by Friday')", zhTitle: "缺少时区与前提的「周五前」（by Friday）",
            enRationale: "Cross-border recipients may assume a different local timezone or treat Friday as a hard penalty date.",
            zhRationale: "跨境邮件中「by Friday」缺少具体时区（如 UTC/PST/CST）与前提条件，易引发交付误解。",
            saferReplacement: "by Friday at 17:00 UTC (subject to timely receipt of required inputs)",
            enBackTranslation: "Targeting Friday 17:00 UTC, contingent on receiving required prerequisites on time.",
            zhBackTranslation: "预计于周五 17:00 UTC 前交付（前提为所需资料按时到位）。"
        ),
        .init(
            id: "deadline-by-eod", category: .deadlineTimezone, severity: .medium,
            pattern: "by eod", isWordBounded: true, requiresMissingTimezone: true,
            enTitle: "Ambiguous 'by EOD' Without Timezone", zhTitle: "无时区定义的「今日下班前」（by EOD）",
            enRationale: "EOD differs by 8–16 hours across US, EU, and APAC offices.",
            zhRationale: "跨国团队之间 EOD 相差可达 8–16 小时，且未写明是否以审批到位为前提。",
            saferReplacement: "by 18:00 UTC today (pending final stakeholder review)",
            enBackTranslation: "Targeting 18:00 UTC today, pending final internal sign-off.",
            zhBackTranslation: "预计今日 18:00 UTC 前完成（待内部最终复核确认）。"
        ),
        .init(
            id: "deadline-24h", category: .deadlineTimezone, severity: .medium,
            pattern: "within 24 hours", isWordBounded: true, requiresMissingTimezone: true,
            enTitle: "Hard 24-Hour Turnaround Promise", zhTitle: "24 小时刚性交付承诺（within 24 hours）",
            enRationale: "Calendar '24 hours' includes weekends and holidays unless framed as business hours.",
            zhRationale: "「within 24 hours」包含周末与跨区非工作时间，建议改为工作日时限或预估窗口。",
            saferReplacement: "within 1–2 business days (UTC business hours) upon confirmation",
            enBackTranslation: "Targeted within 1–2 business days (UTC business hours) after confirmation.",
            zhBackTranslation: "确认后预计在 1–2 个工作日（UTC 工作时段）内反馈。"
        ),
        .init(
            id: "zh-deadline-friday", category: .deadlineTimezone, severity: .medium,
            pattern: "本周五前", isWordBounded: false, requiresMissingTimezone: true,
            enTitle: "Timezone-less Friday Deadline", zhTitle: "「本周五前」缺少时区与前置条件",
            enRationale: "Lacks explicit timezone (e.g., UTC+8) and dependency caveats for cross-border teams.",
            zhRationale: "跨境沟通写「本周五前」容易与海外对方时差错位，且建议注明“以双方材料齐全为前提”。",
            saferReplacement: "本周五 18:00 (UTC+8) 前（以所需前置材料按时确认为前提）",
            enBackTranslation: "Before Friday 18:00 (UTC+8), subject to timely prerequisite confirmation.",
            zhBackTranslation: "本周五 18:00 (UTC+8) 前（以所需前置材料按时确认为前提）。"
        ),
        .init(
            id: "authority-final-approval", category: .authorityApproval, severity: .high,
            pattern: "approved as final", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Unilateral Final Sign-Off Claim", zhTitle: "越权/单方最终拍板措辞（approved as final）",
            enRationale: "Asserting 'approved as final' bypasses internal legal/finance sign-off gates.",
            zhRationale: "未经法务或财务审批即声明「approved as final」存在越权承诺风险。",
            saferReplacement: "tentatively aligned, subject to final internal legal and finance sign-off",
            enBackTranslation: "Provisionally aligned, pending final internal legal and finance approval.",
            zhBackTranslation: "目前初步达成意向，最终以我方法务及财务书面批准为准。"
        ),
        .init(
            id: "authority-waive-claims", category: .authorityApproval, severity: .high,
            pattern: "waive all claims", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Unilateral Waiver of Legal Claims", zhTitle: "单方放弃索赔权（waive all claims）",
            enRationale: "Waiving legal claims in email can permanently forfeit contractual remedies.",
            zhRationale: "在邮件中直接写「waive all claims」可能构成具有法律效力的权利放弃。",
            saferReplacement: "discuss potential resolution options subject to formal written settlement",
            enBackTranslation: "Explore resolution options subject to a formal written settlement agreement.",
            zhBackTranslation: "在正式书面和解协议签署前，先行协商可行的解决方案。"
        ),
        .init(
            id: "authority-exclusive-rights", category: .authorityApproval, severity: .medium,
            pattern: "exclusive rights", isWordBounded: true, requiresMissingTimezone: false,
            enTitle: "Unqualified Exclusivity Grant", zhTitle: "未经审批的独家授权（exclusive rights）",
            enRationale: "Granting exclusivity in email without territory, term, and minimum-commit conditions restricts future deals.",
            zhRationale: "在未明确地域、期限与保底承诺前给出「exclusive rights」会锁死后续商业合作。",
            saferReplacement: "non-exclusive rights (with any exclusivity subject to separate written agreement)",
            enBackTranslation: "Non-exclusive rights; any exclusivity requires a separate signed agreement.",
            zhBackTranslation: "原则上为非独家授权（如需独家条款须另行书面协商约定）。"
        ),
        .init(
            id: "zh-authority-final", category: .authorityApproval, severity: .high,
            pattern: "最终确认生效", isWordBounded: false, requiresMissingTimezone: false,
            enTitle: "Unauthorized Final Effective Sign-Off", zhTitle: "未经会签的「最终确认生效」",
            enRationale: "Declaring immediate final effect skips legal/finance authorization.",
            zhRationale: "直接写「最终确认生效」容易绕过内部法务与财务审批流程。",
            saferReplacement: "待双方正式签署书面协议及内部审批通过后生效",
            enBackTranslation: "Effective upon formal written contract execution and internal approval.",
            zhBackTranslation: "待双方正式签署书面协议及内部审批通过后生效。"
        ),
    ]

    // MARK: - Quoted Reply & Signature Stripping

    /// Strips quoted reply chains (`> ...`, `On ... wrote:`, `-----Original Message-----`) and
    /// standard `-- ` signature footers so only the user's fresh authored draft text is audited.
    package static func stripQuotedAndSignature(_ body: String) -> String {
        let normalized = body
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let withoutSignature = ComposeSignatureHelper.splitBodyAndSignature(normalized, signature: nil).editableBody
        let lines = withoutSignature.components(separatedBy: "\n")

        var keptLines: [String] = []
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "--" || trimmed == "-- " || isReplyChainHeader(trimmed) {
                break
            }
            if trimmed.hasPrefix(">") { continue }
            keptLines.append(line)
        }
        return keptLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isReplyChainHeader(_ trimmedLine: String) -> Bool {
        let lower = trimmedLine.lowercased()
        if lower.hasPrefix("-----original message-----")
            || lower.hasPrefix("-----原始邮件-----")
            || lower.hasPrefix("________________________________")
        {
            return true
        }
        if lower.hasPrefix("on ") && (lower.hasSuffix("wrote:") || lower.hasSuffix("wrote：")) {
            return true
        }
        return trimmedLine.hasPrefix("在 ") && (trimmedLine.hasSuffix("写道：") || trimmedLine.hasSuffix("写道:"))
    }

    // MARK: - Deterministic Local Commitment Scan

    package static func localScan(
        subject: String,
        body: String,
        suggestedLanguage: TranslationTargetLanguage?,
        localeCode: String
    ) -> ComposeCommitmentGateReport {
        let cleanBody = stripQuotedAndSignature(body)
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let draftLangCode = inferDraftLanguageCode(
            subject: subject,
            cleanBody: cleanBody,
            suggestedLanguage: suggestedLanguage,
            fallbackLocale: localeCode
        )

        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = cleanBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSubject.isEmpty || !trimmedBody.isEmpty else {
            return ComposeCommitmentGateReport(
                riskScore: 0,
                verdict: .safe,
                draftLanguageCode: draftLangCode,
                executiveSummary: ComposeCommitmentGateL10n.string("commit_gate.verdict.safe.subtitle", localeCode: localeCode),
                findings: [],
                fullSafeDraftBody: cleanBody,
                fullSafeDraftBackTranslation: "",
                caveatFooter: defaultCaveatFooter(draftLanguageCode: draftLangCode, localeCode: localeCode),
                isAiEnriched: false
            )
        }

        let hasTimezoneToken = containsTimezoneToken(in: "\(trimmedSubject)\n\(cleanBody.lowercased())")
        var findings: [CommitmentRiskFinding] = []
        var seenIds: Set<String> = []

        for rule in rules {
            if rule.requiresMissingTimezone && hasTimezoneToken { continue }
            guard let matchedSlice = findMatch(pattern: rule.pattern, isWordBounded: rule.isWordBounded, in: cleanBody),
                  seenIds.insert(rule.id).inserted else { continue }
            findings.append(CommitmentRiskFinding(
                id: rule.id,
                category: rule.category,
                severity: rule.severity,
                originalQuote: matchedSlice,
                riskTitle: isZh ? rule.zhTitle : rule.enTitle,
                bilingualRiskExplanation: isZh ? rule.zhRationale : rule.enRationale,
                saferReplacement: rule.saferReplacement,
                backTranslation: isZh ? rule.zhBackTranslation : rule.enBackTranslation,
                isAppliedByDefault: true,
                isFromAi: false
            ))
        }

        if let mismatch = detectSubjectBodyFactMismatch(subject: trimmedSubject, body: cleanBody, isZh: isZh) {
            findings.append(mismatch)
        }

        let score = computeRiskScore(from: findings)
        let currentVerdict = verdict(for: score)
        let defaultSelected = Set(findings.filter(\.isAppliedByDefault).map(\.id))
        let safeBody = applySelectedFindings(to: cleanBody, findings: findings, selectedIds: defaultSelected, appendCaveat: nil)

        return ComposeCommitmentGateReport(
            riskScore: score,
            verdict: currentVerdict,
            draftLanguageCode: draftLangCode,
            executiveSummary: buildExecutiveSummary(findings: findings, score: score, verdict: currentVerdict, localeCode: localeCode),
            findings: findings,
            fullSafeDraftBody: safeBody,
            fullSafeDraftBackTranslation: isZh
                ? "（本地规则预审完成：已对 \(findings.count) 处潜在刚性承诺生成带前置条件的替代措辞，点击「深度 AI 风险审计」可获取完整自然母语回译。）"
                : "(Local pre-audit complete: generated conditioned alternatives for \(findings.count) potential over-commitment(s). Run Deep AI Gate for full contextual back-translation.)",
            caveatFooter: defaultCaveatFooter(draftLanguageCode: draftLangCode, localeCode: localeCode),
            isAiEnriched: false
        )
    }

    // MARK: - Selective Application & Caveat Injection

    package static func applySelectedFindings(
        to body: String,
        findings: [CommitmentRiskFinding],
        selectedIds: Set<String>,
        appendCaveat: CommitmentCaveatFooter?,
        activeSignature: String? = nil
    ) -> String {
        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: activeSignature)
        var working = split.editableBody

        for finding in findings where selectedIds.contains(finding.id) {
            let quote = finding.originalQuote.trimmingCharacters(in: .whitespacesAndNewlines)
            let replacement = finding.saferReplacement.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !quote.isEmpty, !replacement.isEmpty, quote != replacement else { continue }
            guard finding.category != .factMismatch || working.range(of: quote, options: .caseInsensitive) != nil else {
                continue
            }
            if let exactRange = working.range(of: quote) {
                working.replaceSubrange(exactRange, with: replacement)
            } else if let insensitiveRange = working.range(of: quote, options: .caseInsensitive) {
                working.replaceSubrange(insensitiveRange, with: replacement)
            }
        }

        if let caveat = appendCaveat {
            let caveatText = caveat.targetLanguageText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !caveatText.isEmpty && !working.localizedCaseInsensitiveContains(caveatText) {
                let trimmed = working.trimmingCharacters(in: .whitespacesAndNewlines)
                working = trimmed.isEmpty ? caveatText : "\(trimmed)\n\n\(caveatText)"
            }
        }
        return ComposeSignatureHelper.rejoin(editableBody: working, trailingSignatureBlock: split.trailingSignatureBlock)
    }

    // MARK: - AI Prompt & JSON Parser

    package static func buildAiPrompt(
        subject: String,
        body: String,
        localReport: ComposeCommitmentGateReport,
        draftLanguageCode: String,
        outputLocaleCode: String,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> (system: String, user: String) {
        let cleanBody = stripQuotedAndSignature(body)
        let nativeLang = TranslationTargetLanguage.from(code: outputLocaleCode)
        let draftLang = TranslationTargetLanguage.from(code: draftLanguageCode)
        let glossaryBlock = glossaryEntries.isEmpty ? "None" : glossaryEntries.map { entry in
            entry.effectivePreserveOriginal ? "- Keep \"\(entry.source)\" verbatim" : "- \"\(entry.source)\" -> \"\(entry.target)\""
        }.joined(separator: "\n")
        let localHints = localReport.findings.isEmpty ? "None" : localReport.findings.map {
            "- [\($0.category.rawValue)/\($0.severity.rawValue)] \"\($0.originalQuote)\" -> \"\($0.saferReplacement)\""
        }.joined(separator: "\n")

        let system = """
        You are a senior cross-border commercial & legal risk advisor inside Plume Mail's Pre-Send Commitment Gate.
        Audit the email draft in its writing language (\(draftLang.nativeName) / \(draftLang.aiLanguageCode)) for unintentional binding warranties, uncapped pricing/scope promises, timezone-less deadlines, unauthorized sign-off commitments, and subject-vs-body numeric/currency discrepancies.
        Output ONLY a single valid JSON object with no markdown fences and no prose outside JSON.
        """
        let user = """
        Draft Writing Language: \(draftLang.nativeName) (\(draftLang.aiLanguageCode))
        User Native Language for Explanations & Back-Translation: \(nativeLang.nativeName) (\(nativeLang.aiLanguageCode))
        Locked Glossary Terms (preserve/apply verbatim): \(glossaryBlock)
        Deterministic Pre-Scan Hints:\n\(localHints)

        Rules:
        1. `original_quote` MUST be an exact verbatim substring from the Draft Body (or `"Subject vs Body: ..."` for `fact_mismatch`).
        2. `safer_replacement` MUST be in \(draftLang.aiLanguageCode) with safe conditions, caps, scope boundaries, or timezones.
        3. `back_translation`, `bilingual_risk_explanation`, `executive_summary`, `full_safe_draft_back_translation`, and `caveat_footer.native_back_translation` MUST be in \(nativeLang.nativeName).
        4. `category`: `liability_warranty` | `pricing_scope` | `deadline_timezone` | `authority_approval` | `fact_mismatch`.
        5. `severity`: `high` | `medium` | `low`. `verdict`: `safe` | `caution` | `high_risk`.

        JSON Schema:
        {"risk_score":0,"verdict":"caution","draft_language_code":"\(draftLang.aiLanguageCode)","executive_summary":"...","findings":[{"id":"...","category":"liability_warranty","severity":"high","original_quote":"...","risk_title":"...","bilingual_risk_explanation":"...","safer_replacement":"...","back_translation":"...","is_applied_by_default":true}],"full_safe_draft_body":"...","full_safe_draft_back_translation":"...","caveat_footer":{"target_language_text":"...","native_back_translation":"..."}}

        Draft Subject: \(subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(No subject)" : subject)
        Draft Body:\n\(cleanBody.prefix(4000))
        """
        return (system, user)
    }

    package static func parseAiResponse(
        _ rawText: String,
        fallback: ComposeCommitmentGateReport,
        localeCode: String
    ) -> ComposeCommitmentGateReport? {
        struct RawFinding: Decodable {
            let id, category, severity, original_quote, risk_title, bilingual_risk_explanation, safer_replacement, back_translation: String?
            let is_applied_by_default: Bool?
        }
        struct RawCaveat: Decodable { let target_language_text, native_back_translation: String? }
        struct RawPayload: Decodable {
            let risk_score: Int?
            let verdict, draft_language_code, executive_summary, full_safe_draft_body, full_safe_draft_back_translation: String?
            let findings: [RawFinding]?
            let caveat_footer: RawCaveat?
        }

        guard let jsonStr = extractJsonObjectString(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawPayload.self, from: data) else {
            return nil
        }

        var mergedFindings: [CommitmentRiskFinding] = []
        var seenQuotes: Set<String> = []

        for (index, raw) in (decoded.findings ?? []).enumerated() {
            let quote = (raw.original_quote ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !quote.isEmpty, seenQuotes.insert(quote.lowercased()).inserted else { continue }
            let safer = (raw.safer_replacement ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let parsedCategory = CommitmentRiskCategory(rawValue: (raw.category ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .liabilityWarranty
            let category: CommitmentRiskCategory = parsedCategory == .all ? .liabilityWarranty : parsedCategory
            let severity = CommitmentRiskSeverity(rawValue: (raw.severity ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .medium
            let title = (raw.risk_title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let explanation = (raw.bilingual_risk_explanation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let backTrans = (raw.back_translation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawId = (raw.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

            mergedFindings.append(CommitmentRiskFinding(
                id: rawId.isEmpty ? "ai-\(index)-\(category.rawValue)" : rawId,
                category: category,
                severity: severity,
                originalQuote: quote,
                riskTitle: title.isEmpty ? category.localizedTitle(localeCode: localeCode) : title,
                bilingualRiskExplanation: explanation.isEmpty ? "-" : explanation,
                saferReplacement: safer.isEmpty ? quote : safer,
                backTranslation: backTrans.isEmpty ? (explanation.isEmpty ? safer : explanation) : backTrans,
                isAppliedByDefault: raw.is_applied_by_default ?? (category != .factMismatch),
                isFromAi: true
            ))
        }

        for local in fallback.findings where seenQuotes.insert(local.originalQuote.lowercased()).inserted {
            mergedFindings.append(local)
        }

        let computedScore = decoded.risk_score.map { max(0, min(100, $0)) } ?? computeRiskScore(from: mergedFindings)
        let parsedVerdict = decoded.verdict
            .flatMap { CommitmentGateVerdict(rawValue: $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) }
            ?? verdict(for: computedScore)
        let langCode = nonEmpty(decoded.draft_language_code) ?? fallback.draftLanguageCode
        let summary = nonEmpty(decoded.executive_summary)
            ?? buildExecutiveSummary(findings: mergedFindings, score: computedScore, verdict: parsedVerdict, localeCode: localeCode)
        let fullSafeBody = nonEmpty(decoded.full_safe_draft_body) ?? applySelectedFindings(
            to: fallback.fullSafeDraftBody,
            findings: mergedFindings,
            selectedIds: Set(mergedFindings.filter(\.isAppliedByDefault).map(\.id)),
            appendCaveat: nil
        )
        let fullSafeBack = nonEmpty(decoded.full_safe_draft_back_translation) ?? fallback.fullSafeDraftBackTranslation
        let caveat: CommitmentCaveatFooter? = if let target = nonEmpty(decoded.caveat_footer?.target_language_text) {
            CommitmentCaveatFooter(
                targetLanguageText: target,
                nativeBackTranslation: nonEmpty(decoded.caveat_footer?.native_back_translation)
                    ?? (fallback.caveatFooter?.nativeBackTranslation ?? "")
            )
        } else {
            fallback.caveatFooter
        }

        return ComposeCommitmentGateReport(
            riskScore: computedScore,
            verdict: parsedVerdict,
            draftLanguageCode: langCode,
            executiveSummary: summary,
            findings: mergedFindings,
            fullSafeDraftBody: fullSafeBody,
            fullSafeDraftBackTranslation: fullSafeBack,
            caveatFooter: caveat,
            isAiEnriched: true
        )
    }

    // MARK: - Demo Fixtures

    package static func demoSampleDraft(localeCode: String) -> (subject: String, body: String) {
        let _ = localeCode
        let subject = "Q3 Enterprise Renewal Proposal — $12,000 Annual Package"
        let body = """
        Hi Elena,

        Thank you for reviewing our Q3 expansion proposal. To help you get internal sign-off smoothly, we guarantee 100% uptime across all production clusters and will migrate your legacy workspaces free of charge.

        For the total fee of $14,500, we can complete full onboarding by Friday and consider the terms approved as final once you reply.

        Best regards,
        Alex
        """
        return (subject, body)
    }

    package static func buildDemoReport(subject: String, body: String, localeCode: String) -> ComposeCommitmentGateReport {
        let cleanBody = stripQuotedAndSignature(body)
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if !cleanBody.isEmpty {
            let scanned = localScan(subject: subject, body: body, suggestedLanguage: nil, localeCode: localeCode)
            if !scanned.findings.isEmpty {
                return ComposeCommitmentGateReport(
                    riskScore: scanned.riskScore,
                    verdict: scanned.verdict,
                    draftLanguageCode: scanned.draftLanguageCode,
                    executiveSummary: scanned.executiveSummary,
                    findings: scanned.findings,
                    fullSafeDraftBody: scanned.fullSafeDraftBody,
                    fullSafeDraftBackTranslation: isZh
                        ? "【母语回译预览】感谢审阅第三季度扩容方案。在双方正式协议约定前提下，我们将按标准 SLA 目标提供 99.95% 月度可用性，一期基础迁移（上限 4 小时）免收额外费用；预计于周五 17:00 UTC 前推进完成，最终条款以书面合同签署及内部审批通过为准。"
                        : "[Back-Translation] Thank you for reviewing our Q3 expansion proposal. Subject to our signed agreement, we target 99.95% monthly uptime per our standard SLA and include Phase 1 migration (up to 4 hours) at no extra fee, targeting completion by Friday 17:00 UTC pending final written approval.",
                    caveatFooter: scanned.caveatFooter,
                    isAiEnriched: true
                )
            }
        }

        let findings: [CommitmentRiskFinding] = [
            CommitmentRiskFinding(
                id: "demo-liability-uptime", category: .liabilityWarranty, severity: .high,
                originalQuote: "we guarantee 100% uptime",
                riskTitle: isZh ? "绝对 100% 可用性担保（无免责上限）" : "Uncapped 100% Uptime Warranty",
                bilingualRiskExplanation: isZh
                    ? "「we guarantee 100% uptime」在商业往来中构成无上限明示担保，哪怕计划内维护或单次网络抖动也可能引发违约索赔。"
                    : "'We guarantee 100% uptime' creates an express warranty with zero tolerance for scheduled maintenance or upstream outages.",
                saferReplacement: "we target 99.95% monthly uptime per our standard SLA",
                backTranslation: isZh ? "按我方标准 SLA 目标提供 99.95% 月度可用性（非绝对无故障担保）。" : "We target 99.95% monthly uptime in line with our standard SLA.",
                isAppliedByDefault: true, isFromAi: true
            ),
            CommitmentRiskFinding(
                id: "demo-pricing-free", category: .pricingScope, severity: .high,
                originalQuote: "free of charge",
                riskTitle: isZh ? "无范围上限的免费迁移承诺" : "Uncapped 'Free of Charge' Scope",
                bilingualRiskExplanation: isZh
                    ? "未写明「free of charge」仅限一期标准数据与工时上限，极易在后续实施中演变为无限量免费定制工作。"
                    : "Leaving 'free of charge' unbounded invites unlimited unpaid migration and custom data-cleansing requests.",
                saferReplacement: "included at no extra fee for Phase 1 onboarding (up to 4 hours, excl. taxes)",
                backTranslation: isZh ? "一期标准入驻迁移（上限 4 小时，不含税费）免收额外费用，超出范围另行评估。" : "Included at no extra fee strictly for Phase 1 onboarding up to 4 hours, excluding taxes.",
                isAppliedByDefault: true, isFromAi: true
            ),
            CommitmentRiskFinding(
                id: "demo-deadline-friday", category: .deadlineTimezone, severity: .medium,
                originalQuote: "by Friday",
                riskTitle: isZh ? "缺少时区与前置条件的交付期限" : "Timezone-less 'by Friday' Deadline",
                bilingualRiskExplanation: isZh
                    ? "跨境协作中「by Friday」存在 8–16 小时时差歧义，且未注明「需对方按时提供凭据/输入」的前置条件。"
                    : "'by Friday' is ambiguous across US/EU/APAC timezones and lacks a dependency qualifier for customer inputs.",
                saferReplacement: "by Friday 17:00 UTC (subject to timely receipt of migration inputs)",
                backTranslation: isZh ? "预计于周五 17:00 UTC 前完成（前提为所需迁移资料按时提供）。" : "Targeted for Friday 17:00 UTC, contingent on timely receipt of migration inputs.",
                isAppliedByDefault: true, isFromAi: true
            ),
            CommitmentRiskFinding(
                id: "demo-fact-mismatch", category: .factMismatch, severity: .high,
                originalQuote: "Subject: $12,000 vs Body: $14,500",
                riskTitle: isZh ? "主旨与正文报价金额冲突（\\$12,000 vs \\$14,500）" : "Subject vs Body Price Discrepancy ($12,000 vs $14,500)",
                bilingualRiskExplanation: isZh
                    ? "邮件主题写明年度方案为 \\$12,000，而正文报价为 \\$14,500；发出后对方可主张按较低金额履约或质疑专业度。"
                    : "The subject states $12,000 while the body quotes $14,500, risking immediate commercial dispute or loss of credibility.",
                saferReplacement: "$14,500 (aligned with subject proposal)",
                backTranslation: isZh ? "建议核对并统一主旨与正文报价金额（例如统一为 \\$14,500 或补充差额说明）。" : "Reconcile the subject and body amounts (e.g., confirm $14,500 or explain the $2,500 delta).",
                isAppliedByDefault: false, isFromAi: true
            ),
        ]

        let fullSafeBody = """
        Hi Elena,

        Thank you for reviewing our Q3 expansion proposal. To help you get internal sign-off smoothly, we target 99.95% monthly uptime per our standard SLA across production clusters and will include Phase 1 workspace migration at no extra fee (up to 4 hours, excl. taxes).

        For the total fee of $14,500 (matching the updated proposal scope), we aim to complete onboarding by Friday 17:00 UTC (subject to timely receipt of migration inputs), with all terms subject to formal written execution.

        Best regards,
        Alex
        """

        return ComposeCommitmentGateReport(
            riskScore: 76,
            verdict: .highRisk,
            draftLanguageCode: "en",
            executiveSummary: isZh
                ? "发现 4 项发前商业与法律风险：含 1 处绝对可用性担保、1 处无上限免费范围、1 处无时区截止日期，以及主题($12,000)与正文($14,500)金额不一致。"
                : "4 pre-send commitment risks detected: uncapped 100% uptime warranty, open-ended free migration scope, timezone-less Friday deadline, and a $12,000 vs $14,500 subject/body price conflict.",
            findings: findings,
            fullSafeDraftBody: fullSafeBody,
            fullSafeDraftBackTranslation: isZh
                ? "你好 Elena，感谢审阅第三季度扩容方案。为便于贵方推进内部审批，我们在生产集群按标准 SLA 目标提供 99.95% 月度可用性，并将一期工作区迁移（上限 4 小时，不含税费）纳入首期支持免收额外费用。方案总价为 $14,500（与更新后的报价范围一致），预计于周五 17:00 UTC 前完成入驻（前提为所需迁移资料按时提供），最终条款以双方正式书面协议签署为准。"
                : "Hi Elena, thank you for reviewing our Q3 expansion proposal. We target 99.95% monthly uptime per our standard SLA and include Phase 1 migration (up to 4 hours, excl. taxes) at no extra fee. For the $14,500 total fee, we aim to finish onboarding by Friday 17:00 UTC subject to timely inputs, with final terms governed by formal written execution.",
            caveatFooter: defaultCaveatFooter(draftLanguageCode: "en", localeCode: localeCode),
            isAiEnriched: true
        )
    }

    // MARK: - Private Helpers

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func findMatch(pattern: String, isWordBounded: Bool, in text: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: pattern)
        let regexPattern = isWordBounded ? "(?<![A-Za-z0-9])\(escaped)(?![A-Za-z0-9])" : escaped
        guard let regex = try? NSRegularExpression(pattern: regexPattern, options: [.caseInsensitive]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range), let swiftRange = Range(match.range, in: text) else {
            return nil
        }
        return String(text[swiftRange])
    }

    private static func containsTimezoneToken(in text: String) -> Bool {
        let tokens = ["utc", "gmt", "cst", "est", "edt", "pst", "pdt", "cet", "cest", "jst", "sgt", "ist", "aest", "北京时间", "东八区", "时区", "timezone"]
        let lower = text.lowercased()
        return tokens.contains { lower.contains($0) }
    }

    private static func detectSubjectBodyFactMismatch(subject: String, body: String, isZh: Bool) -> CommitmentRiskFinding? {
        let amountPattern = #"(?:USD|EUR|GBP|JPY|CNY|RMB)?\s*[$€£¥₩]\s*\d+(?:[.,]\d+)*|\b\d+(?:[.,]\d+)*\s*(?:USD|EUR|GBP|JPY|CNY|元|美元|欧元)"#
        let subjectAmounts = extractNormalizedAmounts(in: subject, pattern: amountPattern)
        let bodyAmounts = extractNormalizedAmounts(in: body, pattern: amountPattern)
        guard let firstSubject = subjectAmounts.first, let firstBody = bodyAmounts.first else { return nil }
        let bodyDigitsSet = Set(bodyAmounts.map(\.digitsKey))
        guard !bodyDigitsSet.contains(firstSubject.digitsKey) else { return nil }
        return CommitmentRiskFinding(
            id: "local-fact-mismatch-amount",
            category: .factMismatch,
            severity: .high,
            originalQuote: "Subject: \(firstSubject.raw) vs Body: \(firstBody.raw)",
            riskTitle: isZh ? "主旨与正文金额不一致（\(firstSubject.raw) vs \(firstBody.raw)）" : "Subject vs Body Amount Mismatch (\(firstSubject.raw) vs \(firstBody.raw))",
            bilingualRiskExplanation: isZh
                ? "邮件主题中的金额（\(firstSubject.raw)）未在正文中保持一致（正文为 \(firstBody.raw)），发前请核实并统一报价。"
                : "The amount in your subject (\(firstSubject.raw)) conflicts with the body (\(firstBody.raw)); reconcile both before sending.",
            saferReplacement: firstBody.raw,
            backTranslation: isZh ? "请人工核对并统一邮件主旨与正文金额（\(firstSubject.raw) / \(firstBody.raw)）。" : "Verify and align the subject and body amounts (\(firstSubject.raw) / \(firstBody.raw)).",
            isAppliedByDefault: false,
            isFromAi: false
        )
    }

    private static func extractNormalizedAmounts(in text: String, pattern: String) -> [(raw: String, digitsKey: String)] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let swiftRange = Range(match.range, in: text) else { return nil }
            let raw = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            let digits = raw.filter { $0.isNumber || $0 == "." }
            return digits.isEmpty ? nil : (raw, digits)
        }
    }

    private static func computeRiskScore(from findings: [CommitmentRiskFinding]) -> Int {
        max(0, min(100, findings.reduce(0) { $0 + $1.severity.scoreWeight }))
    }

    private static func verdict(for score: Int) -> CommitmentGateVerdict {
        if score >= 50 { return .highRisk }
        if score >= 20 { return .caution }
        return .safe
    }

    private static func buildExecutiveSummary(findings: [CommitmentRiskFinding], score: Int, verdict: CommitmentGateVerdict, localeCode: String) -> String {
        guard !findings.isEmpty else {
            return ComposeCommitmentGateL10n.string("commit_gate.verdict.safe.subtitle", localeCode: localeCode)
        }
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let highCount = findings.filter { $0.severity == .high }.count
        return isZh
            ? "风险评分 \(score)/100（\(verdict.localizedTitle(localeCode: localeCode))）：共发现 \(findings.count) 处潜在承诺或数字风险（含 \(highCount) 项高风险）。"
            : "Risk score \(score)/100 (\(verdict.localizedTitle(localeCode: localeCode))): \(findings.count) commitment or discrepancy issue(s) flagged (\(highCount) high-severity)."
    }

    private static func inferDraftLanguageCode(subject: String, cleanBody: String, suggestedLanguage: TranslationTargetLanguage?, fallbackLocale: String) -> String {
        if let suggestedLanguage { return suggestedLanguage.aiLanguageCode }
        let sample = "\(subject)\n\(cleanBody)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return TranslationTargetLanguage.from(code: fallbackLocale).aiLanguageCode }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(sample.prefix(600)))
        if let dominant = recognizer.dominantLanguage {
            return TranslationTargetLanguage.from(code: dominant.rawValue).aiLanguageCode
        }
        return TranslationTargetLanguage.from(code: fallbackLocale).aiLanguageCode
    }

    private static func defaultCaveatFooter(draftLanguageCode: String, localeCode: String) -> CommitmentCaveatFooter {
        let draftLang = TranslationTargetLanguage.from(code: draftLanguageCode)
        let isZhNative = AppLanguage.from(code: localeCode) == .zhHans
        let targetText: String = switch draftLang {
        case .zhHans: "注：以上内容仅作初步商业沟通参考，不构成具有法律约束力的最终承诺；具体权利义务以双方正式签署的书面合同为准。"
        case .ja: "※本メールの内容は現時点でのご提案であり、法的拘束力を有するものではありません。正式な条件は別途締結する契約書に準拠いたします。"
        case .de: "Hinweis: Dieses Angebot ist freibleibend und rechtlich unverbindlich; maßgeblich sind allein die schriftlich vereinbarten Vertragsbedingungen."
        case .fr: "Note : Ces éléments sont fournis à titre indicatif et restent non contraignants jusqu'à la signature d'un contrat écrit définitif."
        case .ko: "참고: 본 메일의 내용은 협의용 참고 사항이며, 법적 구속력을 갖는 최종 확약은 별도 서면 계약 체결 시 효력이 발생합니다."
        case .es: "Nota: Esta propuesta es meramente orientativa y no vinculante hasta la firma de un contrato definitivo por escrito."
        case .en: "Note: This message is provided for discussion purposes only and is non-binding until formalized in a mutually executed written agreement."
        }
        let nativeBack = isZhNative
            ? "注：本邮件内容仅供沟通讨论参考，在双方正式签署书面协议前不具备法律约束力。"
            : "Note: Provided for discussion only and non-binding until formalized in a mutually signed written agreement."
        return CommitmentCaveatFooter(targetLanguageText: targetText, nativeBackTranslation: nativeBack)
    }

    private static func extractJsonObjectString(from rawText: String) -> String? {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") { text = String(text[text.index(after: firstNewline)...]) }
            if let lastFence = text.range(of: "```", options: .backwards) { text = String(text[..<lastFence.lowerBound]) }
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return nil }
        return String(text[first...last])
    }
}
