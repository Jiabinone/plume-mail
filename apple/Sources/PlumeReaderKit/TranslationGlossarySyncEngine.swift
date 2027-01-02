import Foundation
import PlumeModels

/// Pure, deterministic engine for bidirectional SQLite ↔ local glossary merging,
/// RFC 4180 CSV/TSV portability, and local fallback term-matching preview.
public enum TranslationGlossarySyncEngine: Sendable {

    // MARK: - Normalization

    public static func normalizeTerm(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // MARK: - Bidirectional Merge

    /// Deterministically merges local `TranslationGlossaryStore` entries with SQLite daemon records.
    ///
    /// - Deduplicates by normalized lowercased source term.
    /// - Preserves local `id` and `isEnabled` flags on collision while enriching missing notes
    ///   or missing target mappings from daemon records.
    /// - Appends daemon-only records cleanly and computes how many local entries differ from
    ///   (or are missing in) daemon state so callers know whether to push.
    public static func merge(
        local: [TranslationGlossaryEntry],
        daemon: [GlossarySyncRecordSnapshot]
    ) -> GlossaryMergeOutcome {
        var merged: [TranslationGlossaryEntry] = []
        var indexByNorm: [String: Int] = [:]

        for entry in local {
            let norm = normalizeTerm(entry.source)
            guard !norm.isEmpty else { continue }
            if indexByNorm[norm] == nil {
                indexByNorm[norm] = merged.count
                merged.append(entry)
            }
        }

        var daemonByNorm: [String: GlossarySyncRecordSnapshot] = [:]
        var daemonOrder: [String] = []
        for record in daemon {
            let norm = normalizeTerm(record.sourceTerm)
            guard !norm.isEmpty else { continue }
            if daemonByNorm[norm] == nil {
                daemonOrder.append(norm)
            }
            daemonByNorm[norm] = record
        }

        var addedFromDaemon = 0
        var updated = 0

        for norm in daemonOrder {
            guard let record = daemonByNorm[norm] else { continue }
            if let existingIdx = indexByNorm[norm] {
                var current = merged[existingIdx]
                var didMutate = false

                let localNote = current.note.trimmingCharacters(in: .whitespacesAndNewlines)
                let daemonNote = record.note.trimmingCharacters(in: .whitespacesAndNewlines)
                if localNote.isEmpty && !daemonNote.isEmpty {
                    current.note = daemonNote
                    didMutate = true
                }

                let localTarget = current.target.trimmingCharacters(in: .whitespacesAndNewlines)
                let daemonTarget = record.targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
                if !current.preserveOriginal && localTarget.isEmpty && !record.effectivePreserveOriginal && !daemonTarget.isEmpty {
                    current.target = daemonTarget
                    current.preserveOriginal = false
                    didMutate = true
                }

                if didMutate {
                    merged[existingIdx] = current
                    updated += 1
                }
            } else {
                let entry = record.toGlossaryEntry()
                indexByNorm[norm] = merged.count
                merged.append(entry)
                addedFromDaemon += 1
            }
        }

        var pushedFromLocal = 0
        for entry in merged {
            let norm = normalizeTerm(entry.source)
            guard let daemonRecord = daemonByNorm[norm] else {
                pushedFromLocal += 1
                continue
            }
            let localTarget = entry.effectivePreserveOriginal
                ? ""
                : entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let daemonTarget = daemonRecord.effectivePreserveOriginal
                ? ""
                : daemonRecord.targetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
            let localNote = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let daemonNote = daemonRecord.note.trimmingCharacters(in: .whitespacesAndNewlines)
            if entry.effectivePreserveOriginal != daemonRecord.effectivePreserveOriginal
                || localTarget != daemonTarget
                || localNote != daemonNote
                || entry.isEnabled != daemonRecord.isEnabled
            {
                pushedFromLocal += 1
            }
        }

        return GlossaryMergeOutcome(
            mergedEntries: merged,
            addedFromDaemon: addedFromDaemon,
            pushedFromLocal: pushedFromLocal,
            updated: updated
        )
    }

    // MARK: - RFC 4180 CSV Export & CSV/TSV Import

    public static func exportCsv(entries: [TranslationGlossaryEntry]) -> String {
        var lines: [String] = ["source,target,preserve_original,note,enabled"]
        for entry in entries {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { continue }
            let preserve = entry.effectivePreserveOriginal
            let tgt = preserve ? "" : entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let fields = [
                csvEscape(src),
                csvEscape(tgt),
                preserve ? "true" : "false",
                csvEscape(note),
                entry.isEnabled ? "true" : "false",
            ]
            lines.append(fields.joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public static func parseCsvOrTsv(_ raw: String) -> GlossaryCsvImportResult {
        var cleaned = raw
        if cleaned.hasPrefix("\u{FEFF}") {
            cleaned.removeFirst()
        }
        cleaned = cleaned
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let delimiter = detectDelimiter(in: cleaned)
        let delimiterLabel = (delimiter == "\t") ? "TSV" : "CSV"
        let rows = parseDelimitedRows(cleaned, delimiter: delimiter)

        guard !rows.isEmpty else {
            return GlossaryCsvImportResult(
                entries: [],
                skippedRows: 0,
                detectedDelimiter: delimiterLabel
            )
        }

        var startIndex = 0
        if let firstRow = rows.first, isHeaderRow(firstRow) {
            startIndex = 1
        }

        var orderedNorms: [String] = []
        var entryByNorm: [String: TranslationGlossaryEntry] = [:]
        var skippedRows = 0

        for idx in startIndex..<rows.count {
            let cols = rows[idx]
            let allEmpty = cols.allSatisfy { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            if allEmpty {
                continue
            }
            let source = cols.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let norm = normalizeTerm(source)
            guard !norm.isEmpty else {
                skippedRows += 1
                continue
            }

            let targetRaw = cols.count > 1
                ? cols[1].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let preserveFlag = cols.count > 2 ? parseLooseBool(cols[2]) : nil
            let noteRaw = cols.count > 3
                ? cols[3].trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            let enabledFlag = cols.count > 4 ? (parseLooseBool(cols[4]) ?? true) : true

            let effectivePreserve = (preserveFlag ?? targetRaw.isEmpty) || targetRaw.isEmpty
            let entry = TranslationGlossaryEntry(
                source: source,
                target: effectivePreserve ? "" : targetRaw,
                preserveOriginal: effectivePreserve,
                note: noteRaw,
                isEnabled: enabledFlag
            )

            if entryByNorm[norm] == nil {
                orderedNorms.append(norm)
            }
            entryByNorm[norm] = entry
        }

        let entries = orderedNorms.compactMap { entryByNorm[$0] }
        return GlossaryCsvImportResult(
            entries: entries,
            skippedRows: skippedRows,
            detectedDelimiter: delimiterLabel
        )
    }

    // MARK: - Local Fallback Match Preview

    public static func localMatchPreview(
        text: String,
        entries: [TranslationGlossaryEntry],
        maxItems: Int = 40,
        isDemoSeeded: Bool = false
    ) -> GlossaryMatchPreviewSnapshot {
        let enabled = entries.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !enabled.isEmpty else {
            return GlossaryMatchPreviewSnapshot(
                matchedRecords: [],
                totalEnabledInStore: enabled.count,
                effectiveInjectionCount: 0,
                isFromDaemon: false,
                isDemoSeeded: isDemoSeeded
            )
        }

        let limit = max(1, min(maxItems, 100))
        let haystackLower = trimmed.lowercased()
        let matched = enabled
            .filter { entry in
                let needle = normalizeTerm(entry.source)
                return termMatchesLower(haystackLower: haystackLower, needleNorm: needle)
            }
            .sorted { lhs, rhs in
                let lc = lhs.source.count
                let rc = rhs.source.count
                if lc != rc { return lc > rc }
                return lhs.source.lowercased() < rhs.source.lowercased()
            }
            .prefix(limit)
            .map { GlossarySyncRecordSnapshot.from($0) }

        let effectiveCount = matched.isEmpty
            ? min(enabled.count, min(limit, 40))
            : matched.count

        return GlossaryMatchPreviewSnapshot(
            matchedRecords: Array(matched),
            totalEnabledInStore: enabled.count,
            effectiveInjectionCount: effectiveCount,
            isFromDaemon: false,
            isDemoSeeded: isDemoSeeded
        )
    }

    // MARK: - Internal Helpers

    private static func csvEscape(_ field: String) -> String {
        let needsQuoting = field.contains(",")
            || field.contains("\"")
            || field.contains("\n")
            || field.contains("\r")
        guard needsQuoting else { return field }
        let escaped = field.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    private static func detectDelimiter(in text: String) -> Character {
        let firstLine = text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? ""
        let tabCount = firstLine.filter { $0 == "\t" }.count
        let commaCount = firstLine.filter { $0 == "," }.count
        return tabCount > commaCount ? "\t" : ","
    }

    private static func parseDelimitedRows(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var currentField = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        currentField.append("\"")
                        i += 2
                        continue
                    } else {
                        inQuotes = false
                    }
                } else {
                    currentField.append(ch)
                }
            } else {
                if ch == "\"" && currentField.isEmpty {
                    inQuotes = true
                } else if ch == delimiter {
                    currentRow.append(currentField)
                    currentField = ""
                } else if ch == "\n" {
                    currentRow.append(currentField)
                    rows.append(currentRow)
                    currentRow = []
                    currentField = ""
                } else {
                    currentField.append(ch)
                }
            }
            i += 1
        }

        if !currentField.isEmpty || !currentRow.isEmpty {
            currentRow.append(currentField)
            rows.append(currentRow)
        }
        return rows
    }

    private static func isHeaderRow(_ cols: [String]) -> Bool {
        guard let first = cols.first?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return false
        }
        let knownSourceHeaders: Set<String> = [
            "source", "source_term", "sourceterm", "term", "original",
            "原文", "原词", "原文术语", "术语",
        ]
        if knownSourceHeaders.contains(first) {
            return true
        }
        if cols.count > 1 {
            let second = cols[1].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let knownTargetHeaders: Set<String> = [
                "target", "target_term", "targetterm", "translation",
                "译文", "指定译文", "目标词",
            ]
            if knownTargetHeaders.contains(second) {
                return true
            }
        }
        return false
    }

    private static func parseLooseBool(_ raw: String) -> Bool? {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "1", "yes", "y", "on", "是", "保留", "启用":
            return true
        case "false", "0", "no", "n", "off", "否", "停用":
            return false
        default:
            return nil
        }
    }

