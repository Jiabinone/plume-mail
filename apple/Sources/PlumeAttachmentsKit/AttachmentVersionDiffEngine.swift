import Foundation
import PlumeModels

/// Pure-Swift engine for smart attachment version pairing, bounded line/word LCS diffing,
/// RFC 4180 CSV/TSV cell-level semantic diffing, and Markdown report export.
public enum AttachmentVersionDiffEngine: Sendable {
    public static let maxLcsLines: Int = 800
    public static let maxInlineWords: Int = 1_200
    public static let maxDisplayLines: Int = 5_000
    private static let fastWindowSize: Int = 64

    private static let comparableExtensions: Set<String> = [
        "pdf", "txt", "log", "md", "markdown", "csv", "tsv",
        "json", "yaml", "yml", "xml", "html", "htm", "xhtml", "rtf",
        "ics", "conf", "ini", "toml",
    ]
    private static let tabularExtensions: Set<String> = ["csv", "tsv"]
    private static let comparableMimeTypes: Set<String> = [
        "application/pdf", "application/x-pdf", "application/json", "application/xml",
        "application/x-yaml", "application/yaml", "application/csv",
        "application/rtf", "application/xhtml+xml",
    ]

    // MARK: - Format Support

    public static func isComparable(filename: String, contentType: String) -> Bool {
        let ext = rawExtension(from: filename)
        if !ext.isEmpty { return comparableExtensions.contains(ext) }
        let mime = normalizedMimeType(from: contentType)
        return comparableMimeTypes.contains(mime) || mime.hasPrefix("text/")
    }

    public static func isComparable(_ item: IndexedAttachmentItem) -> Bool {
        isComparable(filename: item.filename, contentType: item.contentType)
    }

    public static func isTabularFilename(_ filename: String) -> Bool {
        tabularExtensions.contains(rawExtension(from: filename))
    }

    public static func isTabularItem(_ item: IndexedAttachmentItem) -> Bool {
        if isTabularFilename(item.filename) { return true }
        let mime = normalizedMimeType(from: item.contentType)
        return mime == "text/csv" || mime == "application/csv" || mime == "text/tab-separated-values"
    }

    // MARK: - Version Normalization & Smart Pairing

    public struct NormalizedFilename: Sendable, Equatable {
        public let baseStem: String
        public let canonicalExtension: String
        public let groupKey: String
        public let hadVersionMarker: Bool
        public let versionRank: Double
    }

