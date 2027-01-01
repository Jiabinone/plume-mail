import Foundation
import PlumeModels

/// User preferences controlling macOS CoreSpotlight indexing and privacy redaction.
public struct SpotlightIndexingPreferences: Codable, Equatable, Sendable {
    public static let defaultsKey = "plume.spotlight.preferences.v1"
    public static let minIndexedItems = 50
    public static let maxIndexedItemsLimit = 2000
    public static let defaultMaxIndexedItems = 500

    public var isEnabled: Bool
    public var privacySubjectAndSenderOnly: Bool
    public var maxIndexedItems: Int {
        didSet {
            maxIndexedItems = Self.clampMaxIndexedItems(maxIndexedItems)
        }
    }

    public init(
        isEnabled: Bool = true,
        privacySubjectAndSenderOnly: Bool = false,
        maxIndexedItems: Int = defaultMaxIndexedItems
    ) {
        self.isEnabled = isEnabled
        self.privacySubjectAndSenderOnly = privacySubjectAndSenderOnly
        self.maxIndexedItems = Self.clampMaxIndexedItems(maxIndexedItems)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
        let privacyOnly = try container.decodeIfPresent(Bool.self, forKey: .privacySubjectAndSenderOnly) ?? false
        let rawMax = try container.decodeIfPresent(Int.self, forKey: .maxIndexedItems) ?? Self.defaultMaxIndexedItems
        self.init(
            isEnabled: isEnabled,
            privacySubjectAndSenderOnly: privacyOnly,
            maxIndexedItems: rawMax
        )
    }

    public static func clampMaxIndexedItems(_ value: Int) -> Int {
        min(maxIndexedItemsLimit, max(minIndexedItems, value))
    }

    /// Loads persisted Spotlight preferences, returning clean defaults without reading
    /// `UserDefaults` when `--demo` mode is active.
    public static func load(
        from defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) -> SpotlightIndexingPreferences {
        guard !isDemoMode,
              let data = defaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(SpotlightIndexingPreferences.self, from: data) else {
            return SpotlightIndexingPreferences()
        }
        return decoded
    }

    /// Persists Spotlight preferences unless running in `--demo` mode.
    public static func save(
        _ preferences: SpotlightIndexingPreferences,
        to defaults: UserDefaults = .standard,
        isDemoMode: Bool = false
    ) {
        guard !isDemoMode, let data = try? JSONEncoder().encode(preferences) else { return }
        defaults.set(data, forKey: defaultsKey)
    }
}

/// Pure, CoreSpotlight-ready representation of an indexed message summary.
public struct SpotlightSearchableRecord: Equatable, Sendable {
    public static let uniqueIdentifierPrefix = "plume.message."
    public static let domainIdentifierPrefix = "plume.account."
    public static let maxSnippetLength = 200

    public let uniqueIdentifier: String
    public let domainIdentifier: String
    public let messageId: String
    public let title: String
    public let contentDescription: String
    public let keywords: [String]
    public let contentModificationDate: Date

    public init(
        uniqueIdentifier: String,
        domainIdentifier: String,
        messageId: String,
        title: String,
        contentDescription: String,
        keywords: [String],
        contentModificationDate: Date
    ) {
        self.uniqueIdentifier = uniqueIdentifier
        self.domainIdentifier = domainIdentifier
        self.messageId = messageId
        self.title = title
        self.contentDescription = contentDescription
        self.keywords = keywords
        self.contentModificationDate = contentModificationDate
    }

    public static func uniqueIdentifier(forMessageId messageId: String) -> String {
        "\(uniqueIdentifierPrefix)\(messageId)"
    }

    public static func domainIdentifier(forAccountId accountId: String) -> String {
        "\(domainIdentifierPrefix)\(accountId)"
    }

