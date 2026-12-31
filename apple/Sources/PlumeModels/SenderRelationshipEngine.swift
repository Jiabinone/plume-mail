import Foundation

/// Relationship cadence tier derived from total interactions and recent contact recency.
public enum SenderCadenceTier: String, Codable, Sendable, CaseIterable, Hashable {
    case frequent
    case active
    case occasional
    case firstContact

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .frequent:
            SenderRelationshipL10n.string("dossier.cadence.frequent", localeCode: localeCode)
        case .active:
            SenderRelationshipL10n.string("dossier.cadence.active", localeCode: localeCode)
        case .occasional:
            SenderRelationshipL10n.string("dossier.cadence.occasional", localeCode: localeCode)
        case .firstContact:
            SenderRelationshipL10n.string("dossier.cadence.first_contact", localeCode: localeCode)
        }
    }
}

/// Summary of another known contact sharing the same corporate/organization domain.
public struct SenderColleagueSummary: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String { email }
    public var displayName: String
    public var email: String
    public var messageCount: Int

    public init(displayName: String, email: String, messageCount: Int) {
        self.displayName = displayName
        self.email = email
        self.messageCount = max(1, messageCount)
    }

    /// Best human-readable label for compact colleague chips.
    public var effectiveLabel: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        if let atIdx = email.firstIndex(of: "@") {
            return String(email[..<atIdx])
        }
        return email
    }
}

/// Computed relationship intelligence for a single sender.
public struct SenderRelationshipInsights: Equatable, Sendable {
    public let cadence: SenderCadenceTier
    public let organizationDomain: String?
    public let colleagues: [SenderColleagueSummary]
    public let unreadRatioPercent: Int
    public let attachmentRatioPercent: Int
    public let firstSeenTs: Int64?
    public let lastSeenTs: Int64?

    public init(
        cadence: SenderCadenceTier,
        organizationDomain: String?,
        colleagues: [SenderColleagueSummary],
        unreadRatioPercent: Int,
        attachmentRatioPercent: Int,
        firstSeenTs: Int64?,
        lastSeenTs: Int64?
    ) {
        self.cadence = cadence
        self.organizationDomain = organizationDomain
        self.colleagues = colleagues
        self.unreadRatioPercent = unreadRatioPercent
        self.attachmentRatioPercent = attachmentRatioPercent
        self.firstSeenTs = firstSeenTs
        self.lastSeenTs = lastSeenTs
    }
}

/// Pure, deterministic, zero-I/O engine for sender relationship cadence,
/// `@domain` colleague discovery, interaction ratios, and Markdown brief export.
public enum SenderRelationshipEngine: Sendable {
    public static let maxColleagues = 5
    private static let secondsPerDay: Int64 = 86_400

    public static let freemailDomains: Set<String> = [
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
        "proton.me",
        "protonmail.com",
        "pm.me",
        "qq.com",
        "163.com",
        "126.com",
        "foxmail.com",
        "sina.com",
        "sina.cn",
        "yeah.net",
        "sohu.com",
        "aliyun.com",
        "aol.com",
        "fastmail.com",
        "zoho.com",
        "gmx.com",
        "mail.com",
        "yandex.com",
    ]

    private static let automatedLocalPartPrefixes = [
        "noreply",
        "no-reply",
        "no_reply",
        "donotreply",
        "do-not-reply",
        "do_not_reply",
        "mailer-daemon",
    ]

    private static let automatedLocalPartExact: Set<String> = [
        "postmaster",
        "bounce",
        "bounces",
        "notifications",
        "notification",
        "automated",
        "autoreply",
        "auto-reply",
    ]

    /// Normalizes a raw email or `"Name <email>"` string into a trimmed lowercase email address.
    public static func normalizeEmail(_ raw: String) -> String {
        ContactsDirectoryBuilder.normalizeEmail(raw)
    }