    public static func normalizeFilename(_ filename: String) -> NormalizedFilename {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawExt = rawExtension(from: trimmed)
        let ext = canonicalExtension(rawExt)
        let rawStem: String = if let dotIdx = trimmed.lastIndex(of: "."), dotIdx > trimmed.startIndex, !rawExt.isEmpty {
            String(trimmed[..<dotIdx])
        } else {
            trimmed
        }

        var stem = rawStem.trimmingCharacters(in: .whitespacesAndNewlines)
        var hadMarker = false
        var rank: Double = 0
        var stageWeight: Double = 1

        for _ in 0..<8 {
            guard let stripped = stripTrailingMarker(from: stem),
                  !stripped.stem.trimmingCharacters(in: CharacterSet.alphanumerics.inverted).isEmpty else { break }
            stem = stripped.stem
            hadMarker = true
            rank += stripped.rank * stageWeight
            stageWeight *= 0.01
        }

        let cleanedStem = stem.trimmingCharacters(in: CharacterSet(charactersIn: " _-"))
        let finalStem = cleanedStem.isEmpty ? rawStem : cleanedStem
        let groupKey = finalStem
            .lowercased()
            .replacingOccurrences(of: #"[\s_-]+"#, with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))

        return NormalizedFilename(
            baseStem: finalStem,
            canonicalExtension: ext,
            groupKey: groupKey.isEmpty ? finalStem.lowercased() : groupKey,
            hadVersionMarker: hadMarker,
            versionRank: rank
        )
    }

    public static func detectVersionPairs(from items: [IndexedAttachmentItem]) -> [AttachmentVersionPair] {
        var dedupedById: [String: IndexedAttachmentItem] = [:]
        for item in items where isComparable(item) && dedupedById[item.id] == nil {
            dedupedById[item.id] = item
        }

        struct GroupEntry {
            let item: IndexedAttachmentItem
            let norm: NormalizedFilename
        }

        var groups: [String: [GroupEntry]] = [:]
        for item in dedupedById.values {
            let norm = normalizeFilename(item.filename)
            guard !norm.groupKey.isEmpty else { continue }
            groups["\(norm.groupKey)::\(norm.canonicalExtension)", default: []].append(GroupEntry(item: item, norm: norm))
        }

        var pairs: [AttachmentVersionPair] = []
        for entries in groups.values where entries.count >= 2 {
            let sorted = entries.sorted { lhs, rhs in
                if lhs.item.messageDateTs != rhs.item.messageDateTs { return lhs.item.messageDateTs < rhs.item.messageDateTs }
                if lhs.norm.versionRank != rhs.norm.versionRank { return lhs.norm.versionRank < rhs.norm.versionRank }
                let cmp = lhs.item.filename.localizedStandardCompare(rhs.item.filename)
                return cmp != .orderedSame ? cmp == .orderedAscending : lhs.item.id < rhs.item.id
            }

            for idx in 0..<(sorted.count - 1) {
                let oldEntry = sorted[idx]
                let newEntry = sorted[idx + 1]
                let sameSender = isSameSender(oldEntry.item, newEntry.item)
                let anyMarker = oldEntry.norm.hadVersionMarker || newEntry.norm.hadVersionMarker
                let distinctNames = oldEntry.item.filename.lowercased() != newEntry.item.filename.lowercased()
                let laterDate = newEntry.item.messageDateTs > oldEntry.item.messageDateTs

                var confidence = 0.68
                if anyMarker { confidence += 0.14 }
                if distinctNames { confidence += 0.04 }
                if sameSender { confidence += 0.09 }
                if laterDate { confidence += 0.05 }

                pairs.append(AttachmentVersionPair(
                    baseStem: newEntry.norm.baseStem,
                    fileExtension: newEntry.norm.canonicalExtension,
                    older: oldEntry.item,
                    newer: newEntry.item,
                    isSameSender: sameSender,
                    confidence: min(0.99, confidence)
                ))
            }
        }

        return pairs.sorted { lhs, rhs in
            if abs(lhs.confidence - rhs.confidence) > 0.0001 { return lhs.confidence > rhs.confidence }
            if lhs.newer.messageDateTs != rhs.newer.messageDateTs { return lhs.newer.messageDateTs > rhs.newer.messageDateTs }
            return lhs.baseStem.localizedStandardCompare(rhs.baseStem) == .orderedAscending
        }
    }

    // MARK: - Line-Level LCS Diff & Inline Segments

    private enum SeqOp<T> {
        case unchanged(T)
        case removed(T)
        case added(T)
    }

    public static func computeDiff(
        oldText: String,
        newText: String,
        oldName: String = "older.txt",
        newName: String = "newer.txt"
    ) -> AttachmentDiffReport {
        let oldLines = splitNormalizedLines(oldText)
        let newLines = splitNormalizedLines(newText)
        let isCsvAvailable = isTabularFilename(oldName) && isTabularFilename(newName)

        let (prefixCount, suffixCount) = commonEnds(oldLines, newLines)
        let oldMid = Array(oldLines[prefixCount..<(oldLines.count - suffixCount)])
        let newMid = Array(newLines[prefixCount..<(newLines.count - suffixCount)])

        var usedFallback = false
        var midOps: [SeqOp<String>] = []
        if oldLines.count > maxLcsLines || newLines.count > maxLcsLines {
            usedFallback = true
            midOps = windowedMatchLines(oldMid: oldMid, newMid: newMid)
        } else if !oldMid.isEmpty || !newMid.isEmpty {
            midOps = lcsBacktrack(oldMid, newMid)
        }

        var allOps: [SeqOp<String>] = []
        allOps.reserveCapacity(oldLines.count + newMid.count)
        for i in 0..<prefixCount { allOps.append(.unchanged(oldLines[i])) }
        allOps.append(contentsOf: midOps)
        if suffixCount > 0 {
            for i in (oldLines.count - suffixCount)..<oldLines.count { allOps.append(.unchanged(oldLines[i])) }
        }

        var builtLines: [AttachmentDiffLine] = []
        builtLines.reserveCapacity(allOps.count)
        var oldNum = 1, newNum = 1, idx = 0
        var addedCount = 0, removedCount = 0, modifiedCount = 0, unchangedCount = 0
        var modifiedSimilaritySum = 0.0
        var truncated = false

        func appendLine(_ line: AttachmentDiffLine) -> Bool {
            if builtLines.count >= maxDisplayLines {
                truncated = true
                return false
            }
            builtLines.append(line)
            return true
        }

        while idx < allOps.count && !truncated {
            switch allOps[idx] {
            case .unchanged(let text):
                if appendLine(AttachmentDiffLine(id: builtLines.count, oldLineNumber: oldNum, newLineNumber: newNum, kind: .unchanged, oldText: text, newText: text)) {
                    unchangedCount += 1; oldNum += 1; newNum += 1
                }
                idx += 1

            case .removed:
                var removedRun: [String] = []
                while idx < allOps.count, case .removed(let t) = allOps[idx] { removedRun.append(t); idx += 1 }
                var addedRun: [String] = []
                while idx < allOps.count, case .added(let t) = allOps[idx] { addedRun.append(t); idx += 1 }

                let pairCount = min(removedRun.count, addedRun.count)
                for p in 0..<pairCount {
                    let (segments, inlineFallback, sim) = computeInlineSegments(oldText: removedRun[p], newText: addedRun[p])
                    if inlineFallback { usedFallback = true }
                    let line = AttachmentDiffLine(id: builtLines.count, oldLineNumber: oldNum, newLineNumber: newNum, kind: .modified, oldText: removedRun[p], newText: addedRun[p], inlineSegments: segments)
                    if appendLine(line) {
                        modifiedCount += 1; modifiedSimilaritySum += sim; oldNum += 1; newNum += 1
                    } else { break }
                }
                if !truncated, removedRun.count > pairCount {
                    for r in pairCount..<removedRun.count {
                        if appendLine(AttachmentDiffLine(id: builtLines.count, oldLineNumber: oldNum, newLineNumber: nil, kind: .removed, oldText: removedRun[r], newText: "")) {
                            removedCount += 1; oldNum += 1
                        } else { break }
                    }
                }
                if !truncated, addedRun.count > pairCount {
                    for a in pairCount..<addedRun.count {
                        if appendLine(AttachmentDiffLine(id: builtLines.count, oldLineNumber: nil, newLineNumber: newNum, kind: .added, oldText: "", newText: addedRun[a])) {
                            addedCount += 1; newNum += 1
                        } else { break }
                    }
                }

            case .added(let text):
                if appendLine(AttachmentDiffLine(id: builtLines.count, oldLineNumber: nil, newLineNumber: newNum, kind: .added, oldText: "", newText: text)) {
                    addedCount += 1; newNum += 1
                }
                idx += 1
            }
        }

        let hunkIndices = builtLines.enumerated().compactMap { index, line -> Int? in
            guard line.isChanged, (index == 0 || !builtLines[index - 1].isChanged) else { return nil }
            return index
        }
        let totalLines = unchangedCount + addedCount + removedCount + modifiedCount
        let similarityRatio = totalLines == 0 ? 1.0 : (Double(unchangedCount) + modifiedSimilaritySum) / Double(totalLines)

        let csvChanges: [AttachmentCsvCellDiff] = if isCsvAvailable {
            computeCsvDiff(oldText: oldText, newText: newText, delimiter: (rawExtension(from: oldName) == "tsv" && rawExtension(from: newName) == "tsv") ? "\t" : ",")
        } else { [] }

        let stats = AttachmentDiffStats(
            addedLines: addedCount, removedLines: removedCount, modifiedLines: modifiedCount,
            unchangedLines: unchangedCount, similarityRatio: similarityRatio,
            hunkIndices: hunkIndices, usedFallback: usedFallback
        )
        return AttachmentDiffReport(
            olderName: oldName, newerName: newName, lines: builtLines,
            csvChanges: csvChanges, stats: stats, isCsvModeAvailable: isCsvAvailable, truncated: truncated
        )
    }

    // MARK: - CSV / TSV Semantic Cell Diff

    public static func parseCsvRecords(_ text: String, delimiter: Character = ",") -> [[String]] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        guard !normalized.isEmpty else { return [] }

        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        var idx = normalized.startIndex

        while idx < normalized.endIndex {
            let ch = normalized[idx]
            if inQuotes {
                if ch == "\"" {
                    let nextIdx = normalized.index(after: idx)
                    if nextIdx < normalized.endIndex && normalized[nextIdx] == "\"" {
                        currentField.append("\"")
                        idx = normalized.index(after: nextIdx)
                        continue
                    }
                    inQuotes = false
                } else {
                    currentField.append(ch)
                }
            } else if ch == "\"" && currentField.isEmpty {
                inQuotes = true
            } else if ch == delimiter {
                currentRow.append(currentField); currentField = ""
            } else if ch == "\n" {
                currentRow.append(currentField); rows.append(currentRow)
                currentRow = []; currentField = ""
            } else {
                currentField.append(ch)
            }
            idx = normalized.index(after: idx)
        }
        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }
        return rows
    }

    public static func computeCsvDiff(oldText: String, newText: String, delimiter: Character = ",") -> [AttachmentCsvCellDiff] {
        let oldRows = parseCsvRecords(oldText, delimiter: delimiter)
        let newRows = parseCsvRecords(newText, delimiter: delimiter)
        guard !oldRows.isEmpty || !newRows.isEmpty else { return [] }

        let maxRows = max(oldRows.count, newRows.count)
        let maxCols = max(oldRows.map(\.count).max() ?? 0, newRows.map(\.count).max() ?? 0)
        guard maxCols > 0 else { return [] }

        let oldHeaderRow = oldRows.first ?? []
        let newHeaderRow = newRows.first ?? []

        func headerName(col: Int) -> String {
            let candNew = col < newHeaderRow.count ? newHeaderRow[col].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            if !candNew.isEmpty { return candNew }
            let candOld = col < oldHeaderRow.count ? oldHeaderRow[col].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            return candOld.isEmpty ? "Col \(col + 1)" : candOld
        }

        var changes: [AttachmentCsvCellDiff] = []
        let startRow = (oldRows.count > 1 || newRows.count > 1) ? 1 : 0

        if startRow == 1 {
            for col in 0..<maxCols {
                let oldH = col < oldHeaderRow.count ? oldHeaderRow[col] : ""
                let newH = col < newHeaderRow.count ? newHeaderRow[col] : ""
                if oldH != newH {
                    let status: AttachmentCsvCellStatus = oldH.isEmpty ? .added : (newH.isEmpty ? .removed : .modified)
                    changes.append(AttachmentCsvCellDiff(rowIndex: 0, columnIndex: col, columnHeader: headerName(col: col), oldValue: oldH, newValue: newH, status: status))
                }
            }
        }

        for row in startRow..<maxRows {
            let oldRow = row < oldRows.count ? oldRows[row] : nil
            let newRow = row < newRows.count ? newRows[row] : nil
            for col in 0..<maxCols {
                let oldVal = oldRow.flatMap { col < $0.count ? $0[col] : "" } ?? ""
                let newVal = newRow.flatMap { col < $0.count ? $0[col] : "" } ?? ""
                if oldRow == nil {
                    if !newVal.isEmpty {
                        changes.append(AttachmentCsvCellDiff(rowIndex: row, columnIndex: col, columnHeader: headerName(col: col), oldValue: "", newValue: newVal, status: .added))
                    }
                } else if newRow == nil {
                    if !oldVal.isEmpty {
                        changes.append(AttachmentCsvCellDiff(rowIndex: row, columnIndex: col, columnHeader: headerName(col: col), oldValue: oldVal, newValue: "", status: .removed))
                    }
                } else if oldVal != newVal {
                    let status: AttachmentCsvCellStatus = oldVal.isEmpty ? .added : (newVal.isEmpty ? .removed : .modified)
                    changes.append(AttachmentCsvCellDiff(rowIndex: row, columnIndex: col, columnHeader: headerName(col: col), oldValue: oldVal, newValue: newVal, status: status))
                }
            }
        }
        return changes
    }

    // MARK: - Markdown Report Export

    public static func exportMarkdownReport(
        older: IndexedAttachmentItem,
        newer: IndexedAttachmentItem,
        report: AttachmentDiffReport,
        localeCode: String = "en"
    ) -> String {
        let l = { (key: String) in AttachmentVersionDiffL10n.string(key, localeCode: localeCode) }
        let lf = { (key: String, args: [CVarArg]) in
            String(format: AttachmentVersionDiffL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
        }
        let similarityPct = Int64((report.stats.similarityRatio * 100).rounded())
        var out: [String] = [
            l("diff.markdown.title"), "",
            lf("diff.markdown.pair_line", [older.filename, newer.filename]),
            lf("diff.markdown.similarity_line", [similarityPct]),
            lf("diff.markdown.stats_line", [Int64(report.stats.addedLines), Int64(report.stats.removedLines), Int64(report.stats.modifiedLines), Int64(report.stats.unchangedLines)]),
            lf("diff.markdown.older_source", [older.subject.isEmpty ? older.filename : older.subject, older.displaySender, older.messageId]),
            lf("diff.markdown.newer_source", [newer.subject.isEmpty ? newer.filename : newer.subject, newer.displaySender, newer.messageId]),
            "",
        ]

        if report.isCsvModeAvailable && !report.csvChanges.isEmpty {
            out.append(lf("diff.markdown.csv_heading", [Int64(report.csvChanges.count)]))
            out.append("")
            out.append("| \(l("diff.csv.col_row")) | \(l("diff.csv.col_header")) | \(l("diff.csv.col_status")) | \(l("diff.csv.col_old")) | \(l("diff.csv.col_new")) |")
            out.append("|---:|---|---|---|---|")
            for change in report.csvChanges.prefix(120) {
                let statusText = l("diff.csv.status.\(change.status.rawValue)")
                let safeOld = change.oldValue.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
                let safeNew = change.newValue.replacingOccurrences(of: "|", with: "\\|").replacingOccurrences(of: "\n", with: " ")
                let safeHeader = change.columnHeader.replacingOccurrences(of: "|", with: "\\|")
                out.append("| \(change.rowIndex) | \(safeHeader) | \(statusText) | \(safeOld) | \(safeNew) |")
            }
            out.append("")
        }

        out.append(l("diff.markdown.diff_heading"))
        out.append("")
        let changedLines = report.lines.filter(\.isChanged)
        if changedLines.isEmpty {
            out.append(l("diff.markdown.no_changes"))
        } else {
            out.append("```diff")
            for line in changedLines.prefix(200) {
                switch line.kind {
                case .unchanged: out.append("  \(line.newText)")
                case .added: out.append("+ \(line.newText)")
                case .removed: out.append("- \(line.oldText)")
                case .modified: out.append("- \(line.oldText)"); out.append("+ \(line.newText)")
                }
            }
            out.append("```")
        }
        return out.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func rawExtension(from filename: String) -> String {
        let trimmed = filename.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let dotIdx = trimmed.lastIndex(of: "."), dotIdx > trimmed.startIndex else { return "" }
        return String(trimmed[trimmed.index(after: dotIdx)...]).lowercased()
    }

    private static func canonicalExtension(_ ext: String) -> String {
        switch ext {
        case "htm": return "html"
        case "yml": return "yaml"
        case "markdown": return "md"
        default: return ext
        }
    }

    private static func normalizedMimeType(from contentType: String) -> String {
        (contentType.split(separator: ";", maxSplits: 1).first ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func isSameSender(_ lhs: IndexedAttachmentItem, _ rhs: IndexedAttachmentItem) -> Bool {
        let lAddr = lhs.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let rAddr = rhs.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !lAddr.isEmpty && !rAddr.isEmpty { return lAddr == rAddr }
        let lName = lhs.senderName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let rName = rhs.senderName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !lName.isEmpty && lName == rName
    }

    private static func stripTrailingMarker(from stem: String) -> (stem: String, rank: Double)? {
        let patterns: [(String, (String) -> Double)] = [
            (#"(?i)[ _-]*\(\s*(\d+)\s*\)$"#, { Double($0) ?? 0 }),
            (#"(?i)[ _-]+v(?:er(?:sion)?)?[._-]*(\d+(?:\.\d+)?)$"#, { Double($0) ?? 0 }),
            (#"(?i)[ _-]+rev(?:ision)?[._-]*(\d+)$"#, { 100 + (Double($0) ?? 0) }),
            (#"(?i)[ _-]+(20\d{2})[-_]?(\d{2})[-_]?(\d{2})$"#, { Double($0) ?? 0 }),
            (#"(?i)[ _-]+(draft)$"#, { _ in -50 }),
            (#"(?i)[ _-]+(old|prev|previous|orig|original)$"#, { _ in -20 }),
            (#"(?i)[ _-]+(copy|backup)(?:[ _-]*\d+)?$"#, { _ in 50 }),
            (#"(?i)[ _-]+(redline|markup)$"#, { _ in 200 }),
            (#"(?i)[ _-]+(updated|revised|rev)$"#, { _ in 500 }),
            (#"(?i)[ _-]+(clean|new)$"#, { _ in 700 }),
            (#"(?i)[ _-]+(final|approved|signed)$"#, { _ in 1000 }),
        ]
        for (pattern, ranker) in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: stem, range: NSRange(stem.startIndex..<stem.endIndex, in: stem)),
                  let fullRange = Range(match.range, in: stem) else { continue }
            var captured = ""
            for group in 1..<match.numberOfRanges {
                if let r = Range(match.range(at: group), in: stem) { captured += String(stem[r]) }
            }
            let prefix = String(stem[..<fullRange.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: " _-"))
            if !prefix.isEmpty { return (prefix, ranker(captured)) }
        }
        return nil
    }

    private static func splitNormalizedLines(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        return text.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
    }

    private static func commonEnds<T: Equatable>(_ a: [T], _ b: [T]) -> (prefix: Int, suffix: Int) {
        var prefix = 0
        let minCount = min(a.count, b.count)
        while prefix < minCount && a[prefix] == b[prefix] { prefix += 1 }
        var suffix = 0
        while suffix < (minCount - prefix) && a[a.count - 1 - suffix] == b[b.count - 1 - suffix] { suffix += 1 }
        return (prefix, suffix)
    }

    private static func lcsBacktrack<T: Equatable>(_ a: [T], _ b: [T]) -> [SeqOp<T>] {
        let m = a.count, n = b.count, cols = n + 1
        var dp = [Int](repeating: 0, count: (m + 1) * cols)
        if m > 0 && n > 0 {
            for i in stride(from: m - 1, through: 0, by: -1) {
                for j in stride(from: n - 1, through: 0, by: -1) {
                    dp[i * cols + j] = a[i] == b[j]
                        ? 1 + dp[(i + 1) * cols + (j + 1)]
                        : max(dp[(i + 1) * cols + j], dp[i * cols + (j + 1)])
                }
            }
        }
        var ops: [SeqOp<T>] = []
        ops.reserveCapacity(m + n)
        var i = 0, j = 0
        while i < m && j < n {
            if a[i] == b[j] { ops.append(.unchanged(a[i])); i += 1; j += 1 }
            else if dp[(i + 1) * cols + j] >= dp[i * cols + (j + 1)] { ops.append(.removed(a[i])); i += 1 }
            else { ops.append(.added(b[j])); j += 1 }
        }
        while i < m { ops.append(.removed(a[i])); i += 1 }
        while j < n { ops.append(.added(b[j])); j += 1 }
        return ops
    }

    private static func windowedMatchLines(oldMid: [String], newMid: [String]) -> [SeqOp<String>] {
        var newIndexMap: [String: [Int]] = [:]
        for (idx, line) in newMid.enumerated() { newIndexMap[line, default: []].append(idx) }
        var oldIndexMap: [String: [Int]] = [:]
        for (idx, line) in oldMid.enumerated() { oldIndexMap[line, default: []].append(idx) }

        var ops: [SeqOp<String>] = []
        ops.reserveCapacity(oldMid.count + newMid.count)
        var i = 0, j = 0
        while i < oldMid.count && j < newMid.count {
            if oldMid[i] == newMid[j] { ops.append(.unchanged(oldMid[i])); i += 1; j += 1; continue }
            let njOpt = newIndexMap[oldMid[i]]?.first(where: { $0 >= j && $0 < min(newMid.count, j + fastWindowSize) })
            let oiOpt = oldIndexMap[newMid[j]]?.first(where: { $0 >= i && $0 < min(oldMid.count, i + fastWindowSize) })
            switch (njOpt, oiOpt) {
            case (.some(let nj), .some(let oi)):
                if (nj - j) <= (oi - i) { while j < nj { ops.append(.added(newMid[j])); j += 1 } }
                else { while i < oi { ops.append(.removed(oldMid[i])); i += 1 } }
            case (.some(let nj), .none):
                while j < nj { ops.append(.added(newMid[j])); j += 1 }
            case (.none, .some(let oi)):
                while i < oi { ops.append(.removed(oldMid[i])); i += 1 }
            case (.none, .none):
                ops.append(.removed(oldMid[i])); ops.append(.added(newMid[j])); i += 1; j += 1
            }
        }
        while i < oldMid.count { ops.append(.removed(oldMid[i])); i += 1 }
        while j < newMid.count { ops.append(.added(newMid[j])); j += 1 }
        return ops
    }

    private static func computeInlineSegments(
        oldText: String,
        newText: String
    ) -> (segments: [AttachmentInlineDiffSpan], usedFallback: Bool, tokenSimilarity: Double) {
        let oldTokens = tokenizeInline(oldText)
        let newTokens = tokenizeInline(newText)
        let (prefix, suffix) = commonEnds(oldTokens, newTokens)
        let oldMid = Array(oldTokens[prefix..<(oldTokens.count - suffix)])
        let newMid = Array(newTokens[prefix..<(newTokens.count - suffix)])

        var rawSpans: [(String, AttachmentDiffLineKind)] = []
        if prefix > 0 { rawSpans.append((oldTokens[0..<prefix].joined(), .unchanged)) }

        var usedFallback = false
        var matchedTokenCount = prefix + suffix

        if oldTokens.count > maxInlineWords || newTokens.count > maxInlineWords {
            usedFallback = true
            if !oldMid.isEmpty { rawSpans.append((oldMid.joined(), .removed)) }
            if !newMid.isEmpty { rawSpans.append((newMid.joined(), .added)) }
        } else if !oldMid.isEmpty || !newMid.isEmpty {
            for op in lcsBacktrack(oldMid, newMid) {
                switch op {
                case .unchanged(let tok): rawSpans.append((tok, .unchanged)); matchedTokenCount += 1
                case .removed(let tok): rawSpans.append((tok, .removed))
                case .added(let tok): rawSpans.append((tok, .added))
                }
            }
        }
        if suffix > 0 { rawSpans.append((oldTokens[(oldTokens.count - suffix)...].joined(), .unchanged)) }

        var coalesced: [AttachmentInlineDiffSpan] = []
        for (text, kind) in rawSpans where !text.isEmpty {
            if let last = coalesced.last, last.kind == kind {
                coalesced[coalesced.count - 1] = AttachmentInlineDiffSpan(id: last.id, text: last.text + text, kind: kind)
            } else {
                coalesced.append(AttachmentInlineDiffSpan(id: coalesced.count, text: text, kind: kind))
            }
        }
        let maxTokenCount = max(oldTokens.count, newTokens.count)
        let similarity = maxTokenCount == 0 ? 1.0 : Double(matchedTokenCount) / Double(maxTokenCount)
        return (coalesced, usedFallback, similarity)
    }

    private static func tokenizeInline(_ text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        var tokens: [String] = []
        var buffer = ""
        enum Bucket { case none, word, space }
        var bucket: Bucket = .none

        func flush() {
            if !buffer.isEmpty { tokens.append(buffer); buffer = "" }
            bucket = .none
        }

        let chars = Array(text)
        for (index, ch) in chars.enumerated() {
            if ch.isWhitespace {
                if bucket != .space { flush(); bucket = .space }
                buffer.append(ch)
            } else if isCjkCharacter(ch) {
                flush(); tokens.append(String(ch))
            } else if isWordCharacter(ch)
                || ((ch == "." || ch == ",") && bucket == .word && index + 1 < chars.count
                    && chars[index + 1].isNumber && (buffer.last?.isNumber ?? false))
            {
                if bucket != .word { flush(); bucket = .word }
                buffer.append(ch)
            } else {
                flush(); tokens.append(String(ch))
            }
        }
        flush()
        return tokens
    }

    private static func isWordCharacter(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else { return ch.isLetter || ch.isNumber }
        return (scalar.value >= 48 && scalar.value <= 57)
            || (scalar.value >= 65 && scalar.value <= 90)
            || (scalar.value >= 97 && scalar.value <= 122)
            || scalar.value == 95
    }

    private static func isCjkCharacter(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains {
            switch $0.value {
            case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0x20000...0x2A6DF, 0x3040...0x30FF, 0xAC00...0xD7AF: true
            default: false
            }
        }
    }
}
