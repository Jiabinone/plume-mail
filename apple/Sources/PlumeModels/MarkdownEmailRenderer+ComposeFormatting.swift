import Foundation

// MARK: - Compose Format Mode & Layout Preferences

public enum ComposeFormatMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case plain = "plain"
    case markdown = "markdown"

    public var id: String { rawValue }
}

public enum ComposePreviewLayout: String, Codable, Sendable, CaseIterable, Identifiable {
    case edit = "edit"
    case split = "split"
    case preview = "preview"

    public var id: String { rawValue }
}

public final class ComposeFormatPreferenceStore: @unchecked Sendable {
    public static let defaultModeKey = "plume.compose.formatMode"

    private let userDefaults: UserDefaults

    public init(userDefaults: UserDefaults = .standard) {
        self.userDefaults = userDefaults
    }

    public func loadDefaultMode() -> ComposeFormatMode {
        guard let raw = userDefaults.string(forKey: Self.defaultModeKey),
              let parsed = ComposeFormatMode(rawValue: raw) else {
            return .plain
        }
        return parsed
    }

    public func saveDefaultMode(_ mode: ComposeFormatMode) {
        userDefaults.set(mode.rawValue, forKey: Self.defaultModeKey)
    }

    public static func shouldPersistModeChange(
        isDemoMode: Bool,
        commandLineArguments: [String] = CommandLine.arguments
    ) -> Bool {
        !(isDemoMode || commandLineArguments.contains("--demo"))
    }
}

// MARK: - Formatting Actions & Pure Editing Helper

public enum MarkdownFormattingAction: String, Sendable, CaseIterable, Identifiable {
    case bold
    case italic
    case code
    case link
    case bulletList
    case quote
    case heading

    public var id: String { rawValue }

    public var sfSymbol: String {
        switch self {
        case .bold: return "bold"
        case .italic: return "italic"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .link: return "link"
        case .bulletList: return "list.bullet"
        case .quote: return "text.quote"
        case .heading: return "number"
        }
    }
}

public struct MarkdownEditResult: Sendable, Equatable {
    public let text: String
    public let selectedRange: NSRange?

    public init(text: String, selectedRange: NSRange? = nil) {
        self.text = text
        self.selectedRange = selectedRange
    }
}

public enum MarkdownFormattingHelper {
    public static func apply(_ action: MarkdownFormattingAction, to text: String) -> String {
        apply(action, to: text, selection: nil).text
    }

    public static func apply(
        _ action: MarkdownFormattingAction,
        to text: String,
        selection: NSRange?
    ) -> MarkdownEditResult {
        let nsText = text as NSString
        if let selection,
           selection.location != NSNotFound,
           selection.location >= 0,
           selection.length >= 0,
           selection.location <= nsText.length,
           selection.length <= nsText.length - selection.location {
            return applyWithValidSelection(action, to: text, nsText: nsText, selection: selection)
        }
        return applyAtEnd(action, to: text)
    }

    private static func applyAtEnd(_ action: MarkdownFormattingAction, to text: String) -> MarkdownEditResult {
        switch action {
        case .bold:
            return appendInline(placeholder: "bold", prefix: "**", suffix: "**", to: text)
        case .italic:
            return appendInline(placeholder: "italic", prefix: "*", suffix: "*", to: text)
        case .code:
            return appendInline(placeholder: "code", prefix: "`", suffix: "`", to: text)
        case .link:
            return appendInline(placeholder: "link text", prefix: "[", suffix: "](https://example.com)", to: text)
        case .bulletList:
            return appendBlock(starter: "- List item", blankLineBefore: false, to: text)
        case .quote:
            return appendBlock(starter: "> Quote", blankLineBefore: false, to: text)
        case .heading:
            return appendBlock(starter: "## Heading", blankLineBefore: true, to: text)
        }
    }

