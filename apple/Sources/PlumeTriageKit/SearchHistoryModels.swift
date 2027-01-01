import Foundation
import PlumeModels

// MARK: - Recent Search History

public struct RecentSearchEntry: Codable, Sendable, Identifiable, Equatable {
    public var id: String
    public var query: String
    public var lastUsedAtTs: Int64
    public var useCount: Int

    public init(
        id: String? = nil,
        query: String,
        lastUsedAtTs: Int64,
        useCount: Int = 1
    ) {
        let normalized = RecentSearchHistoryStore.normalizedQuery(query)
        self.id = id ?? normalized.lowercased()
        self.query = normalized
        self.lastUsedAtTs = lastUsedAtTs
        self.useCount = max(1, useCount)
    }
}

public enum RecentSearchHistoryStore {
    public static let maxEntries = 12
    public static let defaultStorageKey = "plume.search.recentHistory"

    public static func normalizedQuery(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func normalizedId(for raw: String) -> String {
        normalizedQuery(raw).lowercased()
    }

    /// Records `query` into `entries` using case-insensitive MRU deduplication and a 12-item cap.
    public static func record(
        _ query: String,
        into entries: [RecentSearchEntry],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [RecentSearchEntry] {
        let trimmed = normalizedQuery(query)
        guard !trimmed.isEmpty else {
            return Array(entries.prefix(maxEntries))
        }
        let key = trimmed.lowercased()
        let existingCount = entries.first(where: { $0.id == key })?.useCount ?? 0
        var updated = entries.filter { $0.id != key }
        let entry = RecentSearchEntry(
            id: key,
            query: trimmed,
            lastUsedAtTs: nowTs,
            useCount: existingCount + 1
        )
        updated.insert(entry, at: 0)
        return Array(updated.prefix(maxEntries))
    }

    /// Removes the entry matching `id` (case-insensitively) from `entries`.
    public static func remove(id: String, from entries: [RecentSearchEntry]) -> [RecentSearchEntry] {
        let normalizedTarget = normalizedId(for: id)
        return entries.filter { $0.id != id && $0.id != normalizedTarget }
    }

    public static func loadPersisted(userDefaults: UserDefaults = .standard) -> [RecentSearchEntry] {
        guard let data = userDefaults.data(forKey: defaultStorageKey),
              let decoded = try? JSONDecoder().decode([RecentSearchEntry].self, from: data) else {
            return []
        }
        return sanitize(decoded)
    }

    public static func savePersisted(_ entries: [RecentSearchEntry], userDefaults: UserDefaults = .standard) {
        let sanitized = sanitize(entries)
        guard let data = try? JSONEncoder().encode(sanitized) else { return }
        userDefaults.set(data, forKey: defaultStorageKey)
    }

    public static func demoSeedEntries(
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [RecentSearchEntry] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh {
            return [
                RecentSearchEntry(query: "has:attachment 发票", lastUsedAtTs: nowTs - 180, useCount: 4),
                RecentSearchEntry(query: "is:vip is:unread", lastUsedAtTs: nowTs - 900, useCount: 3),
                RecentSearchEntry(query: "from:github release", lastUsedAtTs: nowTs - 3600, useCount: 2),
            ]
        }
        return [
            RecentSearchEntry(query: "has:attachment invoice", lastUsedAtTs: nowTs - 180, useCount: 4),
            RecentSearchEntry(query: "is:vip is:unread", lastUsedAtTs: nowTs - 900, useCount: 3),
            RecentSearchEntry(query: "from:github release", lastUsedAtTs: nowTs - 3600, useCount: 2),
        ]
    }

    private static func sanitize(_ entries: [RecentSearchEntry]) -> [RecentSearchEntry] {
        var seen = Set<String>()
        var result: [RecentSearchEntry] = []
        for raw in entries {
            let trimmed = normalizedQuery(raw.query)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            guard seen.insert(key).inserted else { continue }
            result.append(RecentSearchEntry(
                id: key,
                query: trimmed,
                lastUsedAtTs: raw.lastUsedAtTs,
                useCount: raw.useCount
            ))
            if result.count >= maxEntries { break }
        }
        return result
    }
}

// MARK: - Quick Search Operator Presets

public enum QuickSearchOperatorPreset: String, CaseIterable, Identifiable, Sendable {
    case unread
    case vip
    case attachment
    case starred
    case pinned
    case muted
    case last7Days

    public var id: String { rawValue }

    public var token: String {
        switch self {
        case .unread: "is:unread"
        case .vip: "is:vip"
        case .attachment: "has:attachment"
        case .starred: "is:starred"
        case .pinned: "is:pinned"
        case .muted: "is:muted"
        case .last7Days: "after:7d"
        }
    }

    public var systemImage: String {
        switch self {
        case .unread: "envelope.badge"
        case .vip: "crown.fill"
        case .attachment: "paperclip"
        case .starred: "star.fill"
        case .pinned: "pin.fill"
        case .muted: "bell.slash.fill"
        case .last7Days: "calendar"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        let key: String = switch self {
        case .unread: "search_history.operators.unread"
        case .vip: "search_history.operators.vip"
        case .attachment: "search_history.operators.attachment"
        case .starred: "search_history.operators.starred"
        case .pinned: "search_history.operators.pinned"
        case .muted: "search_history.operators.muted"
        case .last7Days: "search_history.operators.last_7_days"
        }
        return SearchHistoryL10n.string(key, localeCode: localeCode)
    }

    /// Concrete search token inserted into live queries (resolves `after:7d` to `after:YYYY-MM-DD`
    /// so Search 2.0 chip parsing and Rust query filtering both treat it as a real date bound).
    public func resolvedToken(now: Date = Date()) -> String {
        switch self {
        case .last7Days:
            "after:\(SearchQueryParser.utcDateString(daysAgo: 7, from: now))"
        default:
            token
        }
    }

    public func isActive(in query: String, now: Date = Date()) -> Bool {
        if Self.isTokenActive(token, in: query) {
            return true
        }
        if self == .last7Days {
            return Self.isTokenActive(resolvedToken(now: now), in: query)
        }
        return false
    }

    public func toggling(in query: String, now: Date = Date()) -> String {
        if self == .last7Days && Self.isTokenActive(token, in: query) {
            return Self.togglingToken(token, in: query)
        }
        return Self.togglingToken(resolvedToken(now: now), in: query)
    }

    public static func isTokenActive(_ token: String, in query: String) -> Bool {
        let target = token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !target.isEmpty else { return false }
        return splitQueryTokens(query).contains { !$0.contains("\"") && $0.lowercased() == target }
    }

    /// Idempotently toggles `token` inside `query`, normalizing whitespace and preserving quoted phrases.
    public static func togglingToken(_ token: String, in query: String) -> String {
        let trimmedToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = splitQueryTokens(query)
        guard !trimmedToken.isEmpty else {
            return tokens.joined(separator: " ")
        }
        let target = trimmedToken.lowercased()
        let hasActive = tokens.contains { !$0.contains("\"") && $0.lowercased() == target }
        if hasActive {
            let remaining = tokens.filter { $0.contains("\"") || $0.lowercased() != target }
            return remaining.joined(separator: " ")
        }
        return (tokens + [trimmedToken]).joined(separator: " ")
    }

    private static func splitQueryTokens(_ query: String) -> [String] {
        var tokens: [String] = []
        var current = ""
        var inQuotes = false
        var prevWasEscape = false

        for ch in query {
            if prevWasEscape {
                current.append(ch)
                prevWasEscape = false
                continue
            }
            if ch == "\\" && inQuotes {
                current.append(ch)
                prevWasEscape = true
                continue
            }
            if ch == "\"" {
                inQuotes.toggle()
                current.append(ch)
                continue
            }
            if ch.isWhitespace && !inQuotes {
                if !current.isEmpty {
                    tokens.append(current)
                    current.removeAll(keepingCapacity: true)
                }
                continue
            }
            current.append(ch)
        }
        if !current.isEmpty {
            tokens.append(current)
        }
        return tokens
    }
}

// MARK: - Saved View Editor Draft

public struct SavedViewFormDraft: Equatable, Sendable {
    public static let iconOptions: [String] = SavedSearch.presetIcons
    public static let colorOptions: [String] = SavedSearch.presetColors

    public var id: String
    public var name: String
    public var query: String
    public var icon: String
    public var color: String

    public init(
        id: String = "",
        name: String = "",
        query: String = "",
        icon: String = "bookmark.fill",
        color: String = "indigo"
    ) {
        self.id = id
        self.name = name
        self.query = query
        self.icon = icon
        self.color = color
    }

    public init(from saved: SavedSearch) {
        self.id = saved.id
        self.name = saved.name
        self.query = saved.query
        self.icon = saved.icon
        self.color = saved.color
    }

    public var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var isValid: Bool {
        !trimmedName.isEmpty && !trimmedQuery.isEmpty
    }

    public var parsedQuery: StructuredSearchQuery {
        SearchQueryParser.parse(query)
    }

    public var parsedChips: [SearchFilterChip] {
        SearchQueryParser.extractChips(from: parsedQuery)
    }

    public func sanitizedSavedSearch(
        position: Int64 = 0,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) -> SavedSearch? {
        guard isValid else { return nil }
        let allowedIcons = Set(Self.iconOptions).union(SavedViewStarterPreset.allCases.map(\.icon))
        let resolvedIcon = allowedIcons.contains(icon) ? icon : "bookmark.fill"
        let resolvedColor = Self.colorOptions.contains(color) ? color : "indigo"
        return SavedSearch(
            id: id,
            name: trimmedName,
            query: trimmedQuery,
            icon: resolvedIcon,
            color: resolvedColor,
            position: position,
            createdAtTs: createdAtTs,
            updatedAtTs: updatedAtTs
        )
    }
}
