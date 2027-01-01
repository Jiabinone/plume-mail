import Foundation
import PlumeModels

/// Zero-dependency offline parser and privacy sanitizer for local `.eml` (RFC 5322)
/// and `.mbox` (mboxo/mboxrd) email archives.
public enum LocalArchiveParser: Sendable {
    public static let defaultMaxFileBytes = 64 * 1024 * 1024
    public static let defaultMaxMessages = 500
    internal static let dateParserBox = LocalArchiveDateFormatterBox()

    // MARK: - Public Entry Points

    /// Reads an `.eml` or `.mbox` file from disk using bounded I/O (`maxFileBytes + 1`)
    /// so oversized archives never exhaust memory.
    public static func parseURL(
        _ url: URL,
        maxFileBytes: Int = defaultMaxFileBytes,
        maxMessages: Int = defaultMaxMessages,
        localeCode: String = "en"
    ) throws -> LocalArchiveParseResult {
        guard FileManager.default.isReadableFile(atPath: url.path) else {
            throw LocalArchiveParserError.unreadableFile(url.path)
        }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        let readLimit = maxFileBytes > 0 ? maxFileBytes + 1 : Int.max
        let data = try handle.read(upToCount: readLimit) ?? Data()
        if data.isEmpty {
            throw LocalArchiveParserError.emptyArchive
        }
        return parse(
            data: data,
            fileName: url.lastPathComponent,
            maxFileBytes: maxFileBytes,
            maxMessages: maxMessages,
            localeCode: localeCode
        )
    }

    /// Parses raw `.eml` or `.mbox` bytes in memory with size and message-count guards.
    public static func parse(
        data: Data,
        fileName: String,
        maxFileBytes: Int = defaultMaxFileBytes,
        maxMessages: Int = defaultMaxMessages,
        localeCode: String = "en"
    ) -> LocalArchiveParseResult {
        let totalBytes = data.count
        var warnings: [String] = []
        var isTruncated = false

        let boundedData: Data
        if maxFileBytes > 0 && data.count > maxFileBytes {
            boundedData = Data(data.prefix(maxFileBytes))
            isTruncated = true
            let limitText = ByteCountFormatter.string(fromByteCount: Int64(maxFileBytes), countStyle: .file)
            warnings.append(LocalArchiveL10n.format("local_archive.warning.size_limit", localeCode: localeCode, limitText))
        } else {
            boundedData = data
        }

        let rawText = String(data: boundedData, encoding: .utf8)
            ?? String(data: boundedData, encoding: .isoLatin1)
            ?? ""
        let kind = detectKind(fileName: fileName, rawText: rawText)

        let rawMessages: [String]
        switch kind {
        case .eml:
            let normalized = normalizeNewlines(rawText)
            rawMessages = normalized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? [] : [normalized]
        case .mbox:
            let split = splitMboxInternal(raw: rawText, maxMessages: maxMessages > 0 ? maxMessages : nil)
            rawMessages = split.messages
            if split.truncated {
                isTruncated = true
                warnings.append(
                    LocalArchiveL10n.format("local_archive.warning.message_limit", localeCode: localeCode, Int64(maxMessages))
                )
            }
        }

        let parsedMessages = rawMessages.enumerated().map { idx, rawMsg in
            parseSingleMessage(rawSource: rawMsg, index: idx)
        }

        return LocalArchiveParseResult(
            sourceName: fileName,
            kind: kind,
            totalBytes: totalBytes,
            messages: parsedMessages,
            isTruncated: isTruncated,
            warnings: warnings
        )
    }

    // MARK: - MBOX Splitting

    /// Splits an `.mbox` archive into RFC 5322 message strings and unescapes `>From ` lines in bodies.
    public static func splitMboxMessages(raw: String) -> [String] {
        splitMboxInternal(raw: raw, maxMessages: nil).messages
    }

