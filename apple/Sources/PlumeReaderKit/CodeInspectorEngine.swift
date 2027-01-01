import Foundation
import PlumeModels

/// Pure-Swift, zero-dependency extractor for code snippets, JSON payloads,
/// unified git diffs, SQL/YAML/shell blocks, and multi-language stack traces.
public enum CodeInspectorEngine: Sendable {
    public static let maxBlocksDefault: Int = 24
    public static let maxBlockBytes: Int = 256 * 1024
    public static let maxJsonPrettyBytes: Int = 256 * 1024

    private static let ignoredHtmlRegex = try! NSRegularExpression(
        pattern: #"<!--[\s\S]*?-->|<style\b[^>]*>[\s\S]*?</style>|<script\b[^>]*>[\s\S]*?</script>|<noscript\b[^>]*>[\s\S]*?</noscript>"#,
        options: [.caseInsensitive]
    )
    private static let preBlockRegex = try! NSRegularExpression(
        pattern: #"<pre\b([^>]*)>([\s\S]*?)</pre>"#,
        options: [.caseInsensitive]
    )
    private static let innerCodeRegex = try! NSRegularExpression(
        pattern: #"^\s*<code\b([^>]*)>([\s\S]*?)</code>\s*$"#,
        options: [.caseInsensitive]
    )
    private static let standaloneCodeRegex = try! NSRegularExpression(
        pattern: #"<code\b([^>]*)>([\s\S]*?)</code>"#,
        options: [.caseInsensitive]
    )
    private static let lineBreakTagRegex = try! NSRegularExpression(
        pattern: #"<br\s*/?>|</(?:p|div|li|tr|h[1-6])>"#,
        options: [.caseInsensitive]
    )
    private static let htmlTagRegex = try! NSRegularExpression(pattern: #"<[^>]+>"#)
    private static let diffHunkRegex = try! NSRegularExpression(
        pattern: #"^@@\s+-\d+(?:,\d+)?\s+\+\d+(?:,\d+)?\s+@@"#
    )
    private static let rustPanicRegex = try! NSRegularExpression(
        pattern: #"thread\s+'[^']+'\s+panicked\s+at|stack backtrace:"#,
        options: [.caseInsensitive]
    )
    private static let swiftFatalRegex = try! NSRegularExpression(
        pattern: #"^(?:Fatal error:|Thread \d+ Crashed:|.*Fatal error: )"#,
        options: [.caseInsensitive]
    )
    private static let jsStackFrameRegex = try! NSRegularExpression(
        pattern: #"^\s+at\s+(?:async\s+)?(?:[\w.$<>]+\s+\()?[^\s()]+:\d+(?::\d+)?\)?"#
    )
    private static let jsErrorHeaderRegex = try! NSRegularExpression(
        pattern: #"^(?:Uncaught\s+)?(?:[A-Za-z_$][\w$]*(?:Error|Exception)|UnhandledPromiseRejection(?:Warning)?)\b.*:"#
    )
    private static let pythonFrameRegex = try! NSRegularExpression(
        pattern: #"^\s+File\s+\"[^\"]+\",\s+line\s+\d+"#
    )
    private static let javaErrorHeaderRegex = try! NSRegularExpression(
        pattern: #"^(?:Exception in thread |Caused by:\s*|[\w.$]+(?:Exception|Error)\b.*:)"#
    )
    private static let javaFrameRegex = try! NSRegularExpression(
        pattern: #"^\s+at\s+[\w.$<>]+\([^\)]*\)"#
    )
    private static let goGoroutineRegex = try! NSRegularExpression(
        pattern: #"^(?:goroutine \d+ \[[^\]]+\]:|panic:)"#
    )
    private static let yamlLineRegex = try! NSRegularExpression(
        pattern: #"^(?:[A-Za-z_][A-Za-z0-9_.\-]*\s*:\s*.*|\s+-\s+.+)$"#
    )
    private static let sqlStartRegex = try! NSRegularExpression(
        pattern: #"^(?:SELECT\s+|WITH\s+[A-Za-z_]\w*\s+AS\s*\(|INSERT\s+INTO\s+|UPDATE\s+[A-Za-z_`\"\[\.]+\s+SET\s+|DELETE\s+FROM\s+|CREATE\s+(?:OR\s+REPLACE\s+)?(?:TABLE|VIEW|INDEX)\s+|ALTER\s+TABLE\s+|DROP\s+(?:TABLE|VIEW|INDEX)\s+)"#,
        options: [.caseInsensitive]
    )
    private static let errorLineRegex = try! NSRegularExpression(
        pattern: #"(?:\bpanicked at\b|\bfatal error\b|\btraceback \(most recent call last\)|\bexception\b|\bsegmentation fault\b|\bassertion failed\b|\bunhandled\b|\bcaused by:|\berror\[E\d+\]|\berror:\s|\[error\]|\bfailed\b.*(?:exit code|status|test|build)|\bexit code\s+[1-9]\d*|\bHTTP/\d(?:\.\d)?\s+5\d{2}\b)"#,
        options: [.caseInsensitive]
    )

    private static let ignoredEmailHeaderKeys: Set<String> = [
        "from", "to", "cc", "bcc", "subject", "date", "reply-to", "sent",
        "message-id", "in-reply-to", "references", "return-path", "delivered-to",
    ]

    private struct RawCandidate {
        let content: String
        let languageHint: String?
        let titleHint: String?
        let priority: Int
    }

    // MARK: - Public Extraction Seam

    /// Extracts structured code, JSON, diff, SQL, YAML, shell, and stack-trace blocks
    /// from an email's plain-text and/or sanitized HTML bodies.
    public static func extract(
        textBody: String,
        htmlBody: String?,
        maxBlocks: Int = maxBlocksDefault
    ) -> [ExtractedCodeBlock] {
        guard maxBlocks > 0 else { return [] }

        var candidates: [RawCandidate] = []
        let normalizedText = normalizeLineEndings(textBody)

        let (fencedCandidates, fencedLineIndices) = extractFencedBlocks(from: normalizedText)
        candidates.append(contentsOf: fencedCandidates)

        if let htmlBody, !htmlBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            candidates.append(contentsOf: extractHtmlCodeBlocks(from: htmlBody))
        }

        candidates.append(contentsOf: extractUnfencedBlocks(from: normalizedText, skipping: fencedLineIndices))
        return finalizeBlocks(from: candidates, maxBlocks: maxBlocks)
    }

