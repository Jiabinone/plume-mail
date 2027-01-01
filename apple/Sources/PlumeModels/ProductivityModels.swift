import Foundation

// MARK: - Saved Smart Views

public struct SavedSearch: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var query: String
    public var icon: String
    public var color: String
    public var position: Int64
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    public static let presetIcons: [String] = [
        "bookmark.fill",
        "star.fill",
        "crown.fill",
        "doc.text.fill",
        "paperclip",
        "tag.fill",
        "bell.fill",
        "bolt.fill",
    ]

    public static let presetColors: [String] = [
        "indigo",
        "blue",
        "teal",
        "purple",
        "amber",
        "green",
    ]

    enum CodingKeys: String, CodingKey {
        case id, name, query, icon, color, position
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String = "",
        name: String,
        query: String,
        icon: String = "bookmark.fill",
        color: String = "indigo",
        position: Int64 = 0,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.query = query
        self.icon = icon.isEmpty ? "bookmark.fill" : icon
        self.color = color.isEmpty ? "indigo" : color
        self.position = position
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        self.name = try c.decode(String.self, forKey: .name)
        self.query = try c.decode(String.self, forKey: .query)
        let rawIcon = try c.decodeIfPresent(String.self, forKey: .icon)
        self.icon = (rawIcon?.isEmpty == false) ? rawIcon! : "bookmark.fill"
        let rawColor = try c.decodeIfPresent(String.self, forKey: .color)
        self.color = (rawColor?.isEmpty == false) ? rawColor! : "indigo"
        self.position = try c.decodeIfPresent(Int64.self, forKey: .position) ?? 0
        self.createdAtTs = try c.decodeIfPresent(Int64.self, forKey: .createdAtTs) ?? 0
        self.updatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtTs) ?? 0
    }
}

// MARK: - Quick Reply Templates

public struct ReplyTemplate: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var title: String
    public var shortcut: String
    public var body: String
    public var usageCount: UInt64
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    enum CodingKeys: String, CodingKey {
        case id, title, shortcut, body
        case usageCount = "usage_count"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String = "",
        title: String,
        shortcut: String = "",
        body: String,
        usageCount: UInt64 = 0,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.title = title
        self.shortcut = shortcut
        self.body = body
        self.usageCount = usageCount
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        self.title = try c.decode(String.self, forKey: .title)
        self.shortcut = try c.decodeIfPresent(String.self, forKey: .shortcut) ?? ""
        self.body = try c.decodeIfPresent(String.self, forKey: .body) ?? ""
        self.usageCount = try c.decodeIfPresent(UInt64.self, forKey: .usageCount) ?? 0
        self.createdAtTs = try c.decodeIfPresent(Int64.self, forKey: .createdAtTs) ?? 0
        self.updatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtTs) ?? 0
    }
}

// MARK: - Sender Dossier Profile

public struct SenderProfileColleague: Codable, Sendable, Equatable {
    public var email: String
    public var displayName: String?
    public var messageCount: UInt64

    enum CodingKeys: String, CodingKey {
        case email
        case displayName = "display_name"
        case messageCount = "message_count"
    }

    public init(
        email: String,
        displayName: String? = nil,
        messageCount: UInt64 = 1
    ) {
        self.email = email
        self.displayName = displayName
        self.messageCount = messageCount
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.email = try c.decode(String.self, forKey: .email)
        self.displayName = try c.decodeIfPresent(String.self, forKey: .displayName)
        self.messageCount = try c.decodeIfPresent(UInt64.self, forKey: .messageCount) ?? 0
    }
}

public struct SenderProfile: Codable, Sendable, Equatable {
    public var senderAddr: String
    public var senderName: String?
    public var totalMessages: UInt64
    public var unreadMessages: UInt64
    public var attachmentCount: UInt64
    public var firstSeenTs: Int64?
    public var lastSeenTs: Int64?
    public var isVip: Bool
    public var isTrustedRemote: Bool
    public var preference: SenderPreference?
    public var recentMessages: [MessageSummary]
    public var colleagues: [SenderProfileColleague]

    enum CodingKeys: String, CodingKey {
        case senderAddr = "sender_addr"
        case senderName = "sender_name"
        case totalMessages = "total_messages"
        case unreadMessages = "unread_messages"
        case attachmentCount = "attachment_count"
        case firstSeenTs = "first_seen_ts"
        case lastSeenTs = "last_seen_ts"
        case isVip = "is_vip"
        case isTrustedRemote = "is_trusted_remote"
        case preference
        case recentMessages = "recent_messages"
        case colleagues
    }

