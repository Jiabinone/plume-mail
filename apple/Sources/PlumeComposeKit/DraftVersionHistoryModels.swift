import Foundation
import PlumeModels

/// Origin of a saved draft checkpoint.
public enum DraftSnapshotSource: String, Codable, Sendable, Equatable, CaseIterable {
    case manual
    case auto
    case beforeRestore
}

/// Immutable point-in-time checkpoint for an in-progress compose draft.
public struct DraftSnapshot: Codable, Sendable, Equatable, Identifiable, Hashable {
    public let id: UUID
    public let draftKey: String
    public let createdAtTs: Int64
    public let subject: String
    public let body: String
    public let source: DraftSnapshotSource
    public let label: String?
    public let wordCount: Int

    public init(
        id: UUID = UUID(),
        draftKey: String,
        createdAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        subject: String,
        body: String,
        source: DraftSnapshotSource,
        label: String? = nil,
        wordCount: Int? = nil
    ) {
        self.id = id
        self.draftKey = draftKey
        self.createdAtTs = createdAtTs
        self.subject = subject
        self.body = body
        self.source = source
        let trimmedLabel = label?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.label = (trimmedLabel?.isEmpty == false) ? trimmedLabel : nil
        self.wordCount = wordCount ?? DraftVersionHistoryHelpers.wordCount(for: body)
    }

    public func previewSnippet(maxLength: Int = 72) -> String {
        let singleLine = body
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate = singleLine.isEmpty
            ? subject.trimmingCharacters(in: .whitespacesAndNewlines)
            : singleLine
        guard maxLength > 0, candidate.count > maxLength else {
            return candidate
        }
        if maxLength == 1 {
            return String(candidate.prefix(1))
        }
        return String(candidate.prefix(maxLength - 1)) + "…"
    }
}

/// Ordered token-level segment returned by `DraftDiffEngine`.
public enum DraftDiffSegment: Equatable, Sendable, Hashable {
    case unchanged(String)
    case added(String)
    case removed(String)

    public var text: String {
        switch self {
        case .unchanged(let value), .added(let value), .removed(let value):
            return value
        }
    }
}

/// Word-level summary statistics for a diff comparison.
public struct DraftDiffStats: Equatable, Sendable {
    public let addedWords: Int
    public let removedWords: Int
    public let hasChanges: Bool

    public init(addedWords: Int, removedWords: Int, hasChanges: Bool? = nil) {
        self.addedWords = max(0, addedWords)
        self.removedWords = max(0, removedWords)
        self.hasChanges = hasChanges ?? (addedWords > 0 || removedWords > 0)
    }
}

/// Complete diff output containing coalesced segments, word stats, and fallback metadata.
public struct DraftDiffResult: Equatable, Sendable {
    public let segments: [DraftDiffSegment]
    public let stats: DraftDiffStats
    public let usedFallback: Bool

    public init(segments: [DraftDiffSegment], stats: DraftDiffStats, usedFallback: Bool) {
        self.segments = segments
        self.stats = stats
        self.usedFallback = usedFallback
    }
}

/// Bilingual helpers for draft key derivation and mixed CJK/Latin word counting.
public enum DraftVersionHistoryHelpers: Sendable {
    /// Counts words in mixed Latin and CJK text (each CJK ideograph/kana/hangul counts as 1 unit;
    /// contiguous non-CJK alphanumeric sequences count as 1 word).
    public static func wordCount(for text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var count = 0
        var inLatinWord = false

        for scalar in text.unicodeScalars {
            if isCJKScalar(scalar) {
                if inLatinWord {
                    inLatinWord = false
                }
                count += 1
            } else if CharacterSet.alphanumerics.contains(scalar) {
                if !inLatinWord {
                    inLatinWord = true
                    count += 1
                }
            } else {
                inLatinWord = false
            }
        }
        return count
    }

