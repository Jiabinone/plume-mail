import Foundation
import PlumeModels

/// Deterministic engine powering AI Table Architect synthesis, `[SEG N]` multilingual localization,
/// Numeric & Entity Integrity Guard, SQLite KV cache keying, and `--demo` / offline fallback.
public enum ComposeTableAiEngine {
    // MARK: - FNV-1a 64-bit Cache Keys & Envelope Serialization

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func synthesisCacheKey(
        prompt: String, existingDocument: ComposeTableDocument?, targetLanguage: TranslationTargetLanguage,
        mode: ComposeTableAiMode, includeBilingualTakeaway: Bool, glossaryFingerprint: String
    ) -> String {
        let docSig = existingDocument.map {
            "\($0.headers.joined(separator: "|"))||\($0.rows.map { $0.joined(separator: "|") }.joined(separator: "\n"))"
        } ?? ""
        let raw = [
            prompt.trimmingCharacters(in: .whitespacesAndNewlines), docSig,
            includeBilingualTakeaway ? "bi:1" : "bi:0", glossaryFingerprint,
        ].joined(separator: "\n---\n")
        return "compose_table_ai:\(fnv1a64Hex(raw)):\(targetLanguage.rawValue):\(mode.rawValue)"
    }

    public static func localizationCacheKey(
        document: ComposeTableDocument, takeaway: String, targetLanguage: TranslationTargetLanguage,
        layout: ComposeTableLocalizationLayout, glossaryFingerprint: String
    ) -> String {
        let norm = document.normalized()
        let raw = [
            norm.headers.joined(separator: "|"),
            norm.rows.map { $0.joined(separator: "|") }.joined(separator: "\n"),
            norm.showTotalsRow ? "tot:1" : "tot:0",
            takeaway.trimmingCharacters(in: .whitespacesAndNewlines),
            glossaryFingerprint,
        ].joined(separator: "\n---\n")
        return "compose_table_loc:\(fnv1a64Hex(raw)):\(targetLanguage.rawValue):\(layout.rawValue)"
    }

    public static func encodeEnvelope<Payload: Codable & Sendable & Equatable>(_ payload: Payload) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(ComposeTableAiCachedEnvelope(payload: payload)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeEnvelope<Payload: Codable & Sendable & Equatable>(
        from json: String, as type: Payload.Type
    ) -> Payload? {
        guard let data = json.data(using: .utf8) else { return nil }
        if let envelope = try? JSONDecoder().decode(ComposeTableAiCachedEnvelope<Payload>.self, from: data) {
            return envelope.payload
        }
        return try? JSONDecoder().decode(Payload.self, from: data)
    }

    // MARK: - Synthesis Prompt & Tolerant JSON Parser

    public static func buildSynthesisPrompt(
        promptText: String, existingDocument: ComposeTableDocument?, mode: ComposeTableAiMode,
        targetLanguage: TranslationTargetLanguage, includeBilingualTakeaway: Bool,
        bilingualSecondLanguage: TranslationTargetLanguage, glossaryEntries: [TranslationGlossaryEntry], uiLocaleCode: String
    ) -> String {
        let matchedGlossary = matchingGlossaryLines(for: promptText, entries: glossaryEntries)
        let glossaryBlock = matchedGlossary.isEmpty ? "" : "\nTerminology constraints:\n" + matchedGlossary.joined(separator: "\n")
        let existingBlock = (mode == .refine && existingDocument?.isEmpty == false)
            ? "\nCurrent table to refine or expand:\n\(ComposeTableStudioEngine.renderMarkdown(existingDocument!))\n" : ""
        let bilingualHint = includeBilingualTakeaway
            ? "Also provide \"bilingual_takeaway\" as a 1-sentence summary in \(bilingualSecondLanguage.nativeName) (\(bilingualSecondLanguage.rawValue))."
            : "Set \"bilingual_takeaway\" to null."
        let uiHint = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "zh-Hans" : "en"

        return """
        You are Plume Mail's AI Table Architect. Convert the user's request or notes into a clean, well-aligned email table in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)).
        Return ONLY valid JSON (no markdown commentary) matching:
        {"headers":["Column 1","Column 2"],"rows":[["Cell 1","Cell 2"]],"alignments":["left","right"],"show_totals":true,"takeaway":"1-2 sentence takeaway","bilingual_takeaway":null}
        Rules:
        1. Preserve EVERY number, currency symbol/code, percentage, ISO date, version, and SKU/ticket ID verbatim.
        2. Keep cell text crisp for email tables.
        3. Use "right" alignment for numeric/currency/percentage columns; "center" for statuses/dates/codes; "left" for text.
        4. Set "show_totals": true only when at least one numeric/currency column can be meaningfully summed.
        5. \(bilingualHint)
        6. UI locale context: \(uiHint).\(glossaryBlock)\(existingBlock)
        User notes / instruction:
        \(promptText.trimmingCharacters(in: .whitespacesAndNewlines))
        """
    }

    private enum FlexibleCell: Decodable {
        case string(String), int(Int), double(Double), bool(Bool), null
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if c.decodeNil() { self = .null }
            else if let s = try? c.decode(String.self) { self = .string(s) }
            else if let b = try? c.decode(Bool.self) { self = .bool(b) }
            else if let i = try? c.decode(Int.self) { self = .int(i) }
            else if let d = try? c.decode(Double.self) { self = .double(d) }
            else { self = .string("") }
        }
        var textValue: String {
            switch self {
            case .string(let s): s.trimmingCharacters(in: .whitespacesAndNewlines)
            case .int(let i): String(i)
            case .double(let d): abs(d.rounded() - d) < 1e-9 ? String(Int(d.rounded())) : String(d)
            case .bool(let b): b ? "Yes" : "No"
            case .null: ""
            }
        }
    }