    // MARK: - Fenced Markdown & HTML Extraction

    private static func extractFencedBlocks(from text: String) -> ([RawCandidate], Set<Int>) {
        let lines = splitLines(text)
        var candidates: [RawCandidate] = []
        var occupiedLines = Set<Int>()

        var i = 0
        while i < lines.count {
            let trimmed = lines[i].trimmingCharacters(in: .whitespaces)
            let fenceToken: String? = trimmed.hasPrefix("```") ? "```" : (trimmed.hasPrefix("~~~") ? "~~~" : nil)

            if let fence = fenceToken {
                let langHintRaw = String(trimmed.dropFirst(fence.count)).trimmingCharacters(in: .whitespaces)
                let langHint = langHintRaw.split(separator: " ").first.map(String.init)
                var bodyLines: [String] = []
                var j = i + 1
                var closed = false
                while j < lines.count {
                    let closeTrimmed = lines[j].trimmingCharacters(in: .whitespaces)
                    if closeTrimmed.hasPrefix(fence) && closeTrimmed.dropFirst(fence.count).trimmingCharacters(in: .whitespaces).isEmpty {
                        closed = true
                        break
                    }
                    bodyLines.append(lines[j])
                    j += 1
                }

                let content = trimBlankBoundaryLines(bodyLines).joined(separator: "\n")
                let nonEmptyCount = bodyLines.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.count
                if !content.isEmpty && (closed || nonEmptyCount >= 2) {
                    let endIdx = closed ? j : (lines.count - 1)
                    for idx in i...endIdx { occupiedLines.insert(idx) }
                    candidates.append(RawCandidate(
                        content: content,
                        languageHint: langHint?.isEmpty == true ? nil : langHint,
                        titleHint: nil,
                        priority: 3
                    ))
                    i = endIdx + 1
                    continue
                }
            }
            i += 1
        }
        return (candidates, occupiedLines)
    }