    /// Derives a deterministic storage key for a compose draft across sessions.
    public static func draftKey(
        accountId: String,
        replyMessageId: String?,
        draftUid: UInt32?,
        sessionId: UUID? = nil
    ) -> String {
        let trimmedAccount = accountId.trimmingCharacters(in: .whitespacesAndNewlines)
        let acct = trimmedAccount.isEmpty ? "default" : trimmedAccount

        if let rawReply = replyMessageId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawReply.isEmpty {
            return "\(acct)|reply|\(rawReply)"
        }
        if let draftUid {
            return "\(acct)|uid|\(draftUid)"
        }
        if let sessionId {
            return "\(acct)|session|\(sessionId.uuidString)"
        }
        return "\(acct)|compose"
    }

    static func isCJKScalar(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x309F, // Hiragana
             0x30A0...0x30FF, // Katakana
             0x3400...0x4DBF, // CJK Extension A
             0x4E00...0x9FFF, // CJK Unified Ideographs
             0xAC00...0xD7AF, // Hangul Syllables
             0xF900...0xFAFF, // CJK Compatibility Ideographs
             0x20000...0x2A6DF, // CJK Extension B
             0x2A700...0x2B73F, // CJK Extension C
             0x2B740...0x2B81F, // CJK Extension D
             0x2B820...0x2CEAF: // CJK Extension E/F
            return true
        default:
            return false
        }
    }
}

/// Zero-dependency, token-preserving word/CJK LCS diff engine with bounded fallback.
public enum DraftDiffEngine: Sendable {
    public static let defaultMaxTokens = 320

    /// Splits text into lossless tokens where `tokenize(text).joined() == text`.
    public static func tokenize(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var tokens: [String] = []
        tokens.reserveCapacity(min(text.count, 256))

        var currentWord = ""
        var currentSpaces = ""

        func flushWord() {
            if !currentWord.isEmpty {
                tokens.append(currentWord)
                currentWord.removeAll(keepingCapacity: true)
            }
        }

        func flushSpaces() {
            if !currentSpaces.isEmpty {
                tokens.append(currentSpaces)
                currentSpaces.removeAll(keepingCapacity: true)
            }
        }

        for char in text {
            if char == "\n" || char == "\r" || char == "\r\n" {
                flushWord()
                flushSpaces()
                tokens.append(String(char))
                continue
            }

            let scalars = char.unicodeScalars
            let isCJK = scalars.contains(where: DraftVersionHistoryHelpers.isCJKScalar)
            if isCJK {
                flushWord()
                flushSpaces()
                tokens.append(String(char))
                continue
            }

            if char.isWhitespace {
                flushWord()
                currentSpaces.append(char)
                continue
            }

            if char.isLetter || char.isNumber {
                flushSpaces()
                currentWord.append(char)
            } else {
                flushWord()
                flushSpaces()
                tokens.append(String(char))
            }
        }

        flushWord()
        flushSpaces()
        return tokens
    }

    /// Computes a word-level diff from `old` to `new`, falling back to prefix/suffix diff
    /// if either side exceeds `maxTokens`.
    public static func diff(
        old: String,
        new: String,
        maxTokens: Int = defaultMaxTokens
    ) -> DraftDiffResult {
        if old == new {
            let segments: [DraftDiffSegment] = old.isEmpty ? [] : [.unchanged(old)]
            return DraftDiffResult(
                segments: segments,
                stats: DraftDiffStats(addedWords: 0, removedWords: 0, hasChanges: false),
                usedFallback: false
            )
        }

        let oldTokens = tokenize(old)
        let newTokens = tokenize(new)

        var prefixCount = 0
        let minCount = min(oldTokens.count, newTokens.count)
        while prefixCount < minCount && oldTokens[prefixCount] == newTokens[prefixCount] {
            prefixCount += 1
        }

        var suffixCount = 0
        let remainingOld = oldTokens.count - prefixCount
        let remainingNew = newTokens.count - prefixCount
        let maxSuffix = min(remainingOld, remainingNew)
        while suffixCount < maxSuffix
            && oldTokens[oldTokens.count - 1 - suffixCount] == newTokens[newTokens.count - 1 - suffixCount] {
            suffixCount += 1
        }

        let oldMid = Array(oldTokens[prefixCount..<(oldTokens.count - suffixCount)])
        let newMid = Array(newTokens[prefixCount..<(newTokens.count - suffixCount)])

        var rawSegments: [DraftDiffSegment] = []
        if prefixCount > 0 {
            rawSegments.append(.unchanged(oldTokens[0..<prefixCount].joined()))
        }

        let effectiveLimit = max(1, maxTokens)
        let useFallback = oldTokens.count > effectiveLimit || newTokens.count > effectiveLimit

        if oldMid.isEmpty && newMid.isEmpty {
            // Covered entirely by prefix/suffix.
        } else if oldMid.isEmpty {
            rawSegments.append(.added(newMid.joined()))
        } else if newMid.isEmpty {
            rawSegments.append(.removed(oldMid.joined()))
        } else if useFallback {
            rawSegments.append(.removed(oldMid.joined()))
            rawSegments.append(.added(newMid.joined()))
        } else {
            rawSegments.append(contentsOf: lcsDiffSegments(oldMid: oldMid, newMid: newMid))
        }

        if suffixCount > 0 {
            let suffixStart = oldTokens.count - suffixCount
            rawSegments.append(.unchanged(oldTokens[suffixStart...].joined()))
        }

        let coalesced = coalesceSegments(rawSegments)
        let stats = computeStats(from: coalesced)
        return DraftDiffResult(segments: coalesced, stats: stats, usedFallback: useFallback)
    }

