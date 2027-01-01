import Foundation
import PlumeModels

/// Source selection scope for compiling a Markdown Knowledge Vault.
public enum VaultExportScope: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case providedSelection = "provided_selection"
    case currentList = "current_list"
    case unreadOnly = "unread_only"
    case starredOnly = "starred_only"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .providedSelection: "checkmark.circle"
        case .currentList: "tray.full"
        case .unreadOnly: "envelope.badge"
        case .starredOnly: "star.fill"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        KnowledgeVaultL10n.string("vault.scope.\(rawValue)", localeCode: localeCode)
    }
}

/// Strategy for grouping exported emails into Markdown note files.
public enum VaultGroupingMode: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case perThread = "per_thread"
    case perMessage = "per_message"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .perThread: "bubble.left.and.bubble.right"
        case .perMessage: "doc.text"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        KnowledgeVaultL10n.string("vault.grouping.\(rawValue)", localeCode: localeCode)
    }
}

/// Formatting style for sender and note cross-references.
public enum VaultLinkStyle: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case obsidianWikilink = "obsidian_wikilink"
    case plainText = "plain_text"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        KnowledgeVaultL10n.string("vault.link_style.\(rawValue)", localeCode: localeCode)
    }
}

/// Filename ordering convention for generated `.md` notes.
public enum VaultFilenamePattern: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case dateAndSubject = "date_and_subject"
    case subjectFirst = "subject_first"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        KnowledgeVaultL10n.string("vault.filename.\(rawValue)", localeCode: localeCode)
    }
}

/// Configuration driving `KnowledgeVaultEngine.compile(...)`.
public struct KnowledgeVaultOptions: Codable, Sendable, Equatable, Hashable {
    public var scope: VaultExportScope
    public var groupingMode: VaultGroupingMode
    public var linkStyle: VaultLinkStyle
    public var filenamePattern: VaultFilenamePattern
    public var includeFrontmatter: Bool
    public var stripQuotedReplies: Bool
    public var includeAttachmentsTable: Bool
    public var includeDeepLink: Bool
    public var generateIndexMOC: Bool
    public var redactSensitiveData: Bool

    public init(
        scope: VaultExportScope = .currentList,
        groupingMode: VaultGroupingMode = .perThread,
        linkStyle: VaultLinkStyle = .obsidianWikilink,
        filenamePattern: VaultFilenamePattern = .dateAndSubject,
        includeFrontmatter: Bool = true,
        stripQuotedReplies: Bool = true,
        includeAttachmentsTable: Bool = true,
        includeDeepLink: Bool = true,
        generateIndexMOC: Bool = true,
        redactSensitiveData: Bool = false
    ) {
        self.scope = scope
        self.groupingMode = groupingMode
        self.linkStyle = linkStyle
        self.filenamePattern = filenamePattern
        self.includeFrontmatter = includeFrontmatter
        self.stripQuotedReplies = stripQuotedReplies
        self.includeAttachmentsTable = includeAttachmentsTable
        self.includeDeepLink = includeDeepLink
        self.generateIndexMOC = generateIndexMOC
        self.redactSensitiveData = redactSensitiveData
    }
}

/// A compiled Markdown note (or `index.md` Map of Content) ready for preview and disk write.
public struct KnowledgeVaultNote: Identifiable, Sendable, Equatable, Hashable {
    public var id: String { relativePath }
    public let relativePath: String
    public let title: String
    public let threadId: String
    public let messageIds: [String]
    public let senders: [String]
    public let labels: [String]
    public let dateStartTs: Int64
    public let dateEndTs: Int64
    public let markdownContent: String

    public init(
        relativePath: String,
        title: String,
        threadId: String,
        messageIds: [String],
        senders: [String],
        labels: [String],
        dateStartTs: Int64,
        dateEndTs: Int64,
        markdownContent: String
    ) {
        self.relativePath = relativePath
        self.title = title
        self.threadId = threadId
        self.messageIds = messageIds
        self.senders = senders
        self.labels = labels
        self.dateStartTs = dateStartTs
        self.dateEndTs = dateEndTs
        self.markdownContent = markdownContent
    }

