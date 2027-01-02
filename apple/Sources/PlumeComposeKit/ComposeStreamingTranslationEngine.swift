import Foundation
import PlumeModels

/// Pure engine for Compose live Responses API streaming translation, blind back-translation,
/// incremental `SUBJECT:` + body parsing, SQLite glossary compliance auditing, fidelity verdicts,
/// and deterministic `--demo` chunked streaming plans.
public enum ComposeStreamingTranslationEngine: Sendable {
    public struct PromptBundle: Sendable, Equatable {
        public let system: String
        public let prompt: String

        public init(system: String, prompt: String) {
            self.system = system
            self.prompt = prompt
        }
    }

    public struct ParsedDraft: Sendable, Equatable {
        public let subject: String?
        public let body: String

        public init(subject: String?, body: String) {
            self.subject = subject
            self.body = body
        }
    }

    public struct DemoStreamPlan: Sendable, Equatable {
        public let reasoningChunks: [String]
        public let textChunks: [String]
        public let fullText: String

        public init(reasoningChunks: [String], textChunks: [String], fullText: String) {
            self.reasoningChunks = reasoningChunks
            self.textChunks = textChunks
            self.fullText = fullText
        }
    }

    // MARK: - Prompt Builders

    /// Builds system + user prompts for streaming forward translation via `ai.complete_text_stream`.
    /// Uses a streaming-friendly plain-text wire format (`SUBJECT: ...` + blank line + body) so
    /// translated prose renders smoothly token-by-token without raw JSON punctuation.
    public static func buildForwardPrompts(
        subject: String,
        body: String,
        includeSubject: Bool,
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister,
        glossary: [TranslationGlossaryParam],
        enforceGlossary: Bool,
        localeCode: String
    ) -> PromptBundle {
        let trimmedSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldTranslateSubject = includeSubject && !trimmedSubject.isEmpty
        let directive = ComposeCrossLangEngine.aiTargetDirective(target: target, register: register)

        var systemLines: [String] = [
            "You are an expert bilingual executive email translator.",
            "Target & cultural register: \(directive)",
            "Preserve all numbers, dates, times, currency amounts, percentages, URLs, email addresses, and proper nouns verbatim.",
            "Maintain clear paragraph breaks and natural salutations/sign-offs appropriate to the target culture.",
        ]

        if shouldTranslateSubject {
            systemLines.append(
                "Output format (strict): Put the translated subject on the VERY FIRST LINE starting with exactly `SUBJECT: `, followed by ONE blank line, followed immediately by the translated email body. Do NOT wrap in markdown code fences and do NOT add commentary."
            )
        } else {
            systemLines.append(
                "Output format (strict): Output ONLY the translated email body directly. Do NOT add a SUBJECT header, markdown fences, or explanatory notes."
            )
        }

        let matchedGlossary = relevantGlossaryEntries(
            for: shouldTranslateSubject ? "\(trimmedSubject)\n\(body)" : body,
            from: glossary
        )
        if !matchedGlossary.isEmpty {
            let strictness = enforceGlossary
                ? "CRITICAL GLOSSARY ENFORCEMENT: Every listed terminology lock MUST appear verbatim in your output — zero paraphrasing or substitution allowed."
                : "Honor the locked terminology rules below accurately whenever the source term appears:"
            systemLines.append(strictness)
            for item in matchedGlossary.prefix(30) {
                let targetDesc: String
                if item.preserveOriginal || (item.target?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) {
                    targetDesc = "KEEP ORIGINAL VERBATIM (`\(item.source)`)"
                } else {
                    targetDesc = "`\(item.target ?? item.source)`"
                }
                if let note = item.note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    systemLines.append("- `\(item.source)` -> \(targetDesc) (\(note))")
                } else {
                    systemLines.append("- `\(item.source)` -> \(targetDesc)")
                }
            }
        }

        if AppLanguage.from(code: localeCode) == .zhHans {
            systemLines.append("Keep reasoning concise and focused on register, honorific, and terminology choices.")
        }