    private struct RawSynthesisJson: Decodable {
        let headers: [FlexibleCell]?
        let rows: [[FlexibleCell]]?
        let alignments: [String]?
        let showTotalsSnake: Bool?
        let showTotalsCamel: Bool?
        let takeaway: String?
        let executiveTakeaway: String?
        let bilingualTakeawaySnake: String?
        let bilingualTakeawayCamel: String?
        enum CodingKeys: String, CodingKey {
            case headers, rows, alignments, takeaway
            case showTotalsSnake = "show_totals", showTotalsCamel = "showTotals"
            case executiveTakeaway = "executive_takeaway"
            case bilingualTakeawaySnake = "bilingual_takeaway", bilingualTakeawayCamel = "bilingualTakeaway"
        }
    }

    public static func parseSynthesisResponse(
        raw: String, targetLanguage: TranslationTargetLanguage, fallbackPrompt: String,
        existingDocument: ComposeTableDocument?, sourceMode: String = "live", localeCode: String
    ) -> ComposeTableAiSynthesisResult {
        let cleaned = stripMarkdownCodeFences(raw)
        if let jsonSlice = extractJsonObjectSlice(from: cleaned),
           let data = jsonSlice.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(RawSynthesisJson.self, from: data) {
            let headers = (parsed.headers ?? []).map(\.textValue)
            let rows = (parsed.rows ?? []).map { $0.map(\.textValue) }
            let rawAligns = (parsed.alignments ?? []).map(parseAlignment)
            let showTotals = parsed.showTotalsSnake ?? parsed.showTotalsCamel ?? false

            var doc = ComposeTableDocument(
                headers: headers, rows: rows, alignments: rawAligns.isEmpty ? nil : rawAligns,
                includeHeaderRow: true, showTotalsRow: showTotals
            ).normalized()

            if !doc.isEmpty {
                doc = ComposeTableStudioEngine.autoAlignNumericColumns(doc)
                let takeaway = (parsed.takeaway ?? parsed.executiveTakeaway ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let biTakeaway = (parsed.bilingualTakeawaySnake ?? parsed.bilingualTakeawayCamel)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return ComposeTableAiSynthesisResult(
                    document: doc,
                    executiveTakeaway: takeaway.isEmpty ? defaultTakeawaySummary(for: doc, targetLanguage: targetLanguage) : takeaway,
                    bilingualTakeaway: biTakeaway,
                    sourceMode: sourceMode, fromCache: false, targetLanguage: targetLanguage
                )
            }
        }

        let mdParsed = ComposeTableStudioEngine.parse(cleaned, format: .markdown)
        if !mdParsed.isEmpty && mdParsed.columnCount >= 2 && !mdParsed.rows.isEmpty {
            let aligned = ComposeTableStudioEngine.autoAlignNumericColumns(mdParsed)
            return ComposeTableAiSynthesisResult(
                document: aligned,
                executiveTakeaway: defaultTakeawaySummary(for: aligned, targetLanguage: targetLanguage),
                bilingualTakeaway: nil, sourceMode: sourceMode, fromCache: false, targetLanguage: targetLanguage
            )
        }

        var fallback = heuristicSynthesize(
            from: fallbackPrompt, existingDocument: existingDocument,
            targetLanguage: targetLanguage, localeCode: localeCode
        )
        fallback.sourceMode = "heuristic"
        return fallback
    }

    public static func appendSynthesizedRows(
        from synthesized: ComposeTableDocument, into current: ComposeTableDocument
    ) -> ComposeTableDocument {
        let curNorm = current.normalized()
        let synNorm = synthesized.normalized()
        guard !synNorm.rows.isEmpty else { return curNorm }
        let curHasContent = !curNorm.rows.isEmpty || curNorm.headers.contains(where: {
            let t = $0.trimmingCharacters(in: .whitespacesAndNewlines)
            return !t.isEmpty && !t.hasPrefix("Column ") && !t.hasPrefix("列 ")
        })
        guard curHasContent else { return synNorm }

        let targetCols = max(curNorm.columnCount, synNorm.columnCount)
        var headers = curNorm.headers
        while headers.count < targetCols {
            headers.append(headers.count < synNorm.headers.count ? synNorm.headers[headers.count] : "Col \(headers.count + 1)")
        }
        var alignments = curNorm.alignments
        while alignments.count < targetCols {
            alignments.append(alignments.count < synNorm.alignments.count ? synNorm.alignments[alignments.count] : .left)
        }
        return ComposeTableDocument(
            headers: headers, rows: curNorm.rows + synNorm.rows, alignments: alignments,
            includeHeaderRow: curNorm.includeHeaderRow, showTotalsRow: curNorm.showTotalsRow || synNorm.showTotalsRow
        ).normalized()
    }

    // MARK: - Multilingual [SEG N] Localization Prompt & Parser

    public static func buildLocalizationPrompt(
        document: ComposeTableDocument, takeaway: String, targetLanguage: TranslationTargetLanguage,
        layout: ComposeTableLocalizationLayout, glossaryEntries: [TranslationGlossaryEntry], uiLocaleCode: String
    ) -> (prompt: String, mapping: PreparedTableLocalization, segPayloadBody: String) {
        let norm = document.normalized()
        var segments: [String] = []
        var headerMap: [Int: Int] = [:]
        var cellMap: [String: Int] = [:]

        for (col, header) in norm.headers.enumerated() {
            let trimmed = header.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && !isProtectedNonTranslatableCell(trimmed) {
                headerMap[col] = segments.count
                segments.append(trimmed)
            }
        }
        for (rowIdx, row) in norm.rows.enumerated() {
            for (colIdx, cell) in row.enumerated() {
                let trimmed = cell.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty && !isProtectedNonTranslatableCell(trimmed) {
                    cellMap["\(rowIdx):\(colIdx)"] = segments.count
                    segments.append(trimmed)
                }
            }
        }
        let trimmedTakeaway = takeaway.trimmingCharacters(in: .whitespacesAndNewlines)
        let takeawayIdx: Int? = trimmedTakeaway.isEmpty ? nil : segments.count
        if !trimmedTakeaway.isEmpty { segments.append(trimmedTakeaway) }

        let matchedGlossary = matchingGlossaryLines(for: segments.joined(separator: "\n"), entries: glossaryEntries)
        let mapping = PreparedTableLocalization(
            sourceDocument: norm, headerSegmentMap: headerMap, cellSegmentMap: cellMap,
            takeawaySegmentIndex: takeawayIdx, segmentTexts: segments, glossaryAppliedCount: matchedGlossary.count
        )
        let segLines = segments.enumerated().map { "[SEG \($0)] \($1)" }.joined(separator: "\n")
        let glossarySection = matchedGlossary.isEmpty ? "" : "\nGlossary terms:\n" + matchedGlossary.joined(separator: "\n")
        let uiHint = AppLanguage.from(code: uiLocaleCode) == .zhHans ? "zh-Hans" : "en"
        let prompt = """
        Translate every [SEG N] line into \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) for a business email table (layout: \(layout.rawValue), UI locale: \(uiHint)).
        Return ONLY the translated [SEG N] lines in exact order, keeping each [SEG N] prefix intact.
        CRITICAL: Preserve every number, currency ($/€/£/¥/USD/CNY), percentage, date, version, email, and SKU/ticket code verbatim.\(glossarySection)

        \(segLines)
        """
        return (prompt, mapping, segLines)
    }

    public static func parseSegMarkers(raw: String, expectedCount: Int) -> [Int: String] {
        let cleaned = stripMarkdownCodeFences(raw)
        var result: [Int: String] = [:]
        var currentIndex: Int? = nil
        var buffer: [String] = []

        func flush() {
            guard let idx = currentIndex else { return }
            let joined = buffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !joined.isEmpty { result[idx] = joined }
            currentIndex = nil
            buffer = []
        }

        for line in cleaned.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            if let (idx, rest) = parseSegPrefix(from: line) {
                flush()
                currentIndex = idx
                if !rest.isEmpty { buffer.append(rest) }
            } else if currentIndex != nil {
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { buffer.append(trimmed) }
            }
        }
        flush()

        if result.isEmpty && expectedCount == 1 {
            let trimmed = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { result[0] = trimmed }
        }
        return result
    }

