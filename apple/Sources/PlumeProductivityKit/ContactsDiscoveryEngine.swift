import Foundation
import PlumeModels

public typealias ContactDirectoryEntry = DirectoryContactRecord

public enum ContactsSheetMode: String, CaseIterable, Identifiable, Sendable {
    case directory
    case discover
    case domains
    case groups

    public var id: String { rawValue }
}

public struct FrequentSenderCandidate: Identifiable, Equatable, Sendable, Hashable {
    public var id: String { email }
    public var email: String
    public var displayName: String
    public var domain: String
    public var messageCount: Int
    public var unreadCount: Int
    public var lastSeenTs: Int64
    public var isVip: Bool

    public init(
        email: String,
        displayName: String = "",
        domain: String? = nil,
        messageCount: Int = 1,
        unreadCount: Int = 0,
        lastSeenTs: Int64 = 0,
        isVip: Bool = false
    ) {
        let normalized = ContactsDirectoryBuilder.normalizeEmail(email)
        self.email = normalized
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normalized)
        if let domain, !domain.isEmpty {
            self.domain = domain.lowercased()
        } else {
            self.domain = ContactsDiscoveryEngine.extractDomain(from: normalized)
        }
        self.messageCount = max(1, messageCount)
        self.unreadCount = max(0, unreadCount)
        self.lastSeenTs = lastSeenTs
        self.isVip = isVip
    }

    public var effectiveTitle: String {
        displayName.isEmpty ? email : displayName
    }

    public var formattedRecipient: String {
        ContactSuggestion(
            email: email,
            displayName: displayName,
            interactionCount: messageCount,
            lastUsedTs: lastSeenTs,
            isPinned: false,
            source: .mailbox
        ).formattedRecipient
    }
}

public struct ContactDomainGroup: Identifiable, Equatable, Sendable, Hashable {
    public static let personalBucketId = "__personal__"

    public var id: String
    public var domain: String
    public var isPersonalWebmail: Bool
    public var members: [ContactDirectoryEntry]
    public var vipCount: Int
    public var totalUses: Int

    public init(
        id: String,
        domain: String,
        isPersonalWebmail: Bool,
        members: [ContactDirectoryEntry],
        vipCount: Int? = nil,
        totalUses: Int? = nil
    ) {
        self.id = id
        self.domain = domain
        self.isPersonalWebmail = isPersonalWebmail
        self.members = members
        self.vipCount = vipCount ?? members.filter(\.isVip).count
        self.totalUses = totalUses ?? members.reduce(0) { $0 + $1.interactionCount }
    }

    public var nonVipMembers: [ContactDirectoryEntry] {
        members.filter { !$0.isVip }
    }

    public var allVip: Bool {
        !members.isEmpty && vipCount == members.count
    }
}

public enum ContactsDiscoveryEngine: Sendable {
    public static let personalWebmailDomains: Set<String> = [
        "gmail.com",
        "googlemail.com",
        "icloud.com",
        "me.com",
        "mac.com",
        "outlook.com",
        "hotmail.com",
        "live.com",
        "msn.com",
        "yahoo.com",
        "yahoo.co.jp",
        "qq.com",
        "foxmail.com",
        "163.com",
        "126.com",
        "sina.com",
        "yeah.net",
        "proton.me",
        "protonmail.com",
        "pm.me",
    ]

    public static let automatedLocalParts: Set<String> = [
        "noreply",
        "no-reply",
        "no_reply",
        "donotreply",
        "do-not-reply",
        "do_not_reply",
        "mailer-daemon",
        "notifications",
        "notification",
        "alerts",
        "alert",
        "newsletter",
        "newsletters",
        "billing",
        "support-bot",
        "postmaster",
        "bounce",
        "bounces",
        "automated",
        "autoreply",
        "auto-reply",
    ]

    private static let automatedLocalPrefixes: [String] = [
        "noreply",
        "no-reply",
        "no_reply",
        "donotreply",
        "do-not-reply",
        "do_not_reply",
        "mailer-daemon",
        "support-bot",
    ]

