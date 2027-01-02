import Foundation
import NaturalLanguage
import PlumeModels

/// Hybrid deterministic + AI engine for pre-send glossary compliance, source-thread fact
/// reconciliation (prices, currencies, percentages, dates, reference IDs), and cross-language
/// convention consistency auditing.
public enum ComposeConsistencyAuditEngine: Sendable {
    // MARK: - Quoted & Signature Isolation

    /// Splits a compose body into the user's fresh editable portion and preserved tail
    /// (quoted reply history and/or trailing signature block).
    public static func stripQuotedAndSignature(
        _ body: String,
        activeSignature: String? = nil
    ) -> (editable: String, suffix: String) {
        let normalized = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        let quoteBoundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines)

        let preQuoteText: String
        let quotedTail: String
        if let quoteBoundary, quoteBoundary < lines.count {
            preQuoteText = lines[0..<quoteBoundary].joined(separator: "\n")
            quotedTail = lines[quoteBoundary..<lines.count].joined(separator: "\n")
        } else {
            preQuoteText = normalized
            quotedTail = ""
        }

        let sigSplit = ComposeSignatureHelper.splitBodyAndSignature(preQuoteText, signature: activeSignature)
        let sigTail = sigSplit.trailingSignatureBlock ?? ""
        let combinedSuffix = switch (sigTail.isEmpty, quotedTail.isEmpty) {
        case (true, true): ""
        case (false, true): sigTail
        case (true, false): quotedTail
        case (false, false): "\(sigTail)\n\n\(quotedTail)"
        }
        return (sigSplit.editableBody, combinedSuffix)
    }

    private static func rejoinEditable(_ editable: String, suffix: String) -> String {
        guard !suffix.isEmpty else { return editable }
        var head = editable
        while head.hasSuffix("\n") { head.removeLast() }
        if head.isEmpty { return suffix }
        return head + (suffix.hasPrefix("\n") ? "" : "\n\n") + suffix
    }

    // MARK: - Local Deterministic Audit

    /// Runs a zero-latency local deterministic pre-audit over `subject`, `body`,
    /// `sourceDetail`, and `glossaryEntries`.
    public static func runLocalPreAudit(
        subject: String,
        body: String,
        sourceDetail: MessageDetail?,
        glossaryEntries: [TranslationGlossaryEntry],
        activeSignature: String? = nil,
        localeCode: String
    ) -> [ConsistencyAuditFinding] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let split = stripQuotedAndSignature(body, activeSignature: activeSignature)
        let editableBody = split.editable
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSubject.isEmpty || !editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        let enabledGlossary = glossaryEntries.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let sourceBundle = resolveSourceText(sourceDetail: sourceDetail, fullDraftBody: body)

        var findings: [ConsistencyAuditFinding] = []
        findings.append(contentsOf: checkGlossaryCompliance(subject: trimmedSubject, body: editableBody, entries: enabledGlossary, isZh: isZh))
        findings.append(contentsOf: checkFactReconciliation(subject: trimmedSubject, body: editableBody, sourceText: sourceBundle?.body, sourceLabel: sourceBundle?.label, isZh: isZh))
        findings.append(contentsOf: checkConventionDrift(subject: trimmedSubject, body: editableBody, isZh: isZh))
        findings.append(contentsOf: checkAcronymClarity(body: editableBody, glossaryEntries: enabledGlossary, isZh: isZh))

        return deduplicateFindings(findings).sorted {
            $0.severity != $1.severity ? $0.severity < $1.severity : $0.id < $1.id
        }
    }

    /// Builds a complete zero-latency report for toolbar badges and initial sheet presentation.
    public static func localSummaryReport(
        subject: String,
        body: String,
        sourceDetail: MessageDetail?,
        glossaryEntries: [TranslationGlossaryEntry],
        activeSignature: String? = nil,
        localeCode: String
    ) -> ComposeConsistencyAuditReport {
        let enabledCount = glossaryEntries.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }.count
        let findings = runLocalPreAudit(
            subject: subject, body: body, sourceDetail: sourceDetail,
            glossaryEntries: glossaryEntries, activeSignature: activeSignature, localeCode: localeCode
        )
        let split = stripQuotedAndSignature(body, activeSignature: activeSignature)
        let factTokensCount = countFactTokens(in: "\(subject)\n\(split.editable)")
        let score = computeScore(from: findings)
        let detectedLang = detectLanguageLabel(text: "\(subject)\n\(split.editable)", fallbackLocale: localeCode)
        let candidates = extractGlossaryCandidates(
            subject: subject, body: split.editable, existingGlossary: glossaryEntries,
            isZh: AppLanguage.from(code: localeCode) == .zhHans
        )
        return ComposeConsistencyAuditReport(
            consistencyScore: score,
            detectedDraftLanguage: detectedLang,
            summaryBilingual: buildLocalSummary(findings: findings, score: score, localeCode: localeCode),
            glossaryCheckedCount: enabledCount,
            factChecksCount: max(factTokensCount, sourceDetail != nil ? 1 : 0),
            findings: findings,
            glossaryCandidates: candidates,
            sourceMode: .localAndDemo,
            isDemoData: false
        )
    }

    // MARK: - AI Prompt Builder & Tolerant JSON Parser

    /// Builds a compact, strict-JSON prompt for `ai.complete_text` (`scenario: "compose"`).
    public static func buildAiPrompt(
        subject: String,
        body: String,
        sourceDetail: MessageDetail?,
        glossaryEntries: [TranslationGlossaryEntry],
        localFindings: [ConsistencyAuditFinding],
        outputLanguage: String,
        localeCode: String
    ) -> (system: String, prompt: String) {
        let split = stripQuotedAndSignature(body)
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let rationaleLang = isZh ? "Simplified Chinese with English key terms where helpful" : "concise English"

        let system = """
        You are an enterprise bilingual email pre-send consistency auditor.
        Audit Subject and Body across 4 categories:
        - glossaryDrift: locked glossary rule violations or Subject/Body term drift.
        - factMismatch: number, price, currency (including ¥100万 vs 1,000,000 JPY), percentage, date/weekday, or invoice/PO ID mismatches vs source email or Subject/Body.
        - conventionDrift: mixed US/UK spelling, mixed Chinese 您/你, mixed Japanese です・ます/である, or register slips.
        - acronymClarity: unexpanded internal acronyms for external recipients.

        Return ONLY valid JSON:
        {"consistency_score":0-100,"detected_draft_language":"EN/ZH","summary_bilingual":"1-2 sentences in \(rationaleLang)","fact_checks_count":3,"findings":[{"id":"kebab-id","category":"glossaryDrift|factMismatch|conventionDrift|acronymClarity","severity":"high|medium|low","field":"subject|body","title":"short title","found_text":"exact substring","suggested_text":"drop-in replacement","source_reference":"optional quote","bilingual_rationale":"explanation in \(rationaleLang)"}],"glossary_candidates":[{"id":"cand-id","source_term":"Term","target_term":"Translation or empty","preserve_original":true,"note":"short note"}]}
        """

        var parts: [String] = [
            "UI/Output Language Preference: \(outputLanguage)",
            "Draft Subject:\n\(subject.isEmpty ? "(empty)" : subject)",
            "Draft Editable Body:\n\(split.editable.isEmpty ? "(empty)" : String(split.editable.prefix(3500)))",
        ]
        if let src = resolveSourceText(sourceDetail: sourceDetail, fullDraftBody: body) {
            parts.append("Source Thread Email (\(src.label)):\n\(String(src.body.prefix(2500)))")
        }
        let enabledGlossary = glossaryEntries.filter(\.isEnabled)
        if !enabledGlossary.isEmpty {
            let lines = enabledGlossary.prefix(24).map {
                $0.effectivePreserveOriginal ? "- \($0.source) => [PRESERVE EXACTLY]" : "- \($0.source) => \($0.target)"
            }.joined(separator: "\n")
            parts.append("Locked Translation Glossary:\n\(lines)")
        }
        if !localFindings.isEmpty {
            let summary = localFindings.prefix(8).map { "- [\($0.category.rawValue)/\($0.field.rawValue)] \($0.foundText) -> \($0.suggestedText)" }.joined(separator: "\n")
            parts.append("Deterministic Pre-Checks Already Detected:\n\(summary)")
        }
        return (system, parts.joined(separator: "\n\n"))
    }

    /// Parses AI JSON output tolerantly, stripping code fences and merging deterministic local checks.
    public static func parseAiReport(
        rawJson: String,
        localFindings: [ConsistencyAuditFinding],
        glossaryCheckedCount: Int,
        factChecksCount: Int,
        localeCode: String
    ) -> ComposeConsistencyAuditReport? {
        guard let jsonString = extractJsonObjectString(from: rawJson),
              let data = jsonString.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        let rawFindings = (obj["findings"] as? [[String: Any]]) ?? []
        let aiFindings: [ConsistencyAuditFinding] = rawFindings.enumerated().compactMap { idx, item in
            let category = mapCategory((item["category"] as? String) ?? "conventionDrift")
            let severity = mapSeverity((item["severity"] as? String) ?? "medium")
            let field: ConsistencyTargetField = ((item["field"] as? String) ?? "body").lowercased().contains("subj") ? .subject : .body
            let foundText = ((item["found_text"] as? String) ?? (item["foundText"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let suggestedText = ((item["suggested_text"] as? String) ?? (item["suggestedText"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = ((item["title"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rationale = ((item["bilingual_rationale"] as? String) ?? (item["bilingualRationale"] as? String) ?? (item["rationale"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !title.isEmpty || !foundText.isEmpty else { return nil }
            let sourceRef = ((item["source_reference"] as? String) ?? (item["sourceReference"] as? String))?.trimmingCharacters(in: .whitespacesAndNewlines)
            let id = ((item["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "ai-\(category.rawValue)-\(idx)"
            return ConsistencyAuditFinding(
                id: id, category: category, severity: severity, field: field,
                title: title.isEmpty ? category.localizedTitle(localeCode: localeCode) : title,
                foundText: foundText, suggestedText: suggestedText,
                sourceReference: (sourceRef?.isEmpty == false) ? sourceRef : nil,
                bilingualRationale: rationale.isEmpty ? title : rationale, isFromAi: true
            )
        }

        let merged = deduplicateFindings(aiFindings + localFindings).sorted {
            $0.severity != $1.severity ? $0.severity < $1.severity : $0.id < $1.id
        }
        let rawScore = (obj["consistency_score"] as? Int) ?? (obj["consistencyScore"] as? Int)
            ?? (obj["consistency_score"] as? Double).map(Int.init) ?? computeScore(from: merged)
        let clampedScore = max(0, min(100, rawScore))
        let detectedLang = ((obj["detected_draft_language"] as? String) ?? (obj["detectedDraftLanguage"] as? String))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "EN"
        let summary = ((obj["summary_bilingual"] as? String) ?? (obj["summaryBilingual"] as? String))?.trimmingCharacters(in: .whitespacesAndNewlines)
            ?? buildLocalSummary(findings: merged, score: clampedScore, localeCode: localeCode)
        let aiFactChecks = (obj["fact_checks_count"] as? Int) ?? (obj["factChecksCount"] as? Int) ?? factChecksCount

        let rawCandidates = (obj["glossary_candidates"] as? [[String: Any]]) ?? (obj["glossaryCandidates"] as? [[String: Any]]) ?? []
        let candidates: [ConsistencyGlossaryCandidate] = rawCandidates.enumerated().compactMap { idx, item in
            let sourceTerm = ((item["source_term"] as? String) ?? (item["sourceTerm"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !sourceTerm.isEmpty else { return nil }
            let targetTerm = ((item["target_term"] as? String) ?? (item["targetTerm"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let preserve = (item["preserve_original"] as? Bool) ?? (item["preserveOriginal"] as? Bool) ?? targetTerm.isEmpty
            let note = ((item["note"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let id = ((item["id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? "cand-\(idx)"
            return ConsistencyGlossaryCandidate(id: id, sourceTerm: sourceTerm, targetTerm: preserve ? "" : targetTerm, preserveOriginal: preserve, note: note)
        }

        return ComposeConsistencyAuditReport(
            consistencyScore: clampedScore, detectedDraftLanguage: detectedLang.isEmpty ? "EN" : detectedLang,
            summaryBilingual: summary, glossaryCheckedCount: glossaryCheckedCount,
            factChecksCount: max(factChecksCount, aiFactChecks), findings: merged,
            glossaryCandidates: candidates, sourceMode: .liveAi, isDemoData: false
        )
    }

    // MARK: - Safe Snippet Replacement Engine

    /// Applies a single finding to `subject` or the editable region of `body`.
    public static func applyFinding(
        _ finding: ConsistencyAuditFinding,
        subject: String,
        body: String,
        activeSignature: String? = nil
    ) -> (subject: String, body: String, changed: Bool) {
        let target = finding.foundText
        let replacement = finding.suggestedText
        guard !target.isEmpty, !replacement.isEmpty, target != replacement else {
            return (subject, body, false)
        }
        switch finding.field {
        case .subject:
            let res = replaceOccurrence(target: target, with: replacement, in: subject)
            return (res.updated, body, res.changed)
        case .body:
            let split = stripQuotedAndSignature(body, activeSignature: activeSignature)
            let res = replaceOccurrence(target: target, with: replacement, in: split.editable)
            return res.changed ? (subject, rejoinEditable(res.updated, suffix: split.suffix), true) : (subject, body, false)
        }
    }

    /// Applies all open, safely replaceable findings to `subject` and `body`.
    public static func applyAllOpenFindings(
        _ findings: [ConsistencyAuditFinding],
        subject: String,
        body: String,
        activeSignature: String? = nil
    ) -> (subject: String, body: String, appliedIds: Set<String>) {
        var currentSubject = subject
        var currentBody = body
        var appliedIds: Set<String> = []
        for finding in findings where finding.canApplyFix {
            let res = applyFinding(finding, subject: currentSubject, body: currentBody, activeSignature: activeSignature)
            if res.changed {
                currentSubject = res.subject
                currentBody = res.body
                appliedIds.insert(finding.id)
            }
        }
        return (currentSubject, currentBody, appliedIds)
    }

    // MARK: - Demo Fixtures & Sample Draft

    /// Provides a realistic bilingual sample draft containing intentional glossary, numeric,
    /// US/UK spelling, and acronym issues for interactive QA and `--demo` testing.
    public static func demoSampleDraft(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                "回复：Q3 扩容报价与 SLA 确认（INV-2026-084 · $12,500）",
                """
                你好 Elena，

                感谢贵司审阅 plume mail 方案。我们确认本次扩容总价为 $14,500（对比上封邮件中提到的 $12,500），并将在 2026-05-18 前完成部署。

                此外，我们将按企业版服务级别协议保障交付；请您提前协调内部团队，你方在周五前确认测试环境名单即可。我们会持续 optimize 响应速度并 synchronise 进度，预计 UAT 阶段无需额外排队。

                顺祝商祺，
                Alex
                """
            )
        }
        return (
            "Re: Q3 Expansion Quote & SLA Confirmation (INV-2026-084 · $12,500)",
            """
            Hi Elena,

            Thank you for reviewing the plume mail proposal. We confirm the updated total is $14,500 (matching INV-2026-084) and target production rollout by May 18, 2026.

            We will also align our quarterly business review cadence and optimize onboarding workflows while we organise the UAT sandbox for your team.

            Best regards,
            Alex
            """
        )
    }

    /// Runs `localSummaryReport` first; if the draft is blank or short with zero findings,
    /// enriches with realistic cross-language demo audit findings and glossary candidates.
    public static func makeDemoReport(
        subject: String,
        body: String,
        sourceDetail: MessageDetail?,
        glossaryEntries: [TranslationGlossaryEntry],
        activeSignature: String? = nil,
        localeCode: String
    ) -> ComposeConsistencyAuditReport {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let split = stripQuotedAndSignature(body, activeSignature: activeSignature)
        let combinedLen = subject.trimmingCharacters(in: .whitespacesAndNewlines).count
            + split.editable.trimmingCharacters(in: .whitespacesAndNewlines).count
        let localReport = localSummaryReport(
            subject: subject, body: body, sourceDetail: sourceDetail,
            glossaryEntries: glossaryEntries, activeSignature: activeSignature, localeCode: localeCode
        )
        if !localReport.findings.isEmpty && combinedLen >= 40 {
            var enriched = localReport
            if enriched.glossaryCandidates.isEmpty {
                enriched.glossaryCandidates = demoGlossaryCandidates(isZh: isZh, existing: glossaryEntries)
            }
            enriched.sourceMode = .localAndDemo
            enriched.isDemoData = true
            return enriched
        }

        let demoFindings: [ConsistencyAuditFinding] = [
            ConsistencyAuditFinding(
                id: "demo-fact-amount-mismatch", category: .factMismatch, severity: .high, field: .body,
                title: isZh ? "报价金额与主题/来信不一致（$14,500 vs $12,500）" : "Price Mismatch vs Subject & Source Thread ($14,500 vs $12,500)",
                foundText: "$14,500", suggestedText: "$12,500",
                sourceReference: isZh ? "主题与上封来信报价：INV-2026-084 约定总额 $12,500" : "Subject & prior thread email: INV-2026-084 agreed total $12,500",
                bilingualRationale: isZh ? "正文写入 $14,500，与主题及来信中的 $12,500 相冲突；发前建议核对并统一金额。" : "Body states $14,500 while the subject and prior message specify $12,500. Reconcile before sending."
            ),
            ConsistencyAuditFinding(
                id: "demo-glossary-brand-case", category: .glossaryDrift, severity: .high, field: .body,
                title: isZh ? "品牌术语大小写违背锁定词库（plume mail）" : "Locked Brand Term Casing Violation (plume mail)",
                foundText: "plume mail", suggestedText: "Plume Mail",
                sourceReference: isZh ? "术语库锁定规则：Plume Mail（保留原文大小写不译）" : "Glossary Rule: \"Plume Mail\" (Preserve Exact Casing)",
                bilingualRationale: isZh ? "「Plume Mail」在术语库中设为保留原文大小写，草稿中出现小写「plume mail」，建议一键修正。" : "\"Plume Mail\" is locked in Translation Glossary with exact casing; normalize \"plume mail\" -> \"Plume Mail\"."
            ),
            ConsistencyAuditFinding(
                id: "demo-convention-uk-us", category: .conventionDrift, severity: .medium, field: .body,
                title: isZh ? "同一封邮件混用美式与英式拼写（organise / optimize）" : "Mixed US & UK English Spelling (organise vs optimize)",
                foundText: "organise", suggestedText: "organize",
                sourceReference: isZh ? "草稿上文已使用美式拼写「optimize」" : "Earlier in draft uses US spelling \"optimize\"",
                bilingualRationale: isZh ? "同一封英文商务邮件混用美式「-ize」与英式「-ise」拼写，建议统一为「organize」。" : "Draft mixes US \"-ize\" (optimize) and UK \"-ise\" (organise). Standardize on \"organize\"."
            ),
            ConsistencyAuditFinding(
                id: "demo-acronym-uat", category: .acronymClarity, severity: .low, field: .body,
                title: isZh ? "首次出现的内部缩写未展开释义（UAT）" : "Unexpanded Acronym on First Mention (UAT)",
                foundText: "UAT", suggestedText: isZh ? "UAT（用户验收测试）" : "UAT (User Acceptance Testing)",
                bilingualRationale: isZh ? "面向外部干系人首次使用「UAT」时补充括号全称，可减少跨部门沟通歧义。" : "Expanding \"UAT\" on first mention avoids ambiguity for external stakeholders."
            ),
        ]
        return ComposeConsistencyAuditReport(
            consistencyScore: 68,
            detectedDraftLanguage: isZh ? "ZH-Hans · EN" : "EN",
            summaryBilingual: isZh
                ? "演示审计发现 4 处可优化项：1 处跨邮件金额不一致、1 处锁定品牌术语违规、1 处美/英拼写混用与 1 处缩写未释义。"
                : "Demo audit flagged 4 consistency issues: 1 quote mismatch vs source thread, 1 locked brand glossary drift, 1 US/UK spelling mix, and 1 unexpanded acronym.",
            glossaryCheckedCount: max(glossaryEntries.filter(\.isEnabled).count, 4),
            factChecksCount: 4, findings: demoFindings,
            glossaryCandidates: demoGlossaryCandidates(isZh: isZh, existing: glossaryEntries),
            sourceMode: .localAndDemo, isDemoData: true
        )
    }

    // MARK: - Private Checkers & Helpers

    private static func checkGlossaryCompliance(
        subject: String, body: String, entries: [TranslationGlossaryEntry], isZh: Bool
    ) -> [ConsistencyAuditFinding] {
        var out: [ConsistencyAuditFinding] = []
        let bodyIsZh = detectLanguageLabel(text: body, fallbackLocale: "en").contains("ZH")

        for entry in entries {
            let source = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let target = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !source.isEmpty else { continue }

            if entry.effectivePreserveOriginal {
                for (field, text) in [(ConsistencyTargetField.subject, subject), (ConsistencyTargetField.body, body)] {
                    if let matched = firstCaseInsensitiveMismatch(term: source, in: text) {
                        out.append(ConsistencyAuditFinding(
                            id: "local-glossary-case-\(field.rawValue)-\(slug(source))",
                            category: .glossaryDrift, severity: .high, field: field,
                            title: isZh ? "术语大小写违背锁定规则（\(matched)）" : "Glossary Casing Drift (\(matched) ≠ \(source))",
                            foundText: matched, suggestedText: source,
                            sourceReference: isZh ? "术语库规则：\(source)（严格保留原文）" : "Glossary Rule: \(source) (Preserve Original)",
                            bilingualRationale: isZh ? "术语词库已锁定「\(source)」需保留原文大小写，当前写法「\(matched)」不一致。" : "\"\(source)\" is locked in Translation Glossary with exact casing; replace \"\(matched)\" with \"\(source)\"."
                        ))
                    }
                }
            } else if !target.isEmpty {
                let subjHasSource = containsWordBounded(source, in: subject)
                let subjHasTarget = subject.localizedCaseInsensitiveContains(target)
                let bodyHasSource = containsWordBounded(source, in: body)
                let bodyHasTarget = body.localizedCaseInsensitiveContains(target)

                if subjHasSource && !subjHasTarget && bodyHasTarget {
                    out.append(ConsistencyAuditFinding(
                        id: "local-glossary-subj-align-\(slug(source))",
                        category: .glossaryDrift, severity: .medium, field: .subject,
                        title: isZh ? "主题与正文术语未对齐（\(source) vs \(target)）" : "Subject vs Body Glossary Drift (\(source) vs \(target))",
                        foundText: source, suggestedText: target, sourceReference: "\(source) → \(target)",
                        bilingualRationale: isZh ? "正文已采用锁定译法「\(target)」，而主题仍使用「\(source)」，建议同步统一。" : "Body uses locked glossary target \"\(target)\", while Subject still uses \"\(source)\"."
                    ))
                } else if bodyIsZh && bodyHasSource && !bodyHasTarget && targetContainsCjk(target) {
                    out.append(ConsistencyAuditFinding(
                        id: "local-glossary-target-\(slug(source))",
                        category: .glossaryDrift, severity: .medium, field: .body,
                        title: isZh ? "未使用术语库锁定译法（\(source)）" : "Unapplied Glossary Target for \"\(source)\"",
                        foundText: source, suggestedText: target, sourceReference: "\(source) → \(target)",
                        bilingualRationale: isZh ? "中文正文中出现「\(source)」，术语库建议统一使用「\(target)」。" : "Draft uses raw \"\(source)\" in Chinese prose; Translation Glossary maps it to \"\(target)\"."
                    ))
                }
            }
        }
        return out
    }

    private static func checkFactReconciliation(
        subject: String, body: String, sourceText: String?, sourceLabel: String?, isZh: Bool
    ) -> [ConsistencyAuditFinding] {
        var out: [ConsistencyAuditFinding] = []
        let amountPattern = #"(?:USD|EUR|GBP|JPY|CNY|RMB)?\s*[$€£¥₩]\s*\d+(?:[.,]\d+)*|\b\d+(?:[.,]\d+)*\s*(?:USD|EUR|GBP|JPY|CNY|元|美元|欧元|万円|万)"#
        let percentPattern = #"\b\d+(?:\.\d+)?%"#
        let refIdPattern = #"\b(?:INV|PO|QBR|SO|CASE|TICKET|PR)-\d{2,}\b"#

        let subjAmounts = extractTokens(pattern: amountPattern, in: subject)
        let bodyAmounts = extractTokens(pattern: amountPattern, in: body)
        if let firstSubj = subjAmounts.first, let firstBody = bodyAmounts.first {
            let bodyDigits = Set(bodyAmounts.map { normalizedDigits($0) })
            if !bodyDigits.contains(normalizedDigits(firstSubj)) {
                out.append(ConsistencyAuditFinding(
                    id: "local-fact-subj-body-amount", category: .factMismatch, severity: .high, field: .body,
                    title: isZh ? "正文金额与主题不一致（\(firstBody) vs \(firstSubj)）" : "Body Amount Conflicts with Subject (\(firstBody) vs \(firstSubj))",
                    foundText: firstBody, suggestedText: firstSubj,
                    sourceReference: isZh ? "邮件主题：\(firstSubj)" : "Email Subject: \(firstSubj)",
                    bilingualRationale: isZh ? "邮件主题金额为 \(firstSubj)，但正文写入 \(firstBody)，发前请核对两者是否一致。" : "Subject specifies \(firstSubj) while Body writes \(firstBody). Reconcile before sending."
                ))
            }
        }

        guard let sourceText, !sourceText.isEmpty else { return out }
        let evidencePrefix = sourceLabel ?? (isZh ? "回复来源邮件" : "Source Email")

        let sourceAmounts = extractTokens(pattern: amountPattern, in: sourceText)
        let draftAmounts = bodyAmounts + subjAmounts
        if let srcAmt = sourceAmounts.first, let drfAmt = draftAmounts.first {
            let srcDigitsSet = Set(sourceAmounts.map { normalizedDigits($0) })
            if !srcDigitsSet.contains(normalizedDigits(drfAmt)) {
                out.append(ConsistencyAuditFinding(
                    id: "local-fact-source-amount", category: .factMismatch, severity: .high,
                    field: bodyAmounts.contains(drfAmt) ? .body : .subject,
                    title: isZh ? "草稿金额与来信不一致（\(drfAmt) vs \(srcAmt)）" : "Draft Amount Differs from Source Email (\(drfAmt) vs \(srcAmt))",
                    foundText: drfAmt, suggestedText: srcAmt, sourceReference: "\(evidencePrefix): \(srcAmt)",
                    bilingualRationale: isZh ? "来信提及金额为 \(srcAmt)，当前草稿为 \(drfAmt)；若非刻意调价，建议核对一致。" : "Source thread states \(srcAmt), whereas your draft states \(drfAmt). Verify if intentional."
                ))
            }
        }

        let sourcePercents = extractTokens(pattern: percentPattern, in: sourceText)
        let draftPercents = extractTokens(pattern: percentPattern, in: body)
        if sourcePercents.count == 1, draftPercents.count == 1,
           normalizedDigits(sourcePercents[0]) != normalizedDigits(draftPercents[0]) {
            out.append(ConsistencyAuditFinding(
                id: "local-fact-source-percent", category: .factMismatch, severity: .high, field: .body,
                title: isZh ? "百分比数值与来信不一致（\(draftPercents[0]) vs \(sourcePercents[0])）" : "Percentage Differs from Source Email (\(draftPercents[0]) vs \(sourcePercents[0]))",
                foundText: draftPercents[0], suggestedText: sourcePercents[0], sourceReference: "\(evidencePrefix): \(sourcePercents[0])",
                bilingualRationale: isZh ? "来信中的比例为 \(sourcePercents[0])，而草稿中为 \(draftPercents[0])。" : "Source email cites \(sourcePercents[0]) while draft cites \(draftPercents[0])."
            ))
        }

        let sourceIds = extractTokens(pattern: refIdPattern, in: sourceText)
        for drfId in extractTokens(pattern: refIdPattern, in: "\(subject)\n\(body)") {
            let prefix = drfId.split(separator: "-").first.map(String.init) ?? ""
            if let matchingSrc = sourceIds.first(where: { $0.hasPrefix(prefix + "-") && $0.caseInsensitiveCompare(drfId) != .orderedSame }) {
                out.append(ConsistencyAuditFinding(
                    id: "local-fact-refid-\(slug(drfId))", category: .factMismatch, severity: .high,
                    field: body.contains(drfId) ? .body : .subject,
                    title: isZh ? "单号/编号与来信不匹配（\(drfId) vs \(matchingSrc)）" : "Reference ID Mismatch (\(drfId) vs \(matchingSrc))",
                    foundText: drfId, suggestedText: matchingSrc, sourceReference: "\(evidencePrefix): \(matchingSrc)",
                    bilingualRationale: isZh ? "来信中的关联编号为 \(matchingSrc)，草稿却写成 \(drfId)，请确认是否笔误。" : "Source thread references \(matchingSrc) while draft writes \(drfId)."
                ))
                break
            }
        }
        return out
    }

    private static func checkConventionDrift(subject: String, body: String, isZh: Bool) -> [ConsistencyAuditFinding] {
        var out: [ConsistencyAuditFinding] = []
        let combined = "\(subject)\n\(body)"
        let usUkPairs: [(us: String, uk: String)] = [
            ("optimize", "optimise"), ("organize", "organise"), ("analyze", "analyse"),
            ("color", "colour"), ("center", "centre"), ("behavior", "behaviour"),
            ("favor", "favour"), ("canceled", "cancelled"), ("defense", "defence"),
            ("synchronize", "synchronise"),
        ]
        var usHits: [(word: String, field: ConsistencyTargetField)] = []
        var ukHits: [(word: String, field: ConsistencyTargetField)] = []
        for pair in usUkPairs {
            if let hit = firstWordMatch(pair.us, in: body) { usHits.append((hit, .body)) }
            else if let hit = firstWordMatch(pair.us, in: subject) { usHits.append((hit, .subject)) }
            if let hit = firstWordMatch(pair.uk, in: body) { ukHits.append((hit, .body)) }
            else if let hit = firstWordMatch(pair.uk, in: subject) { ukHits.append((hit, .subject)) }
        }
        if !usHits.isEmpty && !ukHits.isEmpty {
            let preferUs = usHits.count >= ukHits.count
            let targetHit = preferUs ? ukHits[0] : usHits[0]
            if let counterpart = usUkPairs.first(where: {
                $0.us.caseInsensitiveCompare(targetHit.word) == .orderedSame
                    || $0.uk.caseInsensitiveCompare(targetHit.word) == .orderedSame
            }) {
                let replacement = preferUs ? counterpart.us : counterpart.uk
                out.append(ConsistencyAuditFinding(
                    id: "local-conv-us-uk-\(slug(targetHit.word))", category: .conventionDrift, severity: .medium, field: targetHit.field,
                    title: isZh ? "混用美式与英式拼写（\(targetHit.word)）" : "Mixed US & UK English Spelling (\(targetHit.word))",
                    foundText: targetHit.word, suggestedText: replacement,
                    sourceReference: preferUs ? "Majority style: US English" : "Majority style: UK English",
                    bilingualRationale: isZh ? "同一封邮件同时出现美式与英式拼写（\(usHits[0].word) / \(ukHits[0].word)），建议统一为「\(replacement)」。" : "Both US (\(usHits[0].word)) and UK (\(ukHits[0].word)) spellings appear in this draft. Unify on \"\(replacement)\"."
                ))
            }
        }

        let ninCount = body.components(separatedBy: "您").count - 1
        let niCount = body.replacingOccurrences(of: "你好", with: "").components(separatedBy: "你").count - 1
        if ninCount > 0 && niCount > 0 {
            out.append(ConsistencyAuditFinding(
                id: "local-conv-zh-nin-ni", category: .conventionDrift, severity: .medium, field: .body,
                title: isZh ? "正文混用敬称「您」与「你」" : "Mixed Chinese Honorifics (您 vs 你)",
                foundText: "你", suggestedText: "您",
                sourceReference: isZh ? "文中已使用「您」\(ninCount) 次" : "Draft already uses formal「您」\(ninCount) time(s)",
                bilingualRationale: isZh ? "同一封商务邮件同时出现「您」与「你」，建议统一称呼以保持敬语一致性。" : "Draft mixes formal「您」and casual「你」in Chinese. Unify on「您」for consistent business register."
            ))
        }

        if (combined.contains("です") || combined.contains("ます")) && (combined.contains("である") || combined.contains("だった")) {
            let found = combined.contains("である") ? "である" : "だった"
            let replacement = found == "である" ? "です" : "でした"
            out.append(ConsistencyAuditFinding(
                id: "local-conv-ja-register", category: .conventionDrift, severity: .medium, field: .body,
                title: isZh ? "日语混用敬体（です/ます）与简体（\(found)）" : "Mixed Japanese Polite/Plain Register (\(found))",
                foundText: found, suggestedText: replacement, sourceReference: "Keigo consistency check",
                bilingualRationale: isZh ? "同一封日语邮件同时混用「です/ます」敬体与「\(found)」简体，建议统一为敬体「\(replacement)」。" : "Japanese draft mixes polite です/ます endings with plain「\(found)」. Unify on「\(replacement)」."
            ))
        }
        return out
    }

    private static func checkAcronymClarity(
        body: String, glossaryEntries: [TranslationGlossaryEntry], isZh: Bool
    ) -> [ConsistencyAuditFinding] {
        let expansions: [(acronym: String, enFull: String, zhFull: String)] = [
            ("UAT", "UAT (User Acceptance Testing)", "UAT（用户验收测试）"),
            ("ETA", "ETA (Estimated Time of Arrival)", "ETA（预计完成时间）"),
            ("EOD", "EOD (End of Day)", "EOD（今日下班前）"),
            ("DPA", "DPA (Data Processing Addendum)", "DPA（数据处理协议）"),
            ("MSA", "MSA (Master Services Agreement)", "MSA（主服务协议）"),
            ("QBR", "QBR (Quarterly Business Review)", "QBR（季度业务复盘）"),
        ]
        var out: [ConsistencyAuditFinding] = []
        let lockedTerms = Set(glossaryEntries.map { $0.source.uppercased() })
        for item in expansions {
            guard out.count < 2 else { break }
            guard containsWordBounded(item.acronym, in: body) else { continue }
            if body.contains("\(item.acronym) (") || body.contains("\(item.acronym)（") || lockedTerms.contains(item.acronym) { continue }
            let suggested = isZh ? item.zhFull : item.enFull
            out.append(ConsistencyAuditFinding(
                id: "local-acronym-\(item.acronym.lowercased())", category: .acronymClarity, severity: .low, field: .body,
                title: isZh ? "内部缩写首次出现未释义（\(item.acronym)）" : "Unexpanded Acronym (\(item.acronym))",
                foundText: item.acronym, suggestedText: suggested,
                bilingualRationale: isZh ? "外部收件人可能不熟悉内部缩写「\(item.acronym)」，首次出现建议补全为「\(suggested)」。" : "External recipients may not recognize \"\(item.acronym)\" immediately; consider expanding on first mention."
            ))
        }
        return out
    }

    private static func resolveSourceText(sourceDetail: MessageDetail?, fullDraftBody: String) -> (label: String, body: String)? {
        if let detail = sourceDetail {
            let cleaned = stripQuotedAndSignature(detail.textBody).editable.trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleaned.isEmpty {
                let subj = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                return (subj.isEmpty ? "Source Email" : subj, "\(subj)\n\(cleaned)")
            }
        }
        let lines = fullDraftBody.components(separatedBy: "\n")
        if let boundary = ComposeQuoteCleanerEngine.findQuoteBoundaryIndex(in: lines), boundary < lines.count {
            let quoted = lines[boundary..<lines.count].map { line -> String in
                var s = line
                while s.hasPrefix(">") { s.removeFirst() }
                return s.trimmingCharacters(in: .whitespaces)
            }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !quoted.isEmpty { return ("Quoted Thread", quoted) }
        }
        return nil
    }

    private static func extractGlossaryCandidates(
        subject: String, body: String, existingGlossary: [TranslationGlossaryEntry], isZh: Bool
    ) -> [ConsistencyGlossaryCandidate] {
        let existingKeys = Set(existingGlossary.map { $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
        let corpus = "\(subject)\n\(body)"
        let known: [(source: String, en: String, zh: String, preserve: Bool, enNote: String, zhNote: String)] = [
            ("Plume Mail", "", "", true, "Product brand name", "产品品牌名称保留原文"),
            ("Responses API", "", "", true, "Streaming protocol API", "流式协议接口名称"),
            ("SLA", "Service Level Agreement (SLA)", "服务级别协议 (SLA)", false, "Customer uptime commitment", "企业服务可用性条款"),
            ("QBR", "Quarterly Business Review (QBR)", "季度业务复盘 (QBR)", false, "Enterprise review meeting", "季度客户业务复盘"),
            ("UAT", "User Acceptance Testing (UAT)", "用户验收测试 (UAT)", false, "Pre-production sign-off", "上线前验收测试阶段"),
        ]
        var out: [ConsistencyGlossaryCandidate] = []
        for item in known where out.count < 3 {
            guard containsWordBounded(item.source, in: corpus), !existingKeys.contains(item.source.lowercased()) else { continue }
            out.append(ConsistencyGlossaryCandidate(
                id: "cand-\(slug(item.source))", sourceTerm: item.source,
                targetTerm: item.preserve ? "" : (isZh ? item.zh : item.en),
                preserveOriginal: item.preserve, note: isZh ? item.zhNote : item.enNote
            ))
        }
        return out
    }

    private static func demoGlossaryCandidates(isZh: Bool, existing: [TranslationGlossaryEntry]) -> [ConsistencyGlossaryCandidate] {
        let existingKeys = Set(existing.map { $0.source.lowercased() })
        let pool: [ConsistencyGlossaryCandidate] = [
            ConsistencyGlossaryCandidate(
                id: "demo-cand-uat", sourceTerm: "UAT",
                targetTerm: isZh ? "用户验收测试 (UAT)" : "User Acceptance Testing (UAT)",
                note: isZh ? "上线前客户验收阶段" : "Pre-launch customer validation phase"
            ),
            ConsistencyGlossaryCandidate(
                id: "demo-cand-qbr", sourceTerm: "QBR",
                targetTerm: isZh ? "季度业务复盘 (QBR)" : "Quarterly Business Review (QBR)",
                note: isZh ? "客户成功季度例会" : "Enterprise recurring alignment review"
            ),
        ]
        return pool.filter { !existingKeys.contains($0.sourceTerm.lowercased()) }
    }

    // MARK: - String & Regex Utilities

    private static func replaceOccurrence(target: String, with replacement: String, in text: String) -> (updated: String, changed: Bool) {
        if let range = text.range(of: target) {
            var copy = text
            copy.replaceSubrange(range, with: replacement)
            return (copy, true)
        }
        if let range = text.range(of: target, options: .caseInsensitive) {
            var copy = text
            copy.replaceSubrange(range, with: replacement)
            return (copy, true)
        }
        return (text, false)
    }

    private static func firstCaseInsensitiveMismatch(term: String, in text: String) -> String? {
        let pattern = "(?<![A-Za-z0-9])\(NSRegularExpression.escapedPattern(for: term))(?![A-Za-z0-9])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        for match in regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) {
            if let r = Range(match.range, in: text) {
                let raw = String(text[r])
                if raw != term { return raw }
            }
        }
        return nil
    }

    private static func containsWordBounded(_ term: String, in text: String) -> Bool {
        firstWordMatch(term, in: text) != nil
    }

    private static func firstWordMatch(_ term: String, in text: String) -> String? {
        let pattern = "(?<![A-Za-z0-9])\(NSRegularExpression.escapedPattern(for: term))(?![A-Za-z0-9])"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              let r = Range(match.range, in: text) else { return nil }
        return String(text[r])
    }

    private static func extractTokens(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap {
            guard let r = Range($0.range, in: text) else { return nil }
            let token = String(text[r]).trimmingCharacters(in: .whitespacesAndNewlines)
            return token.isEmpty ? nil : token
        }
    }

    private static func countFactTokens(in text: String) -> Int {
        extractTokens(pattern: #"(?:[$€£¥₩]\s*\d+(?:[.,]\d+)*|\b\d+(?:\.\d+)?%|\b(?:INV|PO|QBR|SO|CASE|TICKET)-\d+\b|\b20\d{2}-\d{2}-\d{2}\b)"#, in: text).count
    }

    private static func normalizedDigits(_ token: String) -> String { token.filter { $0.isNumber || $0 == "." } }
    private static func targetContainsCjk(_ text: String) -> Bool { text.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) } }

    private static func deduplicateFindings(_ items: [ConsistencyAuditFinding]) -> [ConsistencyAuditFinding] {
        var seen: Set<String> = []
        return items.filter {
            seen.insert("\($0.category.rawValue)|\($0.field.rawValue)|\($0.foundText.lowercased())|\($0.suggestedText.lowercased())").inserted
        }
    }

    private static func computeScore(from findings: [ConsistencyAuditFinding]) -> Int {
        max(10, min(100, 100 - findings.filter(\.isOpen).reduce(0) { $0 + $1.severity.deductionWeight }))
    }

    private static func buildLocalSummary(findings: [ConsistencyAuditFinding], score: Int, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if findings.isEmpty {
            return isZh
                ? "本地一致性核验通过（\(score)/100）：未发现术语违规、金额冲突或语体混用。"
                : "Local consistency check passed (\(score)/100): no glossary drift, numeric conflicts, or convention slips detected."
        }
        return isZh
            ? "检测到 \(findings.count) 处术语、数值或语体不一致（当前一致度 \(score)/100），支持一键对齐修复。"
            : "Detected \(findings.count) consistency issue(s) across glossary, facts, or conventions (score \(score)/100)."
    }

    private static func detectLanguageLabel(text: String, fallbackLocale: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return AppLanguage.from(code: fallbackLocale) == .zhHans ? "ZH-Hans" : "EN" }
        let hasCjk = trimmed.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
        let hasAscii = trimmed.unicodeScalars.filter { (65...90).contains($0.value) || (97...122).contains($0.value) }.count >= 12
        if hasCjk && hasAscii { return "ZH · EN" }
        if hasCjk { return "ZH-Hans" }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(trimmed.prefix(500)))
        if let dominant = recognizer.dominantLanguage, dominant != .undetermined {
            return TranslationTargetLanguage.from(code: dominant.rawValue).aiLanguageCode.uppercased()
        }
        return "EN"
    }

    private static func mapCategory(_ raw: String) -> ConsistencyFindingCategory {
        let lower = raw.lowercased()
        if lower.contains("glossary") { return .glossaryDrift }
        if lower.contains("fact") || lower.contains("number") || lower.contains("date") { return .factMismatch }
        if lower.contains("acronym") { return .acronymClarity }
        return .conventionDrift
    }

    private static func mapSeverity(_ raw: String) -> ConsistencyFindingSeverity {
        let lower = raw.lowercased()
        if lower.contains("high") || lower.contains("critical") { return .high }
        if lower.contains("low") || lower.contains("info") { return .low }
        return .medium
    }

    private static func slug(_ raw: String) -> String {
        String(raw.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }).prefix(24).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    private static func extractJsonObjectString(from rawText: String) -> String? {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let nl = text.firstIndex(of: "\n") { text = String(text[text.index(after: nl)...]) }
            if let end = text.range(of: "```", options: .backwards) { text = String(text[..<end.lowerBound]) }
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return nil }
        return String(text[first...last])
    }
}
