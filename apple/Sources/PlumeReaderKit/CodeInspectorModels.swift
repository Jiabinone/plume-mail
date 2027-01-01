import Foundation
import PlumeModels

/// Semantic classification of an extracted code, payload, diff, or log block.
public enum CodeBlockKind: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
    case json
    case diff
    case stackTrace
    case sql
    case yaml
    case shell
    case code

    /// Safe default file extension when exporting the block via `NSSavePanel`.
    public var fileExtension: String {
        switch self {
        case .json: "json"
        case .diff: "diff"
        case .stackTrace: "log"
        case .sql: "sql"
        case .yaml: "yaml"
        case .shell: "sh"
        case .code: "txt"
        }
    }

    /// SF Symbol name representing this block kind in the Plume UI.
    public var sfSymbolName: String {
        switch self {
        case .json: "curlybraces"
        case .diff: "arrow.left.arrow.right.square"
        case .stackTrace: "exclamationmark.triangle"
        case .sql: "cylinder.split.1x2"
        case .yaml: "list.bullet.indent"
        case .shell: "terminal"
        case .code: "chevron.left.forwardslash.chevron.right"
        }
    }

    /// Localization key for the human-readable kind badge.
    public var l10nKey: String {
        switch self {
        case .json: "code_inspector.kind.json"
        case .diff: "code_inspector.kind.diff"
        case .stackTrace: "code_inspector.kind.stack_trace"
        case .sql: "code_inspector.kind.sql"
        case .yaml: "code_inspector.kind.yaml"
        case .shell: "code_inspector.kind.shell"
        case .code: "code_inspector.kind.code"
        }
    }
}

/// Visual semantic classification for a single rendered line in the inspector.
public enum CodeLineSemanticTone: Equatable, Hashable, Sendable {
    case plain
    case diffAdded
    case diffRemoved
    case diffHunk
    case diffMeta
    case errorHighlight
    case stackFrame
}

/// Lightweight token classification for pure-Swift JSON syntax coloring.
public enum JsonTokenKind: Equatable, Hashable, Sendable {
    case key
    case string
    case number
    case keyword
    case punctuation
    case whitespace
}

/// A single token span within a line of JSON.
public struct JsonLineToken: Equatable, Hashable, Sendable {
    public let text: String
    public let kind: JsonTokenKind

    public init(text: String, kind: JsonTokenKind) {
        self.text = text
        self.kind = kind
    }
}

/// A structured code, JSON, diff, or stack-trace block extracted from an email body.
public struct ExtractedCodeBlock: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let kind: CodeBlockKind
    public let title: String
    public let languageLabel: String
    public let rawContent: String
    public let lineCount: Int
    public let byteSize: Int
    public let errorLineIndices: [Int]
    public let hasErrorSignal: Bool
    public let isValidJson: Bool

    public init(
        id: String,
        kind: CodeBlockKind,
        title: String,
        languageLabel: String,
        rawContent: String,
        lineCount: Int? = nil,
        byteSize: Int? = nil,
        errorLineIndices: [Int] = [],
        hasErrorSignal: Bool? = nil,
        isValidJson: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.languageLabel = languageLabel
        self.rawContent = rawContent
        self.lineCount = lineCount ?? CodeInspectorEngine.lineCount(of: rawContent)
        self.byteSize = byteSize ?? rawContent.utf8.count
        self.errorLineIndices = errorLineIndices
        self.hasErrorSignal = hasErrorSignal ?? !errorLineIndices.isEmpty
        self.isValidJson = isValidJson
    }
}

/// Aggregate summary for all extracted blocks in an email message.
public struct CodeBlockSummary: Equatable, Hashable, Sendable {
    public let totalCount: Int
    public let kinds: [CodeBlockKind]
    public let hasErrors: Bool
    public let totalLines: Int

    public init(
        totalCount: Int,
        kinds: [CodeBlockKind],
        hasErrors: Bool,
        totalLines: Int
    ) {
        self.totalCount = totalCount
        self.kinds = kinds
        self.hasErrors = hasErrors
        self.totalLines = totalLines
    }

    public init(blocks: [ExtractedCodeBlock]) {
        self.totalCount = blocks.count
        var orderedKinds: [CodeBlockKind] = []
        var seen = Set<CodeBlockKind>()
        var errorDetected = false
        var lineSum = 0
        for block in blocks {
            if seen.insert(block.kind).inserted {
                orderedKinds.append(block.kind)
            }
            if block.hasErrorSignal {
                errorDetected = true
            }
            lineSum += block.lineCount
        }
        self.kinds = orderedKinds
        self.hasErrors = errorDetected
        self.totalLines = lineSum
    }
}

// MARK: - Formatting, Search, Tokenization & Demo Extensions