    private static func extractHtmlCodeBlocks(from html: String) -> [RawCandidate] {
        let stripped = stripIgnoredHtmlSections(html)
        var candidates: [RawCandidate] = []
        var preRanges: [NSRange] = []

        let fullRange = NSRange(stripped.startIndex..<stripped.endIndex, in: stripped)
        for match in preBlockRegex.matches(in: stripped, range: fullRange) {
            preRanges.append(match.range)
            guard let attrRange = Range(match.range(at: 1), in: stripped),
                  let bodyRange = Range(match.range(at: 2), in: stripped) else { continue }
            var inner = String(stripped[bodyRange])
            var langHint = extractLanguageHint(fromAttributes: String(stripped[attrRange]))

            let innerNSRange = NSRange(inner.startIndex..<inner.endIndex, in: inner)
            if let codeMatch = innerCodeRegex.firstMatch(in: inner, range: innerNSRange),
               let codeAttrRange = Range(codeMatch.range(at: 1), in: inner),
               let codeBodyRange = Range(codeMatch.range(at: 2), in: inner) {
                langHint = langHint ?? extractLanguageHint(fromAttributes: String(inner[codeAttrRange]))
                inner = String(inner[codeBodyRange])
            }

            let decoded = cleanHtmlCodeText(inner)
            if !decoded.isEmpty {
                candidates.append(RawCandidate(content: decoded, languageHint: langHint, titleHint: nil, priority: 3))
            }
        }

        for match in standaloneCodeRegex.matches(in: stripped, range: fullRange) {
            if preRanges.contains(where: { NSIntersectionRange($0, match.range).length > 0 }) { continue }
            guard let attrRange = Range(match.range(at: 1), in: stripped),
                  let bodyRange = Range(match.range(at: 2), in: stripped) else { continue }
            let decoded = cleanHtmlCodeText(String(stripped[bodyRange]))
            let nonEmpty = splitLines(decoded).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            guard nonEmpty.count >= 2 || isValidJson(decoded) else { continue }
            candidates.append(RawCandidate(
                content: decoded,
                languageHint: extractLanguageHint(fromAttributes: String(stripped[attrRange])),
                titleHint: nil,
                priority: 2
            ))
        }
        return candidates
    }

    // MARK: - Unfenced Text Extraction

    private static func extractUnfencedBlocks(from text: String, skipping occupied: Set<Int>) -> [RawCandidate] {
        let lines = splitLines(text)
        var consumed = occupied
        var candidates: [RawCandidate] = []
        var i = 0

        while i < lines.count {
            if consumed.contains(i) || lines[i].trimmingCharacters(in: .whitespaces).isEmpty {
                i += 1
                continue
            }
            if let (endIdx, block) = scanUnfencedAt(lines: lines, start: i, consumed: consumed) {
                for idx in i...endIdx { consumed.insert(idx) }
                candidates.append(block)
                i = endIdx + 1
            } else {
                i += 1
            }
        }
        return candidates
    }

    private static func scanUnfencedAt(
        lines: [String],
        start: Int,
        consumed: Set<Int>
    ) -> (Int, RawCandidate)? {
        if let hit = scanDiff(lines: lines, start: start, consumed: consumed) { return hit }
        if let hit = scanStackTrace(lines: lines, start: start, consumed: consumed) { return hit }
        if let hit = scanJsonBlock(lines: lines, start: start, consumed: consumed) { return hit }
        if let hit = scanSqlBlock(lines: lines, start: start, consumed: consumed) { return hit }
        if let hit = scanYamlBlock(lines: lines, start: start, consumed: consumed) { return hit }
        return scanShellBlock(lines: lines, start: start, consumed: consumed)
    }