    /// Returns the non-consumer organization domain for `email`, or `nil` for freemail/consumer or invalid addresses.
    public static func extractOrganizationDomain(from email: String) -> String? {
        let normalized = normalizeEmail(email)
        guard let atIdx = normalized.lastIndex(of: "@") else { return nil }
        let localPart = normalized[..<atIdx]
        let domain = String(normalized[normalized.index(after: atIdx)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !localPart.isEmpty,
              !domain.isEmpty,
              domain.contains("."),
              !domain.hasPrefix("."),
              !domain.hasSuffix("."),
              !domain.contains(" "),
              !freemailDomains.contains(domain) else {
            return nil
        }
        return domain
    }

    /// Computes relationship cadence tier from interaction count and recency.
    public static func cadenceTier(
        totalMessages: UInt64,
        firstSeenTs: Int64?,
        lastSeenTs: Int64?,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> SenderCadenceTier {
        _ = firstSeenTs
        if totalMessages <= 1 {
            return .firstContact
        }
        let ageSeconds: Int64? = lastSeenTs.map { max(0, nowTs - $0) }
        let within14Days = ageSeconds.map { $0 <= 14 * secondsPerDay } ?? false
        let within30Days = ageSeconds.map { $0 <= 30 * secondsPerDay } ?? false

        if totalMessages >= 10 || (totalMessages >= 5 && within14Days) {
            return .frequent
        }
        if totalMessages >= 3 || (totalMessages >= 2 && within30Days) {
            return .active
        }
        return .occasional
    }

    /// Analyzes sender relationship cadence, ratios, and same-organization colleagues.
    public static func analyze(
        senderAddr: String,
        profile: SenderProfile?,
        knownContacts: [ContactSuggestion],
        loadedMessages: [MessageSummary],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> SenderRelationshipInsights {
        let normalizedSender = normalizeEmail(senderAddr)
        let organizationDomain = extractOrganizationDomain(from: normalizedSender)

        let matchingFromMessages = loadedMessages.filter {
            normalizeEmail($0.from.address) == normalizedSender
        }
        let fallbackFirstTs = matchingFromMessages.map(\.dateTs).min()
        let fallbackLastTs = matchingFromMessages.map(\.dateTs).max()

        let totalCount: UInt64
        let unreadCount: UInt64
        let attachmentCount: UInt64
        let firstSeenTs: Int64?
        let lastSeenTs: Int64?

        if let profile {
            totalCount = profile.totalMessages
            unreadCount = profile.unreadMessages
            attachmentCount = profile.attachmentCount
            firstSeenTs = profile.firstSeenTs ?? fallbackFirstTs
            lastSeenTs = profile.lastSeenTs ?? fallbackLastTs
        } else {
            totalCount = UInt64(matchingFromMessages.count)
            unreadCount = UInt64(matchingFromMessages.filter { !$0.isRead }.count)
            attachmentCount = UInt64(matchingFromMessages.filter(\.hasAttachments).count)
            firstSeenTs = fallbackFirstTs
            lastSeenTs = fallbackLastTs
        }

        let unreadRatioPercent = ratioPercent(numerator: unreadCount, denominator: totalCount)
        let attachmentRatioPercent = ratioPercent(numerator: attachmentCount, denominator: totalCount)
        let cadence = cadenceTier(
            totalMessages: totalCount,
            firstSeenTs: firstSeenTs,
            lastSeenTs: lastSeenTs,
            nowTs: nowTs
        )

        let colleagues = discoverColleagues(
            normalizedSender: normalizedSender,
            organizationDomain: organizationDomain,
            profileColleagues: profile?.colleagues ?? [],
            knownContacts: knownContacts,
            loadedMessages: loadedMessages
        )

        return SenderRelationshipInsights(
            cadence: cadence,
            organizationDomain: organizationDomain,
            colleagues: colleagues,
            unreadRatioPercent: unreadRatioPercent,
            attachmentRatioPercent: attachmentRatioPercent,
            firstSeenTs: firstSeenTs,
            lastSeenTs: lastSeenTs
        )
    }

    /// Formats a clean Markdown relationship brief suitable for notes, issues, or CRM export.
    public static func formatMarkdownBrief(
        displayName: String,
        senderAddr: String,
        isVip: Bool,
        profile: SenderProfile?,
        insights: SenderRelationshipInsights,
        privateNote: String,
        localeCode: String
    ) -> String {
        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let headingName = trimmedName.isEmpty ? senderAddr : trimmedName
        let yesNo = SenderRelationshipL10n.string(
            isVip ? "dossier.brief.yes" : "dossier.brief.no",
            localeCode: localeCode
        )
        let totalMessages = profile?.totalMessages ?? 0

        var lines: [String] = [
            "## \(SenderRelationshipL10n.string("dossier.brief.heading", localeCode: localeCode)): \(headingName)",
            "- **\(SenderRelationshipL10n.string("dossier.brief.email", localeCode: localeCode))**: \(senderAddr)",
            "- **\(SenderRelationshipL10n.string("dossier.brief.vip", localeCode: localeCode))**: \(yesNo)",
            "- **\(SenderRelationshipL10n.string("dossier.brief.cadence", localeCode: localeCode))**: \(insights.cadence.localizedTitle(localeCode: localeCode))",
            "- **\(SenderRelationshipL10n.string("dossier.brief.messages", localeCode: localeCode))**: \(totalMessages) (\(SenderRelationshipL10n.string("dossier.brief.unread_ratio", localeCode: localeCode)): \(insights.unreadRatioPercent)%, \(SenderRelationshipL10n.string("dossier.brief.attachment_ratio", localeCode: localeCode)): \(insights.attachmentRatioPercent)%)",
        ]

        if let domain = insights.organizationDomain {
            lines.append("- **\(SenderRelationshipL10n.string("dossier.brief.organization", localeCode: localeCode))**: @\(domain)")
            if !insights.colleagues.isEmpty {
                let colleagueText = insights.colleagues.map { item in
                    let label = item.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                    return label.isEmpty ? item.email : "\(label) <\(item.email)>"
                }.joined(separator: ", ")
                lines.append("- **\(SenderRelationshipL10n.string("dossier.brief.colleagues", localeCode: localeCode))**: \(colleagueText)")
            }
        }

        let trimmedNote = privateNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedNote.isEmpty {
            lines.append("- **\(SenderRelationshipL10n.string("dossier.brief.private_note", localeCode: localeCode))**: \(trimmedNote)")
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Private Helpers

    private static func ratioPercent(numerator: UInt64, denominator: UInt64) -> Int {
        guard denominator > 0 else { return 0 }
        let clamped = min(numerator, denominator)
        return min(100, Int((Double(clamped) / Double(denominator) * 100.0).rounded()))
    }

    private static func discoverColleagues(
        normalizedSender: String,
        organizationDomain: String?,
        profileColleagues: [SenderProfileColleague],
        knownContacts: [ContactSuggestion],
        loadedMessages: [MessageSummary]
    ) -> [SenderColleagueSummary] {
        guard let domain = organizationDomain else { return [] }

        var namesByEmail: [String: String] = [:]
        var profileCountsByEmail: [String: Int] = [:]
        var contactCountsByEmail: [String: Int] = [:]
        var messageIdsByEmail: [String: Set<String>] = [:]

        for colleague in profileColleagues {
            let norm = normalizeEmail(colleague.email)
            guard isEligibleColleague(norm, targetDomain: domain, excludingSender: normalizedSender) else {
                continue
            }
            let cleanName = ContactsDirectoryBuilder.cleanDisplayName(colleague.displayName, email: norm)
            namesByEmail[norm] = preferRicherName(existing: namesByEmail[norm] ?? "", candidate: cleanName, email: norm)
            let clampedCount = colleague.messageCount > UInt64(Int.max) ? Int.max : Int(colleague.messageCount)
            profileCountsByEmail[norm] = max(profileCountsByEmail[norm] ?? 0, max(1, clampedCount))
        }

        for contact in knownContacts {
            let norm = normalizeEmail(contact.email)
            guard isEligibleColleague(norm, targetDomain: domain, excludingSender: normalizedSender) else {
                continue
            }
            let cleanName = ContactsDirectoryBuilder.cleanDisplayName(contact.displayName, email: norm)
            namesByEmail[norm] = preferRicherName(existing: namesByEmail[norm] ?? "", candidate: cleanName, email: norm)
            contactCountsByEmail[norm] = max(contactCountsByEmail[norm] ?? 0, max(1, contact.interactionCount))
        }

        for msg in loadedMessages {
            var addresses = [msg.from]
            addresses.append(contentsOf: msg.to)
            for addr in addresses {
                let norm = normalizeEmail(addr.address)
                guard isEligibleColleague(norm, targetDomain: domain, excludingSender: normalizedSender) else {
                    continue
                }
                let cleanName = ContactsDirectoryBuilder.cleanDisplayName(addr.name, email: norm)
                namesByEmail[norm] = preferRicherName(existing: namesByEmail[norm] ?? "", candidate: cleanName, email: norm)
                messageIdsByEmail[norm, default: []].insert(msg.id)
            }
        }

        let allEmails = Set(profileCountsByEmail.keys)
            .union(contactCountsByEmail.keys)
            .union(messageIdsByEmail.keys)
        var summaries: [SenderColleagueSummary] = allEmails.map { email in
            let count = max(
                profileCountsByEmail[email] ?? 0,
                contactCountsByEmail[email] ?? 0,
                messageIdsByEmail[email]?.count ?? 0
            )
            return SenderColleagueSummary(
                displayName: namesByEmail[email] ?? "",
                email: email,
                messageCount: max(1, count)
            )
        }

        summaries.sort { lhs, rhs in
            if lhs.messageCount != rhs.messageCount {
                return lhs.messageCount > rhs.messageCount
            }
            let lhsName = lhs.displayName.isEmpty ? lhs.email : lhs.displayName
            let rhsName = rhs.displayName.isEmpty ? rhs.email : rhs.displayName
            let cmp = lhsName.localizedCaseInsensitiveCompare(rhsName)
            if cmp != .orderedSame {
                return cmp == .orderedAscending
            }
            return lhs.email < rhs.email
        }

        return Array(summaries.prefix(maxColleagues))
    }

    private static func isEligibleColleague(
        _ normalizedEmail: String,
        targetDomain: String,
        excludingSender senderEmail: String
    ) -> Bool {
        guard !normalizedEmail.isEmpty,
              normalizedEmail != senderEmail,
              ContactsDirectoryBuilder.isValidContactEmail(normalizedEmail),
              let atIdx = normalizedEmail.lastIndex(of: "@") else {
            return false
        }
        let localPart = String(normalizedEmail[..<atIdx])
        let domain = String(normalizedEmail[normalizedEmail.index(after: atIdx)...])
        guard domain == targetDomain else { return false }
        if automatedLocalPartExact.contains(localPart) {
            return false
        }
        if automatedLocalPartPrefixes.contains(where: { localPart.hasPrefix($0) }) {
            return false
        }
        return true
    }

    private static func preferRicherName(existing: String, candidate: String, email: String) -> String {
        let cleanExisting = ContactsDirectoryBuilder.cleanDisplayName(existing, email: email)
        let cleanCandidate = ContactsDirectoryBuilder.cleanDisplayName(candidate, email: email)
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
}
