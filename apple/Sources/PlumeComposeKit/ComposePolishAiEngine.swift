import Foundation
import PlumeModels

/// Pure-Swift word/CJK LCS diff engine, deterministic Fact-Guard auditor,
/// structured multi-variant prompt builder, resilient JSON parser, and rich
/// `--demo` generator for the Compose AI Polish Diff & Bilingual Studio.
public enum ComposePolishAiEngine: Sendable {
    private static let maxDpCells = 160_000

    // MARK: - Word / CJK-Aware LCS Diff

    public static func computeDiff(original: String, polished: String) -> [ComposePolishDiffSegment] {
        if original.isEmpty && polished.isEmpty { return [] }
        if original == polished { return [.unchanged(original)] }
        if original.isEmpty { return [.added(polished)] }
        if polished.isEmpty { return [.removed(original)] }
        return coalesceAndOrderSegments(diffTokens(tokenizeForDiff(original), tokenizeForDiff(polished)))
    }

    private static func diffTokens(_ left: [String], _ right: [String]) -> [ComposePolishDiffSegment] {
        var prefix = 0
        let minCount = min(left.count, right.count)
        while prefix < minCount, left[prefix] == right[prefix] { prefix += 1 }

        var suffix = 0
        while suffix < (minCount - prefix),
              left[left.count - 1 - suffix] == right[right.count - 1 - suffix] {
            suffix += 1
        }

        var result: [ComposePolishDiffSegment] = []
        if prefix > 0 { result.append(.unchanged(left[0..<prefix].joined())) }

        let leftMid = Array(left[prefix..<(left.count - suffix)])
        let rightMid = Array(right[prefix..<(right.count - suffix)])
        if !leftMid.isEmpty || !rightMid.isEmpty {
            if leftMid.isEmpty {
                result.append(.added(rightMid.joined()))
            } else if rightMid.isEmpty {
                result.append(.removed(leftMid.joined()))
            } else if leftMid.count * rightMid.count <= maxDpCells {
                result.append(contentsOf: exactLcsDiff(leftMid, rightMid))
            } else {
                result.append(contentsOf: lineFallbackDiff(original: leftMid.joined(), polished: rightMid.joined()))
            }
        }

        if suffix > 0 { result.append(.unchanged(left[(left.count - suffix)..<left.count].joined())) }
        return result
    }