    public init(
        senderAddr: String,
        senderName: String? = nil,
        totalMessages: UInt64 = 0,
        unreadMessages: UInt64 = 0,
        attachmentCount: UInt64 = 0,
        firstSeenTs: Int64? = nil,
        lastSeenTs: Int64? = nil,
        isVip: Bool = false,
        isTrustedRemote: Bool = false,
        preference: SenderPreference? = nil,
        recentMessages: [MessageSummary] = [],
        colleagues: [SenderProfileColleague] = []
    ) {
        self.senderAddr = senderAddr
        self.senderName = senderName
        self.totalMessages = totalMessages
        self.unreadMessages = unreadMessages
        self.attachmentCount = attachmentCount
        self.firstSeenTs = firstSeenTs
        self.lastSeenTs = lastSeenTs
        self.isVip = isVip
        self.isTrustedRemote = isTrustedRemote
        self.preference = preference
        self.recentMessages = recentMessages
        self.colleagues = colleagues
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.senderAddr = try c.decode(String.self, forKey: .senderAddr)
        self.senderName = try c.decodeIfPresent(String.self, forKey: .senderName)
        self.totalMessages = try c.decodeIfPresent(UInt64.self, forKey: .totalMessages) ?? 0
        self.unreadMessages = try c.decodeIfPresent(UInt64.self, forKey: .unreadMessages) ?? 0
        self.attachmentCount = try c.decodeIfPresent(UInt64.self, forKey: .attachmentCount) ?? 0
        self.firstSeenTs = try c.decodeIfPresent(Int64.self, forKey: .firstSeenTs)
        self.lastSeenTs = try c.decodeIfPresent(Int64.self, forKey: .lastSeenTs)
        self.isVip = try c.decodeIfPresent(Bool.self, forKey: .isVip) ?? false
        self.isTrustedRemote = try c.decodeIfPresent(Bool.self, forKey: .isTrustedRemote) ?? false
        self.preference = try c.decodeIfPresent(SenderPreference.self, forKey: .preference)
        self.recentMessages = try c.decodeIfPresent([MessageSummary].self, forKey: .recentMessages) ?? []
        self.colleagues = try c.decodeIfPresent([SenderProfileColleague].self, forKey: .colleagues) ?? []
    }
}

// MARK: - Reply Template Renderer & Slash Expansion

public enum ReplyTemplateRenderer {
    public struct Context: Sendable, Equatable {
        public var senderName: String?
        public var senderEmail: String?
        public var subject: String?
        public var myName: String?
        public var date: Date

        public init(
            senderName: String? = nil,
            senderEmail: String? = nil,
            subject: String? = nil,
            myName: String? = nil,
            date: Date = Date()
        ) {
            self.senderName = senderName
            self.senderEmail = senderEmail
            self.subject = subject
            self.myName = myName
            self.date = date
        }
    }

    public static func render(body: String, context: Context) -> String {
        let trimmedEmail = context.senderEmail?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedName = context.senderName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let resolvedSenderName: String
        if !trimmedName.isEmpty {
            resolvedSenderName = trimmedName
        } else if let atIndex = trimmedEmail.firstIndex(of: "@") {
            resolvedSenderName = String(trimmedEmail[..<atIndex])
        } else {
            resolvedSenderName = trimmedEmail
        }

        let resolvedFirstName: String
        if !trimmedName.isEmpty {
            resolvedFirstName = trimmedName.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? trimmedName
        } else {
            resolvedFirstName = resolvedSenderName
        }

        let cleanedSubject = stripSubjectPrefixes(context.subject ?? "")
        let resolvedMyName = context.myName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        let formattedDate = PlumeDateFormatterPool.shared.string(
            from: context.date,
            dateFormat: "yyyy-MM-dd",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: .current
        )

        var output = body
        output = output.replacingOccurrences(of: "{{first_name}}", with: resolvedFirstName)
        output = output.replacingOccurrences(of: "{{name}}", with: resolvedSenderName)
        output = output.replacingOccurrences(of: "{{email}}", with: trimmedEmail)
        output = output.replacingOccurrences(of: "{{sender_name}}", with: resolvedSenderName)
        output = output.replacingOccurrences(of: "{{sender_email}}", with: trimmedEmail)
        output = output.replacingOccurrences(of: "{{subject}}", with: cleanedSubject)
        output = output.replacingOccurrences(of: "{{date}}", with: formattedDate)
        output = output.replacingOccurrences(of: "{{my_name}}", with: resolvedMyName)
        return output
    }

    public static func normalizeShortcut(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasPrefix("/") {
            trimmed.removeFirst()
        }
        let lowered = trimmed.lowercased()
        return String(lowered.filter { ch in
            ch.isLetter || ch.isNumber || ch == "_" || ch == "-"
        })
    }

    /// Locates the split index between the user's editable reply region and any trailing
    /// `-- \n` account signature or quoted reply/forward block (`On ... wrote:`, `---`, `>`).
    public static func editableSuffixStartIndex(in text: String) -> String.Index {
        let markers = [
            "\n-- \n",
            "\n--\n",
            "\n---------- Forwarded",
            "\n-------- Original Message",
            "\n--- Original",
            "\n\nOn ",
            "\n\n在 ",
            "\n> ",
        ]
        var earliest = text.endIndex
        for marker in markers {
            if let range = text.range(of: marker), range.lowerBound < earliest {
                earliest = range.lowerBound
            }
        }
        return earliest
    }

