import Foundation
import PlumeModels

/// Automatic missing `[SEG N]` detection, targeted single-retry payload construction,
/// and deterministic merge recovery for Daily Briefing bilingual batch translation.
extension DailyBriefingAiBilingualEngine {
    /// Returns sorted segment indices in `0..<expectedCount` omitted from `rawBody`.
    public static func missingSegmentIndices(in rawBody: String, expectedCount: Int) -> [Int] {
        guard expectedCount > 0 else { return [] }
        let explicitMap = parseExplicitSegmentMarkers(from: rawBody)
        if !explicitMap.isEmpty {
            return (0..<expectedCount).filter { idx in
                guard let value = explicitMap[idx] else { return true }
                return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
        }
        let plainLines = rawBody
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if plainLines.count >= expectedCount {
            return []
        }
        return Array(plainLines.count..<expectedCount)
    }

    /// Builds a compact targeted retry payload containing ONLY the omitted `[SEG N]` source lines.
    public static func buildRetryPayload(
        briefing: AiDailyBriefingResult,
        encoded: EncodedBriefingSegments,
        missingIndices: [Int],
        targetLanguage: TranslationTargetLanguage? = nil
    ) -> (instructionSubject: String, bodyPayload: String)? {
        let validIndices = Array(Set(missingIndices.filter { $0 >= 0 && $0 < encoded.expectedCount })).sorted()
        guard !validIndices.isEmpty else { return nil }

        let encodedSourceMap = parseExplicitSegmentMarkers(from: encoded.bodyPayload)
        var lines: [String] = []
        lines.reserveCapacity(validIndices.count)

        for idx in validIndices {
            let sourceText = encodedSourceMap[idx] ?? fallbackSourceText(for: idx, briefing: briefing, encoded: encoded)
            let cleaned = recoverySanitizeSingleLine(sourceText)
            if !cleaned.isEmpty {
                lines.append("[SEG \(idx)] \(cleaned)")
            }
        }
        guard !lines.isEmpty else { return nil }

        let targetDirective: String
        if let targetLanguage {
            targetDirective = "into \(targetLanguage.nativeName) (\(targetLanguage.rawValue))"
        } else {
            targetDirective = "into the target language"
        }

        let markerList = validIndices.map { "[SEG \($0)]" }.joined(separator: ", ")
        let instructionSubject = """
        Translate ONLY the missing briefing segment(s) below (\(markerList)) \(targetDirective).
        RULES:
        1. Output EVERY requested [SEG N] marker verbatim at the start of its line: [SEG N] <translated text>.
        2. Do NOT omit, renumber, or merge any [SEG N] marker.
        3. Preserve ALL numbers, currency amounts, percentages, dates, times, and names verbatim.
        4. Return ONLY the [SEG N] lines without markdown fences or extra commentary.
        """

        return (instructionSubject: instructionSubject, bodyPayload: lines.joined(separator: "\n"))
    }

    /// Merges recovered `[SEG N]` lines from a targeted retry into the initial response and parses
    /// the consolidated `BriefingBilingualTranslation` with refreshed Fact Guard verification.
    public static func mergeRecoveredSegments(
        initialRawBody: String,
        recoveredRawBody: String,
        briefing: AiDailyBriefingResult,
        encoded: EncodedBriefingSegments,
        targetLanguage: TranslationTargetLanguage,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> BriefingBilingualTranslation {
        var merged = parseSegmentMapWithFallback(from: initialRawBody, expectedCount: encoded.expectedCount)
        let missing = missingSegmentIndices(in: initialRawBody, expectedCount: encoded.expectedCount)

        if !missing.isEmpty {
            let explicitRecovered = parseExplicitSegmentMarkers(from: recoveredRawBody)
            if !explicitRecovered.isEmpty {
                for idx in missing {
                    if let recovered = explicitRecovered[idx], !recovered.isEmpty {
                        merged[idx] = recovered
                    }
                }
            } else {
                let plainLines = recoveredRawBody
                    .components(separatedBy: .newlines)
                    .map { recoverySanitizeSingleLine($0) }
                    .filter { !$0.isEmpty }
                for (offset, idx) in missing.enumerated() where offset < plainLines.count {
                    merged[idx] = plainLines[offset]
                }
            }
        }

        let canonicalBody = (0..<encoded.expectedCount)
            .compactMap { idx -> String? in
                guard let value = merged[idx], !value.isEmpty else { return nil }
                return "[SEG \(idx)] \(value)"
            }
            .joined(separator: "\n")

        return parseBriefingTranslation(
            rawBody: canonicalBody.isEmpty ? initialRawBody : canonicalBody,
            briefing: briefing,
            encoded: encoded,
            targetLanguage: targetLanguage,
            nowTs: nowTs
        )
    }

    // MARK: - Private Recovery Helpers

    private static func parseExplicitSegmentMarkers(from rawText: String) -> [Int: String] {
        let pattern = #"(?m)^\s*(?:\[SEG\s*(\d+)\]|【SEG\s*(\d+)】|SEG\s*(\d+)\s*:)\s*:?[ \t]*"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return [:]
        }
        let matches = regex.matches(
            in: rawText,
            options: [],
            range: NSRange(rawText.startIndex..<rawText.endIndex, in: rawText)
        )
        guard !matches.isEmpty else { return [:] }

        var map: [Int: String] = [:]
        for (idx, match) in matches.enumerated() {
            let segNum = (1...3).compactMap { group -> Int? in
                let range = match.range(at: group)
                guard range.location != NSNotFound, let swiftRange = Range(range, in: rawText) else {
                    return nil
                }
                return Int(rawText[swiftRange])
            }.first
            guard let segIndex = segNum, let matchRange = Range(match.range, in: rawText) else { continue }
            let start = matchRange.upperBound
            let end = (idx + 1 < matches.count
                ? Range(matches[idx + 1].range, in: rawText)?.lowerBound
                : nil) ?? rawText.endIndex
            let slice = recoverySanitizeSingleLine(String(rawText[start..<end]))
            if !slice.isEmpty {
                map[segIndex] = slice
            }
        }
        return map
    }

    private static func parseSegmentMapWithFallback(from rawText: String, expectedCount: Int) -> [Int: String] {
        let explicit = parseExplicitSegmentMarkers(from: rawText)
        if !explicit.isEmpty {
            return explicit
        }
        let plain = rawText
            .components(separatedBy: .newlines)
            .map { recoverySanitizeSingleLine($0) }
            .filter { !$0.isEmpty }
        var map: [Int: String] = [:]
        for idx in 0..<min(expectedCount, plain.count) {
            map[idx] = plain[idx]
        }
        return map
    }

    private static func fallbackSourceText(
        for segmentIndex: Int,
        briefing: AiDailyBriefingResult,
        encoded: EncodedBriefingSegments
    ) -> String {
        if segmentIndex == 0 {
            let headline = recoverySanitizeSingleLine(briefing.headline)
            return headline.isEmpty ? "Daily Inbox Briefing" : headline
        }
        for slot in encoded.sectionSlots {
            guard briefing.sections.indices.contains(slot.sectionIndex) else { continue }
            let section = briefing.sections[slot.sectionIndex]
            if slot.titleSeg == segmentIndex {
                let title = recoverySanitizeSingleLine(section.title)
                return title.isEmpty ? section.kind.rawValue : title
            }
            for itemSlot in slot.itemSegs where itemSlot.summarySeg == segmentIndex {
                guard section.items.indices.contains(itemSlot.itemIndex) else { continue }
                let item = section.items[itemSlot.itemIndex]
                let summary = recoverySanitizeSingleLine(item.summary)
                if !summary.isEmpty { return summary }
                let subject = recoverySanitizeSingleLine(item.subject)
                return subject.isEmpty ? item.senderName : subject
            }
        }
        return ""
    }

    private static func recoverySanitizeSingleLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