    private static func exactLcsDiff(_ left: [String], _ right: [String]) -> [ComposePolishDiffSegment] {
        let m = left.count, n = right.count, cols = n + 1
        var dp = [Int](repeating: 0, count: (m + 1) * cols)
        if m > 0 && n > 0 {
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    dp[i * cols + j] = left[i] == right[j]
                        ? 1 + dp[(i + 1) * cols + (j + 1)]
                        : max(dp[(i + 1) * cols + j], dp[i * cols + (j + 1)])
                }
            }
        }
        var segments: [ComposePolishDiffSegment] = []
        var i = 0, j = 0
        while i < m && j < n {
            if left[i] == right[j] {
                segments.append(.unchanged(left[i])); i += 1; j += 1
            } else if dp[(i + 1) * cols + j] >= dp[i * cols + (j + 1)] {
                segments.append(.removed(left[i])); i += 1
            } else {
                segments.append(.added(right[j])); j += 1
            }
        }
        while i < m { segments.append(.removed(left[i])); i += 1 }
        while j < n { segments.append(.added(right[j])); j += 1 }
        return segments
    }

    private static func lineFallbackDiff(original: String, polished: String) -> [ComposePolishDiffSegment] {
        let leftLines = splitPreservingNewlines(original)
        let rightLines = splitPreservingNewlines(polished)
        if leftLines.count * rightLines.count <= maxDpCells {
            return exactLcsDiff(leftLines, rightLines)
        }
        return [.removed(original), .added(polished)]
    }

    private static func splitPreservingNewlines(_ text: String) -> [String] {
        var lines: [String] = []
        var start = text.startIndex, idx = text.startIndex
        while idx < text.endIndex {
            if text[idx] == "\n" {
                let next = text.index(after: idx)
                lines.append(String(text[start..<next]))
                start = next
            }
            idx = text.index(after: idx)
        }
        if start < text.endIndex { lines.append(String(text[start..<text.endIndex])) }
        return lines
    }

    private static func coalesceAndOrderSegments(_ raw: [ComposePolishDiffSegment]) -> [ComposePolishDiffSegment] {
        var coalesced: [ComposePolishDiffSegment] = []
        var pendingRemoved = "", pendingAdded = ""
        func flush() {
            if !pendingRemoved.isEmpty { coalesced.append(.removed(pendingRemoved)); pendingRemoved = "" }
            if !pendingAdded.isEmpty { coalesced.append(.added(pendingAdded)); pendingAdded = "" }
        }
        for seg in raw {
            switch seg {
            case .unchanged(let text):
                guard !text.isEmpty else { continue }
                flush()
                if case .unchanged(let prev) = coalesced.last {
                    coalesced[coalesced.count - 1] = .unchanged(prev + text)
                } else {
                    coalesced.append(.unchanged(text))
                }
            case .removed(let text): pendingRemoved.append(text)
            case .added(let text): pendingAdded.append(text)
            }
        }
        flush()
        return coalesced
    }

    private static func tokenizeForDiff(_ text: String) -> [String] {
        var tokens: [String] = []
        var index = text.startIndex
        while index < text.endIndex {
            let ch = text[index]
            if ch == "\n" || ch == "\r" {
                let start = index
                index = text.index(after: index)
                if ch == "\r", index < text.endIndex, text[index] == "\n" { index = text.index(after: index) }
                tokens.append(String(text[start..<index]))
            } else if ch == " " || ch == "\t" {
                let start = index
                while index < text.endIndex, text[index] == " " || text[index] == "\t" { index = text.index(after: index) }
                tokens.append(String(text[start..<index]))
            } else if isCjkTokenChar(ch) {
                let next = text.index(after: index)
                tokens.append(String(text[index..<next]))
                index = next
            } else if isWordStartChar(ch, in: text, at: index) {
                let start = index
                index = text.index(after: index)
                while index < text.endIndex {
                    let cur = text[index]
                    if isCjkTokenChar(cur) || cur == " " || cur == "\t" || cur == "\n" || cur == "\r" { break }
                    if cur.isLetter || cur.isNumber || cur == "_" || cur == "%" {
                        index = text.index(after: index); continue
                    }
                    if isJoinerPunctuation(cur) {
                        let next = text.index(after: index)
                        if next < text.endIndex, text[next].isLetter || text[next].isNumber {
                            index = next; continue
                        }
                    }
                    break
                }
                tokens.append(String(text[start..<index]))
            } else {
                let next = text.index(after: index)
                tokens.append(String(text[index..<next]))
                index = next
            }
        }
        return tokens
    }

    private static func isWordStartChar(_ ch: Character, in text: String, at index: String.Index) -> Bool {
        if ch.isLetter || ch.isNumber || ch == "_" { return true }
        if "$€£¥₩".contains(ch) {
            let next = text.index(after: index)
            return next < text.endIndex && text[next].isNumber
        }
        return false
    }

    private static func isJoinerPunctuation(_ ch: Character) -> Bool { ".,-'’/:@".contains(ch) }

    private static func isCjkTokenChar(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains { scalar in
            let v = scalar.value
            return (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v)
                || (0x3040...0x30FF).contains(v) || (0xAC00...0xD7AF).contains(v) || (0xF900...0xFAFF).contains(v)
        }
    }

    // MARK: - Deterministic Fact-Guard Auditor

    private struct ExtractedFact {
        let kind: ComposePolishFactKind
        let token: String
        let range: Range<String.Index>
    }

    public static func auditFacts(original: String, polished: String) -> ComposePolishFactCheckReport {
        let facts = extractFacts(from: original)
        guard !facts.isEmpty else {
            return ComposePolishFactCheckReport(items: [], preservedCount: 0, totalCount: 0, missingTokens: [], isClean: true)
        }
        let polishedLower = polished.lowercased()
        let polishedCompact = polishedLower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
        var items: [ComposePolishFactItem] = []
        var missing: [String] = []
        var preserved = 0

        for fact in facts {
            let ok = isFactPreserved(fact, inLower: polishedLower, inCompact: polishedCompact)
            items.append(ComposePolishFactItem(kind: fact.kind, token: fact.token, isPreserved: ok))
            if ok { preserved += 1 } else { missing.append(fact.token) }
        }
        return ComposePolishFactCheckReport(
            items: items, preservedCount: preserved, totalCount: facts.count,
            missingTokens: missing, isClean: missing.isEmpty
        )
    }

    private static func extractFacts(from text: String) -> [ExtractedFact] {
        guard !text.isEmpty else { return [] }
        let patterns: [(ComposePolishFactKind, String)] = [
            (.url, #"https?://[^\s<>()\[\]\"']+"#),
            (.email, #"[A-Za-z0-9._%+\-]+@[A-Za-z0-9.\-]+\.[A-Za-z]{2,}"#),
            (.date, #"\b(?:\d{4}[-/]\d{1,2}[-/]\d{1,2}|\d{1,2}[-/]\d{1,2}[-/]\d{2,4})\b|\d{4}年\d{1,2}月(?:\d{1,2}日)?|\d{1,2}月\d{1,2}日|\b(?:Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\s+\d{1,2}(?:st|nd|rd|th)?(?:,\s*\d{4})?\b"#),
            (.currency, #"(?:[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?|\b(?:USD|EUR|GBP|JPY|CNY|RMB|HKD|SGD)\s?\d[\d,]*(?:\.\d+)?\b|\d[\d,]*(?:\.\d+)?\s?(?:美元|欧元|英镑|日元|人民币|万元|元))"#),
            (.percentage, #"(?<![A-Za-z0-9])\d+(?:\.\d+)?%"#),
            (.number, #"(?<![A-Za-z0-9])\d{1,3}(?:,\d{3})+(?:\.\d+)?(?![A-Za-z0-9])|(?<![A-Za-z0-9])\d+\.\d+(?![A-Za-z0-9])|(?<![A-Za-z0-9])\d{2,}(?![A-Za-z0-9])"#),
        ]
        var takenRanges: [Range<String.Index>] = []
        var collected: [ExtractedFact] = []
        var seenCanonical: Set<String> = []

        for (kind, pattern) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            let fullRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, options: [], range: fullRange) {
                guard let swiftRange = Range(match.range, in: text),
                      !takenRanges.contains(where: { $0.overlaps(swiftRange) }) else { continue }
                var token = String(text[swiftRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                if kind == .url { token = trimTrailingUrlPunctuation(token) }
                guard !token.isEmpty else { continue }
                guard seenCanonical.insert("\(kind.rawValue):\(token.lowercased())").inserted else { continue }
                takenRanges.append(swiftRange)
                collected.append(ExtractedFact(kind: kind, token: token, range: swiftRange))
            }
        }
        return collected.sorted { $0.range.lowerBound < $1.range.lowerBound }
    }

    private static func isFactPreserved(
        _ fact: ExtractedFact,
        inLower rewrittenLower: String,
        inCompact rewrittenCompact: String
    ) -> Bool {
        let lower = fact.token.lowercased()
        switch fact.kind {
        case .url:
            return rewrittenLower.contains(trimTrailingUrlPunctuation(lower))
        case .email:
            let escaped = NSRegularExpression.escapedPattern(for: lower)
            return rewrittenLower.range(of: "(?<![a-z0-9._%+\\-])\(escaped)(?![a-z0-9._%+\\-])", options: .regularExpression) != nil
        case .date:
            if containsWithDigitBoundary(token: lower, in: rewrittenLower)
                || containsWithDigitBoundary(token: lower.replacingOccurrences(of: "-", with: "/"), in: rewrittenLower)
                || containsWithDigitBoundary(token: lower.replacingOccurrences(of: "/", with: "-"), in: rewrittenLower) {
                return true
            }
            let digitsOnly = extractDigitGroups(from: lower)
            return digitsOnly.count >= 2 && containsContiguousSubsequence(digitsOnly, in: extractDigitGroups(from: rewrittenLower))
        case .currency:
            if rewrittenLower.contains(lower) { return true }
            let compact = lower.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "")
            if !compact.isEmpty && rewrittenCompact.contains(compact) { return true }
            let numericPart = fact.token.replacingOccurrences(of: ",", with: "").filter { $0.isNumber || $0 == "." }
            return !numericPart.isEmpty && containsWithDigitBoundary(token: numericPart, in: rewrittenCompact)
        case .percentage:
            if containsWithDigitBoundary(token: lower, in: rewrittenLower) { return true }
            if rewrittenCompact.contains(lower.replacingOccurrences(of: " ", with: "")) { return true }
            let numeric = lower.replacingOccurrences(of: "%", with: "")
            return !numeric.isEmpty && rewrittenCompact.contains("百分之\(numeric)")
        case .number:
            if containsWithDigitBoundary(token: lower, in: rewrittenLower) { return true }
            let noCommas = lower.replacingOccurrences(of: ",", with: "")
            if containsWithDigitBoundary(token: noCommas, in: rewrittenLower.replacingOccurrences(of: ",", with: "")) { return true }
            return ComposeCrossLangEngine.matchesSpelledNumber(token: noCommas, in: rewrittenLower)
        }
    }

    private static func containsWithDigitBoundary(token: String, in haystack: String) -> Bool {
        guard !token.isEmpty else { return false }
        let escaped = NSRegularExpression.escapedPattern(for: token)
        let lead = token.first?.isNumber == true ? "(?<!\\d)" : ""
        let trail = token.last?.isNumber == true ? "(?!\\d)" : ""
        return haystack.range(of: "\(lead)\(escaped)\(trail)", options: .regularExpression) != nil
    }

    private static func extractDigitGroups(from text: String) -> [String] {
        var groups: [String] = [], current = ""
        for ch in text {
            if ch.isNumber { current.append(ch) }
            else if !current.isEmpty { groups.append(current); current = "" }
        }
        if !current.isEmpty { groups.append(current) }
        return groups
    }

    private static func containsContiguousSubsequence(_ needle: [String], in haystack: [String]) -> Bool {
        guard !needle.isEmpty, haystack.count >= needle.count else { return false }
        return (0...(haystack.count - needle.count)).contains {
            Array(haystack[$0..<($0 + needle.count)]) == needle
        }
    }

    private static func trimTrailingUrlPunctuation(_ url: String) -> String {
        var trimmed = url
        while let last = trimmed.last, ".,;:!?\"')]}".contains(last) { trimmed.removeLast() }
        return trimmed
    }

    // MARK: - Word / CJK Delta

    public static func wordDeltaPercent(original: String, polished: String) -> Int {
        let origCount = countWordsAndCjkUnits(original)
        guard origCount > 0 else { return 0 }
        let newCount = countWordsAndCjkUnits(polished)
        return Int(((Double(newCount - origCount) / Double(origCount)) * 100.0).rounded())
    }

    private static func countWordsAndCjkUnits(_ text: String) -> Int {
        var count = 0, inAsciiWord = false
        for ch in text {
            if isCjkTokenChar(ch) {
                if inAsciiWord { count += 1; inAsciiWord = false }
                count += 1
            } else if ch.isWhitespace || ch.isNewline {
                if inAsciiWord { count += 1; inAsciiWord = false }
            } else if ch.isLetter || ch.isNumber {
                inAsciiWord = true
            }
        }
        if inAsciiWord { count += 1 }
        return count
    }

    // MARK: - Prompt Builder & JSON Parser

    public static func buildStudioPrompt(
        subject: String,
        body: String,
        targetMode: ComposePolishTargetMode,
        constraints: Set<ComposePolishConstraint>,
        customInstruction: String,
        includeSubject: Bool,
        uiLocale: String,
        glossary: [TranslationGlossaryEntry] = []
    ) -> (system: String, user: String) {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let uiLanguageName = isZhUi ? "Simplified Chinese (简体中文)" : "English"

        let system = """
        You are an executive business email editor and bilingual communication strategist.
        Return ONLY one valid JSON object matching the exact requested schema. Never include markdown prose outside JSON.
        """

        let (targetDescription, glossRule): (String, String) = switch targetMode {
        case .keepOriginal:
            ("Keep the same language as the original draft.", "Set \"native_back_gloss\" to null.")
        case .translateTo(let lang):
            (
                "Polish AND translate naturally into \(lang.nativeName) (\(lang.aiLanguageCode)).",
                "Set \"native_back_gloss\" to a concise, literal back-gloss in \(uiLanguageName) so the sender verifies exact nuance before sending."
            )
        }

        var constraintLines = ComposePolishConstraint.allCases
            .filter { constraints.contains($0) }
            .map { "- \($0.promptDirective)" }
        let trimmedCustom = customInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedCustom.isEmpty { constraintLines.append("- Custom instruction: \(trimmedCustom)") }
        let constraintsBlock = constraintLines.isEmpty ? "- None" : constraintLines.joined(separator: "\n")

        let facts = extractFacts(from: combineSubjectAndBody(subject: subject, body: body))
        let factsBlock = facts.isEmpty ? "None" : facts.map(\.token).joined(separator: ", ")

        let activeGlossary = glossary.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let glossaryBlock = activeGlossary.isEmpty ? "None" : activeGlossary.prefix(20).map { entry in
            entry.effectivePreserveOriginal
                ? "- Keep \"\(entry.source)\" verbatim"
                : "- \"\(entry.source)\" -> \"\(entry.target)\""
        }.joined(separator: "\n")

        let subjectRule = includeSubject
            ? "Rewrite both \"subject\" and \"body\" for each variant."
            : "Keep \"subject\" identical to the original subject and polish only \"body\"."

        let user = """
        Generate exactly 3 distinct polish variants for the email draft below in one JSON response:
        1. "executive_concise": Tight, bottom-line-up-front, minimal filler.
        2. "warm_diplomatic": Empathetic, collaborative, polite, relationship-preserving.
        3. "firm_and_clear": Direct, unambiguous boundaries and crisp accountability without hostility.

        Target output language: \(targetDescription)
        Explanatory "rationale" language: \(uiLanguageName)
        \(glossRule)
        \(subjectRule)

        Active constraints:
        \(constraintsBlock)

        Critical facts to preserve verbatim (numbers, currencies, percentages, dates, emails, URLs):
        \(factsBlock)

        Glossary locks:
        \(glossaryBlock)

        Required JSON schema (provide all 3 kinds in "variants"):
        {
          "variants": [
            {
              "kind": "executive_concise | warm_diplomatic | firm_and_clear",
              "title": "short localized label",
              "subject": "string",
              "body": "string",
              "rationale": "1 crisp sentence explaining tone & structure shifts",
              "native_back_gloss": "string or null"
            }
          ]
        }

        Original Subject: \(subject)
        Original Body:
        \(body)
        """
        return (system, user)
    }

    public static func parseStudioResponse(
        rawText: String,
        originalSubject: String,
        originalBody: String,
        targetMode: ComposePolishTargetMode,
        uiLocale: String = "en",
        elapsedMs: Int = 0,
        usedLocalAi: Bool = false,
        endpointHost: String = ""
    ) -> ComposePolishStudioResult? {
        struct RawVariant: Decodable {
            let kind: String?, title: String?, subject: String?, body: String?
            let rationale: String?, native_back_gloss: String?, nativeBackGloss: String?
        }
        struct RawStudio: Decodable { let variants: [RawVariant]? }

        guard let jsonString = unwrapStudioJson(from: rawText),
              let data = jsonString.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawStudio.self, from: data),
              let rawVariants = decoded.variants, !rawVariants.isEmpty else {
            return nil
        }

        let sourceCombined = combineSubjectAndBody(subject: originalSubject, body: originalBody)
        var parsedByKind: [ComposePolishVariantKind: ComposePolishVariant] = [:]

        for (index, item) in rawVariants.enumerated() {
            let fallbackKind = ComposePolishVariantKind.allCases[min(index, ComposePolishVariantKind.allCases.count - 1)]
            let kind = ComposePolishVariantKind(rawValue: (item.kind ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                ?? fallbackKind
            let resolvedBody = nonEmptyOrFallback(item.body, fallback: originalBody)
            let resolvedSubject = nonEmptyOrFallback(item.subject, fallback: originalSubject)
            let resolvedTitle = nonEmptyOrFallback(item.title, fallback: kind.localizedTitle(localeCode: uiLocale))
            let resolvedRationale = nonEmptyOrFallback(item.rationale, fallback: kind.localizedSubtitle(localeCode: uiLocale))
            let glossCandidate = (item.native_back_gloss ?? item.nativeBackGloss)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedGloss = (targetMode.isCrossLanguage && glossCandidate?.isEmpty == false) ? glossCandidate : nil

            let factReport = auditFacts(
                original: sourceCombined,
                polished: combineSubjectAndBody(subject: resolvedSubject, body: resolvedBody)
            )
            let delta = wordDeltaPercent(original: originalBody, polished: resolvedBody)

            parsedByKind[kind] = ComposePolishVariant(
                kind: kind, title: resolvedTitle, subject: resolvedSubject, body: resolvedBody,
                rationale: resolvedRationale, nativeBackGloss: resolvedGloss,
                wordDeltaPercent: delta, factReport: factReport
            )
        }

        let ordered = ComposePolishVariantKind.allCases.compactMap { parsedByKind[$0] }
        guard !ordered.isEmpty else { return nil }
        return ComposePolishStudioResult(
            variants: ordered, targetMode: targetMode, isDemoFallback: false,
            generatedAt: Date(), elapsedMs: elapsedMs, usedLocalAi: usedLocalAi, endpointHost: endpointHost
        )
    }

    private static func nonEmptyOrFallback(_ value: String?, fallback: String) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private static func unwrapStudioJson(from rawText: String) -> String? {
        let stripped = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !stripped.isEmpty else { return nil }
        struct Wrapper: Decodable { let translated_body: String? }
        if let data = stripped.data(using: .utf8),
           let wrapped = try? JSONDecoder().decode(Wrapper.self, from: data),
           let inner = wrapped.translated_body,
           let extracted = extractFirstJsonObject(from: stripCodeFences(inner)) {
            return extracted
        }
        return extractFirstJsonObject(from: stripped)
    }

    private static func stripCodeFences(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") { trimmed = String(trimmed[trimmed.index(after: nl)...]) }
            if trimmed.hasSuffix("```") { trimmed = String(trimmed.dropLast(3)) }
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractFirstJsonObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escaped = false, idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else {
                if ch == "\"" { inString = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(text[start...idx]) } }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    private static func combineSubjectAndBody(subject: String, body: String) -> String {
        [subject, body].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: "\n")
    }

    // MARK: - Rich Demo & Offline Generator

    public static func sampleDemoDraft(localeCode: String) -> (subject: String, body: String) {
        if AppLanguage.from(code: localeCode) == .zhHans {
            return (
                subject: "关于 Q3 企业版续约与 $48,500 年度扩容报价确认（2026-05-15 前）",
                body: """
                您好团队，

                关于贵司 Q3 亚太区 120 席位续约方案，我们确认整体部署预算维持在 $48,500，其中包含 18% 的年度联合支持折扣。为了确保 2026-05-15 前顺利完成上线，请最晚在本周五前确认最终签字联系人。

                若您需要审阅 SLA 条款明细，可随时访问 https://status.plume.mail/sla 或直接回复 billing@plumemail.dev。感谢协助！
                """
            )
        }
        return (
            subject: "Follow-up on Q3 enterprise renewal & $48,500 expansion quote by 2026-05-15",
            body: """
            Hi team,

            I just wanted to quickly check in again regarding our Q3 expansion for 120 seats. The total annual allocation remains $48,500 with an 18% multi-year partner discount, and we really need sign-off before 2026-05-15 to keep the onboarding window intact.

            You can review the updated SLA terms at https://status.plume.mail/sla or loop in billing@plumemail.dev if procurement needs anything else.
            """
        )
    }

    public static func makeDemoStudioResult(
        subject: String,
        body: String,
        targetMode: ComposePolishTargetMode,
        constraints: Set<ComposePolishConstraint>,
        uiLocale: String = "en",
        customInstruction: String = ""
    ) -> ComposePolishStudioResult {
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let isEmpty = subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let fallback = sampleDemoDraft(localeCode: uiLocale)
        let baseSubject = isEmpty ? fallback.subject : subject
        let baseBody = isEmpty ? fallback.body : body
        let sourceCombined = combineSubjectAndBody(subject: baseSubject, body: baseBody)
        let factsLine = extractFacts(from: sourceCombined).map(\.token).joined(separator: " · ")

        let variants: [ComposePolishVariant] = ComposePolishVariantKind.allCases.map { kind in
            let generated = buildDemoVariantContent(
                kind: kind, originalSubject: baseSubject, originalBody: baseBody,
                factsLine: factsLine, targetMode: targetMode, constraints: constraints,
                customInstruction: customInstruction, isZhUi: isZhUi
            )
            let factReport = auditFacts(
                original: sourceCombined,
                polished: combineSubjectAndBody(subject: generated.subject, body: generated.body)
            )
            return ComposePolishVariant(
                kind: kind, title: kind.localizedTitle(localeCode: uiLocale),
                subject: generated.subject, body: generated.body, rationale: generated.rationale,
                nativeBackGloss: generated.backGloss,
                wordDeltaPercent: wordDeltaPercent(original: baseBody, polished: generated.body),
                factReport: factReport
            )
        }

        return ComposePolishStudioResult(
            variants: variants, targetMode: targetMode, isDemoFallback: true,
            generatedAt: Date(), elapsedMs: 142, usedLocalAi: false, endpointHost: "Demo"
        )
    }

    private static func buildDemoVariantContent(
        kind: ComposePolishVariantKind,
        originalSubject: String,
        originalBody: String,
        factsLine: String,
        targetMode: ComposePolishTargetMode,
        constraints: Set<ComposePolishConstraint>,
        customInstruction: String,
        isZhUi: Bool
    ) -> (subject: String, body: String, rationale: String, backGloss: String?) {
        let tightened = tightenDemoProse(originalBody)
        let bullets = constraints.contains(.preserveBullets)
        let cta = constraints.contains(.addClearCta)
        let soften = constraints.contains(.softenPushback)

        switch targetMode {
        case .keepOriginal:
            let inputIsZh = containsCjk(originalBody + originalSubject)
            let built = buildSameLanguageDemo(
                kind: kind, originalSubject: originalSubject, tightenedBody: tightened,
                bullets: bullets, cta: cta, soften: soften, isChineseDraft: inputIsZh, isZhUi: isZhUi
            )
            return (built.subject, built.body, built.rationale, nil)
        case .translateTo(let lang):
            return buildCrossLanguageDemo(
                kind: kind, targetLang: lang, factsLine: factsLine,
                bullets: bullets, cta: cta, customInstruction: customInstruction, isZhUi: isZhUi
            )
        }
    }

    private static func buildSameLanguageDemo(
        kind: ComposePolishVariantKind,
        originalSubject: String,
        tightenedBody: String,
        bullets: Bool,
        cta: Bool,
        soften: Bool,
        isChineseDraft: Bool,
        isZhUi: Bool
    ) -> (subject: String, body: String, rationale: String) {
        let sentences = splitSentences(tightenedBody)
        let firstSentence = sentences.first ?? tightenedBody
        let restText = sentences.dropFirst().joined(separator: isChineseDraft ? "" : " ")

        switch kind {
        case .executiveConcise:
            let subj = isChineseDraft
                ? (originalSubject.isEmpty ? "【结论待确认】\(firstSentence.prefix(24))" : originalSubject.replacingOccurrences(of: "关于", with: "").trimmingCharacters(in: .whitespaces))
                : (originalSubject.isEmpty ? "Action needed: quick confirmation" : originalSubject.replacingOccurrences(of: "Follow-up on ", with: "Action: "))
            var body = (isChineseDraft ? "核心诉求：\n" : "Bottom line:\n") + firstSentence
            if !restText.isEmpty {
                body += bullets ? "\n\n• " + sentences.dropFirst().joined(separator: "\n• ") : "\n\n\(restText)"
            }
            if cta {
                body += isChineseDraft ? "\n\n请于本周五前回复确认，便于我们同步推进。" : "\n\nNext step: Please confirm by Friday so we can lock the schedule."
            }
            let rationale = isZhUi ? "结论前置并删除寒暄冗余词，关键数字与日期完整保留。" : "Leads with the core ask, trims filler, and preserves all concrete figures and dates."
            return (subj, body, rationale)

        case .warmDiplomatic:
            let opening = isChineseDraft ? "感谢贵方一直以来的高效配合。" : "Thank you again for your partnership and thoughtful collaboration."
            let softenPrefix = soften ? (isChineseDraft ? "理解当前排期较为紧凑，为兼顾双方节奏，" : "We completely understand your team's bandwidth constraints; ") : ""
            var body = "\(opening)\n\n\(softenPrefix)\(tightenedBody)"
            if cta {
                body += isChineseDraft
                    ? "\n\n如方便请于本周五前抽空确认，若有任何需要协调之处也欢迎随时告知。"
                    : "\n\nWhenever convenient before Friday, please let us know if this works or if we can adjust anything."
            }
            let rationale = isZhUi ? "增加致谢与缓冲过渡句，在保持明确诉求的同时降低催促压迫感。" : "Adds appreciative framing and collaborative transitions while keeping every factual detail intact."
            return (originalSubject, body, rationale)

        case .firmAndClear:
            let subj = isChineseDraft
                ? (originalSubject.isEmpty ? "请确认关键节点与交付要求" : "[待确认] \(originalSubject)")
                : (originalSubject.isEmpty ? "Decision required to preserve timeline" : "[Action Required] \(originalSubject)")
            var body = (isChineseDraft ? "为确保既定节点不受影响，请核对以下关键确认项：\n\n" : "To keep our committed milestone on track, please confirm the items below:\n\n") + tightenedBody
            if cta {
                body += isChineseDraft ? "\n\n请指定最终对接人并在周五 17:00 前反馈确认。" : "\n\nPlease assign an owner and reply with final sign-off by Friday at 5:00 PM."
            }
            let rationale = isZhUi ? "强化时间窗口与责任边界，语气客观专业且不显生硬。" : "Clarifies timeline ownership and decision deadline in direct, objective prose."
            return (subj, body, rationale)
        }
    }

    private static func buildCrossLanguageDemo(
        kind: ComposePolishVariantKind,
        targetLang: TranslationTargetLanguage,
        factsLine: String,
        bullets: Bool,
        cta: Bool,
        customInstruction: String,
        isZhUi: Bool
    ) -> (subject: String, body: String, rationale: String, backGloss: String) {
        let templates: [TranslationTargetLanguage: [ComposePolishVariantKind: (String, String, String)]] = [
            .en: [.executiveConcise: ("Action Required: Q3 Renewal & Confirmation", "Hi team,\n\nBottom line: our Q3 plan and core terms are ready for final sign-off.", "Next step: please confirm by Friday."), .warmDiplomatic: ("Checking in on our Q3 plan & next steps", "Hi team,\n\nThank you for your continued collaboration. Whenever convenient, please review the key details below.", "Feel free to share any questions before Friday."), .firmAndClear: ("[Decision Needed] Q3 Milestone Sign-Off", "Hi team,\n\nTo preserve our committed delivery window, we require written approval on the terms below.", "Please reply with final sign-off by Friday 5:00 PM.")],
            .zhHans: [.executiveConcise: ("【结论待确认】Q3 方案核心条款确认", "团队您好：\n\n结论前置：本次 Q3 合作方案已就绪，核心数字与条款保持不变。", "下一步：请于本周五前回复确认。"), .warmDiplomatic: ("感谢协作：关于 Q3 方案细节与排期确认", "团队您好：\n\n非常感谢贵司一直以来的支持。为确保后续实施顺利衔接，烦请核对以下关键信息。", "如有需要调整之处欢迎随时沟通。"), .firmAndClear: ("[需确认] Q3 关键节点与最终签字审批", "团队您好：\n\n为确保既定上线窗口不受影响，请针对以下关键条款给予明确答复。", "请于本周五 17:00 前反馈最终审批意见。")],
            .ja: [.executiveConcise: ("【要確認】Q3プランおよび主要条件について", "関係各位\n\n結論から申し上げますと、Q3プランの主要条件は確定済みです。", "金曜日までにご承認をお願いいたします。"), .warmDiplomatic: ("いつもありがとうございます：Q3プランご確認のお願い", "関係各位\n\n平素より大変お世話になっております。円滑な導入のため下記条件をご確認ください。", "ご不明点がございましたらお気軽にご連絡ください。"), .firmAndClear: ("【期限確認】Q3スケジュール承認のお願い", "関係各位\n\n予定通りのスケジュールを維持するため、下記内容の最終承認をお願いいたします。", "今週金曜日17時までにご回答ください。")],
            .ko: [.executiveConcise: ("[확인 요청] Q3 계획 및 주요 조건 확정", "안녕하세요 팀 여러분,\n\n핵심부터 말씀드리면 Q3 실행안과 주요 수치는 모두 확정되었습니다.", "금요일까지 최종 확인 부탁드립니다."), .warmDiplomatic: ("협조 감사드립니다: Q3 주요 일정 및 조건 안내", "안녕하세요 팀 여러분,\n\n항상 원활한 협업에 감사드립니다. 안정적인 진행을 위해 아래 내용을 검토 부탁드립니다.", "편하신 시간에 의견 회신 부탁드립니다."), .firmAndClear: ("[승인 필요] Q3 마일스톤 일정 준수 요청", "안녕하세요 팀 여러분,\n\n약속된 일정을 유지하기 위해 아래 조건에 대한 명확한 회신이 필요합니다.", "이번 주 금요일 오후 5시까지 회신해 주세요.")],
            .fr: [.executiveConcise: ("Action requise : confirmation Q3", "Bonjour l'équipe,\n\nEn synthèse, nos conditions clés restent inchangées.", "Merci de confirmer avant vendredi."), .warmDiplomatic: ("Merci pour votre collaboration — suite Q3", "Bonjour l'équipe,\n\nMerci pour votre partenariat continu. Nous serions ravis d'avoir votre confirmation.", "N'hésitez pas à nous écrire d'ici vendredi."), .firmAndClear: ("[Décision requise] Validation du calendrier Q3", "Bonjour l'équipe,\n\nPour respecter l'échéance prévue, merci de valider les points suivants.", "Merci de répondre avant vendredi 17h00.")],
            .de: [.executiveConcise: ("Handlungsbedarf: Q3-Freigabe", "Hallo zusammen,\n\nKurz zusammengefasst bleiben alle Kernkonditionen unverändert.", "Bitte bestätigen Sie bis Freitag."), .warmDiplomatic: ("Vielen Dank für die Zusammenarbeit – Q3", "Hallo zusammen,\n\nvielen Dank für die angenehme Zusammenarbeit. Bitte prüfen Sie die folgenden Eckdaten.", "Geben Sie uns bei Fragen gern bis Freitag Bescheid."), .firmAndClear: ("[Freigabe erforderlich] Q3-Zeitplan einhalten", "Hallo zusammen,\n\num den vereinbarten Starttermin zu sichern, benötigen wir Ihre verbindliche Rückmeldung.", "Bitte senden Sie die Freigabe bis Freitag 17:00 Uhr.")],
            .es: [.executiveConcise: ("Acción requerida: confirmación Q3", "Hola equipo,\n\nEn resumen, los términos clave se mantienen sin cambios.", "Por favor confirmen antes del viernes."), .warmDiplomatic: ("Gracias por su colaboración: detalles Q3", "Hola equipo,\n\nAgradecemos su apoyo continuo. Cuando les sea posible, confirmen los siguientes datos.", "Quedamos atentos a sus comentarios antes del viernes."), .firmAndClear: ("[Aprobación requerida] Hito Q3", "Hola equipo,\n\nPara mantener el calendario comprometido, necesitamos su confirmación formal.", "Por favor envíen la aprobación antes del viernes 17:00.")],
        ]

        let entry = templates[targetLang]?[kind] ?? templates[.en]![kind]!
        let factReference = factsLine.isEmpty ? "" : "\n\n\(factsLine)"
        let bulletSuffix = bullets ? "\n\n• \(kind.localizedTitle(localeCode: targetLang.rawValue))" : ""
        let ctaSuffix = cta ? "\n\n\(entry.2)" : ""
        let customTag = customInstruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let customSuffix = customTag.isEmpty ? "" : "\n\n[\(customTag)]"
        let fullBody = entry.1 + factReference + bulletSuffix + ctaSuffix + customSuffix

        let rationale = isZhUi
            ? "已直接润色并本地化为\(targetLang.nativeName)「\(kind.localizedTitle(localeCode: "zh-Hans"))」风格，所有事实数据已保留。"
            : "Localized directly into \(targetLang.nativeName) in \(kind.localizedTitle(localeCode: "en")) register with all facts preserved."
        let backGloss = isZhUi
            ? "【回译核验（\(kind.localizedTitle(localeCode: "zh-Hans"))）】确认核心方案与既定数据（\(factsLine.isEmpty ? "无特定数字" : factsLine)）保持不变，并请于周五前答复确认。"
            : "Back-gloss (\(kind.localizedTitle(localeCode: "en"))): Confirms core plan and exact figures (\(factsLine.isEmpty ? "none" : factsLine)) remain unchanged and requests sign-off before Friday."

        return (entry.0, fullBody, rationale, backGloss)
    }

    private static func tightenDemoProse(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for filler in ["I just wanted to quickly check in again regarding ", "I just wanted to quickly ", "just wanted to ", "really ", "关于贵司"] {
            result = result.replacingOccurrences(of: filler, with: "", options: [.caseInsensitive])
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func splitSentences(_ text: String) -> [String] {
        let normalized = text.replacingOccurrences(of: "\n", with: " ")
        var sentences: [String] = [], current = ""
        for ch in normalized {
            current.append(ch)
            if ".。!！?？".contains(ch) {
                let trimmed = current.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { sentences.append(trimmed) }
                current = ""
            }
        }
        let remainder = current.trimmingCharacters(in: .whitespacesAndNewlines)
        if !remainder.isEmpty { sentences.append(remainder) }
        return sentences
    }

    private static func containsCjk(_ text: String) -> Bool { text.contains(where: isCjkTokenChar) }
}
