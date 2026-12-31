import Foundation

public enum AttachmentCategory: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case all = "all"
    case pdfInvoice = "pdf_invoice"
    case images = "images"
    case documents = "documents"
    case archives = "archives"
    case other = "other"

    public var id: String { rawValue }

    /// Primary filter pills shown in the Attachments Hub header.
    public static let filterCases: [AttachmentCategory] = [
        .all, .pdfInvoice, .images, .documents, .archives
    ]

    /// Value sent to the `attachments.list` RPC (`nil` when `.all`).
    public var rpcCategoryFilter: String? {
        self == .all ? nil : rawValue
    }

    public var systemImage: String {
        switch self {
        case .all: "paperclip"
        case .pdfInvoice: "doc.richtext"
        case .images: "photo"
        case .documents: "doc.text"
        case .archives: "archivebox"
        case .other: "paperclip"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("attachments.category.\(rawValue)", localeCode: localeCode)
    }
}

public struct IndexedAttachmentItem: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String { "\(messageId)::\(partId)" }

    public var messageId: String
    public var accountId: String
    public var partId: String
    public var filename: String
    public var contentType: String
    public var sizeBytes: UInt64
    public var category: AttachmentCategory
    public var isInline: Bool
    public var senderName: String
    public var senderAddr: String
    public var subject: String
    public var messageDateTs: Int64

    enum CodingKeys: String, CodingKey {
        case filename, category, subject
        case messageId = "message_id"
        case accountId = "account_id"
        case partId = "part_id"
        case contentType = "content_type"
        case sizeBytes = "size_bytes"
        case isInline = "is_inline"
        case senderName = "sender_name"
        case senderAddr = "sender_addr"
        case messageDateTs = "message_date_ts"
    }

    public init(
        messageId: String,
        accountId: String,
        partId: String,
        filename: String,
        contentType: String,
        sizeBytes: UInt64,
        category: AttachmentCategory,
        isInline: Bool = false,
        senderName: String,
        senderAddr: String,
        subject: String,
        messageDateTs: Int64
    ) {
        self.messageId = messageId
        self.accountId = accountId
        self.partId = partId
        self.filename = filename
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.category = category
        self.isInline = isInline
        self.senderName = senderName
        self.senderAddr = senderAddr
        self.subject = subject
        self.messageDateTs = messageDateTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.messageId = try c.decode(String.self, forKey: .messageId)
        self.accountId = try c.decode(String.self, forKey: .accountId)
        self.partId = try c.decode(String.self, forKey: .partId)
        self.filename = try c.decode(String.self, forKey: .filename)
        self.contentType = try c.decode(String.self, forKey: .contentType)
        self.sizeBytes = try c.decode(UInt64.self, forKey: .sizeBytes)
        let rawCategory = try c.decodeIfPresent(String.self, forKey: .category) ?? "other"
        self.category = AttachmentCategory(rawValue: rawCategory) ?? .other
        self.isInline = try c.decodeIfPresent(Bool.self, forKey: .isInline) ?? false
        self.senderName = try c.decodeIfPresent(String.self, forKey: .senderName) ?? ""
        self.senderAddr = try c.decodeIfPresent(String.self, forKey: .senderAddr) ?? ""
        self.subject = try c.decodeIfPresent(String.self, forKey: .subject) ?? ""
        self.messageDateTs = try c.decode(Int64.self, forKey: .messageDateTs)
    }

    public var displaySender: String {
        let trimmed = senderName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? senderAddr : trimmed
    }

    public var messageDate: Date {
        Date(timeIntervalSince1970: TimeInterval(messageDateTs))
    }

    public func formattedSize(locale: Locale) -> String {
        AttachmentSizeFormatter.format(bytes: sizeBytes, locale: locale)
    }

    public func formattedSize(localeCode: String) -> String {
        AttachmentSizeFormatter.format(bytes: sizeBytes, localeCode: localeCode)
    }

    public var formattedSize: String {
        formattedSize(locale: .current)
    }

    public var iconSystemName: String {
        category.systemImage
    }
}

public enum AttachmentCachePathSanitizer {
    public static let maxFilenameUTF8Bytes: Int = 200