    private static func scanDiff(lines: [String], start: Int, consumed: Set<Int>) -> (Int, RawCandidate)? {
        let first = lines[start]
        let startsGitDiff = first.hasPrefix("diff --git ")
        let startsUnifiedPair = first.hasPrefix("--- ") && start + 1 < lines.count
            && !consumed.contains(start + 1) && lines[start + 1].hasPrefix("+++ ")
        let startsHunk = isDiffHunkHeader(first)
        guard startsGitDiff || startsUnifiedPair || startsHunk else { return nil }

        var end = start
        var hasHunk = startsHunk
        var hasChangeLine = false
        var j = start + 1
        while j < lines.count && !consumed.contains(j) {
            let l = lines[j]
            if l.hasPrefix("diff --git ") || l.hasPrefix("index ") || l.hasPrefix("--- ") || l.hasPrefix("+++ ") {
                end = j
            } else if isDiffHunkHeader(l) {
                hasHunk = true
                end = j
            } else if l.hasPrefix("+") || l.hasPrefix("-") {
                hasChangeLine = true
                end = j
            } else if l.hasPrefix(" ") || l.hasPrefix("\\ No newline") {
                end = j
            } else if l.trimmingCharacters(in: .whitespaces).isEmpty,
                      j + 1 < lines.count,
                      lines[j + 1].hasPrefix("diff --git ") || isDiffHunkHeader(lines[j + 1]) {
                end = j
            } else {
                break
            }
            j += 1
        }

        let slice = trimBlankBoundaryLines(Array(lines[start...end]))
        guard slice.count >= 3, hasHunk || hasChangeLine else { return nil }
        return (end, RawCandidate(
            content: slice.joined(separator: "\n"),
            languageHint: "diff",
            titleHint: extractDiffTitle(from: slice),
            priority: 2
        ))
    }

    private static func scanStackTrace(lines: [String], start: Int, consumed: Set<Int>) -> (Int, RawCandidate)? {
        let first = lines[start]
        let lang: String? = if matchesRegex(rustPanicRegex, in: first) {
            "rust"
        } else if matchesRegex(swiftFatalRegex, in: first) {
            "swift"
        } else if first.trimmingCharacters(in: .whitespaces) == "Traceback (most recent call last):" {
            "python"
        } else if matchesRegex(goGoroutineRegex, in: first) {
            "go"
        } else if matchesRegex(jsErrorHeaderRegex, in: first),
                  hasUpcomingMatch(jsStackFrameRegex, lines: lines, after: start, limit: 3, consumed: consumed) {
            "javascript"
        } else if matchesRegex(javaErrorHeaderRegex, in: first),
                  hasUpcomingMatch(javaFrameRegex, lines: lines, after: start, limit: 3, consumed: consumed) {
            "java"
        } else {
            nil
        }
        guard let detectedLang = lang else { return nil }

        var end = start
        var j = start + 1
        var consecutiveBlanks = 0
        while j < lines.count && !consumed.contains(j) {
            let l = lines[j]
            if l.trimmingCharacters(in: .whitespaces).isEmpty {
                consecutiveBlanks += 1
                if consecutiveBlanks > 1 || !(j + 1 < lines.count && isStackContinuationLine(lines[j + 1])) {
                    break
                }
                end = j
                j += 1
                continue
            }
            consecutiveBlanks = 0
            guard isStackContinuationLine(l) else { break }
            end = j
            j += 1
        }

        let slice = trimBlankBoundaryLines(Array(lines[start...end]))
        guard slice.count >= 2 else { return nil }
        return (end, RawCandidate(
            content: slice.joined(separator: "\n"),
            languageHint: detectedLang,
            titleHint: slice.first.map { String($0.prefix(60)) },
            priority: 2
        ))
    }