    private static func isAsciiWordChar(_ ch: Character) -> Bool {
        guard let scalar = ch.unicodeScalars.first, ch.unicodeScalars.count == 1 else {
            return false
        }
        let v = scalar.value
        return (v >= 48 && v <= 57) // 0-9
            || (v >= 65 && v <= 90) // A-Z
            || (v >= 97 && v <= 122) // a-z
            || v == 95 // _
    }

    private static func termMatchesLower(haystackLower: String, needleNorm: String) -> Bool {
        guard !haystackLower.isEmpty, !needleNorm.isEmpty else { return false }
        let startsWord = needleNorm.first.map(isAsciiWordChar) ?? false
        let endsWord = needleNorm.last.map(isAsciiWordChar) ?? false
        if !startsWord && !endsWord {
            return haystackLower.contains(needleNorm)
        }

        var searchStart = haystackLower.startIndex
        while searchStart < haystackLower.endIndex {
            guard let range = haystackLower.range(of: needleNorm, range: searchStart..<haystackLower.endIndex) else {
                return false
            }
            let leftOk: Bool = {
                guard startsWord, range.lowerBound > haystackLower.startIndex else { return true }
                let prevIdx = haystackLower.index(before: range.lowerBound)
                return !isAsciiWordChar(haystackLower[prevIdx])
            }()
            let rightOk: Bool = {
                guard endsWord, range.upperBound < haystackLower.endIndex else { return true }
                return !isAsciiWordChar(haystackLower[range.upperBound])
            }()
            if leftOk && rightOk {
                return true
            }
            searchStart = haystackLower.index(after: range.lowerBound)
        }
        return false
    }
}
