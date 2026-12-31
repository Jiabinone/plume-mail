import Foundation

extension MarkdownEmailRenderer {
    // MARK: - Inline Parsing & Strict XSS Escaping

    static func renderInline(
        _ text: String,
        target: TargetStyle,
        allowLinks: Bool = true,
        depth: Int = 0
    ) -> String {
        if depth >= maxInlineDepth {
            return escapeHTMLText(text).replacingOccurrences(of: "\n", with: "<br />\n")
        }
        var result = ""
        var i = text.startIndex
        var matchingParens: [String.Index: String.Index]? = nil
        var noMoreDoubleAsterisk = false
        var noMoreDoubleTilde = false
        var noMoreSingleAsterisk = false

        while i < text.endIndex {
            let ch = text[i]

            // 1. Backslash escape for Markdown punctuation
            if ch == "\\" {
                let nextIdx = text.index(after: i)
                if nextIdx < text.endIndex {
                    let nextChar = text[nextIdx]
                    if "*`[]\\~_".contains(nextChar) {
                        result.append(escapeHTMLChar(nextChar))
                        i = text.index(after: nextIdx)
                        continue
                    }
                }
            }

            // 2. Inline code (`...`)
            if ch == "`" {
                let afterOpen = text.index(after: i)
                if let closeIdx = text[afterOpen...].firstIndex(of: "`"),
                   closeIdx > afterOpen {
                    let codeContent = String(text[afterOpen..<closeIdx])
                    let escaped = escapeHTMLText(codeContent)
                    switch target {
                    case .emailInline:
                        result.append("<code style=\"font-family:ui-monospace,'SF Mono',Menlo,monospace;font-size:0.9em;background:#F3F4F6;border:1px solid #E5E7EB;border-radius:4px;padding:1px 5px;\">\(escaped)</code>")
                    case .previewDocument:
                        result.append("<code>\(escaped)</code>")
                    }
                    i = text.index(after: closeIdx)
                    continue
                }
            }

            // 3. Link ([label](url)) with strict scheme & attribute validation
            if allowLinks, ch == "[" {
                if matchingParens == nil {
                    matchingParens = buildMatchingParenMap(in: text, from: i)
                }
                if let parsedLink = parseLink(in: text, from: i, matchingParens: matchingParens ?? [:]) {
                    if let safeHref = sanitizedLinkURL(parsedLink.rawURL) {
                        let escapedHref = escapeHTMLAttribute(safeHref)
                        let renderedLabel = renderInline(
                            parsedLink.label,
                            target: target,
                            allowLinks: false,
                            depth: depth + 1
                        )
                        switch target {
                        case .emailInline:
                            result.append("<a href=\"\(escapedHref)\" style=\"color:#3B5BDB;text-decoration:underline;\">\(renderedLabel)</a>")
                        case .previewDocument:
                            result.append("<a href=\"\(escapedHref)\">\(renderedLabel)</a>")
                        }
                        i = parsedLink.nextIndex
                        continue
                    } else {
                        // Reject dangerous or invalid URL schemes: render strictly as escaped plain text
                        let rawLiteral = String(text[i..<parsedLink.nextIndex])
                        result.append(escapeHTMLText(rawLiteral))
                        i = parsedLink.nextIndex
                        continue
                    }
                }
            }

            // 4. Bold (**...**)
            if !noMoreDoubleAsterisk, text[i...].hasPrefix("**") {
                let afterOpen = text.index(i, offsetBy: 2)
                if let closeRange = text.range(of: "**", range: afterOpen..<text.endIndex) {
                    if closeRange.lowerBound > afterOpen {
                        let inner = String(text[afterOpen..<closeRange.lowerBound])
                        result.append("<strong>\(renderInline(inner, target: target, allowLinks: allowLinks, depth: depth + 1))</strong>")
                        i = closeRange.upperBound
                        continue
                    }
                } else {
                    noMoreDoubleAsterisk = true
                }
            }

            // 5. Strikethrough (~~...~~)
            if !noMoreDoubleTilde, text[i...].hasPrefix("~~") {
                let afterOpen = text.index(i, offsetBy: 2)
                if let closeRange = text.range(of: "~~", range: afterOpen..<text.endIndex) {
                    if closeRange.lowerBound > afterOpen {
                        let inner = String(text[afterOpen..<closeRange.lowerBound])
                        result.append("<del>\(renderInline(inner, target: target, allowLinks: allowLinks, depth: depth + 1))</del>")
                        i = closeRange.upperBound
                        continue
                    }
                } else {
                    noMoreDoubleTilde = true
                }
            }

            // 6. Italic (*...*)
            if !noMoreSingleAsterisk, ch == "*" {
                let afterOpen = text.index(after: i)
                if let closeIdx = findClosingSingleAsterisk(in: text, from: afterOpen) {
                    if closeIdx > afterOpen {
                        let inner = String(text[afterOpen..<closeIdx])
                        result.append("<em>\(renderInline(inner, target: target, allowLinks: allowLinks, depth: depth + 1))</em>")
                        i = text.index(after: closeIdx)
                        continue
                    }
                } else {
                    noMoreSingleAsterisk = true
                }
            }

            // 7. Plain character (HTML-escaped, preserving line breaks as <br />)
            if ch == "\n" {
                result.append("<br />\n")
            } else {
                result.append(escapeHTMLChar(ch))
            }
            i = text.index(after: i)
        }

        return result
    }