    /// Extracts the underlying message ID from a Spotlight `CSSearchableItemActivityIdentifier`.
    public static func parseMessageId(fromUniqueIdentifier identifier: String) -> String? {
        guard identifier.hasPrefix(uniqueIdentifierPrefix) else { return nil }
        let suffix = String(identifier.dropFirst(uniqueIdentifierPrefix.count))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !suffix.isEmpty else { return nil }
        let hasControl = suffix.unicodeScalars.contains { CharacterSet.controlCharacters.contains($0) }
        guard !hasControl else { return nil }
        return suffix
    }

    /// Maps a `MessageSummary` into a `SpotlightSearchableRecord`, applying privacy redaction
    /// and snippet truncation according to `preferences`.
    public static func from(
        summary: MessageSummary,
        preferences: SpotlightIndexingPreferences,
        localeCode: String
    ) -> SpotlightSearchableRecord {
        let trimmedSubject = normalizeWhitespace(summary.subject)
        let title = trimmedSubject.isEmpty
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : trimmedSubject

        let senderLine = formatSenderLine(summary.from)
        let contentDescription: String
        if preferences.privacySubjectAndSenderOnly {
            contentDescription = senderLine
        } else {
            let truncatedSnippet = truncateSnippet(summary.snippet, maxLength: maxSnippetLength)
            if truncatedSnippet.isEmpty {
                contentDescription = senderLine
            } else if senderLine.isEmpty {
                contentDescription = truncatedSnippet
            } else {
                contentDescription = "\(senderLine) — \(truncatedSnippet)"
            }
        }

        var rawKeywords: [String] = []
        if let name = summary.from.name {
            rawKeywords.append(name)
        }
        rawKeywords.append(summary.from.address)
        rawKeywords.append(contentsOf: summary.labels.map(\.name))
        rawKeywords.append("Plume Mail")

        var seen = Set<String>()
        var keywords: [String] = []
        for candidate in rawKeywords {
            let cleaned = normalizeWhitespace(candidate)
            guard !cleaned.isEmpty, seen.insert(cleaned).inserted else { continue }
            keywords.append(cleaned)
        }

        return SpotlightSearchableRecord(
            uniqueIdentifier: uniqueIdentifier(forMessageId: summary.id),
            domainIdentifier: domainIdentifier(forAccountId: summary.accountId),
            messageId: summary.id,
            title: title,
            contentDescription: contentDescription,
            keywords: keywords,
            contentModificationDate: summary.date
        )
    }

    /// Builds up to `preferences.maxIndexedItems` deduplicated Spotlight records ordered newest-first.
    public static func buildRecords(
        from messages: [MessageSummary],
        preferences: SpotlightIndexingPreferences,
        localeCode: String
    ) -> [SpotlightSearchableRecord] {
        let limit = SpotlightIndexingPreferences.clampMaxIndexedItems(preferences.maxIndexedItems)
        let sorted = messages.sorted { lhs, rhs in
            if lhs.dateTs != rhs.dateTs {
                return lhs.dateTs > rhs.dateTs
            }
            return lhs.id < rhs.id
        }

        var seenIds = Set<String>()
        var results: [SpotlightSearchableRecord] = []
        results.reserveCapacity(min(limit, sorted.count))

        for summary in sorted {
            guard seenIds.insert(summary.id).inserted else { continue }
            results.append(from(summary: summary, preferences: preferences, localeCode: localeCode))
            if results.count >= limit {
                break
            }
        }
        return results
    }

    private static func formatSenderLine(_ from: EmailAddress) -> String {
        let name = normalizeWhitespace(from.name ?? "")
        let address = normalizeWhitespace(from.address)
        if !name.isEmpty && !address.isEmpty && name.caseInsensitiveCompare(address) != .orderedSame {
            return "\(name) <\(address)>"
        }
        return !name.isEmpty ? name : address
    }

    private static func truncateSnippet(_ snippet: String, maxLength: Int) -> String {
        let normalized = normalizeWhitespace(snippet)
        guard normalized.count > maxLength else { return normalized }
        guard maxLength > 1 else { return String(normalized.prefix(maxLength)) }
        return String(normalized.prefix(maxLength - 1)) + "…"
    }

    private static func normalizeWhitespace(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