    private static func splitMboxInternal(raw: String, maxMessages: Int?) -> (messages: [String], truncated: Bool) {
        let lines = normalizeNewlines(raw).split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var entries: [String] = []
        var currentLines: [String] = []
        var inMessage = false
        var inBody = false
        var previousLineWasEmpty = true
        var truncated = false

        func flushCurrent() {
            guard inMessage else { return }
            while currentLines.last?.isEmpty == true { currentLines.removeLast() }
            let joined = currentLines.joined(separator: "\n")
            if !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { entries.append(joined) }
            currentLines.removeAll(keepingCapacity: true)
            inBody = false
        }

        for line in lines {
            if line.hasPrefix("From ") && (!inMessage || previousLineWasEmpty || looksLikeMboxEnvelope(line)) {
                flushCurrent()
                if let maxMessages, entries.count >= maxMessages {
                    truncated = true
                    inMessage = false
                    break
                }
                inMessage = true
                inBody = false
                previousLineWasEmpty = false
                continue
            }
            if !inMessage {
                if !line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    inMessage = true
                } else {
                    previousLineWasEmpty = true
                    continue
                }
            }
            if !inBody && line.isEmpty {
                inBody = true
                currentLines.append(line)
                previousLineWasEmpty = true
                continue
            }
            currentLines.append((inBody && isEscapedFromLine(line)) ? String(line.dropFirst()) : line)
            previousLineWasEmpty = line.isEmpty
        }