    private static func scanJsonBlock(lines: [String], start: Int, consumed: Set<Int>) -> (Int, RawCandidate)? {
        let trimmed = lines[start].trimmingCharacters(in: .whitespaces)
        if !trimmed.hasPrefix("{") && !trimmed.hasPrefix("[") {
            guard let colonRange = trimmed.range(of: ":") else { return nil }
            let afterColon = trimmed[colonRange.upperBound...].trimmingCharacters(in: .whitespaces)
            guard (afterColon.hasPrefix("{") || afterColon.hasPrefix("[")),
                  afterColon.utf8.count >= 20, isValidJson(afterColon) else { return nil }
            let prefixTitle = String(trimmed[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
            return (start, RawCandidate(
                content: afterColon,
                languageHint: "json",
                titleHint: prefixTitle.isEmpty ? nil : prefixTitle,
                priority: 2
            ))
        }

        if ((trimmed.hasPrefix("{") && trimmed.hasSuffix("}")) || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]"))),
           trimmed.utf8.count >= 16, isValidJson(trimmed) {
            return (start, RawCandidate(content: trimmed, languageHint: "json", titleHint: nil, priority: 2))
        }

        var accumulated = ""
        var depth = 0
        var inString = false
        var escaped = false
        var totalBytes = 0
        let maxScanLines = min(lines.count, start + 500)

        for j in start..<maxScanLines {
            if consumed.contains(j) { break }
            let l = lines[j]
            if j > start { accumulated.append("\n") }
            accumulated.append(l)
            totalBytes += l.utf8.count + 1
            if totalBytes > maxBlockBytes { break }

            for ch in l {
                if escaped { escaped = false; continue }
                if ch == "\\" && inString { escaped = true; continue }
                if ch == "\"" { inString.toggle(); continue }
                if !inString {
                    if ch == "{" || ch == "[" { depth += 1 }
                    else if ch == "}" || ch == "]" { depth -= 1 }
                }
            }
            if depth == 0 {
                let candidateTrimmed = accumulated.trimmingCharacters(in: .whitespacesAndNewlines)
                guard candidateTrimmed.utf8.count >= 16, isValidJson(candidateTrimmed) else { return nil }
                return (j, RawCandidate(content: candidateTrimmed, languageHint: "json", titleHint: nil, priority: 2))
            } else if depth < 0 {
                return nil
            }
        }
        return nil
    }

    private static func scanSqlBlock(lines: [String], start: Int, consumed: Set<Int>) -> (Int, RawCandidate)? {
        let firstTrimmed = lines[start].trimmingCharacters(in: .whitespaces)
        guard matchesRegex(sqlStartRegex, in: firstTrimmed) else { return nil }
        var end = start
        var j = start + 1
        while j < lines.count && !consumed.contains(j) {
            let t = lines[j].trimmingCharacters(in: .whitespaces)
            if t.isEmpty { break }
            end = j
            if t.hasSuffix(";") { break }
            j += 1
        }
        let slice = trimBlankBoundaryLines(Array(lines[start...end]))
        let joined = slice.joined(separator: "\n")
        let upper = joined.uppercased()
        let hasClause = upper.contains(" FROM ") || upper.contains("\nFROM ")
            || upper.contains(" VALUES") || upper.contains(" SET ")
            || upper.contains("CREATE TABLE") || upper.contains("CREATE OR REPLACE")
        guard slice.count >= 2 || (hasClause && joined.trimmingCharacters(in: .whitespaces).hasSuffix(";")) else {
            return nil
        }
        return (end, RawCandidate(content: joined, languageHint: "sql", titleHint: nil, priority: 1))
    }

    private static func scanYamlBlock(lines: [String], start: Int, consumed: Set<Int>) -> (Int, RawCandidate)? {
        guard isYamlCandidateLine(lines[start]) else { return nil }
        var end = start
        var count = 1
        var j = start + 1
        while j < lines.count && !consumed.contains(j) {
            if lines[j].trimmingCharacters(in: .whitespaces).isEmpty { break }
            guard isYamlCandidateLine(lines[j]) || lines[j].hasPrefix("  ") else { break }
            end = j
            count += 1
            j += 1
        }
        guard count >= 3 else { return nil }
        let slice = trimBlankBoundaryLines(Array(lines[start...end]))
        guard slice.count >= 3 else { return nil }
        return (end, RawCandidate(content: slice.joined(separator: "\n"), languageHint: "yaml", titleHint: nil, priority: 1))
    }

    private static func scanShellBlock(lines: [String], start: Int, consumed: Set<Int>) -> (Int, RawCandidate)? {
        let firstTrimmed = lines[start].trimmingCharacters(in: .whitespaces)
        let isShebang = firstTrimmed.hasPrefix("#!/")
        guard isShebang || isShellLine(firstTrimmed) else { return nil }
        var end = start
        var j = start + 1
        while j < lines.count && !consumed.contains(j) {
            let t = lines[j].trimmingCharacters(in: .whitespaces)
            if t.isEmpty { break }
            guard isShebang || isShellLine(t) || lines[j - 1].trimmingCharacters(in: .whitespaces).hasSuffix("\\") else { break }
            end = j
            j += 1
        }
        let slice = trimBlankBoundaryLines(Array(lines[start...end]))
        guard slice.count >= 2 else { return nil }
        return (end, RawCandidate(content: slice.joined(separator: "\n"), languageHint: "bash", titleHint: nil, priority: 1))
    }

    // MARK: - Classification, Deduplication & Safety Bounds

    private static func finalizeBlocks(from candidates: [RawCandidate], maxBlocks: Int) -> [ExtractedCodeBlock] {
        var orderedFingerprints: [String] = []
        var bestByFingerprint: [String: RawCandidate] = [:]

        for candidate in candidates {
            let trimmed = candidate.content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let fp = canonicalFingerprint(trimmed)
            if let existing = bestByFingerprint[fp] {
                if candidate.priority > existing.priority
                    || (candidate.priority == existing.priority && candidate.languageHint != nil && existing.languageHint == nil) {
                    bestByFingerprint[fp] = candidate
                }
            } else {
                orderedFingerprints.append(fp)
                bestByFingerprint[fp] = candidate
            }
        }

        let highPriorityContents = orderedFingerprints
            .compactMap { bestByFingerprint[$0] }
            .filter { $0.priority >= 3 }
            .map { $0.content }

        var results: [ExtractedCodeBlock] = []
        for fp in orderedFingerprints {
            guard results.count < maxBlocks, let candidate = bestByFingerprint[fp] else { continue }
            if candidate.priority < 3 {
                let trimmed = candidate.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if highPriorityContents.contains(where: { $0.contains(trimmed) }) { continue }
            }

            let bounded = truncateUTF8(candidate.content, maxBytes: maxBlockBytes)
            let (kind, languageLabel, validJson) = classify(content: bounded, languageHint: candidate.languageHint)
            let lines = splitLines(bounded)
            let errorIndices = detectErrorLines(in: lines, kind: kind)
            let index = results.count
            let title = deriveTitle(hint: candidate.titleHint, kind: kind, languageLabel: languageLabel, lines: lines, index: index)

            results.append(ExtractedCodeBlock(
                id: "code-\(index)",
                kind: kind,
                title: title,
                languageLabel: languageLabel,
                rawContent: bounded,
                lineCount: lines.count,
                byteSize: bounded.utf8.count,
                errorLineIndices: errorIndices,
                hasErrorSignal: !errorIndices.isEmpty || kind == .stackTrace,
                isValidJson: validJson
            ))
        }
        return results
    }

    private static func classify(content: String, languageHint: String?) -> (CodeBlockKind, String, Bool) {
        let hint = languageHint?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let validJson = isValidJson(content)
        if hint == "json" || hint == "jsonc" || validJson { return (.json, "JSON", validJson) }
        if hint == "diff" || hint == "patch" || looksLikeDiff(content) { return (.diff, "Diff", false) }
        if ["sql", "postgres", "postgresql", "sqlite", "mysql"].contains(hint) { return (.sql, "SQL", false) }
        if hint == "yaml" || hint == "yml" { return (.yaml, "YAML", false) }
        if ["sh", "bash", "zsh", "shell", "console"].contains(hint) { return (.shell, "Shell", false) }
        if looksLikeStackTrace(content) {
            let label: String = switch hint {
            case "rust", "rs": "Rust"
            case "swift": "Swift"
            case "python", "py": "Python"
            case "js", "javascript", "ts", "typescript": "JS/TS"
            case "java": "Java"
            case "go", "golang": "Go"
            default: inferStackLanguageLabel(content)
            }
            return (.stackTrace, label, false)
        }
        if !hint.isEmpty { return (.code, displayLanguageLabel(for: hint), false) }
        if matchesRegex(sqlStartRegex, in: content.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return (.sql, "SQL", false)
        }
        return (.code, "Code", false)
    }

    private static func detectErrorLines(in lines: [String], kind: CodeBlockKind) -> [Int] {
        lines.enumerated().compactMap { idx, line in
            if kind == .diff && (line.hasPrefix("+") || line.hasPrefix("-"))
                && !line.contains("panicked at") && !line.contains("Fatal error:") {
                return nil
            }
            let hit = matchesRegex(errorLineRegex, in: line)
                || matchesRegex(rustPanicRegex, in: line)
                || matchesRegex(swiftFatalRegex, in: line)
                || matchesRegex(jsErrorHeaderRegex, in: line)
                || matchesRegex(goGoroutineRegex, in: line)
            return hit ? idx : nil
        }
    }

    // MARK: - Internal Helpers & Predicates

    static func isDiffHunkHeader(_ line: String) -> Bool {
        matchesRegex(diffHunkRegex, in: line)
    }

    static func isStackFrameLine(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        return matchesRegex(jsStackFrameRegex, in: line)
            || matchesRegex(javaFrameRegex, in: line)
            || matchesRegex(pythonFrameRegex, in: line)
            || t.hasPrefix("at ")
            || (t.first?.isNumber == true && t.contains(": "))
            || t.range(of: #"^\d+\s+\S+\s+0x[0-9a-fA-F]+"#, options: .regularExpression) != nil
            || t.hasPrefix("note:")
            || t.contains(".swift:") || t.contains(".rs:") || t.contains(".go:")
            || t.hasPrefix("... ")
    }

    private static func stripIgnoredHtmlSections(_ html: String) -> String {
        ignoredHtmlRegex.stringByReplacingMatches(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html), withTemplate: "")
    }

    private static func cleanHtmlCodeText(_ raw: String) -> String {
        var text = lineBreakTagRegex.stringByReplacingMatches(in: raw, range: NSRange(raw.startIndex..<raw.endIndex, in: raw), withTemplate: "\n")
        text = htmlTagRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text), withTemplate: "")
        text = EmailTableExtractor.decodeHtmlEntities(text)
        return trimBlankBoundaryLines(normalizeLineEndings(text).components(separatedBy: "\n")).joined(separator: "\n")
    }

