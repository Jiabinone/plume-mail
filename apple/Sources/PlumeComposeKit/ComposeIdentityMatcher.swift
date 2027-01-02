import Foundation
import PlumeModels

/// Input snapshot evaluated by ``ComposeIdentityMatcher`` for the compose header.
public struct ComposeIdentityInput: Sendable, Equatable {
    public var currentAccountId: String
    public var to: String
    public var cc: String
    public var bcc: String
    public var accounts: [AccountInfo]

    public init(
        currentAccountId: String,
        to: String,
        cc: String = "",
        bcc: String = "",
        accounts: [AccountInfo]
    ) {
        self.currentAccountId = currentAccountId
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.accounts = accounts
    }
}

/// Recommendation to switch the compose `From` account to match recipient organization domains.
public struct IdentitySwitchRecommendation: Codable, Sendable, Equatable, Hashable {
    public var accountId: String
    public var displayName: String
    public var emailAddress: String
    public var accountColor: AccountColor
    public var matchedDomain: String
    public var matchedRecipientCount: Int
    public var matchedRecipients: [String]

    public init(
        accountId: String,
        displayName: String,
        emailAddress: String,
        accountColor: AccountColor,
        matchedDomain: String,
        matchedRecipientCount: Int,
        matchedRecipients: [String]
    ) {
        self.accountId = accountId
        self.displayName = displayName
        self.emailAddress = emailAddress
        self.accountColor = accountColor
        self.matchedDomain = matchedDomain
        self.matchedRecipientCount = matchedRecipientCount
        self.matchedRecipients = matchedRecipients
    }
}

/// Breakdown of internal vs. external recipient domains relative to a non-freemail `From` account.
public struct AudienceDomainBreakdown: Sendable, Equatable, Hashable {
    public var internalDomain: String
    public var internalCount: Int
    public var externalCount: Int
    public var internalRecipients: [String]
    public var externalRecipients: [String]
    public var externalDomains: [String]

    public init(
        internalDomain: String,
        internalCount: Int,
        externalCount: Int,
        internalRecipients: [String],
        externalRecipients: [String],
        externalDomains: [String]
    ) {
        self.internalDomain = internalDomain
        self.internalCount = internalCount
        self.externalCount = externalCount
        self.internalRecipients = internalRecipients
        self.externalRecipients = externalRecipients
        self.externalDomains = externalDomains
    }

    public func recipients(forExternalDomain domain: String) -> [String] {
        let normalizedDomain = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return externalRecipients.filter {
            ComposeIdentityMatcher.extractDomain(from: $0) == normalizedDomain
        }
    }

    public func recipientCount(forExternalDomain domain: String) -> Int {
        recipients(forExternalDomain: domain).count
    }
}

/// Deterministic output of evaluating the current `From` identity against `To`/`Cc`/`Bcc` recipients.
public struct ComposeIdentityEvaluation: Sendable, Equatable {
    public var currentAccount: AccountInfo?
    public var recipientAddresses: [String]
    public var recipientDomains: [String]
    public var recommendation: IdentitySwitchRecommendation?
    public var audience: AudienceDomainBreakdown?
    public var dismissKey: String?

    public init(
        currentAccount: AccountInfo?,
        recipientAddresses: [String],
        recipientDomains: [String],
        recommendation: IdentitySwitchRecommendation?,
        audience: AudienceDomainBreakdown?,
        dismissKey: String?
    ) {
        self.currentAccount = currentAccount
        self.recipientAddresses = recipientAddresses
        self.recipientDomains = recipientDomains
        self.recommendation = recommendation
        self.audience = audience
        self.dismissKey = dismissKey
    }
}

/// Zero-latency local matcher that detects `From` / recipient domain mismatches and
/// summarizes internal vs. external recipient domains.
public enum ComposeIdentityMatcher: Sendable {
    /// Canonical consumer/freemail domain set shared with ``SenderRelationshipEngine``.
    public static let freemailDomains: Set<String> = SenderRelationshipEngine.freemailDomains

    public static func isFreemailDomain(_ domain: String) -> Bool {
        let normalized = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return freemailDomains.contains(normalized)
    }