    /// Inserts rendered template text cleanly into the editable top region of a compose body
    /// (above any `-- ` signature or quoted reply block).
    public static func insertRendered(_ rendered: String, into body: String) -> String {
        let splitIdx = editableSuffixStartIndex(in: body)
        let prefixRaw = String(body[..<splitIdx])
        let suffix = String(body[splitIdx...])
        let trimmedPrefix = prefixRaw.trimmingCharacters(in: .whitespacesAndNewlines)

        if suffix.isEmpty {
            if trimmedPrefix.isEmpty {
                return rendered
            }
            let sep = prefixRaw.hasSuffix("\n") ? "\n" : "\n\n"
            return prefixRaw + sep + rendered
        }

        let normalizedSuffix = suffix.hasPrefix("\n\n") ? suffix : "\n\n" + suffix.drop(while: { $0 == "\n" })
        if trimmedPrefix.isEmpty {
            return rendered + normalizedSuffix
        }
        let cleanedPrefix = prefixRaw.replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression)
        return cleanedPrefix + "\n\n" + rendered + normalizedSuffix
    }

    public static func trailingSlashToken(in text: String) -> (token: String, range: Range<String.Index>)? {
        let editableEnd = editableSuffixStartIndex(in: text)
        var scanEnd = editableEnd
        // Allow trailing newlines inside the editable region (common when replying above a quote/signature),
        // while keeping trailing spaces on the same line terminating the token.
        while scanEnd > text.startIndex {
            let prev = text.index(before: scanEnd)
            if text[prev] == "\n" || text[prev] == "\r" {
                scanEnd = prev
            } else {
                break
            }
        }
        guard scanEnd > text.startIndex else { return nil }
        let editableSlice = text[..<scanEnd]
        guard let slashIdx = editableSlice.lastIndex(of: "/") else { return nil }
        if slashIdx != text.startIndex {
            let prev = text[text.index(before: slashIdx)]
            guard prev.isWhitespace else { return nil }
        }
        let afterSlash = text.index(after: slashIdx)
        let rawToken = String(text[afterSlash..<scanEnd])
        guard !rawToken.isEmpty else { return nil }
        guard !rawToken.contains(where: { $0.isWhitespace }) else { return nil }

        let normalized = normalizeShortcut(rawToken)
        guard !normalized.isEmpty, normalized == rawToken.lowercased() else { return nil }
        return (token: normalized, range: slashIdx..<scanEnd)
    }

    public static func expandTrailingSlash(
        in text: String,
        templates: [ReplyTemplate],
        context: Context
    ) -> (expanded: String, matchedTemplate: ReplyTemplate)? {
        guard let match = trailingSlashToken(in: text) else { return nil }
        guard let template = templates.first(where: { tpl in
            let norm = normalizeShortcut(tpl.shortcut)
            return !norm.isEmpty && norm == match.token
        }) else {
            return nil
        }
        let rendered = render(body: template.body, context: context)
        var expanded = text
        expanded.replaceSubrange(match.range, with: rendered)
        return (expanded: expanded, matchedTemplate: template)
    }

    private static func stripSubjectPrefixes(_ raw: String) -> String {
        var current = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["re:", "re：", "fwd:", "fwd：", "fw:", "fw：", "回复:", "回复：", "转发:", "转发："]
        var stripped = true
        while stripped {
            stripped = false
            let lower = current.lowercased()
            for prefix in prefixes {
                if lower.hasPrefix(prefix) {
                    current = String(current.dropFirst(prefix.count))
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    stripped = true
                    break
                }
            }
        }
        return current
    }
}

// MARK: - Interactive Thread Timeline Helper

public enum ThreadTimelineHelper {
    public static func orderedChronologically(_ messages: [MessageSummary]) -> [MessageSummary] {
        messages.sorted { lhs, rhs in
            if lhs.dateTs != rhs.dateTs {
                return lhs.dateTs < rhs.dateTs
            }
            return lhs.id < rhs.id
        }
    }

    public static func adjacentMessageId(
        in messages: [MessageSummary],
        currentId: String,
        delta: Int
    ) -> String? {
        let ordered = orderedChronologically(messages)
        guard let idx = ordered.firstIndex(where: { $0.id == currentId }) else { return nil }
        let target = idx + delta
        guard target >= 0, target < ordered.count else { return nil }
        return ordered[target].id
    }

    public static func positionLabel(
        in messages: [MessageSummary],
        currentId: String
    ) -> (current: Int, total: Int)? {
        let ordered = orderedChronologically(messages)
        guard let idx = ordered.firstIndex(where: { $0.id == currentId }) else { return nil }
        return (current: idx + 1, total: ordered.count)
    }
}