    private static func extractLanguageHint(fromAttributes attrs: String) -> String? {
        let patterns = [
            #"(?:class|data-lang|data-language)\s*=\s*["'][^"']*(?:language-|lang-)([A-Za-z0-9_+-]+)"#,
            #"(?:data-lang|data-language|lang)\s*=\s*["']([A-Za-z0-9_+-]+)["']"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: attrs, range: NSRange(attrs.startIndex..<attrs.endIndex, in: attrs)),
               let r = Range(match.range(at: 1), in: attrs) {
                return String(attrs[r])
            }
        }
        return nil
    }

    private static func trimBlankBoundaryLines(_ lines: [String]) -> [String] {
        var slice = lines
        while let first = slice.first, first.trimmingCharacters(in: .whitespaces).isEmpty { slice.removeFirst() }
        while let last = slice.last, last.trimmingCharacters(in: .whitespaces).isEmpty { slice.removeLast() }
        return slice
    }

    private static func canonicalFingerprint(_ text: String) -> String {
        splitLines(text).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private static func truncateUTF8(_ text: String, maxBytes: Int) -> String {
        guard text.utf8.count > maxBytes else { return text }
        var byteCount = 0
        var endIndex = text.startIndex
        for idx in text.unicodeScalars.indices {
            let scalarBytes = text.unicodeScalars[idx].utf8.count
            if byteCount + scalarBytes > maxBytes { break }
            byteCount += scalarBytes
            endIndex = text.unicodeScalars.index(after: idx)
        }
        return String(text[..<endIndex])
    }

    private static func matchesRegex(_ regex: NSRegularExpression, in text: String) -> Bool {
        regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) != nil
    }

