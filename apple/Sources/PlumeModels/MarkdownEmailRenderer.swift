import Foundation

// MARK: - Pure Swift Markdown-to-HTML Compiler

public enum MarkdownEmailRenderer: Sendable {
    enum TargetStyle {
        case emailInline
        case previewDocument
    }

    private enum Block {
        case heading(level: Int, text: String)
        case paragraph(text: String)
        case unorderedList(items: [String])
        case orderedList(items: [String])
        case blockquote(lines: [String])
        case codeBlock(code: String)
        case horizontalRule
    }

    public static func renderEmailHTML(markdown: String) -> String {
        let normalized = normalizeNewlines(markdown)
        let blocks = parseBlocks(normalized)
        let inner = renderBlocks(blocks, target: .emailInline)
        return """
        <div style="font-family:-apple-system,BlinkMacSystemFont,'SF Pro Text','PingFang SC','Hiragino Sans GB','Helvetica Neue',Arial,sans-serif;font-size:15px;line-height:1.65;color:#1D1D1F;word-wrap:break-word;overflow-wrap:break-word;">\(inner)</div>
        """
    }

    public static func renderPreviewHTML(markdown: String, isDark: Bool) -> String {
        let normalized = normalizeNewlines(markdown)
        let blocks = parseBlocks(normalized)
        let bodyHTML = renderBlocks(blocks, target: .previewDocument)

        let colorScheme = isDark ? "dark" : "light"
        let textColor = isDark ? "#F2F3F7" : "#16171C"
        let secondaryColor = isDark ? "#A1A6B5" : "#525560"
        let linkColor = isDark ? "#6B8AFF" : "#3B5BDB"
        let quoteBorder = isDark ? "rgba(107, 138, 255, 0.48)" : "rgba(59, 91, 219, 0.36)"
        let quoteBg = isDark ? "rgba(255, 255, 255, 0.045)" : "rgba(22, 23, 28, 0.032)"
        let codeBg = isDark ? "rgba(255, 255, 255, 0.08)" : "rgba(22, 23, 28, 0.055)"
        let codeBorder = isDark ? "rgba(255, 255, 255, 0.12)" : "rgba(22, 23, 28, 0.10)"
        let hrColor = isDark ? "rgba(255, 255, 255, 0.14)" : "rgba(22, 23, 28, 0.12)"

        return """
        <!doctype html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline';">
        <style>
          :root { color-scheme: \(colorScheme); }
          html, body {
            margin: 0;
            padding: 0;
            background: transparent;
          }
          body {
            font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", "Hiragino Sans GB", sans-serif;
            font-size: 13.5px;
            line-height: 1.65;
            color: \(textColor);
            padding: 14px 18px 40px 18px;
            word-wrap: break-word;
            overflow-wrap: break-word;
            -webkit-font-smoothing: antialiased;
          }
          h1, h2, h3 {
            margin: 0.95em 0 0.45em 0;
            line-height: 1.3;
            letter-spacing: -0.015em;
            font-weight: 600;
          }
          h1:first-child, h2:first-child, h3:first-child, p:first-child, blockquote:first-child, pre:first-child, ul:first-child, ol:first-child {
            margin-top: 0;
          }
          h1 { font-size: 1.45em; }
          h2 { font-size: 1.22em; }
          h3 { font-size: 1.08em; }
          p { margin: 0 0 0.85em 0; }
          p:last-child { margin-bottom: 0; }
          a {
            color: \(linkColor);
            text-decoration: underline;
            text-underline-offset: 2px;
          }
          ul, ol {
            margin: 0 0 0.85em 0;
            padding-left: 1.4em;
          }
          li { margin: 0.22em 0; }
          blockquote {
            margin: 0.85em 0;
            padding: 8px 12px;
            border-left: 3px solid \(quoteBorder);
            background: \(quoteBg);
            border-radius: 0 7px 7px 0;
            color: \(secondaryColor);
          }
          blockquote p:last-child { margin-bottom: 0; }
          code {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 0.88em;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 5px;
            padding: 1.5px 5px;
          }
          pre {
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 12px;
            line-height: 1.55;
            background: \(codeBg);
            border: 1px solid \(codeBorder);
            border-radius: 8px;
            padding: 10px 12px;
            overflow-x: auto;
            margin: 0.85em 0;
          }
          pre code {
            background: transparent;
            border: none;
            padding: 0;
            border-radius: 0;
            font-size: inherit;
          }
          hr {
            border: none;
            border-top: 1px solid \(hrColor);
            margin: 14px 0;
          }
          del { opacity: 0.72; }
        </style>
        </head>
        <body>\(bodyHTML)</body>
        </html>
        """
    }

    // MARK: - Block Parsing

    private static func normalizeNewlines(_ input: String) -> String {
        input
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
    }

    private static func parseBlocks(_ text: String) -> [Block] {
        let lines = text.components(separatedBy: "\n")
        var blocks: [Block] = []
        var i = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                i += 1
                continue
            }

