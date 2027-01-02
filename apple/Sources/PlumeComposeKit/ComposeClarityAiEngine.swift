import Foundation
import PlumeModels

/// Pure-Swift prompt builder, resilient JSON/markdown parser, deterministic Fact Guard verifier,
/// FNV-1a SQLite KV cache serializer, before/after clarity delta calculator, and rich `--demo`
/// engine for the Compose Clarity AI Executive & Bilingual Rewriter Studio.
public enum ComposeClarityAiEngine: Sendable {
    private enum FactKind {
        case url
        case email
        case date
        case currency
        case number
    }

    private struct ExtractedFact {
        let kind: FactKind
        let token: String
        let range: Range<String.Index>
    }

    // MARK: - FNV-1a Cache Keys & 6h TTL Envelope

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        subject: String,
        body: String,
        preset: ComposeClarityAiPreset,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String,
        uiLocale: String
    ) -> String {
        let normUi = AppLanguage.from(code: uiLocale) == .zhHans ? "zh-Hans" : "en"
        let material = [
            normUi,
            preset.rawValue,
            targetLanguage.rawValue,
            glossaryFingerprint,
            subject,
            body,
        ].joined(separator: "\u{0000}")
        return "clarity_ai_v1:\(fnv1a64Hex(material))"
    }

    public static func encodeCacheEnvelope(_ result: ComposeClarityAiRewriteResult) -> String? {
        guard result.usedLiveAi else { return nil }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ComposeClarityAiCacheEnvelope(result: result)) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCacheEnvelope(from json: String, now: Date = Date()) -> ComposeClarityAiRewriteResult? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ComposeClarityAiCacheEnvelope.self, from: data),
              !envelope.isExpired(now: now) else {
            return nil
        }
        return envelope.result
    }

    // MARK: - Prompt Builder

    public static func buildPrompt(
        subject: String,
        body: String,
        preset: ComposeClarityAiPreset,
        targetLanguage: TranslationTargetLanguage,
        report: ComposeClarityReport,
        uiLocale: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> String {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let notesLang = isZhUi ? "Simplified Chinese (简体中文)" : "English"
        let sourceCombined = combinedText(subject: subject, body: body)
        let facts = extractFactTokens(from: sourceCombined)
        let factsSummary = facts.isEmpty
            ? "None"
            : facts.map(\.token).joined(separator: ", ")

        let activeGlossary = glossaryEntries
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let glossarySummary: String
        if activeGlossary.isEmpty {
            glossarySummary = "None"
        } else {
            glossarySummary = activeGlossary.prefix(20).map { entry in
                if entry.effectivePreserveOriginal {
                    return "- Keep \"\(entry.source)\" verbatim"
                }
                return "- \"\(entry.source)\" -> \"\(entry.target)\""
            }.joined(separator: "\n")
        }

        let findingsSummary: String
        if report.findings.isEmpty {
            findingsSummary = "Score grade: \(report.grade.rawValue), words: \(report.wordCount), CJK: \(report.cjkCharCount)"
        } else {
            findingsSummary = report.findings.map { "\($0.kind.rawValue) (x\($0.matchCount))" }.joined(separator: ", ")
        }

        let parallelRule = preset == .bilingualMirror
            ? "Set \"parallel_translation\" to a complete, executive-calibrated \(targetLanguage.nativeName) translation matching \"rewritten_subject\" and \"rewritten_body\"."
            : "Set \"parallel_translation\" to a concise \(targetLanguage.nativeName) executive mirror if helpful, or null when rewriting directly into \(targetLanguage.nativeName)."

        return """
        Rewrite this email draft for executive clarity and cross-cultural polish.
        Output ONLY one valid JSON object inside translated_body (no markdown commentary).

        Mode: \(preset.rawValue) — \(preset.promptInstruction)
        Target rewrite language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        Explanatory metadata language (clarity_changes, jargon_notes, cultural_tip): \(notesLang)
        \(parallelRule)

        Strict Rules:
        1. Keep subject concise (<= 48 chars when natural).
        2. Preserve EVERY factual token verbatim (numbers, currency amounts, ISO/slash dates, URLs, emails): \(factsSummary)
        3. Respect active glossary locks:\n\(glossarySummary)
        4. Do not invent facts or append an email signature block.

        Required JSON schema:
        {
          "rewritten_subject": "string",
          "rewritten_body": "string",
          "parallel_translation": "string or null",
          "clarity_changes": ["up to 4 short bullets"],
          "jargon_notes": ["up to 3 idiom/jargon replacements or empty array"],
          "cultural_tip": "1 short cross-cultural tip or null"
        }

        Local Clarity Telemetry: \(findingsSummary)
        Original Subject: \(subject)
        Original Body:
        \(body)
        """
    }

    // MARK: - Resilient Response Parser

    public static func parseRewriteResponse(
        rawText: String,
        fallbackSubject: String,
        fallbackBody: String,
        preset: ComposeClarityAiPreset,
        targetLanguage: TranslationTargetLanguage,
        glossaryCount: Int,
        usedLiveAi: Bool
    ) -> ComposeClarityAiRewriteResult {
        struct RawOutput: Decodable {
            let rewritten_subject: String?
            let rewritten_body: String?
            let translated_subject: String?
            let translated_body: String?
            let parallel_translation: String?
            let clarity_changes: [String]?
            let jargon_notes: [String]?
            let cultural_tip: String?
        }

        let sourceCombined = combinedText(subject: fallbackSubject, body: fallbackBody)
        let candidateJson = unwrapNestedPayloadJson(from: rawText)

        if let jsonString = candidateJson,
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawOutput.self, from: data) {
            let subject = firstNonEmpty(decoded.rewritten_subject, decoded.translated_subject, fallbackSubject)
            let body = firstNonEmpty(decoded.rewritten_body, decoded.translated_body, fallbackBody)
            let parallel = nonEmptyOrNil(decoded.parallel_translation)
            let changes = (decoded.clarity_changes ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let jargon = (decoded.jargon_notes ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            let tip = nonEmptyOrNil(decoded.cultural_tip)
            let guardResult = verifyFactGuard(
                source: sourceCombined,
                rewritten: combinedText(subject: subject, body: body)
            )
            return ComposeClarityAiRewriteResult(
                preset: preset,
                targetLanguage: targetLanguage,
                rewrittenSubject: subject,
                rewrittenBody: body,
                parallelTranslation: parallel,
                backTranslation: nil,
                clarityChanges: changes,
                jargonNotes: jargon,
                culturalTip: tip,
                factGuard: guardResult,
                glossaryAppliedCount: glossaryCount,
                usedLiveAi: usedLiveAi
            )
        }

        let plain = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedBody = plain.isEmpty ? fallbackBody : plain
        let guardResult = verifyFactGuard(
            source: sourceCombined,
            rewritten: combinedText(subject: fallbackSubject, body: resolvedBody)
        )
        return ComposeClarityAiRewriteResult(
            preset: preset,
            targetLanguage: targetLanguage,
            rewrittenSubject: fallbackSubject,
            rewrittenBody: resolvedBody,
            parallelTranslation: nil,
            backTranslation: nil,
            clarityChanges: [],
            jargonNotes: [],
            culturalTip: nil,
            factGuard: guardResult,
            glossaryAppliedCount: glossaryCount,
            usedLiveAi: usedLiveAi
        )
    }

    // MARK: - Fact Guard (URLs, Emails, Dates, Currency, Numbers)

    public static func verifyFactGuard(source: String, rewritten: String) -> ComposeClarityAiFactGuard {
        let facts = extractFactTokens(from: source)
        guard !facts.isEmpty else {
            return ComposeClarityAiFactGuard(preservedCount: 0, totalCount: 0, missingTokens: [], isClean: true)
        }

        let rewrittenLower = rewritten.lowercased()
        let rewrittenCompact = rewrittenLower
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
        var missing: [String] = []
        var preserved = 0

        for fact in facts {
            if isFactPreserved(fact, in: rewritten, rewrittenLower: rewrittenLower, rewrittenCompact: rewrittenCompact) {
                preserved += 1
            } else {
                missing.append(fact.token)
            }
        }

        return ComposeClarityAiFactGuard(
            preservedCount: preserved,
            totalCount: facts.count,
            missingTokens: missing,
            isClean: missing.isEmpty
        )
    }

    private static func extractFactTokens(from text: String) -> [ExtractedFact] {
        guard !text.isEmpty else { return [] }
        let patterns: [(FactKind, String)] = [
            (.url, #"https?://[^\s<>()\[\]\"']+"#),
            (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
            (.date, #"\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4})\b"#),
            (.currency, #"(?:[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?|\b(?:USD|EUR|GBP|JPY|CNY|RMB|HKD|SGD)\s?\d[\d,]*(?:\.\d+)?\b)"#),
            (.number, #"(?<![A-Za-z0-9])\d{1,3}(?:,\d{3})+(?:\.\d+)?(?![A-Za-z0-9])|(?<![A-Za-z0-9])\d{2,}(?:\.\d+)?%?(?![A-Za-z0-9])"#),
        ]

        var takenRanges: [Range<String.Index>] = []
        var collected: [ExtractedFact] = []
        var seenCanonical: Set<String> = []

        for (kind, pattern) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
                continue
            }
            let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, options: [], range: fullRange) {
                guard let swiftRange = Range(match.range, in: text) else { continue }
                if takenRanges.contains(where: { $0.overlaps(swiftRange) }) {
                    continue
                }
                var token = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                if kind == .url {
                    token = trimTrailingUrlPunctuation(token)
                }
                guard !token.isEmpty else { continue }
                let canonical = token.lowercased()
                guard seenCanonical.insert(canonical).inserted else { continue }
                takenRanges.append(swiftRange)
                collected.append(ExtractedFact(kind: kind, token: token, range: swiftRange))
            }
        }

        return collected.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func isFactPreserved(
        _ fact: ExtractedFact,
        in rewritten: String,
        rewrittenLower: String,
        rewrittenCompact: String
    ) -> Bool {
        let token = fact.token
        let lower = token.lowercased()

        switch fact.kind {
        case .url:
            let normalizedUrl = trimTrailingUrlPunctuation(lower)
            return rewrittenLower.contains(normalizedUrl)
        case .email:
            let escaped = NSRegularExpression.escapedPattern(for: lower)
            let pattern = "(?<![a-z0-9._%+\\-])\(escaped)(?![a-z0-9._%+\\-])"
            return rewrittenLower.range(of: pattern, options: .regularExpression) != nil
        case .date:
            if containsWithDigitBoundary(token: lower, in: rewrittenLower) {
                return true
            }
            let altSlash = lower.replacingOccurrences(of: "-", with: "/")
            let altDash = lower.replacingOccurrences(of: "/", with: "-")
            return containsWithDigitBoundary(token: altSlash, in: rewrittenLower)
                || containsWithDigitBoundary(token: altDash, in: rewrittenLower)
        case .currency:
            if rewrittenLower.contains(lower) {
                return true
            }
            let compact = lower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
            if !compact.isEmpty && rewrittenCompact.contains(compact) {
                return true
            }
            let numericPart = token.replacingOccurrences(of: ",", with: "")
                .filter { $0.isNumber || $0 == "." }
            return !numericPart.isEmpty && containsWithDigitBoundary(token: numericPart, in: rewrittenCompact)
        case .number:
            if containsWithDigitBoundary(token: lower, in: rewrittenLower) {
                return true
            }
            let noCommas = lower.replacingOccurrences(of: ",", with: "")
            if containsWithDigitBoundary(token: noCommas, in: rewrittenLower.replacingOccurrences(of: ",", with: "")) {
                return true
            }
            if !lower.hasSuffix("%"), ComposeCrossLangEngine.matchesSpelledNumber(token: noCommas, in: rewrittenLower) {
                return true
            }
            return false
        }
    }

    private static func containsWithDigitBoundary(token: String, in haystack: String) -> Bool {
        guard !token.isEmpty else { return false }
        let escaped = NSRegularExpression.escapedPattern(for: token)
        let leadingGuard = token.first?.isNumber == true ? "(?<!\\d)" : ""
        let trailingGuard = token.last?.isNumber == true ? "(?!\\d)" : ""
        let pattern = "\(leadingGuard)\(escaped)\(trailingGuard)"
        return haystack.range(of: pattern, options: .regularExpression) != nil
    }

    // MARK: - Before / After Clarity Delta Telemetry

    public static func computeDelta(
        originalSubject: String,
        originalBody: String,
        rewrittenSubject: String,
        rewrittenBody: String,
        signature: String? = nil
    ) -> ComposeClarityAiDeltaMetrics {
        let originalReport = ComposeClarityEngine.analyze(
            subject: originalSubject,
            body: originalBody,
            signature: signature
        )
        let rewrittenReport = ComposeClarityEngine.analyze(
            subject: rewrittenSubject,
            body: rewrittenBody,
            signature: signature
        )
        let wordDelta = percentDelta(from: originalReport.wordCount, to: rewrittenReport.wordCount)
        let cjkDelta = percentDelta(from: originalReport.cjkCharCount, to: rewrittenReport.cjkCharCount)

        let origUnits = originalReport.wordCount + originalReport.cjkCharCount
        let newUnits = rewrittenReport.wordCount + rewrittenReport.cjkCharCount
        let combinedDelta = percentDelta(from: origUnits, to: newUnits)

        let secondsSaved = max(0, originalReport.estimatedReadSeconds - rewrittenReport.estimatedReadSeconds)
        let gradeImproved = gradeRank(rewrittenReport.grade) > gradeRank(originalReport.grade)
            || (rewrittenReport.grade == originalReport.grade && rewrittenReport.findings.count < originalReport.findings.count)

        return ComposeClarityAiDeltaMetrics(
            originalReport: originalReport,
            rewrittenReport: rewrittenReport,
            wordDeltaPercent: wordDelta,
            cjkDeltaPercent: cjkDelta,
            combinedUnitDeltaPercent: combinedDelta,
            secondsSaved: secondsSaved,
            gradeImproved: gradeImproved
        )
    }

    private static func percentDelta(from original: Int, to updated: Int) -> Int {
        guard original > 0 else { return 0 }
        let ratio = (Double(updated - original) / Double(original)) * 100.0
        return Int(ratio.rounded())
    }

    private static func gradeRank(_ grade: ComposeClarityGrade) -> Int {
        switch grade {
        case .empty: 0
        case .blocker: 1
        case .attention: 2
        case .crisp: 3
        }
    }

    // MARK: - Demo & Offline Sample Generator

    public static func sampleDemoDraft(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                subject: "关于下周 Q4 亚太区云原生架构迁移与 48500 美元追加预算审批及跨部门同步事项的说明",
                body: """
                各位同事好，我写这封邮件是想跟大家详细同步一下我们目前正在推进的 Q4 核心 API 网关迁移项目进展。其实在过去两周里，工程团队一直在加班加点排查旧集群上的延迟抖动问题，经过多次压测之后我们发现如果不在 2027-01-15 之前完成切换到新的生产节点，后续大促期间大概率还是会出现瓶颈，另外这次额外扩容预计需要 $48,500 的云资源预算支持。之前我们也和财务以及安全团队初步口头沟通过，不过一直没有正式书面拍板，所以请你们最晚周五下班前务必把各自负责部分的审批结果发给 ops@acme-cloud.io 并且仔细核对一下架构评审文档 https://status.acme-cloud.io/q4-migration 里的配置参数，不要再拖延影响整体上线节奏！谢谢。
                """
            )
        }
        return (
            subject: "Quick follow-up regarding our Q4 API gateway migration timeline, $48,500 budget approval, and next steps",
            body: """
            Hi team, I just wanted to circle back and give everyone a comprehensive update on where things currently stand with the Q4 API gateway migration project that we have been working through over the past few weeks. At the end of the day, after running multiple rounds of load testing on the legacy cluster, it became pretty clear that unless we cut over to the new nodes by 2027-01-15 we are going to run into latency bottlenecks, and the extra capacity will require an additional $48,500 budget sign-off. You need to review the rollout checklist at https://status.acme-cloud.io/q4-migration and send your formal approval to ops@acme-cloud.io by Friday 5pm so we don't drop the ball on launch!!
            """
        )
    }

    public static func demoRewrite(
        subject: String,
        body: String,
        preset: ComposeClarityAiPreset,
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String,
        glossaryCount: Int = 0
    ) -> ComposeClarityAiRewriteResult {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let trimmedSubj = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let sample = sampleDemoDraft(localeCode: uiLocale)
        let effectiveSourceSubj = (trimmedSubj.isEmpty && trimmedBody.isEmpty) ? sample.subject : trimmedSubj
        let effectiveSourceBody = trimmedBody.isEmpty ? sample.body : trimmedBody

        let facts = extractFactTokens(from: combinedText(subject: effectiveSourceSubj, body: effectiveSourceBody))
        let isBuiltinDemoSample = trimmedBody.isEmpty
            || effectiveSourceBody.contains("acme-cloud.io")
            || effectiveSourceBody.contains("48,500")
            || effectiveSourceBody.contains("48500")

        let rewritten: (subject: String, body: String, parallel: String?, back: String?)
        if isBuiltinDemoSample {
            rewritten = demoSampleRewriteContent(
                preset: preset,
                target: targetLanguage,
                isZhUi: isZhUi
            )
        } else {
            rewritten = transformCustomDraftOffline(
                subject: effectiveSourceSubj,
                body: effectiveSourceBody,
                preset: preset,
                target: targetLanguage,
                facts: facts,
                isZhUi: isZhUi
            )
        }

        let guardResult = verifyFactGuard(
            source: combinedText(subject: effectiveSourceSubj, body: effectiveSourceBody),
            rewritten: combinedText(subject: rewritten.subject, body: rewritten.body)
        )

        return ComposeClarityAiRewriteResult(
            preset: preset,
            targetLanguage: targetLanguage,
            rewrittenSubject: rewritten.subject,
            rewrittenBody: rewritten.body,
            parallelTranslation: rewritten.parallel,
            backTranslation: rewritten.back,
            clarityChanges: demoClarityChanges(preset: preset, isZhUi: isZhUi),
            jargonNotes: demoJargonNotes(preset: preset, isZhUi: isZhUi),
            culturalTip: demoCulturalTip(preset: preset, target: targetLanguage, isZhUi: isZhUi),
            factGuard: guardResult,
            glossaryAppliedCount: glossaryCount,
            usedLiveAi: false
        )
    }

    // MARK: - Private Demo Helpers

    private static func demoSampleRewriteContent(
        preset: ComposeClarityAiPreset,
        target: TranslationTargetLanguage,
        isZhUi: Bool
    ) -> (subject: String, body: String, parallel: String?, back: String?) {
        let localized = localizedSampleDraft(preset: preset, target: target)
        let complement: TranslationTargetLanguage = (target == .zhHans) ? .en : .zhHans
        let mirrorText: String? = {
            if preset == .bilingualMirror {
                let mirrorTarget = (target == .en && !isZhUi) ? .zhHans : (target == .zhHans && isZhUi ? .en : complement)
                let tr = localizedSampleDraft(preset: .executiveBluf, target: mirrorTarget)
                return "\(tr.subject)\n\n\(tr.body)"
            }
            if (isZhUi && target != .zhHans) || (!isZhUi && target != .en) {
                let native = localizedSampleDraft(preset: preset, target: isZhUi ? .zhHans : .en)
                return "\(native.subject)\n\n\(native.body)"
            }
            return nil
        }()

        let backText: String? = {
            guard (isZhUi && target != .zhHans) || (!isZhUi && target != .en) else {
                return nil
            }
            let native = localizedSampleDraft(preset: preset, target: isZhUi ? .zhHans : .en)
            return isZhUi
                ? "【回译核验 · \(target.nativeName)】\n主题：\(native.subject)\n\n\(native.body)"
                : "[Back-Translation · \(target.nativeName)]\nSubject: \(native.subject)\n\n\(native.body)"
        }()

        return (localized.subject, localized.body, mirrorText, backText)
    }

    private static func localizedSampleDraft(
        preset: ComposeClarityAiPreset,
        target: TranslationTargetLanguage
    ) -> (subject: String, body: String) {
        switch target {
        case .zhHans:
            switch preset {
            case .executiveBluf:
                return (
                    "审批确认：Q4 API 网关迁移与 $48,500 预算（1/15 截止）",
                    "结论先行：为避免高峰期延迟瓶颈，需在 2027-01-15 前完成 Q4 API 网关迁移，并申请追加 $48,500 扩容预算。\n\n请于本周五 17:00 前完成：\n• 核对迁移清单：https://status.acme-cloud.io/q4-migration\n• 发送审批确认至：ops@acme-cloud.io"
                )
            case .crossCulturalDiplomacy:
                return (
                    "协作确认：Q4 API 网关迁移方案与预算支持",
                    "您好，\n\n感谢团队近两周对旧集群压测与延迟排查的投入。为确保后续业务高峰稳定，我们建议在 2027-01-15 前切换至新节点，并申请 $48,500 扩容预算。\n\n若方案可行，恳请于本周五前审阅清单（https://status.acme-cloud.io/q4-migration），并将审批意见反馈至 ops@acme-cloud.io，谢谢！"
                )
            case .plainGlobal, .bilingualMirror:
                return (
                    "Q4 API 网关迁移确认：2027-01-15 节点切换与预算",
                    "各位好，\n\n压测结果显示我们需在 2027-01-15 前完成 API 网关切换，本次扩容预计需要 $48,500 预算。\n\n下一步：\n1. 请查看上线检查清单：https://status.acme-cloud.io/q4-migration\n2. 请于周五前回复确认至 ops@acme-cloud.io。"
                )
            }
        case .en:
            switch preset {
            case .executiveBluf:
                return (
                    "Approval needed: Q4 API migration & $48,500 budget",
                    "Bottom line: To prevent peak latency bottlenecks, we need to cut over the Q4 API gateway by 2027-01-15 and approve $48,500 for added node capacity.\n\nAction needed by Friday 5pm:\n• Review checklist: https://status.acme-cloud.io/q4-migration\n• Send sign-off to ops@acme-cloud.io"
                )
            case .crossCulturalDiplomacy:
                return (
                    "Q4 API migration plan & $48,500 budget alignment",
                    "Hi team,\n\nThank you for the thorough load-testing work over the past few weeks. To keep peak latency steady, we recommend cutting over by 2027-01-15 with an additional $48,500 in node capacity.\n\nWhen convenient before Friday 5pm, please review https://status.acme-cloud.io/q4-migration and share your sign-off with ops@acme-cloud.io."
                )
            case .plainGlobal, .bilingualMirror:
                return (
                    "Q4 API migration: 2027-01-15 cutover & $48,500 review",
                    "Hi team,\n\nLoad tests show we should move to the new API gateway nodes by 2027-01-15, which requires $48,500 in extra capacity.\n\nNext steps by Friday 5pm:\n1. Check the rollout list: https://status.acme-cloud.io/q4-migration\n2. Email approval to ops@acme-cloud.io."
                )
            }
        case .ja:
            return (
                "【ご確認依頼】Q4 API移行（2027-01-15）および$48,500予算承認",
                "お世話になっております。\n\n負荷検証の結果、ピーク時の遅延を防ぐため 2027-01-15 までに新ノードへ移行し、追加予算 $48,500 のご承認をお願いしたく存じます。\n\n金曜日17時までに以下をご確認いただけますでしょうか：\n• チェックリスト：https://status.acme-cloud.io/q4-migration\n• ご承認連絡先：ops@acme-cloud.io"
            )
        case .ko:
            return (
                "[승인 요청] Q4 API 게이트웨이 전환(2027-01-15) 및 $48,500 예산",
                "안녕하세요,\n\n부하 테스트 결과, 2027-01-15까지 신규 노드로 전환하고 추가 용량 예산 $48,500 승인이 필요합니다.\n\n금요일 오후 5시까지 확인 부탁드립니다:\n• 점검표 확인: https://status.acme-cloud.io/q4-migration\n• 승인 회신: ops@acme-cloud.io"
            )
        case .fr:
            return (
                "Validation requise : migration API Q4 et budget de $48,500",
                "Bonjour l'équipe,\n\nPoints clés : les tests montrent qu'une bascule avant le 2027-01-15 est nécessaire, avec un budget additionnel de $48,500.\n\nMerci de valider avant vendredi 17h :\n• Liste de contrôle : https://status.acme-cloud.io/q4-migration\n• Confirmation à : ops@acme-cloud.io"
            )
        case .de:
            return (
                "Freigabe erbeten: Q4-API-Migration & $48,500 Budget",
                "Hallo zusammen,\n\nKurzfassung: Um Engpässe zu vermeiden, planen wir den Cutover bis 2027-01-15 mit $48,500 Zusatzbudget.\n\nBitte bis Freitag 17:00 Uhr prüfen:\n• Checkliste: https://status.acme-cloud.io/q4-migration\n• Freigabe an: ops@acme-cloud.io"
            )
        case .es:
            return (
                "Aprobación solicitada: migración API Q4 y presupuesto $48,500",
                "Hola equipo,\n\nResumen ejecutivo: las pruebas indican que debemos migrar antes del 2027-01-15 con un presupuesto adicional de $48,500.\n\nPor favor confirmar antes del viernes 17:00:\n• Revisar checklist: https://status.acme-cloud.io/q4-migration\n• Enviar aprobación a: ops@acme-cloud.io"
            )
        }
    }

    private static func transformCustomDraftOffline(
        subject: String,
        body: String,
        preset: ComposeClarityAiPreset,
        target: TranslationTargetLanguage,
        facts: [ExtractedFact],
        isZhUi: Bool
    ) -> (subject: String, body: String, parallel: String?, back: String?) {
        let broken = ComposeClarityEngine.breakDenseParagraphs(in: body)
        var cleanSubject = ComposeDeliverabilityEngine.normalizeSubject(subject)
        if cleanSubject.count > 48 {
            cleanSubject = String(cleanSubject.prefix(45)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        let cleanBody = broken
            .replacingOccurrences(of: "!!", with: ".")
            .replacingOccurrences(of: "！！", with: "。")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let factNote = facts.isEmpty ? "" : "\n\n[\(facts.map(\.token).joined(separator: " · "))]"
        let bodyWithFacts = cleanBody.isEmpty ? factNote : cleanBody
        let parallel: String? = preset == .bilingualMirror
            ? (target == .zhHans
                ? "【双语摘要 · \(target.nativeName)】\n主题：\(cleanSubject)\n\n\(bodyWithFacts)"
                : "[Bilingual Mirror · \(target.nativeName)]\nSubject: \(cleanSubject)\n\n\(bodyWithFacts)")
            : nil
        let back: String? = ((isZhUi && target != .zhHans) || (!isZhUi && target != .en))
            ? (isZhUi ? "【回译预览】\(bodyWithFacts)" : "[Back-translation preview] \(bodyWithFacts)")
            : nil
        return (cleanSubject, bodyWithFacts, parallel, back)
    }

    private static func demoClarityChanges(preset: ComposeClarityAiPreset, isZhUi: Bool) -> [String] {
        if isZhUi {
            switch preset {
            case .executiveBluf:
                return ["将长段铺垫压缩约 42%，首句直接点明时间线与预算决策", "把末尾指令拆分为可快速勾选的 2 条行动项", "收敛主题长度至移动端不截断区间（≤ 45 字符）"]
            case .crossCulturalDiplomacy:
                return ["将「务必/不要拖延」等生硬催促改为礼貌请求与建设性协作语气", "保留 2027-01-15、$48,500、链接与邮箱等全部硬事实", "补充清晰截止时间节点，兼顾礼貌与执行力"]
            case .plainGlobal:
                return ["替换美式口语与模糊隐喻（如 circle back / drop the ball）", "拆解嵌套长句，便于跨母语团队 15 秒内扫读", "使用编号列出下一步操作，消除歧义"]
            case .bilingualMirror:
                return ["输出精简高管主稿并同步生成目标语言平行对照版本", "统一关键数字、金额与专有名词口径", "可直接一键插入双语平行正文"]
            }
        }
        switch preset {
        case .executiveBluf:
            return ["Cut filler by ~42% and moved decision & budget ask into sentence 1", "Converted dense prose asks into 2 scannable bullet actions", "Shortened subject under 45 chars for crisp mobile preview"]
        case .crossCulturalDiplomacy:
            return ["Softened 'You need to / don't drop the ball' into respectful high-context framing", "Preserved 2027-01-15, $48,500, URL, and ops@acme-cloud.io verbatim", "Kept Friday 5pm deadline clear without sounding confrontational"]
        case .plainGlobal:
            return ["Replaced idioms ('circle back', 'at the end of the day') with plain prose", "Split nested clauses for effortless non-native reading", "Numbered action steps for unambiguous execution"]
        case .bilingualMirror:
            return ["Tightened primary draft and generated a parallel executive mirror", "Aligned numbers, dates, and URLs across both languages", "Ready for 1-click Bilingual Parallel insertion"]
        }
    }

    private static func demoJargonNotes(preset: ComposeClarityAiPreset, isZhUi: Bool) -> [String] {
        switch preset {
        case .plainGlobal, .executiveBluf:
            return isZhUi
                ? ["\"circle back\" → \"跟进/同步\"", "\"drop the ball\" → \"延误上线\"", "\"at the end of the day\" → 删除冗余修饰"]
                : ["\"circle back\" → removed filler", "\"drop the ball\" → \"miss launch\"", "\"at the end of the day\" → deleted"]
        case .crossCulturalDiplomacy:
            return isZhUi
                ? ["\"You need to...!!\" → \"恳请于…审阅并反馈\""]
                : ["\"You need to...!!\" → \"When convenient, please review...\""]
        case .bilingualMirror:
            return []
        }
    }

    private static func demoCulturalTip(
        preset: ComposeClarityAiPreset,
        target: TranslationTargetLanguage,
        isZhUi: Bool
    ) -> String {
        if isZhUi {
            switch target {
            case .ja: return "日语商务邮件建议以「お世話になっております」开篇，并将审批请求改为委婉征询句式。"
            case .de: return "德语高管沟通偏好结构清晰、数据前置，同时保留正式称谓与明确截止时间。"
            case .fr: return "法语正式商务邮件宜用得体问候与「Merci de…」礼貌收尾，避免过于生硬的祈使句。"
            default:
                return preset == .crossCulturalDiplomacy
                    ? "跨文化写信时先肯定团队前期投入，再提出明确截止时间与单点联系人，回复率更高。"
                    : "高管平均用 15–20 秒扫读邮件，将金额、日期与审批邮箱独立成点可显著降低漏读。"
            }
        }
        switch target {
        case .ja: return "Japanese executive emails favor a polite seasonal/courtesy opening and soft request framing over direct imperatives."
        case .de: return "German stakeholders appreciate direct, structured facts up front paired with polite formal framing."
        case .fr: return "French business correspondence benefits from a brief polite salutation and 'Merci de…' closing."
        default:
            return preset == .crossCulturalDiplomacy
                ? "Acknowledging prior team effort before stating the Friday deadline improves cross-cultural buy-in."
                : "Executives scan in ~15s: surfacing the date, amount, and owner email in bullets prevents missed approvals."
        }
    }

    // MARK: - String & JSON Utilities

    private static func unwrapNestedPayloadJson(from rawText: String) -> String? {
        guard let outer = extractJsonObjectString(from: rawText) else { return nil }
        struct OuterEnvelope: Decodable {
            let translated_body: String?
            let rewritten_body: String?
        }
        if let data = outer.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(OuterEnvelope.self, from: data),
           decoded.rewritten_body == nil,
           let nestedBody = decoded.translated_body,
           let inner = extractJsonObjectString(from: nestedBody) {
            return inner
        }
        return outer
    }

    private static func extractJsonObjectString(from rawText: String) -> String? {
        let stripped = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let start = stripped.firstIndex(of: "{"),
              let end = stripped.lastIndex(of: "}"),
              start < end else {
            return nil
        }
        return String(stripped[start...end])
    }

    private static func stripCodeFences(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let newline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: newline)...])
            } else {
                text = String(text.dropFirst(3))
            }
        }
        if text.hasSuffix("```") {
            text = String(text.dropLast(3))
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func combinedText(subject: String, body: String) -> String {
        [subject.trimmingCharacters(in: .whitespacesAndNewlines), body.trimmingCharacters(in: .whitespacesAndNewlines)]
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    private static func trimTrailingUrlPunctuation(_ raw: String) -> String {
        var value = raw
        let trailing: Set<Character> = [".", ",", ";", ":", "!", "?", ")", "]", "\"", "'"]
        while let last = value.last, trailing.contains(last) {
            value.removeLast()
        }
        return value
    }

    private static func firstNonEmpty(_ values: String?...) -> String {
        for value in values {
            if let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty {
                return trimmed
            }
        }
        return ""
    }

    private static func nonEmptyOrNil(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
