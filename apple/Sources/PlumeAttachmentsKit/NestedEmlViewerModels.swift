import Foundation
import PlumeModels

/// Active tab inside the Nested `.eml` Safe Viewer sheet.
public enum NestedEmlViewTab: String, CaseIterable, Identifiable, Sendable {
    case preview
    case headers
    case attachments
    case rawSource

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        switch self {
        case .preview:
            NestedEmlViewerL10n.string("nested_eml.tab.preview", localeCode: localeCode)
        case .headers:
            NestedEmlViewerL10n.string("nested_eml.tab.headers", localeCode: localeCode)
        case .attachments:
            NestedEmlViewerL10n.string("nested_eml.tab.attachments", localeCode: localeCode)
        case .rawSource:
            NestedEmlViewerL10n.string("nested_eml.tab.raw_source", localeCode: localeCode)
        }
    }
}

/// Unfolded RFC 5322 header key-value entry with security/auth highlighting metadata.
public struct NestedEmlHeaderEntry: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let value: String
    public let isSecurityRelevant: Bool

    public init(id: String, name: String, value: String, isSecurityRelevant: Bool) {
        self.id = id
        self.name = name
        self.value = value
        self.isSecurityRelevant = isSecurityRelevant
    }
}

/// Privacy and spoofing telemetry derived from a parsed nested `.eml` message.
public struct NestedEmlSecuritySummary: Equatable, Sendable {
    public let blockedRemoteImageCount: Int
    public let blockedScriptCount: Int
    public let replyToMismatch: Bool
    public let replyToAddress: String?
    public let authResultsSnippet: String?
    public let suspiciousHostHints: [String]
    public let hasRiskSignals: Bool

    public init(
        blockedRemoteImageCount: Int,
        blockedScriptCount: Int,
        replyToMismatch: Bool,
        replyToAddress: String?,
        authResultsSnippet: String?,
        suspiciousHostHints: [String],
        hasRiskSignals: Bool? = nil
    ) {
        self.blockedRemoteImageCount = blockedRemoteImageCount
        self.blockedScriptCount = blockedScriptCount
        self.replyToMismatch = replyToMismatch
        self.replyToAddress = replyToAddress
        self.authResultsSnippet = authResultsSnippet
        self.suspiciousHostHints = suspiciousHostHints
        self.hasRiskSignals = hasRiskSignals ?? (
            blockedRemoteImageCount > 0
                || blockedScriptCount > 0
                || replyToMismatch
                || !suspiciousHostHints.isEmpty
        )
    }

    public var totalBlockedTrackers: Int {
        blockedRemoteImageCount + blockedScriptCount
    }
}

/// Complete inspection output for a single nested `.eml` (`message/rfc822`) payload.
public struct NestedEmlInspection: Equatable, Sendable {
    public let fileName: String
    public let depth: Int
    public let maxDepth: Int
    public let sizeBytes: Int
    public let isTruncated: Bool
    public let warnings: [String]
    public let message: LocalArchiveMessage
    public let headers: [NestedEmlHeaderEntry]
    public let security: NestedEmlSecuritySummary
    public let isDemoSample: Bool

    public init(
        fileName: String,
        depth: Int,
        maxDepth: Int,
        sizeBytes: Int,
        isTruncated: Bool,
        warnings: [String],
        message: LocalArchiveMessage,
        headers: [NestedEmlHeaderEntry],
        security: NestedEmlSecuritySummary,
        isDemoSample: Bool = false
    ) {
        self.fileName = fileName
        self.depth = depth
        self.maxDepth = maxDepth
        self.sizeBytes = sizeBytes
        self.isTruncated = isTruncated
        self.warnings = warnings
        self.message = message
        self.headers = headers
        self.security = security
        self.isDemoSample = isDemoSample
    }
}

/// Typed errors thrown when inspecting a nested `.eml` payload.
public enum NestedEmlError: Error, LocalizedError, Equatable, Sendable {
    case emptyData
    case maxDepthExceeded
    case parseFailed

    public func localizedMessage(localeCode: String, maxDepth: Int = NestedEmlViewerEngine.maxNestingDepth) -> String {
        switch self {
        case .emptyData:
            NestedEmlViewerL10n.string("nested_eml.error.empty_data", localeCode: localeCode)
        case .maxDepthExceeded:
            NestedEmlViewerL10n.format("nested_eml.error.max_depth", localeCode: localeCode, Int64(maxDepth))
        case .parseFailed:
            NestedEmlViewerL10n.string("nested_eml.error.parse_failed", localeCode: localeCode)
        }
    }

    public var errorDescription: String? {
        localizedMessage(localeCode: "en")
    }
}