            // 1. Fenced code block (```)
            if isFenceStart(line) {
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    if isFenceEnd(lines[i]) {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                blocks.append(.codeBlock(code: codeLines.joined(separator: "\n")))
                continue
            }

            // 2. Horizontal rule (---, ***, ___)
            if isHorizontalRule(trimmed) {
                blocks.append(.horizontalRule)
                i += 1
                continue
            }

            // 3. ATX Heading (#, ##, ###)
            if let heading = parseHeading(line) {
                blocks.append(.heading(level: heading.level, text: heading.text))
                i += 1
                continue
            }

            // 4. Blockquote (>)
            if isBlockquoteLine(line) {
                var quoteLines: [String] = []
                while i < lines.count, isBlockquoteLine(lines[i]) {
                    quoteLines.append(stripBlockquotePrefix(lines[i]))
                    i += 1
                }
                blocks.append(.blockquote(lines: quoteLines))
                continue
            }

            // 5. Unordered list (- , * )
            if let firstItem = parseUnorderedListItem(line) {
                var items = [firstItem]
                i += 1
                while i < lines.count {
                    let next = lines[i]
                    if isHorizontalRule(next.trimmingCharacters(in: .whitespaces)) {
                        break
                    }
                    if let item = parseUnorderedListItem(next) {
                        items.append(item)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.unorderedList(items: items))
                continue
            }

            // 6. Ordered list (1. )
            if let firstItem = parseOrderedListItem(line) {
                var items = [firstItem]
                i += 1
                while i < lines.count {
                    if let item = parseOrderedListItem(lines[i]) {
                        items.append(item)
                        i += 1
                    } else {
                        break
                    }
                }
                blocks.append(.orderedList(items: items))
                continue
            }

            // 7. Paragraph (until blank line or next block construct)
            var paraLines: [String] = [line]
            i += 1
            while i < lines.count {
                let next = lines[i]
                let nextTrimmed = next.trimmingCharacters(in: .whitespaces)
                if nextTrimmed.isEmpty
                    || isFenceStart(next)
                    || isHorizontalRule(nextTrimmed)
                    || parseHeading(next) != nil
                    || isBlockquoteLine(next)
                    || parseUnorderedListItem(next) != nil
                    || parseOrderedListItem(next) != nil {
                    break
                }
                paraLines.append(next)
                i += 1
            }
            blocks.append(.paragraph(text: paraLines.joined(separator: "\n")))
        }

        return blocks
    }

    private static func stripLeadingSpaces(_ line: String, maxSpaces: Int = 3) -> String {
        var idx = line.startIndex
        var count = 0
        while idx < line.endIndex && count < maxSpaces && line[idx] == " " {
            idx = line.index(after: idx)
            count += 1
        }
        return String(line[idx...])
    }

    private static func isFenceStart(_ line: String) -> Bool {
        stripLeadingSpaces(line).hasPrefix("```")
    }

    private static func isFenceEnd(_ line: String) -> Bool {
        let stripped = stripLeadingSpaces(line).trimmingCharacters(in: .whitespaces)
        return stripped.hasPrefix("```") && stripped.allSatisfy { $0 == "`" }
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let noSpaces = trimmed.filter { $0 != " " && $0 != "\t" }
        guard noSpaces.count >= 3, let marker = noSpaces.first,
              marker == "-" || marker == "*" || marker == "_" else {
            return false
        }
        return noSpaces.allSatisfy { $0 == marker }
    }

    private static func parseHeading(_ line: String) -> (level: Int, text: String)? {
        let stripped = stripLeadingSpaces(line)
        var hashes = 0
        var idx = stripped.startIndex
        while idx < stripped.endIndex && stripped[idx] == "#" {
            hashes += 1
            idx = stripped.index(after: idx)
        }
        guard (1...3).contains(hashes), idx < stripped.endIndex,
              stripped[idx] == " " || stripped[idx] == "\t" else {
            return nil
        }
        var content = stripped[idx...].trimmingCharacters(in: .whitespaces)
        while content.hasSuffix("#") {
            let withoutLast = content.dropLast()
            if withoutLast.isEmpty || withoutLast.last == " " || withoutLast.last == "\t" {
                content = String(withoutLast).trimmingCharacters(in: .whitespaces)
            } else {
                break
            }
        }
        return (level: hashes, text: content)
    }

    private static func isBlockquoteLine(_ line: String) -> Bool {
        stripLeadingSpaces(line).hasPrefix(">")
    }

    private static func stripBlockquotePrefix(_ line: String) -> String {
        let stripped = stripLeadingSpaces(line)
        guard stripped.hasPrefix(">") else { return line }
        let after = stripped.dropFirst()
        if after.hasPrefix(" ") {
            return String(after.dropFirst())
        }
        return String(after)
    }