    public static func extractDomain(from normalizedEmail: String) -> String {
        guard let atIdx = normalizedEmail.lastIndex(of: "@") else { return "" }
        return String(normalizedEmail[normalizedEmail.index(after: atIdx)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    public static func isAutomatedAddress(_ email: String) -> Bool {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        guard let atIdx = norm.lastIndex(of: "@") else { return false }
        let localPart = String(norm[..<atIdx])
        guard !localPart.isEmpty else { return false }

        let baseLocal = localPart.split(separator: "+", maxSplits: 1).first.map(String.init) ?? localPart
        if automatedLocalParts.contains(localPart) || automatedLocalParts.contains(baseLocal) {
            return true
        }
        return automatedLocalPrefixes.contains { prefix in
            localPart.hasPrefix(prefix) || baseLocal.hasPrefix(prefix)
        }
    }

    public static func discoverUnregisteredSenders(
        from messages: [MessageSummary],
        existingEmails: Set<String>,
        vipEmails: Set<String>,
        limit: Int = 25
    ) -> [FrequentSenderCandidate] {
        guard limit > 0 else { return [] }

        let normalizedExisting = Set(
            existingEmails
                .map(ContactsDirectoryBuilder.normalizeEmail)
                .filter(ContactsDirectoryBuilder.isValidContactEmail)
        )
        let normalizedVips = Set(
            vipEmails
                .map(ContactsDirectoryBuilder.normalizeEmail)
                .filter(ContactsDirectoryBuilder.isValidContactEmail)
        )

        struct Aggregate {
            var displayName: String
            var messageCount: Int
            var unreadCount: Int
            var lastSeenTs: Int64
            var sawVip: Bool
        }

        var byEmail: [String: Aggregate] = [:]

        for msg in messages where !msg.isDraft {
            let norm = ContactsDirectoryBuilder.normalizeEmail(msg.from.address)
            guard ContactsDirectoryBuilder.isValidContactEmail(norm),
                  !isAutomatedAddress(norm),
                  !normalizedExisting.contains(norm) else {
                continue
            }

            let cleanName = ContactsDirectoryBuilder.cleanDisplayName(msg.from.name, email: norm)
            let unreadDelta = msg.isRead ? 0 : 1

            if var current = byEmail[norm] {
                current.messageCount += 1
                current.unreadCount += unreadDelta
                current.lastSeenTs = max(current.lastSeenTs, msg.dateTs)
                current.sawVip = current.sawVip || msg.isVip
                if current.displayName.isEmpty && !cleanName.isEmpty {
                    current.displayName = cleanName
                } else if cleanName.count > current.displayName.count {
                    current.displayName = cleanName
                }
                byEmail[norm] = current
            } else {
                byEmail[norm] = Aggregate(
                    displayName: cleanName,
                    messageCount: 1,
                    unreadCount: unreadDelta,
                    lastSeenTs: msg.dateTs,
                    sawVip: msg.isVip
                )
            }
        }

        let candidates = byEmail.map { email, agg in
            FrequentSenderCandidate(
                email: email,
                displayName: agg.displayName,
                domain: extractDomain(from: email),
                messageCount: agg.messageCount,
                unreadCount: agg.unreadCount,
                lastSeenTs: agg.lastSeenTs,
                isVip: agg.sawVip || normalizedVips.contains(email)
            )
        }

        return rankCandidates(candidates, limit: limit)
    }

    public static func demoFallbackCandidates(
        existingEmails: Set<String>,
        vipEmails: Set<String>,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [FrequentSenderCandidate] {
        let normalizedExisting = Set(
            existingEmails
                .map(ContactsDirectoryBuilder.normalizeEmail)
                .filter(ContactsDirectoryBuilder.isValidContactEmail)
        )
        let normalizedVips = Set(
            vipEmails
                .map(ContactsDirectoryBuilder.normalizeEmail)
                .filter(ContactsDirectoryBuilder.isValidContactEmail)
        )

        let seeds: [(email: String, name: String, count: Int, unread: Int, ageSeconds: Int64)] = [
            ("maya.patel@horizon.ai", "Maya Patel", 14, 2, 2_400),
            ("liam.okafor@horizon.ai", "Liam Okafor", 9, 1, 7_200),
            ("sophia.chen@partner.dev", "Sophia Chen", 7, 0, 18_000),
            ("claire.dubois@studio.example.com", "Claire Dubois", 6, 1, 32_400),
            ("marcus.rivera@icloud.com", "Marcus Rivera", 5, 0, 64_800),
            ("hana.sato@acme.jp", "Hana Sato", 4, 1, 129_600),
        ]

        let candidates = seeds.compactMap { seed -> FrequentSenderCandidate? in
            let norm = ContactsDirectoryBuilder.normalizeEmail(seed.email)
            guard !normalizedExisting.contains(norm) else { return nil }
            return FrequentSenderCandidate(
                email: norm,
                displayName: seed.name,
                domain: extractDomain(from: norm),
                messageCount: seed.count,
                unreadCount: seed.unread,
                lastSeenTs: now - seed.ageSeconds,
                isVip: normalizedVips.contains(norm)
            )
        }
        return rankCandidates(candidates, limit: seeds.count)
    }

    public static func discoverCandidates(
        from messages: [MessageSummary],
        existingEmails: Set<String>,
        vipEmails: Set<String>,
        isDemoMode: Bool,
        limit: Int = 25,
        now: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [FrequentSenderCandidate] {
        let live = discoverUnregisteredSenders(
            from: messages,
            existingEmails: existingEmails,
            vipEmails: vipEmails,
            limit: limit
        )
        guard isDemoMode else { return live }

        var byEmail = Dictionary(uniqueKeysWithValues: live.map { ($0.email, $0) })
        for fallback in demoFallbackCandidates(existingEmails: existingEmails, vipEmails: vipEmails, now: now)
        where byEmail[fallback.email] == nil {
            byEmail[fallback.email] = fallback
        }
        return rankCandidates(Array(byEmail.values), limit: limit)
    }

    public static func groupByDomain(entries: [ContactDirectoryEntry]) -> [ContactDomainGroup] {
        var buckets: [String: (isPersonal: Bool, members: [ContactDirectoryEntry])] = [:]

        for entry in entries {
            let domain = entry.domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !domain.isEmpty else { continue }
            let isPersonal = personalWebmailDomains.contains(domain)
            let key = isPersonal ? ContactDomainGroup.personalBucketId : domain
            var bucket = buckets[key] ?? (isPersonal: isPersonal, members: [])
            bucket.members.append(entry)
            buckets[key] = bucket
        }

        let groups = buckets.map { key, bucket -> ContactDomainGroup in
            let sortedMembers = bucket.members.sorted { lhs, rhs in
                if lhs.isVip != rhs.isVip {
                    return lhs.isVip && !rhs.isVip
                }
                if lhs.interactionCount != rhs.interactionCount {
                    return lhs.interactionCount > rhs.interactionCount
                }
                if lhs.lastUsedTs != rhs.lastUsedTs {
                    return lhs.lastUsedTs > rhs.lastUsedTs
                }
                return lhs.email < rhs.email
            }
            return ContactDomainGroup(
                id: key,
                domain: key,
                isPersonalWebmail: bucket.isPersonal,
                members: sortedMembers
            )
        }

        return groups.sorted { lhs, rhs in
            if lhs.isPersonalWebmail != rhs.isPersonalWebmail {
                return !lhs.isPersonalWebmail && rhs.isPersonalWebmail
            }
            if lhs.members.count != rhs.members.count {
                return lhs.members.count > rhs.members.count
            }
            return lhs.domain < rhs.domain
        }
    }

    private static func rankCandidates(
        _ candidates: [FrequentSenderCandidate],
        limit: Int
    ) -> [FrequentSenderCandidate] {
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.messageCount != rhs.messageCount {
                return lhs.messageCount > rhs.messageCount
            }
            if lhs.lastSeenTs != rhs.lastSeenTs {
                return lhs.lastSeenTs > rhs.lastSeenTs
            }
            if lhs.unreadCount != rhs.unreadCount {
                return lhs.unreadCount > rhs.unreadCount
            }
            return lhs.email < rhs.email
        }
        return Array(sorted.prefix(limit))
    }
}