extension CodeInspectorEngine {
    /// Returns true when the trimmed text is a valid JSON object (`{...}`) or array (`[...]`)
    /// within the safety size limit.
    public static func isValidJson(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (trimmed.hasPrefix("{") && trimmed.hasSuffix("}"))
            || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")) else {
            return false
        }
        guard trimmed.utf8.count <= maxJsonPrettyBytes,
              let data = trimmed.data(using: .utf8) else {
            return false
        }
        return (try? JSONSerialization.jsonObject(with: data, options: [])) != nil
    }

    /// Formats a valid JSON object or array using sorted keys and unescaped slashes.
    public static func prettyPrintJson(_ raw: String) -> String? {
        formatJson(raw, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    }

    /// Minifies a valid JSON object or array onto a single line.
    public static func minifyJson(_ raw: String) -> String? {
        formatJson(raw, options: [.sortedKeys, .withoutEscapingSlashes])
    }

    private static func formatJson(_ raw: String, options: JSONSerialization.WritingOptions) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (trimmed.hasPrefix("{") && trimmed.hasSuffix("}"))
            || (trimmed.hasPrefix("[") && trimmed.hasSuffix("]")),
              trimmed.utf8.count <= maxJsonPrettyBytes,
              let data = trimmed.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data, options: []),
              let formattedData = try? JSONSerialization.data(withJSONObject: object, options: options),
              let result = String(data: formattedData, encoding: .utf8) else {
            return nil
        }
        return result
    }

    /// Returns 0-based line indices containing `query` (case-insensitive).
    public static func matchesSearch(_ content: String, query: String) -> [Int] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return [] }
        return splitLines(content).enumerated().compactMap { idx, line in
            line.localizedCaseInsensitiveContains(needle) ? idx : nil
        }
    }

    /// Splits normalized content into lines while preserving empty lines.
    public static func splitLines(_ content: String) -> [String] {
        normalizeLineEndings(content).components(separatedBy: "\n")
    }

    /// Returns the number of lines in `content` (0 for empty).
    public static func lineCount(of content: String) -> Int {
        guard !content.isEmpty else { return 0 }
        return splitLines(content).count
    }

    static func normalizeLineEndings(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    /// Classifies the visual semantic tone for a line in the sheet viewer.
    public static func lineTone(
        line: String,
        lineIndex: Int,
        block: ExtractedCodeBlock
    ) -> CodeLineSemanticTone {
        switch block.kind {
        case .diff:
            if line.hasPrefix("diff --git ") || line.hasPrefix("index ")
                || line.hasPrefix("--- ") || line.hasPrefix("+++ ") {
                return .diffMeta
            }
            if isDiffHunkHeader(line) { return .diffHunk }
            if line.hasPrefix("+") { return .diffAdded }
            if line.hasPrefix("-") { return .diffRemoved }
            return .plain
        case .stackTrace:
            if block.errorLineIndices.contains(lineIndex) { return .errorHighlight }
            return isStackFrameLine(line) ? .stackFrame : .plain
        default:
            return block.errorLineIndices.contains(lineIndex) ? .errorHighlight : .plain
        }
    }

    /// Produces a safe filename with path traversal / invalid characters stripped.
    public static func suggestedFilename(for block: ExtractedCodeBlock, subject: String = "") -> String {
        let baseRaw = block.title.isEmpty ? subject : block.title
        var cleaned = baseRaw.replacingOccurrences(of: "..", with: "-")
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|\0\n\r\t")
        cleaned = cleaned.components(separatedBy: forbidden).joined(separator: "-")
        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: " .-"))
        while cleaned.contains("--") {
            cleaned = cleaned.replacingOccurrences(of: "--", with: "-")
        }
        if cleaned.count > 64 {
            cleaned = String(cleaned.prefix(64)).trimmingCharacters(in: CharacterSet(charactersIn: " .-"))
        }
        let stem = cleaned.isEmpty ? "code-\(block.kind.rawValue)" : cleaned
        let ext = block.kind.fileExtension
        return stem.lowercased().hasSuffix(".\(ext)") ? stem : "\(stem).\(ext)"
    }

    /// Tokenizes a single line of JSON for lightweight native syntax coloring.
    public static func tokenizeJsonLine(_ line: String) -> [JsonLineToken] {
        var tokens: [JsonLineToken] = []
        let chars = Array(line)
        var i = 0
        let n = chars.count

        while i < n {
            let ch = chars[i]
            if ch == " " || ch == "\t" {
                let start = i
                while i < n && (chars[i] == " " || chars[i] == "\t") { i += 1 }
                tokens.append(JsonLineToken(text: String(chars[start..<i]), kind: .whitespace))
            } else if ch == "\"" {
                let start = i
                i += 1
                var escaped = false
                while i < n {
                    let c = chars[i]
                    if escaped { escaped = false }
                    else if c == "\\" { escaped = true }
                    else if c == "\"" { i += 1; break }
                    i += 1
                }
                let literal = String(chars[start..<i])
                var lookahead = i
                while lookahead < n && (chars[lookahead] == " " || chars[lookahead] == "\t") { lookahead += 1 }
                let isKey = lookahead < n && chars[lookahead] == ":"
                tokens.append(JsonLineToken(text: literal, kind: isKey ? .key : .string))
            } else if ch == "-" || ch.isNumber {
                let start = i
                if chars[i] == "-" { i += 1 }
                while i < n && (chars[i].isNumber || chars[i] == "." || chars[i] == "e"
                    || chars[i] == "E" || chars[i] == "+" || chars[i] == "-") { i += 1 }
                tokens.append(JsonLineToken(text: String(chars[start..<i]), kind: .number))
            } else if ch.isLetter {
                let start = i
                while i < n && chars[i].isLetter { i += 1 }
                let word = String(chars[start..<i])
                let kind: JsonTokenKind = (word == "true" || word == "false" || word == "null") ? .keyword : .punctuation
                tokens.append(JsonLineToken(text: word, kind: kind))
            } else {
                tokens.append(JsonLineToken(text: String(ch), kind: .punctuation))
                i += 1
            }
        }
        return tokens
    }

    /// Curated realistic `--demo` payloads (JSON webhook, unified git diff, Rust stack trace).
    public static func demoBlocks(localeCode: String) -> [ExtractedCodeBlock] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let jsonRaw = #"{"workflow":"CI - main","run_id":1042,"commit":"7f3a1c2","status":"failed","duration_ms":48320,"failing_crate":"plume-store","retryable":true,"checks":[{"name":"cargo-test","exit_code":101},{"name":"swift-build","exit_code":0}]}"#
        let diffRaw = """
        diff --git a/crates/plume-store/src/ops/wal.rs b/crates/plume-store/src/ops/wal.rs
        index 4a81d2c..91e0f4b 100644
        --- a/crates/plume-store/src/ops/wal.rs
        +++ b/crates/plume-store/src/ops/wal.rs
        @@ -42,7 +42,8 @@ impl WalCheckpoint {
             pub fn flush_batch(&self, conn: &Connection) -> Result<usize> {
        -        conn.execute_batch("PRAGMA wal_checkpoint(TRUNCATE);")?;
        +        let busy_ms = self.busy_timeout_ms.max(250);
        +        conn.pragma_update(None, "busy_timeout", busy_ms)?;
        +        conn.execute_batch("PRAGMA wal_checkpoint(PASSIVE);")?;
                 Ok(self.pending_frames.load(Ordering::Relaxed))
             }
        """
        let traceRaw = """
        thread 'ops::tests::wal_checkpoint_under_load' panicked at crates/plume-store/src/ops/wal.rs:45:9:
        assertion `left == right` failed: SQLITE_BUSY during concurrent checkpoint
        stack backtrace:
           0: std::panicking::begin_panic_handler
                     at /rustc/library/std/src/panicking.rs:665:5
           1: plume_store::ops::wal::WalCheckpoint::flush_batch
                     at ./crates/plume-store/src/ops/wal.rs:45:9
           2: plume_store::ops::tests::wal_checkpoint_under_load
                     at ./crates/plume-store/src/ops/tests/wal_tests.rs:88:5
        note: Some details are omitted, run with `RUST_BACKTRACE=full` for a verbose backtrace.
        """
        return [
            ExtractedCodeBlock(
                id: "demo-code-0",
                kind: .json,
                title: isZh ? "Webhook CI 失败载荷" : "CI Failure Webhook",
                languageLabel: "JSON",
                rawContent: jsonRaw,
                isValidJson: true
            ),
            ExtractedCodeBlock(
                id: "demo-code-1",
                kind: .diff,
                title: "crates/plume-store/src/ops/wal.rs",
                languageLabel: "Diff",
                rawContent: diffRaw
            ),
            ExtractedCodeBlock(
                id: "demo-code-2",
                kind: .stackTrace,
                title: isZh ? "Rust Cargo 测试崩溃堆栈" : "Cargo Test Panic Trace",
                languageLabel: "Rust",
                rawContent: traceRaw,
                errorLineIndices: [0, 1],
                hasErrorSignal: true
            ),
        ]
    }

    /// Resolves demo blocks for CI/GitHub/Sentry-like demo messages or explicit `PLUME_DEMO_CODE_INSPECTOR=1`.
    public static func demoBlocksIfApplicable(
        messageId: String,
        subject: String,
        senderAddress: String,
        localeCode: String,
        forceOverride: Bool
    ) -> [ExtractedCodeBlock] {
        if forceOverride || messageId == "work:INBOX:206" {
            return demoBlocks(localeCode: localeCode)
        }
        let haystack = "\(subject) \(senderAddress)".lowercased()
        let signals = ["run failed", "ci -", "github actions", "sentry", "stack trace", "deploy failed"]
        return signals.contains(where: { haystack.contains($0) }) ? demoBlocks(localeCode: localeCode) : []
    }
}
