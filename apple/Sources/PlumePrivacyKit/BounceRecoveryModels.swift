import Foundation
import PlumeModels

/// Classified SMTP/DSN bounce failure category.
public enum BounceFailureKind: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case hardBounce = "hard_bounce"
    case mailboxFull = "mailbox_full"
    case policyBlock = "policy_block"
    case softBounce = "soft_bounce"
    case unknown = "unknown"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .hardBounce: "xmark.octagon.fill"
        case .mailboxFull: "externaldrive.badge.exclamationmark"
        case .policyBlock: "shield.slash.fill"
        case .softBounce: "clock.arrow.2.circlepath"
        case .unknown: "exclamationmark.triangle.fill"
        }
    }

    public var severityRank: Int {
        switch self {
        case .hardBounce: 0
        case .policyBlock: 1
        case .mailboxFull: 2
        case .softBounce: 3
        case .unknown: 4
        }
    }

    public var shouldClearRecipientOnResend: Bool {
        self == .hardBounce
    }

    public func localizedTitle(localeCode: String) -> String {
        BounceRecoveryL10n.string("bounce.kind.\(rawValue)", localeCode: localeCode)
    }
}

/// Local contact hygiene resolution state for a bounce diagnostic item.
public enum BounceResolutionState: String, CaseIterable, Codable, Sendable, Hashable {
    case open = "open"
    case suppressed = "suppressed"
    case resolved = "resolved"

    public func localizedTitle(localeCode: String) -> String {
        BounceRecoveryL10n.string("bounce.state.\(rawValue)", localeCode: localeCode)
    }
}

/// Filter options shown in the Bounce & Contact Hygiene Radar sheet.
public enum BounceRecoveryFilter: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case all = "all"
    case hardBounce = "hard_bounce"
    case mailboxFull = "mailbox_full"
    case policyBlock = "policy_block"
    case softBounce = "soft_bounce"
    case suppressed = "suppressed"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        BounceRecoveryL10n.string("bounce.filter.\(rawValue)", localeCode: localeCode)
    }
}

/// Export file formats supported by the Bounce & Contact Hygiene Radar.
public enum BounceExportFormat: String, CaseIterable, Codable, Sendable, Identifiable, Hashable {
    case csv = "csv"
    case markdown = "markdown"

    public var id: String { rawValue }
}

/// Structured bounce/NDR diagnostic parsed deterministically from RFC 3464 or bilingual system bounces.
public struct BounceDiagnosticItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public let id: String
    public let messageId: String
    public let accountId: String
    public let bounceSender: String
    public let failedRecipient: String
    public let originalSubject: String
    public let smtpStatusCode: String?
    public let enhancedStatusCode: String?
    public let remoteMta: String?
    public let failureKind: BounceFailureKind
    public let diagnosticReason: String
    public let recommendedActionKey: String
    public let receivedAtTs: Int64
    public var resolutionState: BounceResolutionState
    public let isDemoSample: Bool

    public init(
        id: String,
        messageId: String,
        accountId: String,
        bounceSender: String,
        failedRecipient: String,
        originalSubject: String,
        smtpStatusCode: String?,
        enhancedStatusCode: String?,
        remoteMta: String?,
        failureKind: BounceFailureKind,
        diagnosticReason: String,
        recommendedActionKey: String,
        receivedAtTs: Int64,
        resolutionState: BounceResolutionState = .open,
        isDemoSample: Bool = false
    ) {
        self.id = id
        self.messageId = messageId
        self.accountId = accountId
        self.bounceSender = bounceSender
        self.failedRecipient = failedRecipient
        self.originalSubject = originalSubject
        self.smtpStatusCode = smtpStatusCode
        self.enhancedStatusCode = enhancedStatusCode
        self.remoteMta = remoteMta
        self.failureKind = failureKind
        self.diagnosticReason = diagnosticReason
        self.recommendedActionKey = recommendedActionKey
        self.receivedAtTs = receivedAtTs
        self.resolutionState = resolutionState
        self.isDemoSample = isDemoSample
    }

    /// Monospaced status code pill text combining SMTP and RFC 3463 enhanced status codes.
    public var formattedStatusBadge: String? {
        switch (smtpStatusCode, enhancedStatusCode) {
        case (.some(let smtp), .some(let enhanced)):
            return "\(smtp) · \(enhanced)"
        case (.some(let smtp), .none):
            return smtp
        case (.none, .some(let enhanced)):
            return enhanced
        case (.none, .none):
            return nil
        }
    }

    /// Deep link to the originating bounce email inside Plume Mail.
    public var deepLinkURL: String {
        "plume://message/\(messageId)"
    }
}

/// Aggregate KPI metrics for detected bounces across mailboxes.
public struct BounceSummary: Equatable, Codable, Sendable {
    public let totalCount: Int
    public let hardCount: Int
    public let softCount: Int
    public let mailboxFullCount: Int
    public let policyBlockCount: Int
    public let suppressedCount: Int
    public let resolvedCount: Int
    public let openCount: Int

    public init(
        totalCount: Int,
        hardCount: Int,
        softCount: Int,
        mailboxFullCount: Int,
        policyBlockCount: Int,
        suppressedCount: Int,
        resolvedCount: Int,
        openCount: Int
    ) {
        self.totalCount = totalCount
        self.hardCount = hardCount
        self.softCount = softCount
        self.mailboxFullCount = mailboxFullCount
        self.policyBlockCount = policyBlockCount
        self.suppressedCount = suppressedCount
        self.resolvedCount = resolvedCount
        self.openCount = openCount
    }

    public static let zero = BounceSummary(
        totalCount: 0,
        hardCount: 0,
        softCount: 0,
        mailboxFullCount: 0,
        policyBlockCount: 0,
        suppressedCount: 0,
        resolvedCount: 0,
        openCount: 0
    )
}

/// Immutable snapshot of locally stored bounce hygiene suppressions, resolutions, and notes.
public struct BounceHygieneSnapshot: Equatable, Codable, Sendable {
    public let suppressedRecipients: Set<String>
    public let resolvedMessageIds: Set<String>
    public let notes: [String: String]

    public init(
        suppressedRecipients: Set<String> = [],
        resolvedMessageIds: Set<String> = [],
        notes: [String: String] = [:]
    ) {
        self.suppressedRecipients = suppressedRecipients
        self.resolvedMessageIds = resolvedMessageIds
        self.notes = notes
    }

    public static let empty = BounceHygieneSnapshot()
}

/// Pre-filled compose payload generated from a bounce diagnostic when fixing and resending.
public struct BounceResendDraft: Equatable, Sendable {
    public let to: String
    public let subject: String
    public let body: String

    public init(to: String, subject: String, body: String) {
        self.to = to
        self.subject = subject
        self.body = body
    }
}