        if !truncated { flushCurrent() }
        return (entries, truncated)
    }

    private static func looksLikeMboxEnvelope(_ line: String) -> Bool {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        return parts.count >= 3 && parts[0] == "From"
    }

    internal static func isEscapedFromLine(_ line: String) -> Bool {
        var idx = line.startIndex
        var gtCount = 0
        while idx < line.endIndex, line[idx] == ">" {
            gtCount += 1
            idx = line.index(after: idx)
        }
        return gtCount > 0 && line[idx...].hasPrefix("From ")
    }

    // MARK: - Header & Encoding Decoders

    /// Decodes RFC 2047 `=?charset?B|Q?text?=` encoded-words across UTF-8, ISO-8859-1, and GB18030/GBK/GB2312.
    public static func decodeRFC2047(_ input: String) -> String {
        guard input.contains("=?") else { return input }
        let collapsed = replaceRegex(pattern: #"(\?=)[ \t\r\n]+(=\?)"#, in: input, with: "$1$2")
        guard let regex = try? NSRegularExpression(pattern: #"=\?([^?\s]+)\?([bBqQ])\?([^?\s]*)\?="#) else {
            return input
        }
        let ns = collapsed as NSString
        let matches = regex.matches(in: collapsed, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return input }

        var output = ""
        var cursor = 0
        var bufferedCharset: String?
        var bufferedData = Data()

        func flushBuffer() {
            guard let charset = bufferedCharset, !bufferedData.isEmpty else { return }
            output += decodeBytes(bufferedData, charset: charset)
            bufferedCharset = nil
            bufferedData.removeAll(keepingCapacity: true)
        }

        for match in matches {
            let fullRange = match.range
            if fullRange.location > cursor {
                flushBuffer()
                output += ns.substring(with: NSRange(location: cursor, length: fullRange.location - cursor))
            }
            let charset = ns.substring(with: match.range(at: 1))
            let enc = ns.substring(with: match.range(at: 2)).uppercased()
            let payload = ns.substring(with: match.range(at: 3))
            let decodedBytes: Data = enc == "B"
                ? (Data(base64Encoded: payload, options: .ignoreUnknownCharacters) ?? Data(payload.utf8))
                : decodeQuotedPrintable(payload.replacingOccurrences(of: "_", with: " "), charset: charset)

            let normalizedCharset = charset.lowercased()
            if bufferedCharset == normalizedCharset {
                bufferedData.append(decodedBytes)
            } else {
                flushBuffer()
                bufferedCharset = normalizedCharset
                bufferedData = decodedBytes
            }
            cursor = fullRange.location + fullRange.length
        }

        flushBuffer()
        if cursor < ns.length { output += ns.substring(from: cursor) }
        return output
    }

    /// Decodes Quoted-Printable payloads (handling soft line breaks and hex escapes while preserving `_`).
    public static func decodeQuotedPrintable(_ input: String, charset: String = "utf-8") -> Data {
        _ = charset
        let bytes = Array(input.utf8)
        var result = Data()
        result.reserveCapacity(bytes.count)

        var i = 0
        while i < bytes.count {
            let b = bytes[i]
            if b == 0x3D {
                if i + 1 < bytes.count && bytes[i + 1] == 0x0A { i += 2; continue }
                if i + 2 < bytes.count && bytes[i + 1] == 0x0D && bytes[i + 2] == 0x0A { i += 3; continue }
                if i + 2 < bytes.count, let hi = hexValue(bytes[i + 1]), let lo = hexValue(bytes[i + 2]) {
                    result.append((hi << 4) | lo)
                    i += 3
                    continue
                }
                var lookahead = i + 1
                while lookahead < bytes.count && (bytes[lookahead] == 0x20 || bytes[lookahead] == 0x09) { lookahead += 1 }
                if lookahead < bytes.count && bytes[lookahead] == 0x0A { i = lookahead + 1; continue }
                if lookahead + 1 < bytes.count && bytes[lookahead] == 0x0D && bytes[lookahead + 1] == 0x0A {
                    i = lookahead + 2; continue
                }
            } else if b == 0x0D && i + 1 < bytes.count && bytes[i + 1] == 0x0A {
                result.append(0x0A); i += 2; continue
            }
            result.append(b)
            i += 1
        }
        return result
    }

    private static func hexValue(_ byte: UInt8) -> UInt8? {
        switch byte {
        case 0x30...0x39: byte - 0x30
        case 0x41...0x46: byte - 0x41 + 10
        case 0x61...0x66: byte - 0x61 + 10
        default: nil
        }
    }

    // MARK: - Message & MIME Recursive Parsing

    private static func parseSingleMessage(rawSource: String, index: Int) -> LocalArchiveMessage {
        let (headers, body) = splitHeadersAndBody(rawSource)
        let messageId = (headers["message-id"]?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = decodeRFC2047(headers["subject"]?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let from = decodeRFC2047(headers["from"]?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let to = decodeRFC2047(headers["to"]?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cc = decodeRFC2047(headers["cc"]?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let dateRaw = (headers["date"]?.first ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let dateTs = dateParserBox.parse(dateRaw)

        var accumulator = MimeAccumulator()
        extractMimeEntity(headers: headers, body: body, depth: 0, accumulator: &accumulator)

        let plainBody = accumulator.plainParts
            .map { $0.trimmingCharacters(in: .newlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")
        let combinedHtml = accumulator.htmlParts.joined(separator: "\n")
        let hasHtml = !combinedHtml.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let htmlSafety = hasHtml
            ? sanitizeHTMLAndCountTrackers(combinedHtml)
            : (text: "", blockedRemoteImages: 0, blockedScripts: 0)

        let previewText = !plainBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? plainBody
            : htmlSafety.text

        return LocalArchiveMessage(
            id: messageId.isEmpty ? "archive-msg-\(index)" : "\(index)-\(messageId)",
            index: index,
            messageId: messageId,
            subject: subject,
            from: from,
            to: to,
            cc: cc,
            dateRaw: dateRaw,
            dateTs: dateTs,
            sizeBytes: rawSource.utf8.count,
            plainBody: plainBody,
            sanitizedPreviewText: previewText,
            hasHtml: hasHtml,
            blockedRemoteImageCount: htmlSafety.blockedRemoteImages,
            blockedScriptCount: htmlSafety.blockedScripts,
            attachments: accumulator.attachments,
            rawSource: rawSource
        )
    }

    private struct MimeAccumulator {
        var plainParts: [String] = []
        var htmlParts: [String] = []
        var attachments: [LocalArchiveAttachment] = []
    }

    private static func extractMimeEntity(
        headers: [String: [String]],
        body: String,
        depth: Int,
        accumulator: inout MimeAccumulator
    ) {
        guard depth <= 8 else { return }

        let parsedCT = parseHeaderParameters(headers["content-type"]?.first ?? "text/plain; charset=utf-8")
        let mimeType = parsedCT.mainValue.isEmpty ? "text/plain" : parsedCT.mainValue.lowercased()
        let charset = parsedCT.params["charset"] ?? "utf-8"

        let parsedDisp = parseHeaderParameters(headers["content-disposition"]?.first ?? "")
        let disposition = parsedDisp.mainValue.lowercased()
        let transferEncoding = (headers["content-transfer-encoding"]?.first ?? "7bit")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if mimeType.hasPrefix("multipart/"), let boundary = parsedCT.params["boundary"], !boundary.isEmpty {
            for part in splitMultipartBody(body, boundary: boundary) {
                let (partHeaders, partBody) = splitHeadersAndBody(part)
                extractMimeEntity(headers: partHeaders, body: partBody, depth: depth + 1, accumulator: &accumulator)
            }
            return
        }

        let rawFilename = parsedDisp.params["filename"] ?? parsedCT.params["name"] ?? ""
        let decodedFilename = decodeRFC2047(rawFilename).trimmingCharacters(in: .whitespacesAndNewlines)
        let isAttachment = disposition == "attachment"
            || (!decodedFilename.isEmpty && mimeType != "text/plain" && mimeType != "text/html")
            || (disposition == "inline" && !decodedFilename.isEmpty)

        let decodedData = decodeTransferBody(body, transferEncoding: transferEncoding, charset: charset)
        if isAttachment {
            let fallbackName = decodedFilename.isEmpty
                ? "attachment-\(accumulator.attachments.count + 1).\(defaultExtension(for: mimeType))"
                : decodedFilename
            let safeName = sanitizeFilename(fallbackName)
            accumulator.attachments.append(LocalArchiveAttachment(
                id: "att-\(accumulator.attachments.count)-\(safeName)",
                filename: fallbackName,
                safeFilename: safeName,
                contentType: mimeType,
                sizeBytes: decodedData.count,
                data: decodedData
            ))
            return
        }

        if mimeType == "text/html" {
            accumulator.htmlParts.append(decodeBytes(decodedData, charset: charset))
        } else if mimeType == "text/plain" || mimeType.hasPrefix("text/") {
            accumulator.plainParts.append(decodeBytes(decodedData, charset: charset))
        }
    }

    private static func decodeTransferBody(_ body: String, transferEncoding: String, charset: String) -> Data {
        switch transferEncoding {
        case "base64":
            let cleaned = body.replacingOccurrences(of: "\n", with: "").replacingOccurrences(of: "\r", with: "")
            return Data(base64Encoded: cleaned, options: .ignoreUnknownCharacters) ?? Data(body.utf8)
        case "quoted-printable":
            return decodeQuotedPrintable(body, charset: charset)
        default:
            return Data(body.utf8)
        }
    }

    private static func splitMultipartBody(_ body: String, boundary: String) -> [String] {
        let delimiter = "--\(boundary)"
        let closing = "--\(boundary)--"
        var parts: [String] = []
        var collecting = false
        var current: [String] = []

        for lineSub in body.split(separator: "\n", omittingEmptySubsequences: false) {
            let line = String(lineSub)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == closing {
                if collecting { parts.append(current.joined(separator: "\n")) }
                break
            }
            if trimmed == delimiter {
                if collecting {
                    parts.append(current.joined(separator: "\n"))
                    current.removeAll(keepingCapacity: true)
                }
                collecting = true
                continue
            }
            if collecting { current.append(line) }
        }
        return parts
    }

    // MARK: - HTML Privacy Sanitization

    private static func sanitizeHTMLAndCountTrackers(_ html: String) -> (text: String, blockedRemoteImages: Int, blockedScripts: Int) {
        let scriptPattern = #"(?is)<script\b[^>]*>[\s\S]*?</script>|<script\b[^>]*/>"#
        let scriptMatches = countMatches(pattern: scriptPattern, in: html)
        var sanitized = replaceRegex(pattern: scriptPattern, in: html, with: " ")

        let imgTrackerCount = countRemoteURLs(
            pattern: #"(?is)<img\b[^>]*\bsrc\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#,
            in: sanitized
        )
        let cssTrackerCount = countRemoteURLs(
            pattern: #"(?is)url\(\s*(?:"([^"]*)"|'([^']*)'|([^)\s]+))\s*\)"#,
            in: sanitized
        )

        sanitized = replaceRegex(pattern: #"(?is)<style\b[^>]*>[\s\S]*?</style>"#, in: sanitized, with: " ")
        sanitized = replaceRegex(pattern: #"(?is)<!--[\s\S]*?-->"#, in: sanitized, with: " ")
        sanitized = replaceRegex(
            pattern: #"(?is)<(?:br\s*/?|/p|/div|/tr|/li|/h[1-6]|/blockquote|/section|/article)\b[^>]*>"#,
            in: sanitized,
            with: "\n"
        )
        sanitized = replaceRegex(pattern: #"(?is)<[^>]+>"#, in: sanitized, with: "")
        sanitized = decodeHTMLEntities(sanitized)

        let lines = sanitized
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { replaceRegex(pattern: #"[ \t]+"#, in: String($0), with: " ").trimmingCharacters(in: .whitespaces) }
        var collapsedLines: [String] = []
        var blankRun = 0
        for line in lines {
            if line.isEmpty {
                blankRun += 1
                if blankRun <= 1 && !collapsedLines.isEmpty { collapsedLines.append("") }
            } else {
                blankRun = 0
                collapsedLines.append(line)
            }
        }
        while collapsedLines.last?.isEmpty == true { collapsedLines.removeLast() }
        return (collapsedLines.joined(separator: "\n"), imgTrackerCount + cssTrackerCount, scriptMatches)
    }

    private static func countRemoteURLs(pattern: String, in html: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        let ns = html as NSString
        var count = 0
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let url = (1...3)
                .compactMap { idx -> String? in
                    let r = match.range(at: idx)
                    return r.location != NSNotFound ? ns.substring(with: r) : nil
                }
                .first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() ?? ""
            if url.hasPrefix("http://") || url.hasPrefix("https://") { count += 1 }
        }
        return count
    }

    private static func decodeHTMLEntities(_ text: String) -> String {
        var out = text
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&mdash;", with: "—")
            .replacingOccurrences(of: "&ndash;", with: "–")
            .replacingOccurrences(of: "&hellip;", with: "…")
            .replacingOccurrences(of: "&ldquo;", with: "“")
            .replacingOccurrences(of: "&rdquo;", with: "”")

        out = decodeNumericEntities(out, pattern: #"&#(\d+);"#, radix: 10)
        return decodeNumericEntities(out, pattern: #"&#x([0-9a-fA-F]+);"#, radix: 16)
    }

    private static func decodeNumericEntities(_ input: String, pattern: String, radix: Int) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        var out = input
        let ns = out as NSString
        for match in regex.matches(in: out, range: NSRange(location: 0, length: ns.length)).reversed() {
            if let code = UInt32(ns.substring(with: match.range(at: 1)), radix: radix),
               let scalar = UnicodeScalar(code)
            {
                out = (out as NSString).replacingCharacters(in: match.range, with: String(scalar))
            }
        }
        return out
    }

    // MARK: - Low-Level Helpers

    private static func detectKind(fileName: String, rawText: String) -> LocalArchiveKind {
        let lower = fileName.lowercased()
        if lower.hasSuffix(".eml") { return .eml }
        if lower.hasSuffix(".mbox") { return .mbox }
        return rawText.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("From ") ? .mbox : .eml
    }

    internal static func normalizeNewlines(_ text: String) -> String {
        text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
    }

    internal static func splitRawHeaderBodyPreserveOrder(_ raw: String) -> (String, String) {
        if let range = raw.range(of: "\n\n") {
            return (String(raw[..<range.lowerBound]), String(raw[range.upperBound...]))
        }
        return (raw, "")
    }

    private static func splitHeadersAndBody(_ raw: String) -> ([String: [String]], String) {
        let (headerBlock, bodyBlock) = splitRawHeaderBodyPreserveOrder(raw)
        let unfolded = replaceRegex(pattern: #"\n[ \t]+"#, in: headerBlock, with: " ")
        var headers: [String: [String]] = [:]
        for line in unfolded.split(separator: "\n", omittingEmptySubsequences: false) {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let val = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[key, default: []].append(val)
        }
        return (headers, bodyBlock)
    }

    private static func parseHeaderParameters(_ header: String) -> (mainValue: String, params: [String: String]) {
        var segments: [String] = []
        var current = ""
        var inQuotes = false
        var escaped = false

        for ch in header {
            if escaped { current.append(ch); escaped = false }
            else if ch == "\\" && inQuotes { escaped = true }
            else if ch == "\"" { inQuotes.toggle(); current.append(ch) }
            else if ch == ";" && !inQuotes { segments.append(current); current = "" }
            else { current.append(ch) }
        }
        segments.append(current)

        let mainValue = segments.first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var params: [String: String] = [:]
        for seg in segments.dropFirst() {
            guard let eq = seg.firstIndex(of: "=") else { continue }
            var key = seg[..<eq].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            var val = seg[seg.index(after: eq)...].trimmingCharacters(in: .whitespacesAndNewlines)
            if val.hasPrefix("\""), val.hasSuffix("\""), val.count >= 2 { val = String(val.dropFirst().dropLast()) }
            if key.hasSuffix("*") {
                key.removeLast()
                if let quotePair = val.range(of: "''") {
                    val = decodePercentEncoded(String(val[quotePair.upperBound...]), charset: String(val[..<quotePair.lowerBound]))
                }
            }
            params[key] = val
        }
        return (mainValue, params)
    }

    private static func decodePercentEncoded(_ input: String, charset: String) -> String {
        var data = Data()
        let bytes = Array(input.utf8)
        var i = 0
        while i < bytes.count {
            if bytes[i] == 0x25, i + 2 < bytes.count, let hi = hexValue(bytes[i + 1]), let lo = hexValue(bytes[i + 2]) {
                data.append((hi << 4) | lo)
                i += 3
            } else {
                data.append(bytes[i])
                i += 1
            }
        }
        return decodeBytes(data, charset: charset)
    }

    private static func decodeBytes(_ data: Data, charset: String) -> String {
        let encoding = stringEncoding(for: charset)
        return String(data: data, encoding: encoding)
            ?? String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""
    }

    private static func stringEncoding(for charset: String) -> String.Encoding {
        let normalized = charset.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "", "utf-8", "utf8": return .utf8
        case "us-ascii", "ascii": return .ascii
        case "iso-8859-1", "latin1", "latin-1": return .isoLatin1
        case "windows-1252", "cp1252": return .windowsCP1252
        case "gb18030", "gbk", "gb2312", "cp936", "x-gbk":
            let cf = CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
        case "big5", "big5-hkscs":
            let cf = CFStringEncoding(CFStringEncodings.big5.rawValue)
            return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
        case "shift_jis", "shift-jis", "sjis": return .shiftJIS
        case "euc-jp": return .japaneseEUC
        case "iso-2022-jp": return .iso2022JP
        default:
            let cf = CFStringConvertIANACharSetNameToEncoding(normalized as CFString)
            if cf != kCFStringEncodingInvalidId {
                return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
            }
            return .utf8
        }
    }

    private static func defaultExtension(for mimeType: String) -> String {
        switch mimeType {
        case "application/pdf": "pdf"
        case "text/csv": "csv"
        case "application/json": "json"
        case "image/png": "png"
        case "image/jpeg": "jpg"
        case "text/plain": "txt"
        default: "bin"
        }
    }

    private static func replaceRegex(pattern: String, in input: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        return regex.stringByReplacingMatches(in: input, range: NSRange(location: 0, length: (input as NSString).length), withTemplate: template)
    }

    private static func countMatches(pattern: String, in input: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return 0 }
        return regex.numberOfMatches(in: input, range: NSRange(location: 0, length: (input as NSString).length))
    }
}