        var promptParts: [String] = []
        if shouldTranslateSubject {
            promptParts.append("SUBJECT: \(trimmedSubject)")
        }
        if !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            promptParts.append("BODY:\n\(body)")
        }
        let userPrompt = promptParts.joined(separator: "\n\n")

        return PromptBundle(
            system: systemLines.joined(separator: "\n"),
            prompt: userPrompt
        )
    }

    /// Builds system + user prompts for strict blind back-translation via `ai.complete_text_stream`.
    /// Translates ONLY the target-language output back into `backTarget` without peeking at the
    /// author's original draft so tone, nuance, and commitment drift surface honestly.
    public static func buildBackTranslationPrompts(
        translatedSubject: String?,
        translatedBody: String,
        backTarget: TranslationTargetLanguage,
        localeCode: String
    ) -> PromptBundle {
        let trimmedSubject = translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasSubject = !trimmedSubject.isEmpty
        let directive = ComposeCrossLangEngine.aiBackTranslateDirective(backTarget: backTarget)

        var systemLines: [String] = [
            "You perform strict blind back-translation for high-stakes business email verification.",
            "Target back-translation language & rule: \(directive)",
            "Translate ONLY what is literally expressed in the provided message. Never invent missing context or soften harsh phrasing — preserve the exact level of politeness, hedging, urgency, deadlines, numbers, currencies, and obligations.",
        ]

        if hasSubject {
            systemLines.append(
                "Output format (strict): Put the back-translated subject on the VERY FIRST LINE starting with exactly `SUBJECT: `, followed by ONE blank line, followed by the back-translated body. No markdown fences or commentary."
            )
        } else {
            systemLines.append(
                "Output format (strict): Output ONLY the back-translated email body directly. No headers, markdown fences, or commentary."
            )
        }

        if AppLanguage.from(code: localeCode) == .zhHans {
            systemLines.append("Keep any reasoning notes focused on tone fidelity, obligations, and potential ambiguity.")
        }

        var promptParts: [String] = []
        if hasSubject {
            promptParts.append("SUBJECT: \(trimmedSubject)")
        }
        promptParts.append("BODY:\n\(translatedBody)")

        return PromptBundle(
            system: systemLines.joined(separator: "\n"),
            prompt: promptParts.joined(separator: "\n\n")
        )
    }

    // MARK: - Incremental Streaming Parser

    /// Incrementally splits optional `SUBJECT:` header + body from a partially or fully streamed draft.
    public static func parseStreamedDraft(
        raw: String,
        expectsSubject: Bool
    ) -> ParsedDraft {
        let normalized = stripCodeFences(
            raw
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
        )

        guard expectsSubject else {
            let cleanedBody = trimLeadingBlankLines(normalized)
            return ParsedDraft(subject: nil, body: cleanedBody)
        }

        let lines = normalized.components(separatedBy: "\n")
        guard let firstNonEmptyIdx = lines.firstIndex(where: {
            !$0.trimmingCharacters(in: .whitespaces).isEmpty
        }) else {
            return ParsedDraft(subject: nil, body: "")
        }

        let firstLine = lines[firstNonEmptyIdx]
        let trimmedFirst = firstLine.trimmingCharacters(in: .whitespaces)

        if let subjectText = extractSubjectPrefix(trimmedFirst) {
            let finalSubject = subjectText.isEmpty ? nil : subjectText
            var bodyStart = firstNonEmptyIdx + 1
            while bodyStart < lines.count {
                let candidate = lines[bodyStart].trimmingCharacters(in: .whitespaces)
                if candidate.isEmpty || candidate == "---" {
                    bodyStart += 1
                } else {
                    break
                }
            }
            let bodyText: String
            if bodyStart < lines.count {
                bodyText = lines[bodyStart...].joined(separator: "\n")
            } else {
                bodyText = ""
            }
            return ParsedDraft(subject: finalSubject, body: bodyText)
        }

        // Still receiving the very beginning of the `SUBJECT:` label before the colon arrives.
        let hasMoreLines = firstNonEmptyIdx + 1 < lines.count
        if !hasMoreLines && isPartialSubjectLabel(trimmedFirst) {
            return ParsedDraft(subject: nil, body: "")
        }

        // Model emitted body directly without a SUBJECT: prefix.
        return ParsedDraft(subject: nil, body: trimLeadingBlankLines(normalized))
    }

    // MARK: - Glossary Compliance Audit & Fidelity Verdict

    /// Audits matched enabled glossary rules against the original & translated text.
    public static func auditGlossaryCompliance(
        originalText: String,
        translatedText: String,
        entries: [TranslationGlossaryParam]
    ) -> [ComposeGlossaryComplianceItem] {
        let trimmedOriginal = originalText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTranslated = translatedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedOriginal.isEmpty, !trimmedTranslated.isEmpty, !entries.isEmpty else {
            return []
        }

        let matched = relevantGlossaryEntries(for: trimmedOriginal, from: entries)
        var results: [ComposeGlossaryComplianceItem] = []

        for entry in matched {
            let source = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let target = entry.target?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let isLockOriginal = entry.preserveOriginal || target.isEmpty

            if isLockOriginal {
                let present = containsTerm(source, in: trimmedTranslated)
                results.append(
                    ComposeGlossaryComplianceItem(
                        sourceTerm: source,
                        expectedTarget: source,
                        status: present ? .lockedUntranslated : .drifted
                    )
                )
            } else {
                let matchedTarget = matchesExpectedTarget(target, in: trimmedTranslated)
                results.append(
                    ComposeGlossaryComplianceItem(
                        sourceTerm: source,
                        expectedTarget: target,
                        status: matchedTarget ? .honored : .drifted
                    )
                )
            }
        }
        return results
    }

    /// Evaluates an overall fidelity & fact-guard verdict for a blind back-translation.
    public static func evaluateBackTranslationVerdict(
        originalBody: String,
        backTranslatedBody: String,
        factWarnings: [String],
        compliance: [ComposeGlossaryComplianceItem]
    ) -> ComposeBackTranslationVerdict {
        let origTrimmed = originalBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let backTrimmed = backTranslatedBody.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !backTrimmed.isEmpty else {
            return .riskyDrift
        }

        let backFactWarnings = ComposeCrossLangEngine.verifyFactualPreservation(
            original: origTrimmed,
            translated: backTrimmed
        )
        let hasDriftedGlossary = compliance.contains { $0.status == .drifted }

        if !factWarnings.isEmpty || !backFactWarnings.isEmpty || hasDriftedGlossary {
            return .riskyDrift
        }

        let origLen = max(1, origTrimmed.count)
        let backLen = backTrimmed.count
        let ratio = Double(backLen) / Double(origLen)

        if origLen >= 40 && (ratio < 0.42 || ratio > 2.45) {
            return .minorNuance
        }

        if hasPolarityDrift(original: origTrimmed, backTranslated: backTrimmed) {
            return .riskyDrift
        }

        if origLen >= 30 && (ratio < 0.62 || ratio > 1.75) {
            return .minorNuance
        }

        return .exact
    }

    // MARK: - Deterministic `--demo` Streaming Plans

    /// Builds a deterministic chunked forward streaming plan (reasoning + translated text) for `--demo`.
    public static func buildDemoForwardPlan(
        subject: String,
        body: String,
        includeSubject: Bool,
        target: TranslationTargetLanguage,
        register: ComposeCulturalRegister,
        glossary: [TranslationGlossaryParam],
        enforceGlossary: Bool,
        localeCode: String
    ) -> DemoStreamPlan {
        let trimmedSubj = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let shouldTranslateSubject = includeSubject && !trimmedSubj.isEmpty
        let demoOut = ComposeCrossLangEngine.demoTranslate(
            subject: shouldTranslateSubject ? trimmedSubj : "",
            body: body,
            target: target,
            register: register
        )

        let sourceCombined = shouldTranslateSubject ? "\(trimmedSubj)\n\(body)" : body
        let matchedGlossary = relevantGlossaryEntries(for: sourceCombined, from: glossary)

        var bodyText = demoOut.body
        if !matchedGlossary.isEmpty {
            let missingRequired = matchedGlossary.compactMap { item -> String? in
                let expected = (item.preserveOriginal || (item.target?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true))
                    ? item.source
                    : (item.target ?? item.source)
                return matchesExpectedTarget(expected, in: bodyText) ? nil : expected
            }
            if !missingRequired.isEmpty {
                let joinedTerms = missingRequired.joined(separator: " / ")
                let noteLine = target == .zhHans
                    ? "\n\n（术语锁定：\(joinedTerms)）"
                    : "\n\n[\(joinedTerms)]"
                bodyText += noteLine
            }
        }

        let fullText: String
        if shouldTranslateSubject, let demoSubj = demoOut.subject, !demoSubj.isEmpty {
            fullText = "SUBJECT: \(demoSubj)\n\n\(bodyText)"
        } else {
            fullText = bodyText
        }

        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let registerTitle = register.localizedTitle(localeCode: localeCode)
        let glossaryNote: String
        if matchedGlossary.isEmpty {
            glossaryNote = isZh
                ? "• 术语锁定检查：正文未命中冲突术语，已原样保留全部数字、日期与联系方式。"
                : "• Glossary & Fact Guard: Preserving all numbers, dates, currencies, and contact addresses verbatim."
        } else {
            let termsList = matchedGlossary.prefix(4).map(\.source).joined(separator: ", ")
            if enforceGlossary {
                glossaryNote = isZh
                    ? "• 强制术语锁定（\(matchedGlossary.count) 项）：严格按词库输出 \(termsList)。"
                    : "• Strict Glossary Enforcement (\(matchedGlossary.count) rules): Locking \(termsList) verbatim."
            } else {
                glossaryNote = isZh
                    ? "• 自动注入 SQLite 术语库（\(matchedGlossary.count) 项）：已对齐 \(termsList)。"
                    : "• Auto-injected SQLite Glossary (\(matchedGlossary.count) rules): Aligning \(termsList)."
            }
        }

        let reasoningChunks: [String] = isZh
            ? [
                "• 目标语言与文化语气：校准为「\(target.nativeName) · \(registerTitle)」，匹配商务收发语境与礼貌称谓。",
                "• 句式与礼仪柔化：保留原意与承诺边界，优化开场问候与收尾敬辞。",
                glossaryNote,
            ]
            : [
                "• Cultural Register: Calibrating to \(target.nativeName) (\(registerTitle)) with idiomatic business salutations.",
                "• Nuance & Etiquette: Preserving commitments and hedging tone without over-promising.",
                glossaryNote,
            ]

        return DemoStreamPlan(
            reasoningChunks: reasoningChunks,
            textChunks: splitIntoStreamingChunks(fullText, targetChunkSize: 12),
            fullText: fullText
        )
    }

    /// Builds a deterministic chunked blind back-translation plan for `--demo`.
    public static func buildDemoBackPlan(
        translatedSubject: String?,
        translatedBody: String,
        originalSubject: String,
        originalBody: String,
        backTarget: TranslationTargetLanguage,
        register: ComposeCulturalRegister,
        localeCode: String
    ) -> DemoStreamPlan {
        let demoBack = ComposeCrossLangEngine.demoBackTranslate(
            translatedSubject: translatedSubject,
            translatedBody: translatedBody,
            originalSubject: originalSubject,
            originalBody: originalBody,
            backTarget: backTarget,
            register: register
        )

        let fullText: String
        if let subj = demoBack.subject, !subj.isEmpty {
            fullText = "SUBJECT: \(subj)\n\n\(demoBack.body)"
        } else {
            fullText = demoBack.body
        }

        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let reasoningChunks: [String] = isZh
            ? [
                "• 盲回译核验：仅依据外文译稿直译回 \(backTarget.nativeName)，不参考原始草稿。",
                "• 语义与事实复核：核对承诺时间节点、金额数字及委婉措辞是否出现偏移。",
            ]
            : [
                "• Blind Back-Translation: Translating exclusively from target output back into \(backTarget.nativeName).",
                "• Fidelity Audit: Verifying deadlines, numerical commitments, and diplomatic register alignment.",
            ]

        return DemoStreamPlan(
            reasoningChunks: reasoningChunks,
            textChunks: splitIntoStreamingChunks(fullText, targetChunkSize: 12),
            fullText: fullText
        )
    }

    // MARK: - Private Helpers

    private static func relevantGlossaryEntries(
        for text: String,
        from entries: [TranslationGlossaryParam]
    ) -> [TranslationGlossaryParam] {
        var seen = Set<String>()
        var matched: [TranslationGlossaryParam] = []
        for entry in entries {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { continue }
            let key = src.lowercased()
            guard !seen.contains(key) else { continue }
            if containsTerm(src, in: text) {
                seen.insert(key)
                matched.append(entry)
            }
        }
        return matched
    }

    private static func containsTerm(_ term: String, in haystack: String) -> Bool {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }

        let isAsciiWordOnly = trimmed.unicodeScalars.allSatisfy { scalar in
            (0x0030...0x0039).contains(scalar.value)
                || (0x0041...0x005A).contains(scalar.value)
                || (0x0061...0x007A).contains(scalar.value)
                || scalar.value == 0x005F
        }

        if isAsciiWordOnly && trimmed.count <= 5 {
            let escaped = NSRegularExpression.escapedPattern(for: trimmed)
            let pattern = #"(?<![A-Za-z0-9_])"# + escaped + #"(?![A-Za-z0-9_])"#
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                let range = NSRange(location: 0, length: (haystack as NSString).length)
                return regex.firstMatch(in: haystack, range: range) != nil
            }
        }

        return haystack.localizedCaseInsensitiveContains(trimmed)
    }

    private static func matchesExpectedTarget(_ expected: String, in translated: String) -> Bool {
        if containsTerm(expected, in: translated) {
            return true
        }
        // Accept core term before parenthetical abbreviation, e.g. "服务级别协议 (SLA)" -> "服务级别协议".
        if let openParen = expected.firstIndex(of: "(") ?? expected.firstIndex(of: "（") {
            let core = expected[..<openParen].trimmingCharacters(in: .whitespacesAndNewlines)
            if core.count >= 2 && containsTerm(core, in: translated) {
                return true
            }
        }
        return false
    }

    private static func hasPolarityDrift(original: String, backTranslated: String) -> Bool {
        let markers = ["cannot", "can't", "unable", "decline", "cancel", "do not", "don't", "not able", "无法", "不能", "取消", "拒绝", "不便"]
        let origLower = original.lowercased()
        let backLower = backTranslated.lowercased()
        let origHasNeg = markers.contains { origLower.contains($0) }
        let backHasNeg = markers.contains { backLower.contains($0) }
        // Only flag if original contained explicit refusal/negation and back-translation lost all negation cues.
        return origHasNeg && !backHasNeg
    }

    private static func stripCodeFences(_ text: String) -> String {
        var working = text
        let trimmed = working.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") {
                working = String(trimmed[trimmed.index(after: nl)...])
            } else {
                return ""
            }
        }
        if working.hasSuffix("```") {
            working = String(working.dropLast(3))
        }
        return working
    }

    private static func trimLeadingBlankLines(_ text: String) -> String {
        var lines = text.components(separatedBy: "\n")
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeFirst()
        }
        return lines.joined(separator: "\n")
    }

    private static func extractSubjectPrefix(_ line: String) -> String? {
        if line.count >= 8, line.prefix(8).lowercased() == "subject:" {
            return String(line.dropFirst(8)).trimmingCharacters(in: .whitespaces)
        }
        for prefix in ["SUBJECT：", "Subject：", "主题:", "主题："] {
            if line.hasPrefix(prefix) {
                return String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private static func isPartialSubjectLabel(_ line: String) -> Bool {
        let lower = line.lowercased()
        guard lower.count < 9 else { return false }
        return "subject:".hasPrefix(lower) || "主题：".hasPrefix(line) || "主题:".hasPrefix(line)
    }

    private static func splitIntoStreamingChunks(_ text: String, targetChunkSize: Int) -> [String] {
        guard !text.isEmpty else { return [] }
        var chunks: [String] = []
        var buffer = ""
        for ch in text {
            buffer.append(ch)
            if buffer.count >= targetChunkSize || ch == "\n" {
                chunks.append(buffer)
                buffer = ""
            }
        }
        if !buffer.isEmpty {
            chunks.append(buffer)
        }
        return chunks
    }
}
