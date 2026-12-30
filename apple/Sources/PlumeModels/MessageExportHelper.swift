import Foundation

/// Supported local archival export formats for individual email messages.
public enum MessageExportFormat: String, Sendable, CaseIterable {
    case pdf
    case markdown
    case eml

    /// Canonical lowercase file extension without a leading dot.
    public var fileExtension: String {
        switch self {
        case .pdf: "pdf"
        case .markdown: "md"
        case .eml: "eml"
        }
    }

    /// Uniform Type Identifier string corresponding to the export format.
    public var utTypeIdentifier: String {
        switch self {
        case .pdf: "com.adobe.pdf"
        case .markdown: "net.daringfireball.markdown"
        case .eml: "com.apple.mail.email"
        }
    }
}

/// Pure, deterministic formatting and sanitization helpers for printing and exporting emails
/// to PDF (via printable light-paper HTML), Markdown, and RFC 5322 `.eml`.
public enum MessageExportHelper {

    // MARK: - Filename & Header Sanitization

    /// Produces a safe, cross-platform filename from an email subject and file extension.
    ///
    /// Strips directory separators (`/`, `\`), control characters (including `\r`, `\n`, `\0`),
    /// and Windows/macOS hostile characters (`:`, `"`, `*`, `?`, `<`, `>`, `|`), collapses
    /// repeated whitespace and consecutive dots, trims leading/trailing whitespace and dots,
    /// guards against empty / `.` / `..` stems (falling back to `"message"`), and truncates
    /// safely by Swift `Character` count without splitting grapheme clusters.
    public static func sanitizeFilename(
        subject: String,
        extension ext: String,
        maxStemLength: Int = 120
    ) -> String {
        let hostileSet: Set<UnicodeScalar> = ["/", "\\", ":", "\"", "*", "?", "<", ">", "|"]
        var cleaned = String()
        cleaned.reserveCapacity(subject.count)

        for scalar in subject.unicodeScalars {
            if scalar == "\r" || scalar == "\n" || scalar == "\t" || hostileSet.contains(scalar) {
                cleaned.append(" ")
            } else if scalar.value <= 0x1F || scalar.value == 0x7F || CharacterSet.controlCharacters.contains(scalar) {
                // Drop NUL and other non-whitespace control characters completely.
                continue
            } else {
                cleaned.unicodeScalars.append(scalar)
            }
        }

        // Collapse repeated whitespace into a single ASCII space.
        let collapsedWhitespace = cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        // Collapse any run of two or more dots so ".." traversal sequences cannot survive.
        var collapsedDots = collapsedWhitespace
        while collapsedDots.contains("..") {
            collapsedDots = collapsedDots.replacingOccurrences(of: "..", with: ".")
        }

        let trimSet = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
        var stem = collapsedDots.trimmingCharacters(in: trimSet)

        let limit = max(1, maxStemLength)
        if stem.count > limit {
            stem = String(stem.prefix(limit)).trimmingCharacters(in: trimSet)
        }

        if stem.isEmpty || stem == "." || stem == ".." {
            stem = "message"
        }

        let cleanExt = ext
            .trimmingCharacters(in: trimSet)
            .unicodeScalars
            .filter { !hostileSet.contains($0) && $0.value > 0x1F && $0.value != 0x7F }
            .map(String.init)
            .joined()

        if cleanExt.isEmpty {
            return stem
        }
        return "\(stem).\(cleanExt)"
    }