    private static func hasUpcomingMatch(
        _ regex: NSRegularExpression,
        lines: [String],
        after start: Int,
        limit: Int,
        consumed: Set<Int>
    ) -> Bool {
        let maxIdx = min(lines.count - 1, start + limit)
        guard start + 1 <= maxIdx else { return false }
        return ((start + 1)...maxIdx).contains { !consumed.contains($0) && matchesRegex(regex, in: lines[$0]) }
    }

    private static func isStackContinuationLine(_ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        if isStackFrameLine(line) || line.hasPrefix("  ") || line.hasPrefix("\t") { return true }
        return t.hasPrefix("stack backtrace:") || t.hasPrefix("Caused by:") || t.hasPrefix("note:")
            || t.hasPrefix("Location:") || matchesRegex(jsErrorHeaderRegex, in: t)
            || matchesRegex(pythonFrameRegex, in: line)
            || t.range(of: #"^[A-Za-z_][\w.]*(?:Error|Exception)\b"#, options: .regularExpression) != nil
    }

    private static func isYamlCandidateLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard matchesRegex(yamlLineRegex, in: line) else { return false }
        if let colonIdx = trimmed.firstIndex(of: ":") {
            let key = String(trimmed[..<colonIdx]).trimmingCharacters(in: .whitespaces).lowercased()
            if ignoredEmailHeaderKeys.contains(key) { return false }
        }
        return true
    }