    private static func appendInline(
        placeholder: String,
        prefix: String,
        suffix: String,
        to text: String
    ) -> MarkdownEditResult {
        let snippet = "\(prefix)\(placeholder)\(suffix)"
        let separator: String
        if text.isEmpty || text.last?.isWhitespace == true || text.last?.isNewline == true {
            separator = ""
        } else {
            separator = " "
        }
        let updated = text + separator + snippet
        let startLoc = ((text + separator + prefix) as NSString).length
        let length = (placeholder as NSString).length
        return MarkdownEditResult(
            text: updated,
            selectedRange: NSRange(location: startLoc, length: length)
        )
    }

    private static func appendBlock(
        starter: String,
        blankLineBefore: Bool,
        to text: String
    ) -> MarkdownEditResult {
        let updated: String
        if text.isEmpty {
            updated = starter
        } else if blankLineBefore {
            if text.hasSuffix("\n\n") {
                updated = text + starter
            } else if text.hasSuffix("\n") {
                updated = text + "\n" + starter
            } else {
                updated = text + "\n\n" + starter
            }
        } else {
            if text.hasSuffix("\n") {
                updated = text + starter
            } else {
                updated = text + "\n" + starter
            }
        }
        let totalLen = (updated as NSString).length
        return MarkdownEditResult(
            text: updated,
            selectedRange: NSRange(location: totalLen, length: 0)
        )
    }

    private static func applyWithValidSelection(
        _ action: MarkdownFormattingAction,
        to text: String,
        nsText: NSString,
        selection: NSRange
    ) -> MarkdownEditResult {
        let selectedText = nsText.substring(with: selection)

        switch action {
        case .bold, .italic, .code, .link:
            let (prefix, suffix, fallback): (String, String, String) = switch action {
            case .bold: ("**", "**", "bold")
            case .italic: ("*", "*", "italic")
            case .code: ("`", "`", "code")
            case .link: ("[", "](https://example.com)", "link text")
            default: ("", "", "")
            }
            let inner = selectedText.isEmpty ? fallback : selectedText
            let replacement = "\(prefix)\(inner)\(suffix)"
            let updated = nsText.replacingCharacters(in: selection, with: replacement)
            let newSelStart = selection.location + (prefix as NSString).length
            let newSelLen = (inner as NSString).length
            return MarkdownEditResult(
                text: updated,
                selectedRange: NSRange(location: newSelStart, length: newSelLen)
            )

        case .bulletList, .quote, .heading:
            let linePrefix: String = switch action {
            case .bulletList: "- "
            case .quote: "> "
            case .heading: "## "
            default: ""
            }
            let lineRange = nsText.lineRange(for: selection)
            let blockText = nsText.substring(with: lineRange)
            if blockText.isEmpty {
                let placeholder = switch action {
                case .bulletList: "- List item"
                case .quote: "> Quote"
                case .heading: "## Heading"
                default: ""
                }
                let updated = nsText.replacingCharacters(in: lineRange, with: placeholder)
                let len = (updated as NSString).length
                return MarkdownEditResult(text: updated, selectedRange: NSRange(location: len, length: 0))
            }

            let lines = blockText.components(separatedBy: "\n")
            let transformedLines = lines.enumerated().map { idx, line -> String in
                // Preserve trailing empty element produced by trailing newline
                if idx == lines.count - 1 && line.isEmpty && lines.count > 1 {
                    return ""
                }
                if line.hasPrefix(linePrefix) {
                    return line
                }
                return linePrefix + line
            }
            let replacement = transformedLines.joined(separator: "\n")
            let updated = nsText.replacingCharacters(in: lineRange, with: replacement)
            let replacementLen = (replacement as NSString).length
            let newCursor = lineRange.location + (replacement.hasSuffix("\n") ? max(0, replacementLen - 1) : replacementLen)
            return MarkdownEditResult(
                text: updated,
                selectedRange: NSRange(location: newCursor, length: 0)
            )
        }
    }
}