    /// Neutralizes an RFC 5322 header value against CRLF / NUL header injection.
    ///
    /// Replaces `\r`, `\n`, and `\t` with spaces, strips `\0` and other control characters,
    /// collapses consecutive whitespace into single spaces, and trims both ends.
    public static func sanitizeHeaderValue(_ raw: String) -> String {
        var cleaned = String()
        cleaned.reserveCapacity(raw.count)

        for scalar in raw.unicodeScalars {
            if scalar == "\r" || scalar == "\n" || scalar == "\t" {
                cleaned.append(" ")
            } else if scalar.value <= 0x1F || scalar.value == 0x7F || CharacterSet.controlCharacters.contains(scalar) {
                continue
            } else {
                cleaned.unicodeScalars.append(scalar)
            }
        }

        return cleaned
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Encodes a header value using RFC 2047 UTF-8 Base64 encoded-words (`=?UTF-8?B?...?=`)
    /// when it contains non-ASCII characters (or existing `=?` sequences).
    ///
    /// Pure printable ASCII values are returned unchanged after `sanitizeHeaderValue(_:)`.
    /// Multi-byte Unicode / CJK strings are split on character boundaries so each encoded-word
    /// stays within the 75-character RFC 2047 limit and multiple chunks are folded with `\r\n `.
    public static func encodeRFC2047IfNeeded(_ raw: String) -> String {
        let sanitized = sanitizeHeaderValue(raw)
        if sanitized.isEmpty {
            return ""
        }

        let isPurePrintableASCII = sanitized.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 && scalar.value <= 0x7E
        }
        if isPurePrintableASCII && !sanitized.contains("=?") {
            return sanitized
        }

        // RFC 2047 §2: each encoded-word <= 75 chars.
        // "=?UTF-8?B?" (10) + "?=" (2) = 12 chars overhead -> 63 chars left -> 60 base64 chars = 45 UTF-8 bytes.
        let maxRawBytesPerChunk = 45
        var encodedWords: [String] = []
        var currentChunk = ""
        var currentByteCount = 0

        func flushChunk() {
            guard !currentChunk.isEmpty else { return }
            let b64 = Data(currentChunk.utf8).base64EncodedString()
            encodedWords.append("=?UTF-8?B?\(b64)?=")
            currentChunk = ""
            currentByteCount = 0
        }

        for char in sanitized {
            let charBytes = char.utf8.count
            if charBytes > maxRawBytesPerChunk {
                flushChunk()
                // Fallback for extraordinarily long grapheme clusters: split on scalar boundaries.
                for scalar in char.unicodeScalars {
                    let scalarStr = String(scalar)
                    let scalarBytes = scalarStr.utf8.count
                    if currentByteCount + scalarBytes > maxRawBytesPerChunk {
                        flushChunk()
                    }
                    currentChunk.append(scalarStr)
                    currentByteCount += scalarBytes
                }
                continue
            }

            if currentByteCount + charBytes > maxRawBytesPerChunk {
                flushChunk()
            }
            currentChunk.append(char)
            currentByteCount += charBytes
        }
        flushChunk()

        return encodedWords.joined(separator: "\r\n ")
    }

    // MARK: - Date Formatting

    /// Formats a Unix epoch timestamp (seconds) as a deterministic UTC RFC 2822 date string
    /// (e.g. `Wed, 30 Dec 2026 10:00:00 +0000`) using `en_US_POSIX` locale and GMT timezone.
    public static func formatRFC2822Date(timestamp: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }

