import Foundation
import PlumeModels

/// Visual and typographic preset for exported PDF thread case files.
public enum ThreadCaseFilePreset: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case legal
    case briefing
    case reimbursement

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .legal: "building.columns"
        case .briefing: "doc.text"
        case .reimbursement: "receipt"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ThreadCaseFileL10n.string("case_file.preset.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ThreadCaseFileL10n.string("case_file.preset.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Configuration options controlling case file structure, metadata visibility, and privacy redaction.
public struct ThreadCaseFileOptions: Sendable, Equatable, Hashable, Codable {
    public var preset: ThreadCaseFilePreset
    public var includeCover: Bool
    public var includeTOC: Bool
    public var includeParticipants: Bool
    public var includeAttachments: Bool
    public var includeHeaders: Bool
    public var redactPII: Bool
    public var caseTitle: String
    public var referenceNote: String

    public init(
        preset: ThreadCaseFilePreset = .legal,
        includeCover: Bool = true,
        includeTOC: Bool = true,
        includeParticipants: Bool = true,
        includeAttachments: Bool = true,
        includeHeaders: Bool = true,
        redactPII: Bool = false,
        caseTitle: String = "",
        referenceNote: String = ""
    ) {
        self.preset = preset
        self.includeCover = includeCover
        self.includeTOC = includeTOC
        self.includeParticipants = includeParticipants
        self.includeAttachments = includeAttachments
        self.includeHeaders = includeHeaders
        self.redactPII = redactPII
        self.caseTitle = caseTitle
        self.referenceNote = referenceNote
    }
}

/// Aggregated participant row in the case file participant roster.
public struct ThreadCaseFileParticipant: Identifiable, Sendable, Equatable, Hashable {
    public var id: String { email.lowercased() }
    public let displayName: String
    public let email: String
    public let domain: String
    public let messageCount: Int
    public let isExternal: Bool

    public init(
        displayName: String,
        email: String,
        domain: String,
        messageCount: Int,
        isExternal: Bool
    ) {
        self.displayName = displayName
        self.email = email
        self.domain = domain
        self.messageCount = messageCount
        self.isExternal = isExternal
    }
}

/// Flattened attachment manifest entry linked back to its chronological message index.
public struct ThreadCaseFileAttachmentRow: Identifiable, Sendable, Equatable, Hashable {
    public var id: String { "\(messageIndex):\(filename):\(sizeBytes)" }
    public let messageIndex: Int
    public let filename: String
    public let contentType: String
    public let sizeBytes: UInt64

    public init(
        messageIndex: Int,
        filename: String,
        contentType: String,
        sizeBytes: UInt64
    ) {
        self.messageIndex = messageIndex
        self.filename = filename
        self.contentType = contentType
        self.sizeBytes = sizeBytes
    }
}

/// Normalized chronological email entry included in the compiled PDF case file.
public struct ThreadCaseFileEntry: Identifiable, Sendable, Equatable, Hashable {
    public let id: String
    public let index: Int
    public let subject: String
    public let from: EmailAddress
    public let to: [EmailAddress]
    public let cc: [EmailAddress]
    public let dateTs: Int64
    public let messageIdHeader: String?
    public let bodyText: String
    public let attachments: [AttachmentMeta]
    public let redactionCount: Int

    public init(
        id: String,
        index: Int,
        subject: String,
        from: EmailAddress,
        to: [EmailAddress],
        cc: [EmailAddress],
        dateTs: Int64,
        messageIdHeader: String?,
        bodyText: String,
        attachments: [AttachmentMeta],
        redactionCount: Int
    ) {
        self.id = id
        self.index = index
        self.subject = subject
        self.from = from
        self.to = to
        self.cc = cc
        self.dateTs = dateTs
        self.messageIdHeader = messageIdHeader
        self.bodyText = bodyText
        self.attachments = attachments
        self.redactionCount = redactionCount
    }
}

/// Complete compiled thread case file ready for WKWebView preview, PDF export, and printing.
public struct ThreadCaseFileDocument: Sendable, Equatable {
    public let title: String
    public let preset: ThreadCaseFilePreset
    public let generatedAtTs: Int64
    public let dateRangeText: String
    public let participants: [ThreadCaseFileParticipant]
    public let entries: [ThreadCaseFileEntry]
    public let attachmentManifest: [ThreadCaseFileAttachmentRow]
    public let totalRedactionCount: Int
    public let html: String

    public init(
        title: String,
        preset: ThreadCaseFilePreset,
        generatedAtTs: Int64,
        dateRangeText: String,
        participants: [ThreadCaseFileParticipant],
        entries: [ThreadCaseFileEntry],
        attachmentManifest: [ThreadCaseFileAttachmentRow],
        totalRedactionCount: Int,
        html: String
    ) {
        self.title = title
        self.preset = preset
        self.generatedAtTs = generatedAtTs
        self.dateRangeText = dateRangeText
        self.participants = participants
        self.entries = entries
        self.attachmentManifest = attachmentManifest
        self.totalRedactionCount = totalRedactionCount
        self.html = html
    }
}