    public var byteCount: Int {
        markdownContent.utf8.count
    }
}

/// Complete compiled output of a vault export run.
public struct KnowledgeVaultPlan: Sendable, Equatable {
    public let notes: [KnowledgeVaultNote]
    public let indexNote: KnowledgeVaultNote?
    public let totalMessages: Int
    public let totalBytes: Int
    public let warnings: [String]

    public init(
        notes: [KnowledgeVaultNote],
        indexNote: KnowledgeVaultNote?,
        totalMessages: Int,
        totalBytes: Int,
        warnings: [String]
    ) {
        self.notes = notes
        self.indexNote = indexNote
        self.totalMessages = totalMessages
        self.totalBytes = totalBytes
        self.warnings = warnings
    }

    /// All Markdown files ordered for preview (`index.md` first when present, followed by notes).
    public var allFiles: [KnowledgeVaultNote] {
        if let indexNote {
            return [indexNote] + notes
        }
        return notes
    }

    public var isEmpty: Bool {
        notes.isEmpty && indexNote == nil
    }

    public static let empty = KnowledgeVaultPlan(
        notes: [],
        indexNote: nil,
        totalMessages: 0,
        totalBytes: 0,
        warnings: []
    )
}

/// Summary returned after safely writing a `KnowledgeVaultPlan` to disk.
public struct KnowledgeVaultWriteResult: Sendable, Equatable {
    public let filesWritten: Int
    public let totalBytes: Int
    public let rootDirectoryURL: URL
    public let indexFileURL: URL?

    public init(
        filesWritten: Int,
        totalBytes: Int,
        rootDirectoryURL: URL,
        indexFileURL: URL?
    ) {
        self.filesWritten = filesWritten
        self.totalBytes = totalBytes
        self.rootDirectoryURL = rootDirectoryURL
        self.indexFileURL = indexFileURL
    }
}

/// Errors thrown during vault validation or safe directory export.
public enum KnowledgeVaultError: Error, LocalizedError, Equatable, Sendable {
    case emptyPlan
    case invalidDestinationDirectory
    case unsafeRelativePath(String)
    case writeFailed(String)

    public var errorDescription: String? {
        switch self {
        case .emptyPlan:
            "No notes to export."
        case .invalidDestinationDirectory:
            "Destination must be a valid local directory."
        case .unsafeRelativePath(let path):
            "Blocked unsafe relative path: \(path)"
        case .writeFailed(let detail):
            "Failed to write vault file: \(detail)"
        }
    }
}

// MARK: - Demo Dataset & Content Normalization Helpers