    private static func parseUnorderedListItem(_ line: String) -> String? {
        let stripped = stripLeadingSpaces(line)
        if stripped.hasPrefix("- ") || stripped.hasPrefix("* ") {
            return String(stripped.dropFirst(2))
        }
        return nil
    }

    private static func parseOrderedListItem(_ line: String) -> String? {
        let stripped = stripLeadingSpaces(line)
        var idx = stripped.startIndex
        var digitCount = 0
        while idx < stripped.endIndex && stripped[idx].isNumber && digitCount < 9 {
            digitCount += 1
            idx = stripped.index(after: idx)
        }
        guard digitCount >= 1, idx < stripped.endIndex, stripped[idx] == "." else {
            return nil
        }
        let afterDot = stripped.index(after: idx)
        guard afterDot < stripped.endIndex, stripped[afterDot] == " " || stripped[afterDot] == "\t" else {
            return nil
        }
        return String(stripped[stripped.index(after: afterDot)...])
    }

    // MARK: - Block Rendering

    private static let maxBlockquoteDepth = 10
    static let maxInlineDepth = 16

    private static func renderBlocks(
        _ blocks: [Block],
        target: TargetStyle,
        blockquoteDepth: Int = 0
    ) -> String {
        var out: [String] = []
        for block in blocks {
            switch block {
            case .heading(let level, let text):
                let inline = renderInline(text, target: target)
                switch target {
                case .emailInline:
                    let (fontSize, topMargin): (String, String) = switch level {
                    case 1: ("21px", "18px")
                    case 2: ("18px", "16px")
                    default: ("16px", "14px")
                    }
                    out.append("<h\(level) style=\"margin:\(topMargin) 0 8px 0;font-size:\(fontSize);line-height:1.3;font-weight:600;color:#16171C;\">\(inline)</h\(level)>")
                case .previewDocument:
                    out.append("<h\(level)>\(inline)</h\(level)>")
                }

            case .paragraph(let text):
                let inline = renderInline(text, target: target)
                switch target {
                case .emailInline:
                    out.append("<p style=\"margin:0 0 12px 0;\">\(inline)</p>")
                case .previewDocument:
                    out.append("<p>\(inline)</p>")
                }

            case .unorderedList(let items):
                let lis = items.map { "<li>\(renderInline($0, target: target))</li>" }.joined()
                switch target {
                case .emailInline:
                    out.append("<ul style=\"margin:0 0 12px 0;padding-left:22px;\">\(lis)</ul>")
                case .previewDocument:
                    out.append("<ul>\(lis)</ul>")
                }

            case .orderedList(let items):
                let lis = items.map { "<li>\(renderInline($0, target: target))</li>" }.joined()
                switch target {
                case .emailInline:
                    out.append("<ol style=\"margin:0 0 12px 0;padding-left:22px;\">\(lis)</ol>")
                case .previewDocument:
                    out.append("<ol>\(lis)</ol>")
                }

            case .blockquote(let lines):
                if blockquoteDepth >= maxBlockquoteDepth {
                    let escaped = escapeHTMLText(lines.joined(separator: "\n"))
                        .replacingOccurrences(of: "\n", with: "<br />\n")
                    switch target {
                    case .emailInline:
                        out.append("<p style=\"margin:0 0 12px 0;\">\(escaped)</p>")
                    case .previewDocument:
                        out.append("<p>\(escaped)</p>")
                    }
                } else {
                    let innerBlocks = parseBlocks(lines.joined(separator: "\n"))
                    let innerHTML = renderBlocks(
                        innerBlocks,
                        target: target,
                        blockquoteDepth: blockquoteDepth + 1
                    )
                    switch target {
                    case .emailInline:
                        out.append("<blockquote style=\"margin:12px 0;padding:8px 14px;border-left:3px solid #3B5BDB;background:#F6F7FB;color:#525560;\">\(innerHTML)</blockquote>")
                    case .previewDocument:
                        out.append("<blockquote>\(innerHTML)</blockquote>")
                    }
                }

            case .codeBlock(let code):
                let escaped = escapeHTMLText(code)
                switch target {
                case .emailInline:
                    out.append("<pre style=\"margin:12px 0;padding:12px 14px;background:#F4F5F8;border:1px solid #E3E5EC;border-radius:8px;font-family:ui-monospace,'SF Mono',Menlo,monospace;font-size:13px;line-height:1.55;overflow-x:auto;color:#1D1D1F;\"><code style=\"background:transparent;border:none;padding:0;font-family:inherit;\">\(escaped)</code></pre>")
                case .previewDocument:
                    out.append("<pre><code>\(escaped)</code></pre>")
                }

            case .horizontalRule:
                switch target {
                case .emailInline:
                    out.append("<hr style=\"border:none;border-top:1px solid #E5E7EB;margin:16px 0;\" />")
                case .previewDocument:
                    out.append("<hr />")
                }
            }
        }
        return out.joined(separator: "\n")
    }
}
