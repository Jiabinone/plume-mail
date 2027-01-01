import Foundation
import PlumeModels

// MARK: - Command Palette Scope & Prefix Parsing

/// Scope filter for the universal `⌘K` Command Palette.
public enum CommandPaletteScope: String, Equatable, Hashable, CaseIterable, Sendable {
    case all
    case commands
    case labelsAndViews
    case messages

    /// Single-character prefix that activates this scope in the search field (`nil` for `.all`).
    public var prefixCharacter: Character? {
        switch self {
        case .all: nil
        case .commands: ">"
        case .labelsAndViews: "#"
        case .messages: "@"
        }
    }

    public var prefixString: String {
        prefixCharacter.map { String($0) } ?? ""
    }
}

/// Parsed query decomposed into an optional scope prefix (`>`, `#`, `@`) and trimmed search term.
public struct CommandPaletteParsedQuery: Equatable, Sendable {
    public let scope: CommandPaletteScope
    public let term: String

    public init(scope: CommandPaletteScope, term: String) {
        self.scope = scope
        self.term = term
    }

    /// Parses a raw command palette query string into scope + trimmed search term.
    public static func parse(_ raw: String) -> CommandPaletteParsedQuery {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else {
            return CommandPaletteParsedQuery(scope: .all, term: "")
        }

        let scope: CommandPaletteScope
        let remainder: Substring
        switch first {
        case ">":
            scope = .commands
            remainder = trimmed.dropFirst()
        case "#":
            scope = .labelsAndViews
            remainder = trimmed.dropFirst()
        case "@":
            scope = .messages
            remainder = trimmed.dropFirst()
        default:
            return CommandPaletteParsedQuery(scope: .all, term: trimmed)
        }

        let term = String(remainder).trimmingCharacters(in: .whitespacesAndNewlines)
        return CommandPaletteParsedQuery(scope: scope, term: term)
    }

    /// Rewrites `raw` so it carries `targetScope`'s prefix while preserving the parsed search term.
    public static func applyingScope(_ targetScope: CommandPaletteScope, to raw: String) -> String {
        let parsed = parse(raw)
        return "\(targetScope.prefixString)\(parsed.term)"
    }
}

// MARK: - MRU Recent Commands (5-Item Ring, Demo-Gated Persistence)

/// Value-type helper managing a bounded 5-item most-recently-used ring for `⌘K` commands.
public struct CommandPaletteMruStore: Equatable, Sendable {
    public static let defaultMaxCount = 5
    public static let defaultStorageKey = "plume.commandPalette.liveJump.mruIds"

    public let maxCount: Int
    public let storageKey: String

    public init(
        maxCount: Int = defaultMaxCount,
        storageKey: String = defaultStorageKey
    ) {
        self.maxCount = max(1, maxCount)
        self.storageKey = storageKey
    }

    /// Inserts or promotes `id` to the front of `existing`, deduplicating and capping at `maxCount`.
    public static func record(
        _ id: String,
        existing: [String],
        maxCount: Int = defaultMaxCount
    ) -> [String] {
        let limit = max(1, maxCount)
        let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Array(existing.prefix(limit))
        }
        var updated = existing.filter { $0 != trimmed }
        updated.insert(trimmed, at: 0)
        return Array(updated.prefix(limit))
    }

    public func record(_ id: String, existing: [String]) -> [String] {
        Self.record(id, existing: existing, maxCount: maxCount)
    }

    /// Loads persisted MRU IDs from `UserDefaults`; returns empty in `--demo` mode so real state stays untouched.
    public func load(from defaults: UserDefaults = .standard, isDemoMode: Bool) -> [String] {
        guard !isDemoMode else { return [] }
        let raw = defaults.stringArray(forKey: storageKey) ?? []
        var seen: Set<String> = []
        var result: [String] = []
        for entry in raw {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            result.append(trimmed)
            if result.count >= maxCount { break }
        }
        return result
    }

    /// Saves MRU IDs to `UserDefaults`; no-ops in `--demo` mode so real preferences are never mutated.
    public func save(_ ids: [String], to defaults: UserDefaults = .standard, isDemoMode: Bool) {
        guard !isDemoMode else { return }
        var seen: Set<String> = []
        var sanitized: [String] = []
        for entry in ids {
            let trimmed = entry.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            sanitized.append(trimmed)
            if sanitized.count >= maxCount { break }
        }
        defaults.set(sanitized, forKey: storageKey)
    }
}

// MARK: - Live Message Local Matcher & Remote Deduplicating Merger

/// Deterministic local message matcher and FTS5 remote deduplicating merger for `⌘K` Live Jump.
public enum CommandPaletteMessageMatcher {
    public static let minimumQueryLength = 2
    public static let defaultLimit = 8

    /// Matches loaded messages in memory (0ms) when `term` has at least `minimumQueryLength` characters.
    public static func matchLocal(
        _ messages: [MessageSummary],
        term: String,
        limit: Int = defaultLimit
    ) -> [MessageSummary] {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= minimumQueryLength, limit > 0 else {
            return []
        }

        let needle = trimmed.lowercased()
        let tokens = needle.split(whereSeparator: { $0.isWhitespace }).map(String.init)

        struct RankedHit {
            let message: MessageSummary
            let tier: Int
        }

        var hits: [RankedHit] = []
        hits.reserveCapacity(min(messages.count, limit * 2))

        for message in messages {
            let subjectLower = message.subject.lowercased()
            let senderNameLower = (message.from.name ?? "").lowercased()
            let senderAddrLower = message.from.address.lowercased()
            let snippetLower = message.snippet.lowercased()

            let primaryText = "\(subjectLower) \(senderNameLower) \(senderAddrLower)"
            let allText = "\(primaryText) \(snippetLower)"

            guard tokens.allSatisfy({ allText.contains($0) }) else {
                continue
            }

            let tier: Int
            if subjectLower.hasPrefix(needle)
                || senderNameLower.hasPrefix(needle)
                || senderAddrLower.hasPrefix(needle)
            {
                tier = 0
            } else if subjectLower.contains(needle)
                || senderNameLower.contains(needle)
                || senderAddrLower.contains(needle)
            {
                tier = 1
            } else if tokens.allSatisfy({ primaryText.contains($0) }) {
                tier = 2
            } else {
                tier = 3
            }

            hits.append(RankedHit(message: message, tier: tier))
        }

        let sorted = hits.sorted { lhs, rhs in
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            if lhs.message.dateTs != rhs.message.dateTs {
                return lhs.message.dateTs > rhs.message.dateTs
            }
            return lhs.message.id < rhs.message.id
        }

        return Array(sorted.prefix(limit).map(\.message))
    }

    /// Merges 0ms local matches with debounced remote FTS5 results, deduplicating by `message.id`.
    public static func merge(
        local: [MessageSummary],
        remote: [MessageSummary],
        limit: Int = defaultLimit
    ) -> [MessageSummary] {
        guard limit > 0 else { return [] }
        var seenIds: Set<String> = []
        var merged: [MessageSummary] = []
        merged.reserveCapacity(min(limit, local.count + remote.count))

        for candidate in local + remote {
            guard seenIds.insert(candidate.id).inserted else { continue }
            merged.append(candidate)
            if merged.count >= limit { break }
        }
        return merged
    }
}