extension KnowledgeVaultEngine {
    /// Rich bilingual demo messages used when previewing in `--demo` mode or when no messages are loaded.
    public static func demoDetails(localeCode: String = "en", now: Date = Date()) -> [MessageDetail] {
        let isZh = KnowledgeVaultL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let baseTs = Int64(now.timeIntervalSince1970) - 3600

        let m1 = MessageDetail(
            summary: MessageSummary(
                id: "demo-vault-1",
                accountId: "demo-work",
                folderPath: "INBOX",
                uid: 101,
                threadId: "thread-vault-roadmap",
                subject: isZh ? "Q1 架构评审：知识库双链与脱敏方案" : "Q1 Architecture Review: Vault Links & Redaction",
                from: EmailAddress(name: "Alice Chen", address: "alice@studio.example.com"),
                to: [EmailAddress(name: "Jiabin", address: "jiabin@plume.local")],
                dateTs: baseTs - 7200,
                snippet: isZh ? "请确认 Obsidian YAML 属性与隐私脱敏规则。" : "Please confirm the Obsidian YAML properties and redaction rules.",
                isRead: false,
                isStarred: true,
                isDraft: false,
                hasAttachments: true,
                needsReply: true,
                category: .primary,
                labels: [MailLabel(id: "lbl-arch", name: isZh ? "架构设计" : "Architecture", color: "indigo")]
            ),
            cc: [EmailAddress(name: "Bob Lin", address: "bob@studio.example.com")],
            textBody: isZh
                ? "你好，\n\n我们完成了本地 Markdown 编译器的初版：\n1. 自动生成 YAML Frontmatter 与 `[[发件人]]` 双链；\n2. 支持导出前自动脱敏测试密钥 sk-proj-DemoSecretKey1234567890 与手机号 13800138000。\n\n请在周四前给出评审意见。\n\n在 2026年12月27日 10:00，Bob Lin <bob@studio.example.com> 写道：\n> 建议把附件清单也写入笔记末尾。"
                : "Hi team,\n\nWe finished the local Markdown vault compiler draft:\n1. Generates Obsidian YAML frontmatter and `[[Sender]]` wikilinks.\n2. Optional redaction masks test keys like sk-proj-DemoSecretKey1234567890 and phone +1 415-555-0199.\n\nPlease share feedback before Thursday.\n\nOn Sun, Dec 27, 2026 at 10:00 AM Bob Lin <bob@studio.example.com> wrote:\n> Let's also include an attachments metadata table at the bottom.",
            attachments: [
                AttachmentMeta(
                    partId: "att-1",
                    filename: "vault-schema-v2.pdf",
                    contentType: "application/pdf",
                    sizeBytes: 248_320,
                    contentId: nil,
                    isInline: false
                )
            ]
        )

        let m2 = MessageDetail(
            summary: MessageSummary(
                id: "demo-vault-2",
                accountId: "demo-work",
                folderPath: "INBOX",
                uid: 102,
                threadId: "thread-vault-roadmap",
                subject: isZh ? "Re: Q1 架构评审：知识库双链与脱敏方案" : "Re: Q1 Architecture Review: Vault Links & Redaction",
                from: EmailAddress(name: "Bob Lin", address: "bob@studio.example.com"),
                to: [EmailAddress(name: "Alice Chen", address: "alice@studio.example.com")],
                dateTs: baseTs - 3600,
                snippet: isZh ? "赞成按 Thread 合并，HTML 回退已验证。" : "Agreed on per-thread grouping; HTML fallback looks clean.",
                isRead: true,
                isStarred: true,
                isDraft: false,
                hasAttachments: false,
                needsReply: false,
                category: .primary,
                labels: [MailLabel(id: "lbl-arch", name: isZh ? "架构设计" : "Architecture", color: "indigo")]
            ),
            cc: [],
            textBody: isZh
                ? "赞成按会话时间线合并成单篇笔记，这样阅读研究脉络最连贯。"
                : "Agreed on merging replies chronologically per thread—it keeps research context intact."
        )

        let m3 = MessageDetail(
            summary: MessageSummary(
                id: "demo-vault-3",
                accountId: "demo-personal",
                folderPath: "INBOX",
                uid: 103,
                threadId: "thread-vault-html",
                subject: isZh ? "设计周报 #14：原生 macOS 排版细节" : "Design Weekly #14: Native macOS Typography",
                from: EmailAddress(name: "Clara Wu", address: "clara@atelier.design"),
                to: [EmailAddress(name: "Jiabin", address: "jiabin@plume.local")],
                dateTs: baseTs,
                snippet: isZh ? "本周要点：等宽预览、高对比度边框与无障碍支持。" : "Highlights: monospaced previews, crisp hairlines, and accessibility.",
                isRead: false,
                isStarred: false,
                isDraft: false,
                hasAttachments: false,
                needsReply: false,
                category: .newsletters,
                labels: [MailLabel(id: "lbl-design", name: isZh ? "设计灵感" : "Design", color: "teal")]
            ),
            cc: [],
            textBody: "",
            sanitizedHtml: isZh
                ? "<h2>本周设计精选</h2><p>探索<strong>原生双栏工作台</strong>与 <a href=\"https://obsidian.md\">Obsidian</a> 知识沉淀流程。</p><ul><li>零第三方依赖</li><li>完整支持深浅色模式</li></ul><script>alert('blocked')</script>"
                : "<h2>Weekly Design Picks</h2><p>Exploring <strong>native dual-pane studios</strong> and <a href=\"https://obsidian.md\">Obsidian</a> workflows.</p><ul><li>Zero third-party dependencies</li><li>Full light &amp; dark mode parity</li></ul><script>alert('blocked')</script>"
        )

        return [m1, m2, m3]
    }