    // MARK: - Private LCS Helpers

    private static func lcsDiffSegments(
        oldMid: [String],
        newMid: [String]
    ) -> [DraftDiffSegment] {
        let m = oldMid.count
        let n = newMid.count
        var dp = Array(repeating: Array(repeating: 0, count: n + 1), count: m + 1)

        for i in stride(from: m - 1, through: 0, by: -1) {
            for j in stride(from: n - 1, through: 0, by: -1) {
                if oldMid[i] == newMid[j] {
                    dp[i][j] = 1 + dp[i + 1][j + 1]
                } else {
                    dp[i][j] = max(dp[i + 1][j], dp[i][j + 1])
                }
            }
        }

        var segments: [DraftDiffSegment] = []
        segments.reserveCapacity(m + n)
        var i = 0
        var j = 0

        while i < m && j < n {
            if oldMid[i] == newMid[j] {
                segments.append(.unchanged(oldMid[i]))
                i += 1
                j += 1
            } else if dp[i + 1][j] >= dp[i][j + 1] {
                // Emit removals before additions for readable inline diff order.
                segments.append(.removed(oldMid[i]))
                i += 1
            } else {
                segments.append(.added(newMid[j]))
                j += 1
            }
        }

        while i < m {
            segments.append(.removed(oldMid[i]))
            i += 1
        }
        while j < n {
            segments.append(.added(newMid[j]))
            j += 1
        }
        return segments
    }

    private static func coalesceSegments(_ segments: [DraftDiffSegment]) -> [DraftDiffSegment] {
        var merged: [DraftDiffSegment] = []
        merged.reserveCapacity(segments.count)

        for segment in segments where !segment.text.isEmpty {
            guard let last = merged.last else {
                merged.append(segment)
                continue
            }
            switch (last, segment) {
            case (.unchanged(let a), .unchanged(let b)):
                merged[merged.count - 1] = .unchanged(a + b)
            case (.added(let a), .added(let b)):
                merged[merged.count - 1] = .added(a + b)
            case (.removed(let a), .removed(let b)):
                merged[merged.count - 1] = .removed(a + b)
            default:
                merged.append(segment)
            }
        }
        return merged
    }

    private static func computeStats(from segments: [DraftDiffSegment]) -> DraftDiffStats {
        var addedWords = 0
        var removedWords = 0
        var hasChanges = false

        for segment in segments {
            switch segment {
            case .unchanged:
                break
            case .added(let text):
                hasChanges = true
                addedWords += DraftVersionHistoryHelpers.wordCount(for: text)
            case .removed(let text):
                hasChanges = true
                removedWords += DraftVersionHistoryHelpers.wordCount(for: text)
            }
        }
        return DraftDiffStats(
            addedWords: addedWords,
            removedWords: removedWords,
            hasChanges: hasChanges
        )
    }
}