    private static func parseSegPrefix(from line: String) -> (Int, String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        for pattern in [#"^\[SEG\s*(\d+)\]\s*:?\s*(.*)$"#, #"^【SEG\s*(\d+)】\s*:?\s*(.*)$"#, #"^SEG\s*(\d+)\s*[:\-]\s*(.*)$"#] {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
               match.numberOfRanges >= 3,
               let idxRange = Range(match.range(at: 1), in: trimmed), let idx = Int(trimmed[idxRange]),
               let bodyRange = Range(match.range(at: 2), in: trimmed) {
                return (idx, String(trimmed[bodyRange]).trimmingCharacters(in: .whitespaces))
            }
        }
        return nil
    }

    public static func applyLocalization(
        mapping: PreparedTableLocalization, translatedSegments: [Int: String],
        targetLanguage: TranslationTargetLanguage, layout: ComposeTableLocalizationLayout,
        sourceTakeaway: String, backTranslatedTakeaway: String? = nil, sourceMode: String = "live"
    ) -> ComposeTableAiLocalizationResult {
        let source = mapping.sourceDocument
        var newHeaders = source.headers
        for (col, srcHeader) in source.headers.enumerated() {
            guard let segIdx = mapping.headerSegmentMap[col],
                  let translated = translatedSegments[segIdx]?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !translated.isEmpty else { continue }
            newHeaders[col] = layout == .targetOnly ? translated : formatBilingualPair(source: srcHeader, translated: translated)
        }

        var newRows = source.rows
        for rowIdx in source.rows.indices {
            for colIdx in source.rows[rowIdx].indices {
                let srcCell = source.rows[rowIdx][colIdx]
                guard let segIdx = mapping.cellSegmentMap["\(rowIdx):\(colIdx)"],
                      let translated = translatedSegments[segIdx]?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !translated.isEmpty else { continue }
                if layout == .bilingualDualCell && !isProtectedNonTranslatableCell(srcCell) {
                    newRows[rowIdx][colIdx] = formatBilingualPair(source: srcCell, translated: translated)
                } else {
                    newRows[rowIdx][colIdx] = translated
                }
            }
        }

        let localizedDoc = ComposeTableDocument(
            headers: newHeaders, rows: newRows, alignments: source.alignments,
            includeHeaderRow: source.includeHeaderRow, showTotalsRow: source.showTotalsRow
        ).normalized()

        let localizedTakeaway: String = if let tIdx = mapping.takeawaySegmentIndex,
           let tr = translatedSegments[tIdx]?.trimmingCharacters(in: .whitespacesAndNewlines), !tr.isEmpty {
            tr
        } else {
            sourceTakeaway.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return ComposeTableAiLocalizationResult(
            targetLanguage: targetLanguage, layout: layout, localizedDocument: localizedDoc,
            localizedTakeaway: localizedTakeaway, backTranslatedTakeaway: backTranslatedTakeaway,
            integrityReport: verifyNumericAndEntityIntegrity(source: source, localized: localizedDoc),
            fromCache: false, sourceMode: sourceMode, glossaryAppliedCount: mapping.glossaryAppliedCount
        )
    }

    public static func formatBilingualPair(source: String, translated: String) -> String {
        let s = source.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = translated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return t }
        guard !t.isEmpty else { return s }
        return s.caseInsensitiveCompare(t) == .orderedSame ? s : "\(s) / \(t)"
    }

    // MARK: - Numeric & Entity Integrity Guard