    /// Produces a single safe filename component free of path separators, traversal sequences,
    /// leading dotfiles, colons, ASCII control scalars, or overlong UTF-8 byte counts.
    public static func safeFilename(_ rawFilename: String, fallbackPartId: String) -> String {
        let normalized = rawFilename
            .replacingOccurrences(of: "\\", with: "/")
            .replacingOccurrences(of: "\0", with: "")
        let lastComponent = (normalized as NSString).lastPathComponent
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let sanitizedScalars = lastComponent.unicodeScalars.map { scalar -> UnicodeScalar in
            if scalar == ":" || scalar.value <= 0x1F || scalar.value == 0x7F {
                return "_"
            }
            return scalar
        }
        var cleaned = String(String.UnicodeScalarView(sanitizedScalars))
        while let first = cleaned.first, first == "." || first.isWhitespace {
            cleaned.removeFirst()
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned.isEmpty || cleaned == "." || cleaned == ".." || cleaned.contains("/") {
            let safePart = safeDirectorySegment(fallbackPartId)
            return "attachment-\(safePart)"
        }

        return truncatePreservingExtension(cleaned, maxBytes: maxFilenameUTF8Bytes)
    }

    /// Produces a deterministic, collision-resistant single directory segment for a `(messageId, partId)` pair.
    public static func safeDirectorySegment(messageId: String, partId: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let combined = "\(messageId)_\(partId)"
        let mapped = combined.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let collapsed = String(mapped).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        let prefixBase: String
        if collapsed.isEmpty || collapsed == "." || collapsed == ".." {
            prefixBase = "item"
        } else {
            prefixBase = String(collapsed.prefix(48))
        }
        let digestHex = fnv1a64Hex("\(messageId)\0\(partId)")
        return "\(prefixBase)-\(digestHex)"
    }

    /// Produces a safe single directory segment for simple identifiers (e.g. fallback part IDs).
    public static func safeDirectorySegment(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let mapped = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let collapsed = String(mapped).trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        if collapsed.isEmpty || collapsed == "." || collapsed == ".." {
            return "item"
        }
        return String(collapsed.prefix(80))
    }

    private static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }

    private static func truncatePreservingExtension(_ filename: String, maxBytes: Int) -> String {
        guard filename.utf8.count > maxBytes else { return filename }

        let safeExtCharset = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        var stem = filename[...]
        var extWithDot = ""

        if let dotIdx = filename.lastIndex(of: "."), dotIdx > filename.startIndex {
            let candidateExt = filename[filename.index(after: dotIdx)...]
            if !candidateExt.isEmpty,
               candidateExt.utf8.count <= 24,
               candidateExt.unicodeScalars.allSatisfy({ safeExtCharset.contains($0) }) {
                stem = filename[..<dotIdx]
                extWithDot = ".\(candidateExt)"
            }
        }

        let maxStemBytes = max(1, maxBytes - extWithDot.utf8.count)
        var truncatedStem = ""
        var usedBytes = 0
        for ch in stem {
            let chBytes = ch.utf8.count
            if usedBytes + chBytes > maxStemBytes {
                break
            }
            truncatedStem.append(ch)
            usedBytes += chBytes
        }
        truncatedStem = truncatedStem.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        if truncatedStem.isEmpty {
            truncatedStem = "file"
        }
        return truncatedStem + extWithDot
    }
}

public enum MessageNavigationDestination: Hashable, Sendable {
    case smart(SmartFolder)
    case folder(accountId: String, path: String, displayName: String)
}

public enum MessageSidebarRouter {
    /// Resolves the sidebar destination that will reliably display `summary` (handling drafts,
    /// snoozed messages, archive/sent smart folders, and custom IMAP folders).
    public static func destination(
        for summary: MessageSummary?,
        folders: [FolderInfo]
    ) -> MessageNavigationDestination {
        guard let summary else {
            return .smart(.unifiedInbox)
        }
        let folderLower = summary.folderPath.lowercased()
        let folderMeta = folders.first(where: {
            $0.accountId == summary.accountId && $0.path == summary.folderPath
        })

        if summary.isDraft || folderMeta?.specialUse == .drafts || folderLower.contains("draft") || summary.folderPath.contains("草稿") {
            return .smart(.drafts)
        } else if summary.snoozeUntilTs != nil {
            return .smart(.snoozed)
        } else if folderMeta?.specialUse == .archive || folderMeta?.specialUse == .all
            || folderLower.contains("archive") || folderLower.contains("all mail")
            || summary.folderPath.contains("归档")
        {
            return .smart(.archive)
        } else if folderMeta?.specialUse == .sent || folderLower.contains("sent") || summary.folderPath.contains("已发送") {
            return .smart(.sent)
        } else if folderLower != "inbox" && folderMeta?.specialUse != .inbox {
            return .folder(
                accountId: summary.accountId,
                path: summary.folderPath,
                displayName: folderMeta?.displayName ?? summary.folderPath
            )
        } else {
            return .smart(.unifiedInbox)
        }
    }
}