    /// Formats a Unix epoch timestamp (seconds) as a deterministic UTC ISO-8601 string
    /// (e.g. `2026-12-30T10:00:00Z`).
    private static func formatISO8601UTC(timestamp: Int64) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(timestamp)))
    }

    // MARK: - Text, YAML & HTML Helpers

    /// Converts HTML markup into clean readable plain text.
    ///
    /// Removes `<style>` and `<script>` blocks, turns block-level breaks (`<br>`, `</p>`,
    /// `</div>`, `</li>`, `</tr>`, `</h1..6>`) into newlines, strips remaining tags, decodes
    /// common HTML entities, and collapses excessive blank lines.
    public static func stripHTMLToPlainText(_ html: String) -> String {
        guard !html.isEmpty else { return "" }

        var result = html
        // Remove <style>...</style> and <script>...</script> blocks case-insensitively.
        result = replacingRegex(
            in: result,
            pattern: "<(script|style)\\b[^>]*>[\\s\\S]*?</\\1\\s*>",
            with: "",
            options: [.caseInsensitive]
        )
        // Replace block-level closing tags and <br> with newlines.
        result = replacingRegex(
            in: result,
            pattern: "<br\\s*/?>|</(?:p|div|li|tr|h[1-6]|blockquote)\\s*>",
            with: "\n",
            options: [.caseInsensitive]
        )
        // Strip remaining HTML tags.
        result = replacingRegex(in: result, pattern: "<[^>]+>", with: "", options: [])

        // Decode common HTML entities (decode &amp; last to avoid double-unescaping).
        result = result
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")

        // Normalize line endings and trim trailing whitespace per line.
        result = result
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        let lines = result.split(separator: "\n", omittingEmptySubsequences: false).map { line in
            line.replacingOccurrences(of: "\\s+$", with: "", options: .regularExpression)
        }
        result = lines.joined(separator: "\n")

        // Collapse 3+ consecutive newlines down to a single blank line.
        result = replacingRegex(in: result, pattern: "\n{3,}", with: "\n\n", options: [])
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Returns a double-quoted YAML-safe scalar string escaping `\`, `"`, `\n`, `\r`, `\t`, and `\0`.
    public static func yamlQuote(_ value: String) -> String {
        var escaped = String()
        escaped.reserveCapacity(value.count + 2)
        escaped.append("\"")
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\\": escaped.append("\\\\")
            case "\"": escaped.append("\\\"")
            case "\n": escaped.append("\\n")
            case "\r": escaped.append("\\r")
            case "\t": escaped.append("\\t")
            case "\0": escaped.append("\\0")
            default: escaped.unicodeScalars.append(scalar)
            }
        }
        escaped.append("\"")
        return escaped
    }

    /// Escapes HTML special characters (`&`, `<`, `>`, `"`, `'`) to prevent XSS injection.
    public static func htmlEscape(_ value: String) -> String {
        var escaped = String()
        escaped.reserveCapacity(value.count)
        for char in value {
            switch char {
            case "&": escaped.append("&amp;")
            case "<": escaped.append("&lt;")
            case ">": escaped.append("&gt;")
            case "\"": escaped.append("&quot;")
            case "'": escaped.append("&#39;")
            default: escaped.append(char)
            }
        }
        return escaped
    }

    // MARK: - Markdown Rendering

    /// Renders a message as a portable Markdown document with YAML frontmatter, metadata header,
    /// plain-text body (falling back to HTML-stripped text), optional attachments list, and
    /// optional chronological thread summary.
    public static func renderMarkdown(
        detail: MessageDetail,
        labels: [String] = [],
        threadMessages: [MessageSummary] = [],
        includeThread: Bool = false
    ) -> String {
        let summary = detail.summary
        let isoDate = formatISO8601UTC(timestamp: summary.dateTs)
        let fromDisplay = formatDisplayAddress(summary.from)
        let toDisplays = summary.to.map(formatDisplayAddress)
        let ccDisplays = detail.cc.map(formatDisplayAddress)
        let cleanLabels = labels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var lines: [String] = []
        lines.append("---")
        lines.append("subject: \(yamlQuote(summary.subject))")
        lines.append("from: \(yamlQuote(fromDisplay))")
        if toDisplays.isEmpty {
            lines.append("to: []")
        } else {
            lines.append("to:")
            for recipient in toDisplays {
                lines.append("  - \(yamlQuote(recipient))")
            }
        }
        if !ccDisplays.isEmpty {
            lines.append("cc:")
            for recipient in ccDisplays {
                lines.append("  - \(yamlQuote(recipient))")
            }
        }
        lines.append("date: \(yamlQuote(isoDate))")
        if let msgId = summary.messageIdHeader?.trimmingCharacters(in: .whitespacesAndNewlines),
           !msgId.isEmpty {
            lines.append("message_id: \(yamlQuote(msgId))")
        }
        if !cleanLabels.isEmpty {
            lines.append("labels:")
            for label in cleanLabels {
                lines.append("  - \(yamlQuote(label))")
            }
        }
        lines.append("---")
        lines.append("")

        let headingSubject = summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append("# \(headingSubject.isEmpty ? "(No Subject)" : headingSubject)")
        lines.append("")
        lines.append("- **From:** \(fromDisplay)")
        if !toDisplays.isEmpty {
            lines.append("- **To:** \(toDisplays.joined(separator: ", "))")
        }
        if !ccDisplays.isEmpty {
            lines.append("- **Cc:** \(ccDisplays.joined(separator: ", "))")
        }
        lines.append("- **Date:** \(isoDate)")
        if !cleanLabels.isEmpty {
            lines.append("- **Labels:** \(cleanLabels.joined(separator: ", "))")
        }
        lines.append("")
        lines.append("---")
        lines.append("")

        let trimmedText = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let body: String
        if !trimmedText.isEmpty {
            body = detail.textBody.replacingOccurrences(of: "\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let htmlSource = nonEmpty(detail.sanitizedHtml) ?? nonEmpty(detail.htmlBody) {
            body = stripHTMLToPlainText(htmlSource)
        } else {
            body = ""
        }
        lines.append(body)

        if !detail.attachments.isEmpty {
            lines.append("")
            lines.append("## Attachments")
            lines.append("")
            for att in detail.attachments {
                let sizeText = formatByteSize(att.sizeBytes)
                lines.append("- `\(att.filename)` (\(att.contentType), \(sizeText))")
            }
        }

        if includeThread && threadMessages.count > 1 {
            let chronological = threadMessages.sorted { lhs, rhs in
                if lhs.dateTs != rhs.dateTs { return lhs.dateTs < rhs.dateTs }
                return lhs.id < rhs.id
            }
            lines.append("")
            lines.append("## Thread")
            lines.append("")
            for msg in chronological {
                let msgDate = formatISO8601UTC(timestamp: msg.dateTs)
                let sender = formatDisplayAddress(msg.from)
                lines.append("### \(sender) — \(msgDate)")
                lines.append("")
                let excerpt = msg.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
                lines.append(excerpt.isEmpty ? msg.subject : excerpt)
                lines.append("")
            }
        }

        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }

    // MARK: - RFC 5322 .eml Rendering

    /// Renders a standards-compliant RFC 5322 `.eml` message with `\r\n` line endings,
    /// strict CRLF header-injection neutralization, RFC 2047 UTF-8 header encoding, and
    /// 76-column Base64 transfer encoding (`text/plain` or `multipart/alternative`).
    public static func renderEML(detail: MessageDetail) -> String {
        let summary = detail.summary
        var headers: [String] = []

        headers.append("From: \(formatRFC5322Address(summary.from))")
        if !summary.to.isEmpty {
            let toList = summary.to.map(formatRFC5322Address).joined(separator: ", ")
            headers.append("To: \(toList)")
        }
        if !detail.cc.isEmpty {
            let ccList = detail.cc.map(formatRFC5322Address).joined(separator: ", ")
            headers.append("Cc: \(ccList)")
        }
        headers.append("Subject: \(encodeRFC2047IfNeeded(summary.subject))")
        headers.append("Date: \(formatRFC2822Date(timestamp: summary.dateTs))")

        if let msgId = summary.messageIdHeader.map(sanitizeHeaderValue), !msgId.isEmpty {
            headers.append("Message-ID: \(msgId)")
        }
        if let inReplyTo = detail.inReplyTo.map(sanitizeHeaderValue), !inReplyTo.isEmpty {
            headers.append("In-Reply-To: \(inReplyTo)")
        }
        let cleanRefs = detail.references.map(sanitizeHeaderValue).filter { !$0.isEmpty }
        if !cleanRefs.isEmpty {
            headers.append("References: \(cleanRefs.joined(separator: " "))")
        }
        headers.append("MIME-Version: 1.0")

        let htmlSource = nonEmpty(detail.sanitizedHtml) ?? nonEmpty(detail.htmlBody)
        let plainSource: String
        if !detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            plainSource = detail.textBody
        } else if let html = htmlSource {
            plainSource = stripHTMLToPlainText(html)
        } else {
            plainSource = ""
        }

        let base64Plain = base64Wrap76(plainSource)

        if let html = htmlSource {
            let boundary = makeSafeBoundary(seed: detail.id)
            let base64HTML = base64Wrap76(html)
            headers.append("Content-Type: multipart/alternative; boundary=\"\(boundary)\"")

            var parts: [String] = []
            parts.append(headers.joined(separator: "\r\n"))
            parts.append("")
            parts.append("--\(boundary)")
            parts.append("Content-Type: text/plain; charset=\"utf-8\"")
            parts.append("Content-Transfer-Encoding: base64")
            parts.append("")
            parts.append(base64Plain)
            parts.append("--\(boundary)")
            parts.append("Content-Type: text/html; charset=\"utf-8\"")
            parts.append("Content-Transfer-Encoding: base64")
            parts.append("")
            parts.append(base64HTML)
            parts.append("--\(boundary)--")
            parts.append("")
            return parts.joined(separator: "\r\n")
        } else {
            headers.append("Content-Type: text/plain; charset=\"utf-8\"")
            headers.append("Content-Transfer-Encoding: base64")

            var lines = headers
            lines.append("")
            lines.append(base64Plain)
            lines.append("")
            return lines.joined(separator: "\r\n")
        }
    }

    // MARK: - Printable Light-Paper HTML Rendering

    /// Renders a self-contained HTML5 document styled for light-paper printing and PDF export.
    ///
    /// Every metadata field (subject, sender, recipients, cc, labels, attachment filenames) is
    /// strictly HTML-escaped to prevent XSS. Never emits `<script>` tags.
    public static func renderPrintableHTML(
        detail: MessageDetail,
        labels: [String] = [],
        localeCode: String = "en",
        allowRemote: Bool = false
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let htmlLang = isZh ? "zh-Hans" : "en"
        let summary = detail.summary

        let fromLabel = isZh ? "发件人" : "From"
        let toLabel = isZh ? "收件人" : "To"
        let ccLabel = isZh ? "抄送" : "Cc"
        let dateLabel = isZh ? "日期" : "Date"
        let labelsTitle = isZh ? "标签" : "Labels"
        let attachmentsTitle = isZh ? "附件" : "Attachments"
        let noSubjectText = isZh ? "(无主题)" : "(No Subject)"

        let rawSubject = summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let escapedSubject = htmlEscape(rawSubject.isEmpty ? noSubjectText : rawSubject)
        let escapedFrom = htmlEscape(formatDisplayAddress(summary.from))
        let escapedTo = summary.to.map { htmlEscape(formatDisplayAddress($0)) }.joined(separator: ", ")
        let escapedCc = detail.cc.map { htmlEscape(formatDisplayAddress($0)) }.joined(separator: ", ")
        let escapedDate = htmlEscape(formatRFC2822Date(timestamp: summary.dateTs))

        let cleanLabels = labels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var metaRows: [String] = []
        metaRows.append("<tr><th>\(fromLabel)</th><td>\(escapedFrom)</td></tr>")
        if !escapedTo.isEmpty {
            metaRows.append("<tr><th>\(toLabel)</th><td>\(escapedTo)</td></tr>")
        }
        if !escapedCc.isEmpty {
            metaRows.append("<tr><th>\(ccLabel)</th><td>\(escapedCc)</td></tr>")
        }
        metaRows.append("<tr><th>\(dateLabel)</th><td>\(escapedDate)</td></tr>")
        if !cleanLabels.isEmpty {
            let chips = cleanLabels
                .map { "<span class=\"label-chip\">\(htmlEscape($0))</span>" }
                .joined(separator: " ")
            metaRows.append("<tr><th>\(labelsTitle)</th><td>\(chips)</td></tr>")
        }

        let attachmentsHTML: String
        if detail.attachments.isEmpty {
            attachmentsHTML = ""
        } else {
            let chips = detail.attachments.map { att in
                let escapedName = htmlEscape(att.filename)
                let size = htmlEscape(formatByteSize(att.sizeBytes))
                return "<span class=\"attachment-chip\">\(escapedName) <span class=\"attachment-size\">(\(size))</span></span>"
            }.joined(separator: "\n")
            attachmentsHTML = """
            <section class="attachments-bar">
              <div class="attachments-title">\(attachmentsTitle) (\(detail.attachments.count))</div>
              <div class="attachments-list">
                \(chips)
              </div>
            </section>
            """
        }

        let bodyHTML: String
        if let sanitized = nonEmpty(detail.sanitizedHtml) {
            // Defensively strip any <script> blocks even if upstream already sanitized.
            let scriptFree = replacingRegex(
                in: sanitized,
                pattern: "<script\\b[^>]*>[\\s\\S]*?</script\\s*>",
                with: "",
                options: [.caseInsensitive]
            )
            bodyHTML = "<div class=\"email-body\">\(scriptFree)</div>"
        } else {
            let plain: String
            if !detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                plain = detail.textBody
            } else if let rawHtml = nonEmpty(detail.htmlBody) {
                plain = stripHTMLToPlainText(rawHtml)
            } else {
                plain = ""
            }
            bodyHTML = "<pre class=\"plain-body\">\(htmlEscape(plain))</pre>"
        }

        let blockedImageCSS = allowRemote
            ? ""
            : "img[data-plume-blocked-src] { display: none !important; }"

        return """
        <!DOCTYPE html>
        <html lang="\(htmlLang)">
        <head>
          <meta charset="utf-8">
          <meta name="viewport" content="width=device-width, initial-scale=1.0">
          <title>\(escapedSubject)</title>
          <style>
            :root {
              color-scheme: light only;
            }
            * {
              box-sizing: border-box;
            }
            html, body {
              margin: 0;
              padding: 0;
              background: #ffffff;
              color: #1c1917;
              font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
              font-size: 13.5px;
              line-height: 1.6;
              -webkit-font-smoothing: antialiased;
            }
            .page {
              max-width: 760px;
              margin: 0 auto;
              padding: 28px 32px;
              background: #ffffff;
            }
            .header-card {
              background: #fafaf9;
              border: 1px solid #e7e5e4;
              border-radius: 10px;
              padding: 18px 20px;
              margin-bottom: 18px;
              break-inside: avoid;
            }
            .subject {
              margin: 0 0 12px 0;
              font-size: 19px;
              font-weight: 600;
              line-height: 1.35;
              color: #1c1917;
              word-break: break-word;
            }
            .meta-table {
              width: 100%;
              border-collapse: collapse;
              font-size: 12.5px;
            }
            .meta-table th {
              text-align: left;
              vertical-align: top;
              width: 74px;
              padding: 3px 10px 3px 0;
              color: #78716c;
              font-weight: 500;
              white-space: nowrap;
            }
            .meta-table td {
              padding: 3px 0;
              color: #292524;
              word-break: break-word;
            }
            .label-chip {
              display: inline-block;
              padding: 1px 8px;
              margin: 1px 4px 1px 0;
              border-radius: 999px;
              background: #f5f5f4;
              border: 1px solid #d6d3d1;
              color: #44403c;
              font-size: 11px;
              font-weight: 500;
            }
            .attachments-bar {
              margin: 0 0 16px 0;
              padding: 10px 14px;
              background: #fafaf9;
              border: 1px solid #e7e5e4;
              border-radius: 8px;
              break-inside: avoid;
            }
            .attachments-title {
              font-size: 11.5px;
              font-weight: 600;
              color: #57534e;
              margin-bottom: 6px;
            }
            .attachments-list {
              display: flex;
              flex-wrap: wrap;
              gap: 6px;
            }
            .attachment-chip {
              display: inline-block;
              padding: 3px 9px;
              border-radius: 6px;
              background: #ffffff;
              border: 1px solid #d6d3d1;
              font-size: 11.5px;
              color: #1c1917;
            }
            .attachment-size {
              color: #78716c;
            }
            .divider {
              border: 0;
              border-top: 1px solid #e7e5e4;
              margin: 0 0 20px 0;
            }
            .email-body {
              color: #1c1917;
              word-wrap: break-word;
              overflow-wrap: break-word;
            }
            .email-body img {
              max-width: 100%;
              height: auto;
            }
            \(blockedImageCSS)
            .email-body table {
              max-width: 100%;
            }
            .plain-body {
              margin: 0;
              white-space: pre-wrap;
              word-break: break-word;
              font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Helvetica Neue", sans-serif;
              font-size: 13.5px;
              line-height: 1.65;
              color: #1c1917;
            }
            @media print {
              @page {
                margin: 14mm;
              }
              html, body {
                background: #ffffff !important;
                color: #1c1917 !important;
              }
              .page {
                max-width: none;
                padding: 0;
              }
            }
          </style>
        </head>
        <body>
          <main class="page">
            <header class="header-card">
              <h1 class="subject">\(escapedSubject)</h1>
              <table class="meta-table">
                \(metaRows.joined(separator: "\n        "))
              </table>
            </header>
            \(attachmentsHTML)
            <hr class="divider">
            \(bodyHTML)
          </main>
        </body>
        </html>
        """
    }

    // MARK: - Private Utilities

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return value
    }

    private static func formatDisplayAddress(_ addr: EmailAddress) -> String {
        let cleanAddress = addr.address.trimmingCharacters(in: .whitespacesAndNewlines)
        if let rawName = addr.name?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawName.isEmpty,
           rawName.caseInsensitiveCompare(cleanAddress) != .orderedSame {
            return "\(rawName) <\(cleanAddress)>"
        }
        return cleanAddress
    }

    private static func formatRFC5322Address(_ addr: EmailAddress) -> String {
        let cleanAddress = sanitizeHeaderValue(addr.address)
            .replacingOccurrences(of: "<", with: "")
            .replacingOccurrences(of: ">", with: "")
        guard let rawName = addr.name else {
            return cleanAddress
        }
        let cleanName = sanitizeHeaderValue(rawName)
        guard !cleanName.isEmpty else {
            return cleanAddress
        }
        let isPurePrintableASCII = cleanName.unicodeScalars.allSatisfy { scalar in
            scalar.value >= 0x20 && scalar.value <= 0x7E
        }
        if isPurePrintableASCII && !cleanName.contains("=?") {
            let escaped = cleanName
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            return "\"\(escaped)\" <\(cleanAddress)>"
        } else {
            return "\(encodeRFC2047IfNeeded(cleanName)) <\(cleanAddress)>"
        }
    }

    private static func base64Wrap76(_ text: String) -> String {
        Data(text.utf8).base64EncodedString(options: [
            .lineLength76Characters,
            .endLineWithCarriageReturn,
            .endLineWithLineFeed,
        ])
    }

    private static func makeSafeBoundary(seed: String) -> String {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        let token = String(
            seed.unicodeScalars
                .filter { allowed.contains($0) }
                .prefix(24)
        )
        return "----=_PlumeMail_Alt_\(token.isEmpty ? "0001" : token)"
    }

    private static func formatByteSize(_ bytes: UInt64) -> String {
        if bytes < 1024 {
            return "\(bytes) B"
        }
        let kb = Double(bytes) / 1024.0
        if kb < 1024.0 {
            return String(format: "%.1f KB", kb)
        }
        let mb = kb / 1024.0
        return String(format: "%.1f MB", mb)
    }

    private static func replacingRegex(
        in text: String,
        pattern: String,
        with template: String,
        options: NSRegularExpression.Options
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }
}