    private static func isShellLine(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix("$ ") && trimmed.count > 2 { return true }
        let prefixes = ["curl ", "cargo ", "swift ", "git ", "docker ", "kubectl ", "npm ", "pnpm ", "yarn ", "pytest "]
        return prefixes.contains { trimmed.hasPrefix($0) }
    }

    private static func looksLikeDiff(_ content: String) -> Bool {
        splitLines(content).contains { $0.hasPrefix("diff --git ") || isDiffHunkHeader($0) }
    }

    private static func looksLikeStackTrace(_ content: String) -> Bool {
        splitLines(content).contains {
            matchesRegex(rustPanicRegex, in: $0) || matchesRegex(swiftFatalRegex, in: $0)
                || $0.trimmingCharacters(in: .whitespaces) == "Traceback (most recent call last):"
                || matchesRegex(jsStackFrameRegex, in: $0) || matchesRegex(javaFrameRegex, in: $0)
                || matchesRegex(goGoroutineRegex, in: $0)
        }
    }

    private static func inferStackLanguageLabel(_ content: String) -> String {
        if content.contains("panicked at") || content.contains(".rs:") { return "Rust" }
        if content.contains("Fatal error:") || content.contains(".swift:") { return "Swift" }
        if content.contains("Traceback (most recent call last):") || content.contains(".py\"") { return "Python" }
        if content.contains("goroutine ") || content.contains(".go:") { return "Go" }
        if content.contains("Exception in thread ") { return "Java" }
        if matchesRegex(jsStackFrameRegex, in: content) || content.contains(".ts:") || content.contains(".js:") { return "JS/TS" }
        return "Stack Trace"
    }

    private static func displayLanguageLabel(for hint: String) -> String {
        switch hint.lowercased() {
        case "ts", "typescript": "TypeScript"
        case "js", "javascript": "JavaScript"
        case "py", "python": "Python"
        case "rs", "rust": "Rust"
        case "swift": "Swift"
        case "go", "golang": "Go"
        case "sql": "SQL"
        case "yaml", "yml": "YAML"
        case "json": "JSON"
        case "diff", "patch": "Diff"
        case "sh", "bash", "zsh", "shell": "Shell"
        default: hint.capitalized
        }
    }

    private static func extractDiffTitle(from lines: [String]) -> String? {
        for line in lines where line.hasPrefix("diff --git ") {
            if let last = line.split(separator: " ").last {
                return String(last.hasPrefix("b/") ? last.dropFirst(2) : last)
            }
        }
        for line in lines where line.hasPrefix("+++ ") {
            let path = String(line.dropFirst(4)).trimmingCharacters(in: .whitespaces)
            if path != "/dev/null" { return path.hasPrefix("b/") ? String(path.dropFirst(2)) : path }
        }
        return nil
    }

    private static func deriveTitle(
        hint: String?,
        kind: CodeBlockKind,
        languageLabel: String,
        lines: [String],
        index: Int
    ) -> String {
        if let hint, !hint.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return hint.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if kind == .diff, let diffTitle = extractDiffTitle(from: lines) { return diffTitle }
        return "\(languageLabel) #\(index + 1)"
    }
}
