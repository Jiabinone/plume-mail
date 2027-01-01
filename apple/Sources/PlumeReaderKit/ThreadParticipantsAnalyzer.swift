import Foundation
import PlumeModels

/// Role(s) a participant holds within a message or thread.
public enum ParticipantRole: String, Codable, Sendable, Hashable, CaseIterable {
    case from
    case to
    case cc
}

/// Aggregated participant entry for a message or thread.
public struct ThreadParticipant: Sendable, Identifiable, Hashable {
    public var id: String { normalizedAddress }
    public let normalizedAddress: String
    public let displayAddress: String
    public let displayName: String?
    public let domain: String
    public let isSelf: Bool
    public let isExternal: Bool
    public let isVip: Bool
    public let roles: Set<ParticipantRole>
    public let messageCount: Int

    public var resolvedDisplayName: String {
        if let displayName, !displayName.isEmpty {
            return displayName
        }
        return displayAddress
    }

    /// Deterministic role display order: From, To, CC.
    public var orderedRoles: [ParticipantRole] {
        ParticipantRole.allCases.filter { roles.contains($0) }
    }
}

/// Deterministic analysis of all unique participants in a message or conversation thread.
public struct ThreadParticipantsSummary: Sendable, Equatable {
    public let participants: [ThreadParticipant]
    public let accountDomain: String
    public let isCorporateAccount: Bool

    public var totalCount: Int { participants.count }
    public var externalParticipants: [ThreadParticipant] { participants.filter(\.isExternal) }
    public var internalParticipants: [ThreadParticipant] { participants.filter { !$0.isExternal } }
    public var externalCount: Int { externalParticipants.count }
    public var hasExternalParticipants: Bool { participants.contains(where: \.isExternal) }
    public var shouldDisplay: Bool { participants.count >= 2 }

    public func copyAllString(excludingSelf: Bool = false) -> String {
        participants
            .filter { !excludingSelf || !$0.isSelf }
            .map(\.displayAddress)
            .joined(separator: ", ")
    }
}

/// Pure-Swift, zero-token analyzer that aggregates, deduplicates, and classifies
/// thread participants relative to the owning account's domain.
public enum ThreadParticipantsAnalyzer: Sendable {
    public static let freemailDomains: Set<String> = [
        "gmail.com",
        "googlemail.com",
        "outlook.com",
        "hotmail.com",
        "live.com",
        "icloud.com",
        "me.com",
        "mac.com",
        "yahoo.com",
        "qq.com",
        "foxmail.com",
        "163.com",
        "126.com",
        "sina.com",
        "proton.me",
        "protonmail.com",
        "fastmail.com",
    ]

