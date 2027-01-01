import Foundation
import PlumeModels

public enum ContactGroupDefaultRole: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case to
    case cc
    case bcc

    public var id: String { rawValue }
}

public enum ContactGroupColor: String, Codable, CaseIterable, Identifiable, Sendable, Hashable {
    case blue
    case indigo
    case emerald
    case amber
    case rose
    case slate

    public var id: String { rawValue }
}

public struct ContactGroupRecord: Identifiable, Codable, Equatable, Sendable, Hashable {
    public var id: UUID
    public var name: String
    public var handle: String
    public var color: ContactGroupColor
    public var defaultRole: ContactGroupDefaultRole
    public var members: [String]
    public var updatedAtTs: Int64

    public init(
        id: UUID = UUID(),
        name: String,
        handle: String,
        color: ContactGroupColor = .blue,
        defaultRole: ContactGroupDefaultRole = .to,
        members: [String] = [],
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.handle = Self.normalizeHandle(handle)
        self.color = color
        self.defaultRole = defaultRole
        self.members = Self.normalizeMembers(members)
        self.updatedAtTs = updatedAtTs
    }

    public var handleTag: String {
        "@\(handle)"
    }

    public static func normalizeHandle(_ raw: String) -> String {
        let stripped = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .drop(while: { $0 == "@" })
        let lower = String(stripped).lowercased()

        var chars: [Character] = []
        var lastWasHyphen = false
        for ch in lower {
            if (ch >= "a" && ch <= "z") || (ch >= "0" && ch <= "9") || ch == "_" {
                chars.append(ch)
                lastWasHyphen = false
            } else if ch == "-" || ch.isWhitespace || ch == "." || ch == "/" {
                if !chars.isEmpty && !lastWasHyphen {
                    chars.append("-")
                    lastWasHyphen = true
                }
            }
        }

        let trimmed = String(chars).trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return String(trimmed.prefix(40))
    }

    public static func deriveHandle(from name: String) -> String {
        let direct = normalizeHandle(name)
        if isValidHandle(direct) {
            return direct
        }
        let latinized = name
            .applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? ""
        let normalizedLatin = normalizeHandle(latinized)
        if isValidHandle(normalizedLatin) {
            return normalizedLatin
        }
        return "group"
    }

    public static func isValidHandle(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let withoutAt = trimmed.hasPrefix("@") ? String(trimmed.dropFirst()) : trimmed
        let normalized = normalizeHandle(withoutAt)
        guard !withoutAt.isEmpty, normalized == withoutAt.lowercased() else {
            return false
        }
        return isValidNormalizedHandle(normalized)
    }

    public static func isValidNormalizedHandle(_ normalized: String) -> Bool {
        guard !normalized.isEmpty, normalized.count <= 40 else { return false }
        let hasAlnum = normalized.unicodeScalars.contains { scalar in
            (scalar >= "a" && scalar <= "z") || (scalar >= "0" && scalar <= "9")
        }
        guard hasAlnum else { return false }
        return normalized.unicodeScalars.allSatisfy { scalar in
            (scalar >= "a" && scalar <= "z")
                || (scalar >= "0" && scalar <= "9")
                || scalar == "_"
                || scalar == "-"
        }
    }

    public static func memberEmail(from rawRecipient: String) -> String? {
        let trimmed = rawRecipient.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let norm = ContactsDirectoryBuilder.normalizeEmail(trimmed)
        guard ContactsDirectoryBuilder.isValidContactEmail(norm) else { return nil }
        return norm
    }

    public static func formatMemberRecipient(_ rawRecipient: String) -> String? {
        let trimmed = rawRecipient.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parsed = AccountOnboardingHelper.parseRecipientAddress(trimmed)
        let normEmail = ContactsDirectoryBuilder.normalizeEmail(parsed?.address ?? trimmed)
        guard ContactsDirectoryBuilder.isValidContactEmail(normEmail) else { return nil }
        let cleanName = ContactsDirectoryBuilder.cleanDisplayName(parsed?.name, email: normEmail)
        return ContactSuggestion(
            email: normEmail,
            displayName: cleanName,
            interactionCount: 1,
            lastUsedTs: 0,
            isPinned: false,
            source: .manual
        ).formattedRecipient
    }

    public static func normalizeMembers(_ rawMembers: [String]) -> [String] {
        var result: [String] = []
        var seenEmails = Set<String>()
        for raw in rawMembers {
            let parts = AccountOnboardingHelper.splitRecipientList(raw)
            let candidates = parts.isEmpty ? [raw] : parts
            for candidate in candidates {
                guard let formatted = formatMemberRecipient(candidate),
                      let email = memberEmail(from: formatted) else {
                    continue
                }
                if seenEmails.insert(email).inserted {
                    result.append(formatted)
                }
            }
        }
        return result
    }
}

public struct ContactGroupExpansionResult: Equatable, Sendable {
    public let addedRecipients: [String]
    public let skippedDuplicateCount: Int
    public let totalMemberCount: Int

    public init(addedRecipients: [String], skippedDuplicateCount: Int, totalMemberCount: Int) {
        self.addedRecipients = addedRecipients
        self.skippedDuplicateCount = skippedDuplicateCount
        self.totalMemberCount = totalMemberCount
    }
}

public enum ContactGroupExpander: Sendable {
    public static func expand(
        group: ContactGroupRecord,
        existingTokens: [String],
        existingOtherFieldEmails: Set<String> = []
    ) -> ContactGroupExpansionResult {
        var seenEmails = Set<String>()

        for token in existingTokens {
            for parsed in AccountOnboardingHelper.parseRecipientAddresses(token) {
                let norm = ContactsDirectoryBuilder.normalizeEmail(parsed.address)
                if ContactsDirectoryBuilder.isValidContactEmail(norm) {
                    seenEmails.insert(norm)
                }
            }
        }
        for rawEmail in existingOtherFieldEmails {
            for parsed in AccountOnboardingHelper.parseRecipientAddresses(rawEmail) {
                let norm = ContactsDirectoryBuilder.normalizeEmail(parsed.address)
                if ContactsDirectoryBuilder.isValidContactEmail(norm) {
                    seenEmails.insert(norm)
                }
            }
        }

        var added: [String] = []
        var skipped = 0
        var total = 0

        for rawMember in group.members {
            guard let formatted = ContactGroupRecord.formatMemberRecipient(rawMember),
                  let email = ContactGroupRecord.memberEmail(from: formatted) else {
                continue
            }
            total += 1
            if seenEmails.insert(email).inserted {
                added.append(formatted)
            } else {
                skipped += 1
            }
        }

        return ContactGroupExpansionResult(
            addedRecipients: added,
            skippedDuplicateCount: skipped,
            totalMemberCount: total
        )
    }

    public static func extractEmails(from rawList: String) -> Set<String> {
        var result = Set<String>()
        for parsed in AccountOnboardingHelper.parseRecipientAddresses(rawList) {
            let norm = ContactsDirectoryBuilder.normalizeEmail(parsed.address)
            if ContactsDirectoryBuilder.isValidContactEmail(norm) {
                result.insert(norm)
            }
        }
        return result
    }
}