    /// Converts email HTML into readable Markdown when plain text is absent.
    public static func htmlToMarkdown(_ html: String) -> String {
        guard !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return ""
        }
        var text = html
        for pattern in [
            #"(?is)<\s*script\b[^>]*>.*?<\s*/\s*script\s*>"#,
            #"(?is)<\s*style\b[^>]*>.*?<\s*/\s*style\s*>"#,
            #"(?is)<\s*head\b[^>]*>.*?<\s*/\s*head\s*>"#,
            #"(?is)<!--.*?-->"#,
        ] {
            text = replacingRegex(pattern, in: text, with: "")
        }

        text = replacingRegex(#"(?is)<\s*pre\b[^>]*>(.*?)<\s*/\s*pre\s*>"#, in: text) { groups in
            let inner = stripRemainingTags(groups[1])
            return "\n\n```\n\(inner.trimmingCharacters(in: .newlines))\n```\n\n"
        }
        text = replacingRegex(#"(?is)<\s*code\b[^>]*>(.*?)<\s*/\s*code\s*>"#, in: text) { groups in
            let inner = stripRemainingTags(groups[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            return inner.isEmpty ? "" : "`\(inner)`"
        }
        text = replacingRegex(#"(?is)<\s*h([1-6])\b[^>]*>(.*?)<\s*/\s*h\1\s*>"#, in: text) { groups in
            let level = Int(groups[1]) ?? 2
            let hashes = String(repeating: "#", count: max(1, min(6, level)))
            let inner = collapseInlineSpaces(decodeHtmlEntities(stripRemainingTags(groups[2])))
            return inner.isEmpty ? "\n" : "\n\n\(hashes) \(inner)\n\n"
        }
        text = replacingRegex(
            #"(?is)<\s*a\b[^>]*\bhref\s*=\s*(?:"([^"]*)"|'([^']*)')[^>]*>(.*?)<\s*/\s*a\s*>"#,
            in: text
        ) { groups in
            let rawHref = decodeHtmlEntities(groups[1].isEmpty ? groups[2] : groups[1])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let label = collapseInlineSpaces(decodeHtmlEntities(stripRemainingTags(groups[3])))
            let lowerHref = rawHref.lowercased()
            if rawHref.isEmpty || lowerHref.hasPrefix("javascript:") || lowerHref.hasPrefix("data:") {
                return label
            }
            return "[\(label.isEmpty ? rawHref : label)](\(rawHref))"
        }
        text = replacingRegex(#"(?is)<\s*(?:strong|b)\b[^>]*>(.*?)<\s*/\s*(?:strong|b)\s*>"#, in: text) { groups in
            let inner = collapseInlineSpaces(stripRemainingTags(groups[1]))
            return inner.isEmpty ? "" : "**\(inner)**"
        }
        text = replacingRegex(#"(?is)<\s*(?:em|i)\b[^>]*>(.*?)<\s*/\s*(?:em|i)\s*>"#, in: text) { groups in
            let inner = collapseInlineSpaces(stripRemainingTags(groups[1]))
            return inner.isEmpty ? "" : "*\(inner)*"
        }
        text = replacingRegex(#"(?is)<\s*li\b[^>]*>"#, in: text, with: "\n- ")
        text = replacingRegex(#"(?is)<\s*br\s*/?\s*>"#, in: text, with: "\n")
        text = replacingRegex(#"(?is)<\s*/\s*(?:p|div|tr|blockquote|ul|ol|section|article)\s*>"#, in: text, with: "\n\n")
        text = replacingRegex(#"(?is)<\s*t[dh]\b[^>]*>"#, in: text, with: " ")
        text = replacingRegex(#"(?is)<\s*hr\b[^>]*/?\s*>"#, in: text, with: "\n\n---\n\n")

        return normalizeParagraphSpacing(decodeHtmlEntities(stripRemainingTags(text)))
    }

    /// Removes English/Chinese quoted reply tails and `>` quote lines while keeping primary content.
    public static func stripQuotedReplies(from rawText: String) -> String {
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        var keptLines: [String] = []
        keptLines.reserveCapacity(lines.count)

        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let nextTrimmed = index + 1 < lines.count ? lines[index + 1].trimmingCharacters(in: .whitespaces) : nil
            if isReplySeparatorLine(trimmed, nextLine: nextTrimmed) {
                break
            }
            if trimmed.hasPrefix(">") {
                continue
            }
            keptLines.append(line)
        }
        return normalizeParagraphSpacing(keptLines.joined(separator: "\n"))
    }

    static func normalizeParagraphSpacing(_ text: String) -> String {
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
            .map { $0.replacingOccurrences(of: #"[ \t]+$"#, with: "", options: .regularExpression) }

        var collapsed: [String] = []
        var blankRun = 0
        for line in lines {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                blankRun += 1
                if blankRun <= 1 { collapsed.append("") }
            } else {
                blankRun = 0
                collapsed.append(line)
            }
        }
        return collapsed.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func isReplySeparatorLine(_ trimmed: String, nextLine: String?) -> Bool {
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        if (lower.hasPrefix("on ") && lower.hasSuffix("wrote:"))
            || (trimmed.hasPrefix("在 ") && (trimmed.hasSuffix("写道：") || trimmed.hasSuffix("写道:") || trimmed.hasSuffix("寫道：") || trimmed.hasSuffix("寫道:")))
        {
            return true
        }
        if let nextLine {
            let nextLower = nextLine.lowercased()
            if (lower.hasPrefix("on ") && nextLower == "wrote:")
                || (trimmed.hasPrefix("在 ") && ["写道：", "写道:", "寫道：", "寫道:"].contains(nextLine))
                || ((lower.hasPrefix("from:") || trimmed.hasPrefix("发件人:") || trimmed.hasPrefix("发件人："))
                    && (nextLower.hasPrefix("sent:") || nextLower.hasPrefix("date:") || nextLine.hasPrefix("发送时间:") || nextLine.hasPrefix("发送时间：")))
            {
                return true
            }
        }
        return lower.contains("-----original message-----")
            || lower.contains("--- original message ---")
            || lower.contains("---------- forwarded message ---------")
            || (trimmed.contains("原始邮件") && trimmed.contains("---"))
    }

    private static func stripRemainingTags(_ html: String) -> String {
        replacingRegex(#"<[^>]+>"#, in: html, with: "")
    }

    private static func collapseInlineSpaces(_ text: String) -> String {
        text.replacingOccurrences(of: #"[ \t\r\n]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeHtmlEntities(_ input: String) -> String {
        var result = input
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&mdash;", with: "—")
            .replacingOccurrences(of: "&ndash;", with: "–")
            .replacingOccurrences(of: "&hellip;", with: "…")

        result = replacingRegex(#"&#(\d+);"#, in: result) { groups in
            guard let code = UInt32(groups[1]), let scalar = UnicodeScalar(code) else { return groups[0] }
            return String(scalar)
        }
        result = replacingRegex(#"&#[xX]([0-9A-Fa-f]+);"#, in: result) { groups in
            guard let code = UInt32(groups[1], radix: 16), let scalar = UnicodeScalar(code) else { return groups[0] }
            return String(scalar)
        }
        return result.replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func replacingRegex(_ pattern: String, in input: String, with template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        return regex.stringByReplacingMatches(in: input, range: NSRange(location: 0, length: (input as NSString).length), withTemplate: template)
    }

    private static func replacingRegex(_ pattern: String, in input: String, transform: ([String]) -> String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let nsInput = input as NSString
        let matches = regex.matches(in: input, range: NSRange(location: 0, length: nsInput.length))
        guard !matches.isEmpty else { return input }
        let mutable = NSMutableString(string: input)
        for match in matches.reversed() {
            let groups = (0..<match.numberOfRanges).map { idx -> String in
                let r = match.range(at: idx)
                return r.location != NSNotFound ? nsInput.substring(with: r) : ""
            }
            mutable.replaceCharacters(in: match.range, with: transform(groups))
        }
        return mutable as String
    }

    static func cleanSenderDisplayName(_ address: EmailAddress, localeCode: String = "en") -> String {
        let trimmedName = address.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let raw = trimmedName.isEmpty ? address.address.trimmingCharacters(in: .whitespacesAndNewlines) : trimmedName
        return raw.isEmpty ? KnowledgeVaultL10n.string("vault.md.unknown_sender", localeCode: localeCode) : raw
    }

    static func sanitizeWikilinkTarget(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "[", with: "(")
            .replacingOccurrences(of: "]", with: ")")
            .replacingOccurrences(of: "|", with: "-")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func sanitizeObsidianTag(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        var out = ""
        var previousWasDash = false
        for scalar in trimmed.unicodeScalars {
            if CharacterSet.whitespacesAndNewlines.contains(scalar)
                || scalar == "#"
                || scalar == "/"
                || scalar == "\\"
                || scalar == ","
                || scalar == ";"
            {
                if !out.isEmpty && !previousWasDash {
                    out.append("-")
                    previousWasDash = true
                }
            } else if !CharacterSet.controlCharacters.contains(scalar) {
                out.unicodeScalars.append(scalar)
                previousWasDash = false
            }
        }
        while out.hasSuffix("-") {
            out.removeLast()
        }
        return out.lowercased()
    }

    static func safeSlug(_ raw: String, maxLength: Int) -> String {
        let forbidden = CharacterSet(charactersIn: "/\\:*?\"<>|.\r\n\t")
        var pieces: [String] = []
        var current = ""

        for scalar in raw.unicodeScalars {
            if CharacterSet.controlCharacters.contains(scalar)
                || forbidden.contains(scalar)
                || CharacterSet.whitespacesAndNewlines.contains(scalar)
            {
                if !current.isEmpty {
                    pieces.append(current)
                    current = ""
                }
            } else {
                current.unicodeScalars.append(scalar)
            }
        }
        if !current.isEmpty {
            pieces.append(current)
        }

        var slug = pieces.joined(separator: "-")
        while slug.contains("..") {
            slug = slug.replacingOccurrences(of: "..", with: "-")
        }
        while slug.contains("--") {
            slug = slug.replacingOccurrences(of: "--", with: "-")
        }
        slug = slug.trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        if slug.count > maxLength {
            slug = String(slug.prefix(maxLength)).trimmingCharacters(in: CharacterSet(charactersIn: "-."))
        }
        return slug.isEmpty ? "untitled-note" : slug
    }

    static func stableShortHash(_ seed: String) -> String {
        var hash: UInt64 = 0xCBF29CE484222325
        for byte in seed.utf8 {
            hash ^= UInt64(byte)
            hash &*= 0x100000001B3
        }
        let hex = String(hash, radix: 16, uppercase: false)
        let padded = String(repeating: "0", count: max(0, 6 - hex.count)) + hex
        return String(padded.suffix(6))
    }

    static func deduplicatedRelativePath(
        folder: String,
        filename: String,
        usedPaths: inout Set<String>
    ) -> String {
        let initial = "\(folder)/\(filename)"
        if usedPaths.insert(initial).inserted {
            return initial
        }
        let stem = filename.hasSuffix(".md") ? String(filename.dropLast(3)) : filename
        var counter = 2
        while true {
            let candidate = "\(folder)/\(stem)-\(counter).md"
            if usedPaths.insert(candidate).inserted {
                return candidate
            }
            counter += 1
        }
    }

    static func escapeMarkdownTableCell(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func formatISODateOnly(ts: Int64, calendar: Calendar) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 1970
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    static func formatISO8601Timestamp(ts: Int64) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.formatOptions = [.withInternetDateTime]
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    static func formatHumanTimestamp(ts: Int64, localeCode: String, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: localeCode)
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }
}