    public static func extractDomain(from email: String) -> String? {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard AccountOnboardingHelper.isValidEmail(normalized),
              let atIdx = normalized.lastIndex(of: "@") else {
            return nil
        }
        let domain = String(normalized[normalized.index(after: atIdx)...])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return domain.isEmpty ? nil : domain
    }

    /// Parses RFC 5322 recipients from `To`, `Cc`, and `Bcc`, keeping valid emails deduplicated case-insensitively.
    public static func extractNormalizedRecipients(to: String, cc: String, bcc: String) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        let fields = [to, cc, bcc]
        for field in fields where !field.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            for parsed in AccountOnboardingHelper.parseRecipientAddresses(field) {
                let normalized = parsed.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                guard AccountOnboardingHelper.isValidEmail(normalized),
                      seen.insert(normalized).inserted else {
                    continue
                }
                result.append(normalized)
            }
        }
        return result
    }

    public static func makeDismissKey(
        currentAccountId: String,
        recommendedAccountId: String,
        sortedRecipientDomains: [String]
    ) -> String {
        "\(currentAccountId)|\(recommendedAccountId)|\(sortedRecipientDomains.joined(separator: ","))"
    }

    public static func evaluate(_ input: ComposeIdentityInput) -> ComposeIdentityEvaluation {
        let recipients = extractNormalizedRecipients(to: input.to, cc: input.cc, bcc: input.bcc)
        let sortedDomains = Array(Set(recipients.compactMap { extractDomain(from: $0) })).sorted()
        let currentAccount = input.accounts.first(where: { $0.id == input.currentAccountId })
            ?? input.accounts.first(where: \.enabled)
            ?? input.accounts.first

        guard let currentAccount, !recipients.isEmpty else {
            return ComposeIdentityEvaluation(
                currentAccount: currentAccount,
                recipientAddresses: recipients,
                recipientDomains: sortedDomains,
                recommendation: nil,
                audience: nil,
                dismissKey: nil
            )
        }

        let currentDomain = extractDomain(from: currentAccount.email.address)
        let currentMatchesNonFreemailRecipient: Bool = {
            guard let currentDomain, !isFreemailDomain(currentDomain) else { return false }
            return sortedDomains.contains(currentDomain)
        }()

        var recommendation: IdentitySwitchRecommendation? = nil
        if !currentMatchesNonFreemailRecipient {
            for candidate in input.accounts where candidate.enabled && candidate.id != currentAccount.id {
                guard let candidateDomain = extractDomain(from: candidate.email.address),
                      !isFreemailDomain(candidateDomain) else {
                    continue
                }
                let matched = recipients.filter { extractDomain(from: $0) == candidateDomain }
                guard !matched.isEmpty else { continue }
                if let existing = recommendation, matched.count <= existing.matchedRecipientCount {
                    continue
                }
                recommendation = IdentitySwitchRecommendation(
                    accountId: candidate.id,
                    displayName: candidate.displayName,
                    emailAddress: candidate.email.address,
                    accountColor: candidate.color,
                    matchedDomain: candidateDomain,
                    matchedRecipientCount: matched.count,
                    matchedRecipients: matched
                )
            }
        }

        var audience: AudienceDomainBreakdown? = nil
        if let internalDomain = currentDomain, !isFreemailDomain(internalDomain) {
            let internalRecipients = recipients.filter { extractDomain(from: $0) == internalDomain }
            let externalRecipients = recipients.filter { extractDomain(from: $0) != internalDomain }
            if !externalRecipients.isEmpty {
                let externalDomains = Array(
                    Set(externalRecipients.compactMap { extractDomain(from: $0) })
                ).sorted()
                audience = AudienceDomainBreakdown(
                    internalDomain: internalDomain,
                    internalCount: internalRecipients.count,
                    externalCount: externalRecipients.count,
                    internalRecipients: internalRecipients,
                    externalRecipients: externalRecipients,
                    externalDomains: externalDomains
                )
            }
        }

        let dismissKey = recommendation.map {
            makeDismissKey(
                currentAccountId: currentAccount.id,
                recommendedAccountId: $0.accountId,
                sortedRecipientDomains: sortedDomains
            )
        }

        return ComposeIdentityEvaluation(
            currentAccount: currentAccount,
            recipientAddresses: recipients,
            recipientDomains: sortedDomains,
            recommendation: recommendation,
            audience: audience,
            dismissKey: dismissKey
        )
    }
}
