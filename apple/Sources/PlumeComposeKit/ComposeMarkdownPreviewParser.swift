import Foundation
import PlumeModels

/// A lightweight block-level AST node used by `ComposeMarkdownPreviewView`
/// to render an instant native preview frame before `WKWebView` finishes loading.
public enum ComposeMarkdownPreviewBlock: Equatable, Sendable, Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case listItem(id: Int, marker: String, text: String)
    case blockquote(id: Int, text: String)
    case codeBlock(id: Int, language: String?, code: String)
    case horizontalRule(id: Int)

    public var id: Int {
        switch self {
        case .heading(let id, _, _),
             .paragraph(let id, _),
             .listItem(let id, _, _),
             .blockquote(let id, _),
             .codeBlock(let id, _, _),
             .horizontalRule(let id):
            return id
        }
    }
}

/// Pure-Swift block-level Markdown parser for the compose instant preview pane.
public enum ComposeMarkdownPreviewParser {
    public static func parse(_ raw: String) -> [ComposeMarkdownPreviewBlock] {
        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")

        var blocks: [ComposeMarkdownPreviewBlock] = []
        var i = 0
        var nextId = 0

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                i += 1
                continue
            }

            if trimmed.hasPrefix("```") {
                let rawLanguage = trimmed.dropFirst(3).trimmingCharacters(in: .whitespaces)
                let language = rawLanguage.isEmpty ? nil : rawLanguage
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                blocks.append(.codeBlock(id: nextId, language: language, code: codeLines.joined(separator: "\n")))
                nextId += 1
                continue
            }

            if isHorizontalRule(trimmed) {
                blocks.append(.horizontalRule(id: nextId))
                nextId += 1
                i += 1
                continue
            }

            if let heading = parseHeading(trimmed) {
                blocks.append(.heading(id: nextId, level: heading.level, text: heading.text))
                nextId += 1
                i += 1
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while i < lines.count {
                    let quoteTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    guard quoteTrimmed.hasPrefix(">") else { break }
                    let stripped = quoteTrimmed.dropFirst()
                    quoteLines.append(stripped.hasPrefix(" ") ? String(stripped.dropFirst()) : String(stripped))
                    i += 1
                }
                blocks.append(.blockquote(id: nextId, text: quoteLines.joined(separator: "\n")))
                nextId += 1
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                blocks.append(.listItem(id: nextId, marker: "•", text: String(trimmed.dropFirst(2))))
                nextId += 1
                i += 1
                continue
            }

            if let ordered = parseOrderedListPrefix(trimmed) {
                blocks.append(.listItem(id: nextId, marker: ordered.marker, text: ordered.content))
                nextId += 1
                i += 1
                continue
            }

            var paraLines: [String] = [line]
            i += 1
            while i < lines.count {
                let nextTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                if nextTrimmed.isEmpty || startsBlockElement(nextTrimmed) {
                    break
                }
                paraLines.append(lines[i])
                i += 1
            }
            blocks.append(.paragraph(id: nextId, text: paraLines.joined(separator: "\n")))
            nextId += 1
        }

        return blocks
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        trimmed == "---" || trimmed == "***" || trimmed == "___"
    }

    private static func parseHeading(_ trimmed: String) -> (level: Int, text: String)? {
        if trimmed.hasPrefix("### ") {
            return (3, String(trimmed.dropFirst(4)))
        }
        if trimmed.hasPrefix("## ") {
            return (2, String(trimmed.dropFirst(3)))
        }
        if trimmed.hasPrefix("# ") {
            return (1, String(trimmed.dropFirst(2)))
        }
        return nil
    }

    private static func parseOrderedListPrefix(_ trimmed: String) -> (marker: String, content: String)? {
        guard let dotIndex = trimmed.firstIndex(of: "."),
              dotIndex > trimmed.startIndex,
              trimmed[..<dotIndex].allSatisfy({ $0.isASCII && $0.isNumber }) else {
            return nil
        }
        let afterDot = trimmed.index(after: dotIndex)
        guard afterDot < trimmed.endIndex, trimmed[afterDot] == " " else {
            return nil
        }
        let marker = String(trimmed[...dotIndex])
        let content = String(trimmed[trimmed.index(after: afterDot)...])
        return (marker, content)
    }

    private static func startsBlockElement(_ trimmed: String) -> Bool {
        trimmed.hasPrefix("```")
            || isHorizontalRule(trimmed)
            || parseHeading(trimmed) != nil
            || trimmed.hasPrefix(">")
            || trimmed.hasPrefix("- ")
            || trimmed.hasPrefix("* ")
            || parseOrderedListPrefix(trimmed) != nil
    }
}