    private static let multiPartPublicSuffixes: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "gov.uk",
        "com.cn", "net.cn", "org.cn", "gov.cn",
        "com.au", "net.au", "org.au",
        "co.jp", "ne.jp", "or.jp",
        "com.hk", "com.tw", "com.sg",
        "co.in", "com.br", "co.kr",
    ]

    public static func analyze(
        detail: MessageDetail,
        threadMessages: [MessageSummary],
        accountEmail: String?,
        vipAddresses: Set<String> = []
    ) -> ThreadParticipantsSummary {
        var acc = [String: ParticipantAccumulator]()
        let normalizedVipSet = Set(
            vipAddresses
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )

        func record(_ addr: EmailAddress, role: ParticipantRole, messageId: String, messageVip: Bool) {
            let trimmedAddress = addr.address.trimmingCharacters(in: .whitespacesAndNewlines)
            let norm = trimmedAddress.lowercased()
            guard !norm.isEmpty else { return }

            let candidateName = cleanDisplayName(addr.name, address: norm)
            var entry = acc[norm] ?? ParticipantAccumulator(
                normalizedAddress: norm,
                displayAddress: trimmedAddress,
                displayName: candidateName
            )
            if entry.displayName == nil, let candidateName {
                entry.displayName = candidateName
            }
            entry.roles.insert(role)
            entry.messageIds.insert(messageId)
            if messageVip || normalizedVipSet.contains(norm) {
                entry.isVip = true
            }
            acc[norm] = entry
        }

        // Record current detail (includes Cc, which MessageSummary lacks).
        record(detail.summary.from, role: .from, messageId: detail.summary.id, messageVip: detail.summary.isVip)
        for recipient in detail.summary.to {
            record(recipient, role: .to, messageId: detail.summary.id, messageVip: false)
        }
        for ccRecipient in detail.cc {
            record(ccRecipient, role: .cc, messageId: detail.summary.id, messageVip: false)
        }

        // Merge all messages in the thread; seen messageIds prevents double-counting detail.summary.
        for msg in threadMessages {
            record(msg.from, role: .from, messageId: msg.id, messageVip: msg.isVip)
            for recipient in msg.to {
                record(recipient, role: .to, messageId: msg.id, messageVip: false)
            }
        }

        let normAccountEmail = (accountEmail ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let accountDomain = extractDomain(from: normAccountEmail)
        let accountOrgRoot = organizationRoot(for: accountDomain)
        let isCorporateAccount = !accountDomain.isEmpty
            && !freemailDomains.contains(accountDomain)
            && !freemailDomains.contains(accountOrgRoot)

        let participants = acc.values.map { entry -> ThreadParticipant in
            let domain = extractDomain(from: entry.normalizedAddress)
            let isSelf = !normAccountEmail.isEmpty && entry.normalizedAddress == normAccountEmail
            let isExternal: Bool = {
                guard isCorporateAccount, !isSelf, !domain.isEmpty else { return false }
                if domain == accountDomain { return false }
                return organizationRoot(for: domain) != accountOrgRoot
            }()

            return ThreadParticipant(
                normalizedAddress: entry.normalizedAddress,
                displayAddress: entry.displayAddress,
                displayName: entry.displayName,
                domain: domain,
                isSelf: isSelf,
                isExternal: isExternal,
                isVip: entry.isVip,
                roles: entry.roles,
                messageCount: entry.messageIds.count
            )
        }
        .sorted { lhs, rhs in
            if lhs.isExternal != rhs.isExternal {
                return lhs.isExternal && !rhs.isExternal
            }
            if lhs.isVip != rhs.isVip {
                return lhs.isVip && !rhs.isVip
            }
            if lhs.messageCount != rhs.messageCount {
                return lhs.messageCount > rhs.messageCount
            }
            let nameOrder = lhs.resolvedDisplayName.localizedCaseInsensitiveCompare(rhs.resolvedDisplayName)
            if nameOrder != .orderedSame {
                return nameOrder == .orderedAscending
            }
            return lhs.normalizedAddress < rhs.normalizedAddress
        }

        return ThreadParticipantsSummary(
            participants: participants,
            accountDomain: accountDomain,
            isCorporateAccount: isCorporateAccount
        )
    }

    private struct ParticipantAccumulator {
        let normalizedAddress: String
        let displayAddress: String
        var displayName: String?
        var roles: Set<ParticipantRole> = []
        var messageIds: Set<String> = []
        var isVip: Bool = false
    }

    private static func cleanDisplayName(_ raw: String?, address normAddress: String) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.lowercased() != normAddress else { return nil }
        return trimmed
    }

    private static func extractDomain(from normalizedAddress: String) -> String {
        guard let atIdx = normalizedAddress.lastIndex(of: "@") else { return "" }
        return String(normalizedAddress[normalizedAddress.index(after: atIdx)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
            .lowercased()
    }

    private static func organizationRoot(for domain: String) -> String {
        let clean = domain.trimmingCharacters(in: CharacterSet(charactersIn: ".")).lowercased()
        let parts = clean.split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return clean }
        let lastTwo = parts.suffix(2).joined(separator: ".")
        if parts.count >= 3, multiPartPublicSuffixes.contains(lastTwo) {
            return parts.suffix(3).joined(separator: ".")
        }
        return lastTwo
    }
}