    private static func findClosingSingleAsterisk(in text: String, from start: String.Index) -> String.Index? {
        var idx = start
        while idx < text.endIndex {
            if text[idx] == "\\" {
                let next = text.index(after: idx)
                if next < text.endIndex {
                    idx = text.index(after: next)
                    continue
                }
            }
            if text[idx] == "*" {
                let after = text.index(after: idx)
                if after < text.endIndex && text[after] == "*" {
                    // Skip `**` delimiter so inner `**bold**` doesn't prematurely close `*italic*`
                    idx = text.index(after: after)
                    continue
                }
                return idx
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    /// Precomputes same-line matching `(` -> `)` indices in a single O(N) pass so `parseLink`
    /// resolves balanced parentheses in O(1) without quadratic rescanning on unbalanced prefixes.
    private static func buildMatchingParenMap(
        in text: String,
        from start: String.Index
    ) -> [String.Index: String.Index] {
        var map: [String.Index: String.Index] = [:]
        var openStack: [String.Index] = []
        var idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if ch == "\n" {
                openStack.removeAll(keepingCapacity: true)
            } else if ch == "(" {
                openStack.append(idx)
            } else if ch == ")" {
                if let openIdx = openStack.popLast() {
                    map[openIdx] = idx
                }
            }
            idx = text.index(after: idx)
        }
        return map
    }

    private static func parseLink(
        in text: String,
        from start: String.Index,
        matchingParens: [String.Index: String.Index]
    ) -> (label: String, rawURL: String, nextIndex: String.Index)? {
        guard text[start] == "[" else { return nil }
        var idx = text.index(after: start)
        var labelClose: String.Index? = nil
        while idx < text.endIndex {
            let ch = text[idx]
            if ch == "\n" || ch == "[" {
                return nil
            }
            if ch == "]" {
                labelClose = idx
                break
            }
            idx = text.index(after: idx)
        }
        guard let closeBracket = labelClose else { return nil }
        let afterBracket = text.index(after: closeBracket)
        guard afterBracket < text.endIndex, text[afterBracket] == "(" else { return nil }
        guard let closeParen = matchingParens[afterBracket] else { return nil }

        let label = String(text[text.index(after: start)..<closeBracket])
        let rawURL = String(text[text.index(after: afterBracket)..<closeParen])
        return (label: label, rawURL: rawURL, nextIndex: text.index(after: closeParen))
    }

    /// Strictly allows only `http://`, `https://`, and `mailto:` URLs without control characters,
    /// whitespace, or attribute-breaking characters (`"`, `'`, `<`, `>`).
    public static func sanitizedLinkURL(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        for scalar in trimmed.unicodeScalars {
            if scalar.value < 0x20 || scalar.value == 0x7F {
                return nil
            }
            if CharacterSet.whitespacesAndNewlines.contains(scalar) {
                return nil
            }
            if scalar == "\"" || scalar == "'" || scalar == "<" || scalar == ">" {
                return nil
            }
        }

        let lower = trimmed.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            guard let url = URL(string: trimmed),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https",
                  let host = url.host,
                  !host.isEmpty else {
                return nil
            }
            return trimmed
        }

        if lower.hasPrefix("mailto:") {
            let recipient = String(trimmed.dropFirst("mailto:".count))
            guard !recipient.isEmpty, recipient.contains("@") else {
                return nil
            }
            return trimmed
        }

        return nil
    }

    public static func escapeHTMLText(_ input: String) -> String {
        var out = String()
        out.reserveCapacity(input.count)
        for ch in input {
            out.append(escapeHTMLChar(ch))
        }
        return out
    }

    public static func escapeHTMLAttribute(_ input: String) -> String {
        escapeHTMLText(input)
    }

    private static func escapeHTMLChar(_ ch: Character) -> String {
        switch ch {
        case "&": return "&amp;"
        case "<": return "&lt;"
        case ">": return "&gt;"
        case "\"": return "&quot;"
        case "'": return "&#39;"
        default: return String(ch)
        }
    }
}