    public static func isProtectedNonTranslatableCell(_ raw: String) -> Bool {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || Set(["-", "—", "–", "n/a", "na", "null", "none", "tbd"]).contains(s.lowercased()) { return true }
        let patterns = [
            #"^[+-]?(?:US\$|HK\$|CA\$|AU\$|USD|CNY|RMB|EUR|GBP|JPY|KRW|\$|€|£|¥|￥)?\s*\d[\d,]*(?:\.\d+)?%?(?:\s*(?:USD|CNY|RMB|EUR|GBP|JPY|M|K|B))?$"#,
            #"^\d{4}[-/]\d{1,2}[-/]\d{1,2}$"#, #"^\d{1,2}:\d{2}(?:\s*(?:AM|PM))?$"#,
            #"^[A-Z]{2,8}-\d+(?:\.\d+)*$"#, #"^#[a-zA-Z0-9_-]+$"#, #"^v?\d+\.\d+(?:\.\d+)*$"#,
            #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, #"^https?://\S+$"#,
        ]
        return patterns.contains { s.range(of: $0, options: [.regularExpression, .caseInsensitive]) != nil }
    }

    public static func extractProtectedTokens(from text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let patterns = [
            #"(?:US\$|HK\$|CA\$|AU\$|\$|€|£|¥|￥)\s*\d[\d,]*(?:\.\d+)?[MKmk]?"#,
            #"\b(?:USD|CNY|RMB|EUR|GBP|JPY|KRW)\s*\d[\d,]*(?:\.\d+)?[MKmk]?\b"#,
            #"[+-]?\d[\d,]*(?:\.\d+)?%"#, #"\b\d{4}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b[A-Z]{2,8}-\d+(?:\.\d+)*\b"#, #"\bQ[1-4]\b"#, #"\bv\d+\.\d+(?:\.\d+)*\b"#,
            #"(?<![\w.])\d[\d,]*(?:\.\d+)?(?![\w.])"#,
        ]
        var matchedRanges: [Range<String.Index>] = []
        var tokens: [String] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for match in regex.matches(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)) {
                guard let range = Range(match.range, in: trimmed), !matchedRanges.contains(where: { range.overlaps($0) }) else { continue }
                matchedRanges.append(range)
                tokens.append(String(trimmed[range]).trimmingCharacters(in: .whitespaces))
            }
        }
        return tokens
    }

    public static func verifyNumericAndEntityIntegrity(
        source: ComposeTableDocument, localized: ComposeTableDocument
    ) -> ComposeTableIntegrityReport {
        let src = source.normalized(), loc = localized.normalized()
        var preserved: [String] = [], missingAll: [String] = [], issues: [ComposeTableIntegrityIssue] = []
        var total = 0

        func checkCell(rowIdx: Int, colIdx: Int, srcCell: String, locCell: String, locLabel: String) {
            let tokens = extractProtectedTokens(from: srcCell)
            guard !tokens.isEmpty else { return }
            total += tokens.count
            var cellMissing: [String] = []
            for token in tokens {
                if localizedCellContainsToken(locCell, token: token) { preserved.append(token) }
                else { cellMissing.append(token); missingAll.append(token) }
            }
            if !cellMissing.isEmpty {
                issues.append(ComposeTableIntegrityIssue(
                    rowIndex: rowIdx, columnIndex: colIdx, cellLocationLabel: locLabel,
                    sourceCell: srcCell, localizedCell: locCell, missingTokens: cellMissing, status: .missing
                ))
            }
        }

        for col in 0..<src.columnCount {
            checkCell(rowIdx: -1, colIdx: col, srcCell: src.headers[col],
                      locCell: col < loc.headers.count ? loc.headers[col] : "", locLabel: "H·C\(col + 1)")
        }
        for row in 0..<src.rowCount {
            for col in 0..<src.columnCount {
                let locCell = (row < loc.rows.count && col < loc.rows[row].count) ? loc.rows[row][col] : ""
                checkCell(rowIdx: row, colIdx: col, srcCell: src.rows[row][col], locCell: locCell, locLabel: "R\(row + 1)·C\(col + 1)")
            }
        }
        return ComposeTableIntegrityReport(
            totalProtectedTokens: total, preservedTokens: preserved, missingTokens: missingAll, issues: issues
        )
    }

    private static func localizedCellContainsToken(_ localizedCell: String, token: String) -> Bool {
        if localizedCell.contains(token) { return true }
        let compactLoc = localizedCell.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "").lowercased()
        let compactTok = token.replacingOccurrences(of: ",", with: "").replacingOccurrences(of: " ", with: "").lowercased()
        return !compactTok.isEmpty && compactLoc.contains(compactTok)
    }

    // MARK: - Markdown + Executive Takeaway Composer

    public static func composeMarkdownWithTakeaway(
        document: ComposeTableDocument, totalsLabel: String = "Total", takeaway: String?,
        bilingualTakeaway: String? = nil, calloutPrefix: String = "Key Takeaway:"
    ) -> String {
        let tableMd = ComposeTableStudioEngine.renderMarkdown(document, totalsLabel: totalsLabel)
        guard !tableMd.isEmpty else { return "" }
        let primary = takeaway?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let secondary = bilingualTakeaway?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var calloutLines: [String] = []
        if !primary.isEmpty { calloutLines.append("> **\(calloutPrefix)** \(primary)") }
        if !secondary.isEmpty && secondary.caseInsensitiveCompare(primary) != .orderedSame {
            calloutLines.append("> \(secondary)")
        }
        return calloutLines.isEmpty ? tableMd : (tableMd + "\n\n" + calloutLines.joined(separator: "\n"))
    }

    // MARK: - Heuristic Offline Prose-to-Table Parser

    public static func heuristicSynthesize(
        from prompt: String, existingDocument: ComposeTableDocument?,
        targetLanguage: TranslationTargetLanguage, localeCode: String
    ) -> ComposeTableAiSynthesisResult {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let isZhTarget = targetLanguage == .zhHans || (trimmed.contains("¥") && AppLanguage.from(code: localeCode) == .zhHans)

        if trimmed.contains("\t") || (trimmed.contains("|") && trimmed.contains("\n")) {
            let parsed = ComposeTableStudioEngine.parse(trimmed, format: .auto)
            if !parsed.isEmpty && parsed.columnCount >= 2 {
                let aligned = ComposeTableStudioEngine.autoAlignNumericColumns(parsed)
                return ComposeTableAiSynthesisResult(
                    document: aligned, executiveTakeaway: defaultTakeawaySummary(for: aligned, targetLanguage: targetLanguage),
                    sourceMode: "heuristic", targetLanguage: targetLanguage
                )
            }
        }

        let rawLines = trimmed.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: CharacterSet(charactersIn: "\n;；"))
            .map { stripBulletPrefix($0) }.filter { !$0.isEmpty }

        if rawLines.count >= 2 {
            var rows: [[String]] = []
            for line in rawLines {
                if line.contains("|") {
                    let parts = line.split(separator: "|").map { String($0).trimmingCharacters(in: .whitespaces) }
                    if parts.count >= 2 { rows.append(parts); continue }
                }
                if let colonRange = line.range(of: ":") ?? line.range(of: "：") {
                    let left = String(line[..<colonRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                    let right = String(line[colonRange.upperBound...]).trimmingCharacters(in: .whitespaces)
                    if let metric = extractProtectedTokens(from: right).first {
                        let note = right.replacingOccurrences(of: metric, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " ,，()（）"))
                        rows.append([left, note.isEmpty ? "—" : note, metric])
                    } else {
                        rows.append([left, right])
                    }
                } else if let metric = extractProtectedTokens(from: line).first {
                    let label = line.replacingOccurrences(of: metric, with: "").trimmingCharacters(in: CharacterSet(charactersIn: " ,，()（）"))
                    rows.append([label.isEmpty ? line : label, metric])
                } else {
                    rows.append([line, "—"])
                }
            }
            if !rows.isEmpty {
                let maxCols = rows.map(\.count).max() ?? 2
                let headers = maxCols >= 3
                    ? (isZhTarget ? ["项目", "说明", "关键指标"] : ["Item", "Details", "Metric"])
                    : (isZhTarget ? ["项目", "内容 / 指标"] : ["Item", "Value / Notes"])
                let doc = ComposeTableStudioEngine.autoAlignNumericColumns(
                    ComposeTableDocument(headers: headers, rows: rows, includeHeaderRow: true, showTotalsRow: false)
                )
                return ComposeTableAiSynthesisResult(
                    document: doc, executiveTakeaway: defaultTakeawaySummary(for: doc, targetLanguage: targetLanguage),
                    sourceMode: "heuristic", targetLanguage: targetLanguage
                )
            }
        }

        let baseDoc = (existingDocument?.isEmpty == false)
            ? existingDocument!
            : ComposeTableStudioEngine.template(.projectStatus, localeCode: targetLanguage == .zhHans ? "zh-Hans" : "en")
        return ComposeTableAiSynthesisResult(
            document: baseDoc, executiveTakeaway: defaultTakeawaySummary(for: baseDoc, targetLanguage: targetLanguage),
            sourceMode: "heuristic", targetLanguage: targetLanguage
        )
    }

    // MARK: - `--demo` Offline Fixtures (Synthesizer + Localizer)

    public static func demoSynthesize(
        preset: ComposeTableAiPreset?, promptText: String, targetLanguage: TranslationTargetLanguage,
        includeBilingualTakeaway: Bool, localeCode: String
    ) -> ComposeTableAiSynthesisResult {
        let resolvedPreset = preset ?? inferPreset(from: promptText)
        let isZh = targetLanguage == .zhHans
        let (doc, takeaway, bi): (ComposeTableDocument, String, String?) = switch resolvedPreset {
        case .vendorQuote:
            isZh ? (
                ComposeTableDocument(headers: ["供应商", "实施费", "单席位/月", "SLA 承诺", "上线周期"],
                    rows: [["云盾安全 CloudShield", "¥8,500.00", "¥120.00", "99.9%", "2 周"], ["邮密堡垒 MailVault", "¥5,000.00", "¥150.00", "99.95%", "1 周"], ["信网关 TrustGate", "¥0.00", "¥180.00", "99.99%", "3 天"]],
                    alignments: [.left, .right, .right, .center, .center], showTotalsRow: true),
                "邮密堡垒兼具 1 周快速上线与 99.95% SLA；若优先零初期投入且要求最高可用性，建议选型信网关。",
                "MailVault balances 1-week onboarding with a 99.95% SLA, while TrustGate offers $0 setup and 99.99% uptime."
            ) : (
                ComposeTableDocument(headers: ["Vendor", "Setup Fee", "Seat / Mo", "SLA", "Onboarding"],
                    rows: [["CloudShield", "$1,200.00", "$18.00", "99.9%", "2 weeks"], ["MailVault", "$800.00", "$22.00", "99.95%", "1 week"], ["TrustGate", "$0.00", "$26.00", "99.99%", "3 days"]],
                    alignments: [.left, .right, .right, .center, .center], showTotalsRow: true),
                "MailVault balances 1-week onboarding with a 99.95% SLA; TrustGate eliminates setup fees ($0.00) with 99.99% uptime.",
                "邮密堡垒兼具 1 周上线与 99.95% SLA，而信网关提供零实施费与 99.99% 高可用保障。"
            )
        case .projectMilestones:
            isZh ? (
                ComposeTableDocument(headers: ["里程碑", "负责人", "目标日期", "状态", "风险"],
                    rows: [["API 契约冻结", "林嘉彬", "2026-07-10", "已完成", "低"], ["多语本地化 QA", "Maya Lin", "2026-08-05", "进行中", "中"], ["全量正式发布 GA", "Alex Chen", "2026-08-25", "待开始", "低"]],
                    alignments: [.left, .left, .center, .center, .center]),
                "API 契约已于 2026-07-10 按期冻结，当前重点推进多语 QA 以确保 2026-08-25 顺利发布。",
                "API freeze completed on 2026-07-10; focus shifts to localization QA ahead of 2026-08-25 GA."
            ) : (
                ComposeTableDocument(headers: ["Milestone", "Owner", "Target Date", "Status", "Risk"],
                    rows: [["API Contract Freeze", "Jiabin", "2026-07-10", "Done", "Low"], ["Localization QA Sign-off", "Maya Lin", "2026-08-05", "In Progress", "Medium"], ["General Availability (GA)", "Alex Chen", "2026-08-25", "Planned", "Low"]],
                    alignments: [.left, .left, .center, .center, .center]),
                "API contract froze on schedule (2026-07-10); localization QA is the active critical path before GA on 2026-08-25.",
                "API 契约已按期于 2026-07-10 冻结，多语本地化 QA 为 2026-08-25 正式发布前的关键路径。"
            )
        case .kpiSummary:
            isZh ? (
                ComposeTableDocument(headers: ["核心指标", "Q2 实绩", "同比 / 环比", "目标达成"],
                    rows: [["年度经常性收入 ARR", "¥1,780万", "+18.5%", "104%"], ["净美元留存率 NRR", "114%", "+4.0%", "106%"], ["企业付费席位数", "4,820", "+22.0%", "109%"], ["平均响应时长", "1.4h", "-31.0%", "达标"]],
                    alignments: [.left, .right, .right, .center]),
                "Q2 核心收入与效率指标全面超预期：ARR 增长 +18.5%，响应耗时缩短 31.0%。",
                "Q2 metrics outperformed targets across the board with +18.5% ARR growth and 31.0% faster response times."
            ) : (
                ComposeTableDocument(headers: ["Metric", "Q2 Actual", "YoY Delta", "Target Attainment"],
                    rows: [["Annual Recurring Revenue (ARR)", "$2.45M", "+18.5%", "104%"], ["Net Dollar Retention", "114%", "+4.0%", "106%"], ["Enterprise Seats", "4,820", "+22.0%", "109%"], ["Median Response Time", "1.4h", "-31.0%", "On Track"]],
                    alignments: [.left, .right, .right, .center]),
                "Q2 performance beat plan across growth and support: ARR reached $2.45M (+18.5% YoY) while response times fell 31.0%.",
                "Q2 营收与响应效率全面超额达成：ARR 达 $2.45M（同比 +18.5%），响应时长缩短 31.0%。"
            )
        case .incidentMatrix:
            isZh ? (
                ComposeTableDocument(headers: ["工单编号", "严重级别", "影响区域", "负责人", "预计恢复 ETA"],
                    rows: [["INC-401", "P1", "亚太东京集群", "Infra 值班组", "15 分钟"], ["INC-402", "P2", "欧洲法兰克福", "网络平台组", "45 分钟"], ["INC-403", "P3", "北美美西节点", "客户端团队", "2 小时"]],
                    alignments: [.center, .center, .left, .left, .right]),
                "最高优先级 INC-401（P1）预计 15 分钟内完成主备切换，其余故障均在可控恢复窗口内。",
                "Top-priority INC-401 (P1) failover completes within 15 minutes; remaining incidents are contained."
            ) : (
                ComposeTableDocument(headers: ["Ticket ID", "Severity", "Region", "Owner", "ETA"],
                    rows: [["INC-401", "P1", "APAC Tokyo", "Infra On-Call", "15 min"], ["INC-402", "P2", "EU Frankfurt", "NetOps", "45 min"], ["INC-403", "P3", "US West", "Client Eng", "2 hours"]],
                    alignments: [.center, .center, .left, .left, .right]),
                "Highest-priority INC-401 (P1) failover is expected within 15 min; P2/P3 mitigations are underway.",
                "最高优先级 INC-401（P1）预计 15 分钟内恢复，其余 P2/P3 问题已进入可控处置流程。"
            )
        }

        let finalDoc = (targetLanguage != .en && targetLanguage != .zhHans)
            ? demoLocalize(document: doc, targetLanguage: targetLanguage, layout: .targetOnly, takeaway: takeaway, localeCode: localeCode).localizedDocument
            : doc
        return ComposeTableAiSynthesisResult(
            document: finalDoc, executiveTakeaway: takeaway,
            bilingualTakeaway: includeBilingualTakeaway ? bi : nil,
            sourceMode: "demo", fromCache: false, targetLanguage: targetLanguage
        )
    }

    public static func demoLocalize(
        document: ComposeTableDocument, targetLanguage: TranslationTargetLanguage,
        layout: ComposeTableLocalizationLayout, takeaway: String, localeCode: String
    ) -> ComposeTableAiLocalizationResult {
        let (_, mapping, _) = buildLocalizationPrompt(
            document: document, takeaway: takeaway, targetLanguage: targetLanguage,
            layout: layout, glossaryEntries: [], uiLocaleCode: localeCode
        )
        var translated: [Int: String] = [:]
        for (idx, text) in mapping.segmentTexts.enumerated() {
            translated[idx] = demoTranslateText(text, to: targetLanguage, isTakeaway: idx == mapping.takeawaySegmentIndex)
        }
        let backNote = !takeaway.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? takeaway.trimmingCharacters(in: .whitespacesAndNewlines)
            : (AppLanguage.from(code: localeCode) == .zhHans
               ? "已校对所有表头、描述文本及数值/货币/SKU 令牌。"
               : "Verified headers, descriptive cells, and preserved numeric/currency/SKU tokens.")
        return applyLocalization(
            mapping: mapping, translatedSegments: translated, targetLanguage: targetLanguage,
            layout: layout, sourceTakeaway: takeaway, backTranslatedTakeaway: backNote, sourceMode: "demo"
        )
    }

    public static func heuristicLocalize(
        document: ComposeTableDocument, targetLanguage: TranslationTargetLanguage,
        layout: ComposeTableLocalizationLayout, takeaway: String,
        glossaryEntries: [TranslationGlossaryEntry], localeCode: String
    ) -> ComposeTableAiLocalizationResult {
        let (_, mapping, _) = buildLocalizationPrompt(
            document: document, takeaway: takeaway, targetLanguage: targetLanguage,
            layout: layout, glossaryEntries: glossaryEntries, uiLocaleCode: localeCode
        )
        var translated: [Int: String] = [:]
        for (idx, text) in mapping.segmentTexts.enumerated() {
            var candidate = demoTranslateText(text, to: targetLanguage, isTakeaway: idx == mapping.takeawaySegmentIndex)
            for entry in glossaryEntries where entry.isEnabled {
                let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
                let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
                if !src.isEmpty && !entry.effectivePreserveOriginal && !tgt.isEmpty && text.localizedCaseInsensitiveContains(src) {
                    candidate = candidate.replacingOccurrences(of: src, with: tgt, options: .caseInsensitive)
                }
            }
            translated[idx] = candidate
        }
        return applyLocalization(
            mapping: mapping, translatedSegments: translated, targetLanguage: targetLanguage,
            layout: layout, sourceTakeaway: takeaway, backTranslatedTakeaway: nil, sourceMode: "heuristic"
        )
    }

    // MARK: - Private Helpers

    private static func inferPreset(from prompt: String) -> ComposeTableAiPreset {
        let lower = prompt.lowercased()
        if lower.contains("incident") || lower.contains("sev") || lower.contains("inc-") || lower.contains("故障") || lower.contains("工单") { return .incidentMatrix }
        if lower.contains("kpi") || lower.contains("arr") || lower.contains("retention") || lower.contains("指标") || lower.contains("营收") { return .kpiSummary }
        if lower.contains("milestone") || lower.contains("launch") || lower.contains("roadmap") || lower.contains("里程碑") || lower.contains("排期") { return .projectMilestones }
        return .vendorQuote
    }

    private static func stripBulletPrefix(_ line: String) -> String {
        var s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["- ", "* ", "• ", "· "] where s.hasPrefix(prefix) {
            s = String(s.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        }
        if let dotRange = s.range(of: #"^\d+[\.\)、]\s*"#, options: .regularExpression) {
            s = String(s[dotRange.upperBound...]).trimmingCharacters(in: .whitespaces)
        }
        return s
    }

    private static func parseAlignment(_ raw: String) -> ComposeTableAlignment {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "right", "trailing": .right
        case "center", "middle": .center
        default: .left
        }
    }

    private static func stripMarkdownCodeFences(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("```") {
            if let firstNl = s.firstIndex(of: "\n") { s = String(s[s.index(after: firstNl)...]) }
            if s.hasSuffix("```") { s = String(s.dropLast(3)) }
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObjectSlice(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end else { return nil }
        return String(text[start...end])
    }

    private static func matchingGlossaryLines(for text: String, entries: [TranslationGlossaryEntry]) -> [String] {
        let lower = text.lowercased()
        return entries.compactMap { entry -> String? in
            guard entry.isEnabled else { return nil }
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, (lower.isEmpty || lower.contains(src.lowercased())) else { return nil }
            return entry.effectivePreserveOriginal
                ? "- Keep \"\(src)\" verbatim."
                : "- Translate \"\(src)\" as \"\(entry.target.trimmingCharacters(in: .whitespacesAndNewlines))\"."
        }
    }

    private static func defaultTakeawaySummary(for doc: ComposeTableDocument, targetLanguage: TranslationTargetLanguage) -> String {
        let r = doc.rowCount, c = doc.columnCount
        switch targetLanguage {
        case .zhHans: return "已生成 \(c) 列 × \(r) 行结构化数据表，可直接编辑或插入邮件正文。"
        case .ja: return "\(c)列 × \(r)行の表を作成しました。数値・日付はそのまま保持されています。"
        case .ko: return "\(c)열 × \(r)행 표가 생성되었습니다. 수치와 날짜는 원문 그대로 유지됩니다."
        case .fr: return "Tableau structuré de \(c) colonnes et \(r) lignes prêt pour votre e-mail."
        case .de: return "Strukturierte Tabelle mit \(c) Spalten und \(r) Zeilen erstellt."
        case .es: return "Tabla estructurada de \(c) columnas y \(r) filas lista para el correo."
        case .en: return "Structured \(c)-column × \(r)-row table ready to refine or insert into Compose."
        }
    }

    private static func demoTranslateText(_ source: String, to target: TranslationTargetLanguage, isTakeaway: Bool) -> String {
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let dict: [String: [TranslationTargetLanguage: String]] = [
            "line item": [.zhHans: "费用项", .ja: "費目", .ko: "항목", .fr: "Poste", .de: "Position", .es: "Concepto", .en: "Line Item"],
            "费用项": [.en: "Line Item", .ja: "費目", .ko: "항목", .fr: "Poste", .de: "Position", .es: "Concepto"],
            "qty": [.zhHans: "数量", .ja: "数量", .ko: "수량", .fr: "Qté", .de: "Menge", .es: "Cant.", .en: "Qty"],
            "数量": [.en: "Qty", .ja: "数量", .ko: "수량", .fr: "Qté", .de: "Menge", .es: "Cant."],
            "unit price": [.zhHans: "单价", .ja: "単価", .ko: "단가", .fr: "Prix unitaire", .de: "Einzelpreis", .es: "Precio unitario", .en: "Unit Price"],
            "单价": [.en: "Unit Price", .ja: "単価", .ko: "단가", .fr: "Prix unitaire", .de: "Einzelpreis", .es: "Precio unitario"],
            "subtotal": [.zhHans: "小计", .ja: "小計", .ko: "소계", .fr: "Sous-total", .de: "Zwischensumme", .es: "Subtotal", .en: "Subtotal"],
            "小计": [.en: "Subtotal", .ja: "小計", .ko: "소계", .fr: "Sous-total", .de: "Zwischensumme", .es: "Subtotal"],
            "team mail seats": [.zhHans: "团队邮箱席位", .ja: "チームメールライセンス", .ko: "팀 메일 좌석", .fr: "Licences messagerie équipe", .de: "Team-Mail-Lizenzen", .es: "Licencias de correo", .en: "Team Mail Seats"],
            "企业邮箱授权": [.en: "Enterprise Mail Seats", .ja: "法人メールライセンス", .ko: "기업 메일 라이선스", .fr: "Licences messagerie pro", .de: "Unternehmenslizenzen", .es: "Licencias empresariales"],
            "compliance archive": [.zhHans: "合规归档存储", .ja: "コンプライアンスアーカイブ", .ko: "컴플라이언스 아카이브", .fr: "Archivage conformité", .de: "Compliance-Archiv", .es: "Archivo de cumplimiento", .en: "Compliance Archive"],
            "安全归档存储": [.en: "Compliance Archive Storage", .ja: "セキュリティアーカイブ", .ko: "보안 아카이브", .fr: "Stockage d'archive", .de: "Sicherheitsarchiv", .es: "Archivo seguro"],
            "onboarding support": [.zhHans: "专属上线支持", .ja: "導入オンボーディング支援", .ko: "온보딩 지원", .fr: "Accompagnement intégration", .de: "Onboarding-Support", .es: "Soporte de incorporación", .en: "Onboarding Support"],
            "专属部署支持": [.en: "Dedicated Onboarding Support", .ja: "専任導入サポート", .ko: "전담 구축 지원", .fr: "Support déploiement dédié", .de: "Dedizierter Rollout-Support", .es: "Soporte de despliegue"],
            "milestone": [.zhHans: "里程碑", .ja: "マイルストーン", .ko: "마일스톤", .fr: "Jalon", .de: "Meilenstein", .es: "Hito", .en: "Milestone"],
            "里程碑": [.en: "Milestone", .ja: "マイルストーン", .ko: "마일스톤", .fr: "Jalon", .de: "Meilenstein", .es: "Hito"],
            "owner": [.zhHans: "负责人", .ja: "担当者", .ko: "담당자", .fr: "Responsable", .de: "Verantwortlich", .es: "Responsable", .en: "Owner"],
            "负责人": [.en: "Owner", .ja: "担当者", .ko: "담당자", .fr: "Responsable", .de: "Verantwortlich", .es: "Responsable"],
            "status": [.zhHans: "状态", .ja: "ステータス", .ko: "상태", .fr: "Statut", .de: "Status", .es: "Estado", .en: "Status"],
            "状态": [.en: "Status", .ja: "ステータス", .ko: "상태", .fr: "Statut", .de: "Status", .es: "Estado"],
            "target date": [.zhHans: "目标日期", .ja: "目標日", .ko: "목표일", .fr: "Date cible", .de: "Zieldatum", .es: "Fecha objetivo", .en: "Target Date"],
            "截止日期": [.en: "Target Date", .ja: "期限日", .ko: "마감일", .fr: "Échéance", .de: "Zieldatum", .es: "Fecha límite"],
            "done": [.zhHans: "已完成", .ja: "完了", .ko: "완료", .fr: "Terminé", .de: "Erledigt", .es: "Hecho", .en: "Done"],
            "已完成": [.en: "Done", .ja: "完了", .ko: "완료", .fr: "Terminé", .de: "Erledigt", .es: "Hecho"],
            "in progress": [.zhHans: "进行中", .ja: "進行中", .ko: "진행 중", .fr: "En cours", .de: "In Bearbeitung", .es: "En curso", .en: "In Progress"],
            "进行中": [.en: "In Progress", .ja: "進行中", .ko: "진행 중", .fr: "En cours", .de: "In Bearbeitung", .es: "En curso"],
            "planned": [.zhHans: "待开始", .ja: "予定", .ko: "예정", .fr: "Planifié", .de: "Geplant", .es: "Planificado", .en: "Planned"],
            "待开始": [.en: "Planned", .ja: "予定", .ko: "예정", .fr: "Planifié", .de: "Geplant", .es: "Planificado"],
            "vendor": [.zhHans: "供应商", .ja: "ベンダー", .ko: "공급업체", .fr: "Fournisseur", .de: "Anbieter", .es: "Proveedor", .en: "Vendor"],
            "供应商": [.en: "Vendor", .ja: "ベンダー", .ko: "공급업체", .fr: "Fournisseur", .de: "Anbieter", .es: "Proveedor"],
            "setup fee": [.zhHans: "实施费", .ja: "初期費用", .ko: "초기 구축비", .fr: "Frais de mise en service", .de: "Einrichtungsgebühr", .es: "Tarifa de configuración", .en: "Setup Fee"],
            "seat / mo": [.zhHans: "单席位/月", .ja: "月額/席", .ko: "좌석/월", .fr: "Par siège / mois", .de: "Platz / Monat", .es: "Asiento / mes", .en: "Seat / Mo"],
            "onboarding": [.zhHans: "上线周期", .ja: "導入期間", .ko: "도입 기간", .fr: "Déploiement", .de: "Einführung", .es: "Implementación", .en: "Onboarding"],
        ]
        if let mapped = dict[trimmed.lowercased()]?[target] { return mapped }
        if isTakeaway {
            return switch target {
            case .zhHans: "核心结论：已将上述表格全部核心数值、币种与业务时间节点精确对齐，可直接对外发送。"
            case .en: "Executive Summary: All figures, currencies, and schedule milestones above are aligned and ready for stakeholder review."
            case .ja: "要点：上記の数値・通貨・スケジュール条件はすべて整合しており、このまま共有可能です。"
            case .ko: "핵심 요약: 위 표의 모든 수치, 통화 및 일정 기준이 원문과 동일하게 검증되었습니다."
            case .fr: "Synthèse : tous les montants, devises et jalons ci-dessus sont alignés et prêts pour envoi."
            case .de: "Kurzfazit: Alle Beträge, Währungen und Termine sind konsistent geprüft und versandbereit."
            case .es: "Resumen ejecutivo: todas las cifras, divisas e hitos anteriores están validados y listos para enviar."
            }
        }
        return switch target {
        case .en: trimmed
        case .zhHans: trimmed.contains(where: { ($0.unicodeScalars.first?.value ?? 0) > 127 }) ? trimmed : "\(trimmed)（中文）"
        case .ja: "\(trimmed)（日本語）"
        case .ko: "\(trimmed) (한국어)"
        case .fr: "\(trimmed) (FR)"
        case .de: "\(trimmed) (DE)"
        case .es: "\(trimmed) (ES)"
        }
    }
}
