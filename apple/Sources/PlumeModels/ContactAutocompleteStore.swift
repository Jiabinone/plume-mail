import Foundation

public enum ContactSuggestionSource: String, Codable, Sendable, Equatable, Hashable {
    case mailbox
    case sent
    case pinned
    case manual
}

public struct ContactSuggestion: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String { email }
    public var email: String
    public var displayName: String
    public var interactionCount: Int
    public var lastUsedTs: Int64
    public var isPinned: Bool
    public var source: ContactSuggestionSource

    public init(
        email: String,
        displayName: String = "",
        interactionCount: Int = 1,
        lastUsedTs: Int64 = 0,
        isPinned: Bool = false,
        source: ContactSuggestionSource = .mailbox
    ) {
        self.email = email
        self.displayName = displayName
        self.interactionCount = max(1, interactionCount)
        self.lastUsedTs = lastUsedTs
        self.isPinned = isPinned
        self.source = source
    }

    public var formattedRecipient: String {
        let sanitizedName = displayName
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "<", with: "")
            .replacingOccurrences(of: ">", with: "")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sanitizedName.isEmpty,
              sanitizedName.caseInsensitiveCompare(email) != .orderedSame else {
            return email
        }
        if sanitizedName.contains(where: { $0 == "," || $0 == ";" || $0 == "\"" || $0 == "\\" }) {
            let escaped = sanitizedName
                .replacingOccurrences(of: "\\", with: "\\\\")
                .replacingOccurrences(of: "\"", with: "\\\"")
            return "\"\(escaped)\" <\(email)>"
        }
        return "\(sanitizedName) <\(email)>"
    }
}

public final class ContactAutocompleteStore: @unchecked Sendable {
    private struct PersistedPayload: Codable {
        var version: Int = 1
        var contacts: [ContactSuggestion]
    }

    private enum MatchTier: Int, Comparable {
        case exact = 0
        case prefix = 1
        case substringOrDomain = 2

        static func < (lhs: MatchTier, rhs: MatchTier) -> Bool {
            lhs.rawValue < rhs.rawValue
        }
    }

    private let lock = NSLock()
    private let storageURL: URL
    private var contactsByEmail: [String: ContactSuggestion] = [:]
    private var ingestedMessageIds: Set<String> = []

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        isDemoMode: Bool = false,
        commandLineArguments: [String] = CommandLine.arguments,
        pid: Int32 = ProcessInfo.processInfo.processIdentifier
    ) -> URL {
        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true)
                .appendingPathComponent("compose-contacts.json")
        }
        if isDemoMode || commandLineArguments.contains("--demo") {
            return FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-demo-\(pid)", isDirectory: true)
                .appendingPathComponent("compose-contacts.json")
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("compose-contacts.json")
    }

    public init(storageURL: URL? = nil) {
        self.storageURL = storageURL ?? Self.defaultStorageURL()
        loadFromDisk()
    }

    public func ingestMessages(_ messages: [MessageSummary]) {
        lock.lock()
        defer { lock.unlock() }

        var changed = false
        for msg in messages {
            guard ingestedMessageIds.insert(msg.id).inserted else { continue }
            var addresses = [msg.from]
            addresses.append(contentsOf: msg.to)
            for addr in addresses {
                if upsertLocked(
                    rawEmail: addr.address,
                    rawName: addr.name,
                    timestamp: msg.dateTs,
                    source: .mailbox
                ) {
                    changed = true
                }
            }
        }
        if changed {
            persistLocked()
        }
    }

    public func ingestMessageDetails(_ details: [MessageDetail]) {
        lock.lock()
        defer { lock.unlock() }

        var changed = false
        for detail in details {
            let detailKey = "detail:\(detail.summary.id)"
            let summaryAlreadyIngested = ingestedMessageIds.contains(detail.summary.id)
            if !summaryAlreadyIngested {
                ingestedMessageIds.insert(detail.summary.id)
                var baseAddresses = [detail.summary.from]
                baseAddresses.append(contentsOf: detail.summary.to)
                for addr in baseAddresses {
                    if upsertLocked(
                        rawEmail: addr.address,
                        rawName: addr.name,
                        timestamp: detail.summary.dateTs,
                        source: .mailbox
                    ) {
                        changed = true
                    }
                }
            }
            guard ingestedMessageIds.insert(detailKey).inserted else { continue }
            for addr in detail.cc {
                if upsertLocked(
                    rawEmail: addr.address,
                    rawName: addr.name,
                    timestamp: detail.summary.dateTs,
                    source: .mailbox
                ) {
                    changed = true
                }
            }
        }
        if changed {
            persistLocked()
        }
    }

    public func recordSentRecipients(
        _ addresses: [String],
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        lock.lock()
        defer { lock.unlock() }

        var changed = false
        for raw in addresses {
            for parsed in AccountOnboardingHelper.parseRecipientAddresses(raw) {
                if upsertLocked(
                    rawEmail: parsed.address,
                    rawName: parsed.name,
                    timestamp: now,
                    source: .sent
                ) {
                    changed = true
                }
            }
        }
        if changed {
            persistLocked()
        }
    }

    public func togglePin(email: String) {
        lock.lock()
        defer { lock.unlock() }

        let normalized = Self.normalizeEmail(email)
        guard var existing = contactsByEmail[normalized] else { return }
        existing.isPinned.toggle()
        existing.source = existing.isPinned ? .pinned : (existing.source == .pinned ? .sent : existing.source)
        contactsByEmail[normalized] = existing
        persistLocked()
    }

    public func setPinned(email: String, isPinned: Bool) {
        lock.lock()
        defer { lock.unlock() }

        let normalized = Self.normalizeEmail(email)
        guard var existing = contactsByEmail[normalized] else { return }
        guard existing.isPinned != isPinned else { return }
        existing.isPinned = isPinned
        existing.source = isPinned ? .pinned : (existing.source == .pinned ? .sent : existing.source)
        contactsByEmail[normalized] = existing
        persistLocked()
    }

    public func suggestion(for email: String) -> ContactSuggestion? {
        lock.lock()
        defer { lock.unlock() }
        return contactsByEmail[Self.normalizeEmail(email)]
    }

    public func allContacts() -> [ContactSuggestion] {
        lock.lock()
        defer { lock.unlock() }
        return Array(contactsByEmail.values)
    }

    @discardableResult
    public func upsertManualContact(
        email: String,
        displayName: String,
        isPinned: Bool = false,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> ContactSuggestion? {
        let norm = Self.normalizeEmail(email)
        guard ContactsDirectoryBuilder.isValidContactEmail(norm) else { return nil }
        let cleanName = Self.cleanDisplayName(displayName, email: norm)

        lock.lock()
        defer { lock.unlock() }

        var record = contactsByEmail[norm] ?? ContactSuggestion(
            email: norm, displayName: cleanName, interactionCount: 1,
            lastUsedTs: now, isPinned: isPinned, source: isPinned ? .pinned : .manual
        )
        record.displayName = cleanName
        record.isPinned = isPinned
        record.lastUsedTs = max(record.lastUsedTs, now)
        record.source = isPinned ? .pinned : (record.source == .pinned ? .manual : record.source)
        contactsByEmail[norm] = record
        persistLocked()
        return record
    }

    @discardableResult
    public func removeContact(email: String) -> Bool {
        let norm = Self.normalizeEmail(email)
        guard !norm.isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        guard contactsByEmail.removeValue(forKey: norm) != nil else { return false }
        persistLocked()
        return true
    }

    @discardableResult
    public func importContacts(
        _ imported: [ImportedContact],
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> ContactsImportResult {
        lock.lock()
        defer { lock.unlock() }
        var added = 0, updated = 0, skipped = 0
        for item in imported {
            let norm = Self.normalizeEmail(item.email)
            guard ContactsDirectoryBuilder.isValidContactEmail(norm) else { skipped += 1; continue }
            let cleanName = Self.cleanDisplayName(item.displayName, email: norm)
            if var existing = contactsByEmail[norm] {
                existing.displayName = Self.preferRicherName(existing: existing.displayName, candidate: cleanName, email: norm)
                existing.isPinned = existing.isPinned || item.isPinned
                existing.lastUsedTs = max(existing.lastUsedTs, now)
                if existing.isPinned { existing.source = .pinned }
                contactsByEmail[norm] = existing
                updated += 1
            } else {
                contactsByEmail[norm] = ContactSuggestion(
                    email: norm, displayName: cleanName, interactionCount: 1,
                    lastUsedTs: now, isPinned: item.isPinned, source: item.isPinned ? .pinned : .manual
                )
                added += 1
            }
        }
        if added > 0 || updated > 0 { persistLocked() }
        return ContactsImportResult(addedCount: added, updatedCount: updated, skippedCount: skipped)
    }

    @discardableResult
    public func seedDemoContactsIfEmpty(
        isDemoMode: Bool,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> Bool {
        guard isDemoMode else { return false }
        lock.lock()
        defer { lock.unlock() }
        guard contactsByEmail.isEmpty else { return false }
        for seed in ContactsDirectoryBuilder.demoSeedContacts(now: now) {
            contactsByEmail[seed.email] = seed
        }
        persistLocked()
        return true
    }

    public func search(
        query: String,
        excluding: Set<String> = [],
        limit: Int = 8,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [ContactSuggestion] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedQuery.isEmpty, limit > 0 else { return [] }

        let q = Self.foldSearchText(trimmedQuery)
        let excludedEmails = Self.normalizeExcludedEmails(excluding)

        lock.lock()
        let candidates = Array(contactsByEmail.values)
        lock.unlock()

        var scored: [(suggestion: ContactSuggestion, tier: MatchTier, score: Double)] = []
        for contact in candidates {
            guard !excludedEmails.contains(contact.email) else { continue }
            guard let tier = Self.matchTier(for: contact, foldedQuery: q) else { continue }
            let score = Self.recencyWeightedScore(for: contact, now: now)
            scored.append((contact, tier, score))
        }

        scored.sort { lhs, rhs in
            if lhs.suggestion.isPinned != rhs.suggestion.isPinned {
                return lhs.suggestion.isPinned && !rhs.suggestion.isPinned
            }
            if lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            if abs(lhs.score - rhs.score) > 0.0001 {
                return lhs.score > rhs.score
            }
            if lhs.suggestion.lastUsedTs != rhs.suggestion.lastUsedTs {
                return lhs.suggestion.lastUsedTs > rhs.suggestion.lastUsedTs
            }
            if lhs.suggestion.interactionCount != rhs.suggestion.interactionCount {
                return lhs.suggestion.interactionCount > rhs.suggestion.interactionCount
            }
            return lhs.suggestion.email < rhs.suggestion.email
        }

        return Array(scored.prefix(limit).map(\.suggestion))
    }

    // MARK: - Internal Helpers

    private func upsertLocked(
        rawEmail: String,
        rawName: String?,
        timestamp: Int64,
        source: ContactSuggestionSource
    ) -> Bool {
        let normalizedEmail = Self.normalizeEmail(rawEmail)
        guard AccountOnboardingHelper.isValidEmail(normalizedEmail) else { return false }

        let cleanName = Self.cleanDisplayName(rawName, email: normalizedEmail)

        if var existing = contactsByEmail[normalizedEmail] {
            existing.interactionCount += 1
            existing.lastUsedTs = max(existing.lastUsedTs, timestamp)
            existing.displayName = Self.preferRicherName(existing: existing.displayName, candidate: cleanName, email: normalizedEmail)
            if existing.isPinned {
                existing.source = .pinned
            } else if source == .sent {
                existing.source = .sent
            }
            contactsByEmail[normalizedEmail] = existing
        } else {
            contactsByEmail[normalizedEmail] = ContactSuggestion(
                email: normalizedEmail,
                displayName: cleanName,
                interactionCount: 1,
                lastUsedTs: timestamp,
                isPinned: source == .pinned,
                source: source
            )
        }
        return true
    }

    private static func normalizeEmail(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = AccountOnboardingHelper.parseRecipientAddress(trimmed) {
            return parsed.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        return trimmed.lowercased()
    }

    private static func normalizeExcludedEmails(_ excluding: Set<String>) -> Set<String> {
        var result = Set<String>()
        for raw in excluding {
            let parsed = AccountOnboardingHelper.parseRecipientAddresses(raw)
            if parsed.isEmpty {
                let norm = normalizeEmail(raw)
                if !norm.isEmpty { result.insert(norm) }
            } else {
                for addr in parsed {
                    let norm = addr.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if !norm.isEmpty { result.insert(norm) }
                }
            }
        }
        return result
    }

    private static func cleanDisplayName(_ rawName: String?, email: String) -> String {
        guard let rawName else { return "" }
        let cleaned = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.lowercased() != email else { return "" }
        return cleaned
    }

    private static func preferRicherName(existing: String, candidate: String, email: String) -> String {
        let cleanExisting = cleanDisplayName(existing, email: email)
        let cleanCandidate = cleanDisplayName(candidate, email: email)
        if cleanExisting.isEmpty { return cleanCandidate }
        if cleanCandidate.isEmpty { return cleanExisting }
        let localPart = email.split(separator: "@").first.map(String.init) ?? ""
        if cleanExisting.lowercased() == localPart && cleanCandidate.lowercased() != localPart {
            return cleanCandidate
        }
        if cleanCandidate.count > cleanExisting.count {
            return cleanCandidate
        }
        return cleanExisting
    }

    private static func foldSearchText(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    private static func matchTier(for contact: ContactSuggestion, foldedQuery q: String) -> MatchTier? {
        let email = foldSearchText(contact.email)
        let name = foldSearchText(contact.displayName)
        let emailParts = email.split(separator: "@", maxSplits: 1)
        let localPart = emailParts.first.map(String.init) ?? email
        let domainPart = emailParts.count > 1 ? String(emailParts[1]) : ""

        if email == q || (!name.isEmpty && name == q) {
            return .exact
        }

        let nameWords = name.split(whereSeparator: { $0.isWhitespace || $0 == "." || $0 == "-" || $0 == "_" })
        if email.hasPrefix(q)
            || localPart.hasPrefix(q)
            || (!name.isEmpty && (name.hasPrefix(q) || nameWords.contains(where: { $0.hasPrefix(q) }))) {
            return .prefix
        }

        if domainPart.hasPrefix(q)
            || domainPart.contains(q)
            || email.contains(q)
            || (!name.isEmpty && name.contains(q)) {
            return .substringOrDomain
        }

        return nil
    }

    private static func recencyWeightedScore(for contact: ContactSuggestion, now: Int64) -> Double {
        let ageSeconds = max(0.0, Double(now - contact.lastUsedTs))
        let ageDays = ageSeconds / 86_400.0
        let recencyBoost: Double
        if ageDays <= 1.0 {
            recencyBoost = 5.0
        } else if ageDays <= 7.0 {
            recencyBoost = 3.0
        } else if ageDays <= 30.0 {
            recencyBoost = 1.5
        } else {
            recencyBoost = 1.0 / (1.0 + ageDays / 30.0)
        }
        let sentBonus = contact.source == .sent || contact.source == .pinned || contact.source == .manual ? 0.5 : 0.0
        return Double(contact.interactionCount) + recencyBoost + sentBonus
    }

    private func loadFromDisk() {
        guard FileManager.default.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL),
              let payload = try? JSONDecoder().decode(PersistedPayload.self, from: data) else {
            return
        }
        var map: [String: ContactSuggestion] = [:]
        for item in payload.contacts {
            let norm = Self.normalizeEmail(item.email)
            guard AccountOnboardingHelper.isValidEmail(norm) else { continue }
            var normalizedItem = item
            normalizedItem.email = norm
            normalizedItem.displayName = Self.cleanDisplayName(item.displayName, email: norm)
            map[norm] = normalizedItem
        }
        contactsByEmail = map
    }

    private func persistLocked() {
        let dir = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let payload = PersistedPayload(
            contacts: contactsByEmail.values.sorted { $0.email < $1.email }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(payload) else { return }
        try? data.write(to: storageURL, options: .atomic)
    }
}
