import Foundation
import PlumeModels

/// Overall or per-finding privacy sensitivity severity for a PDF attachment.
public enum PdfRiskSeverity: String, Codable, Sendable, CaseIterable, Comparable {
    case clean
    case low
    case medium
    case high

    private var rank: Int {
        switch self {
        case .clean: return 0
        case .low: return 1
        case .medium: return 2
        case .high: return 3
        }
    }

    public static func < (lhs: PdfRiskSeverity, rhs: PdfRiskSeverity) -> Bool {
        lhs.rank < rhs.rank
    }
}

/// Supported PDF document-info metadata attributes inspected and scrubbed locally.
public enum PdfMetadataFieldKind: String, Codable, Sendable, CaseIterable {
    case author
    case creator
    case producer
    case title
    case subject
    case keywords
    case creationDate
    case modificationDate

    /// Default privacy risk severity for each attribute kind.
    public var defaultSeverity: PdfRiskSeverity {
        switch self {
        case .author, .keywords:
            return .medium
        case .title, .subject, .creator, .producer, .creationDate, .modificationDate:
            return .low
        }
    }
}

/// A single non-empty metadata field extracted from a PDF's document attributes.
public struct PdfMetadataField: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let kind: PdfMetadataFieldKind
    public let rawKey: String
    public let value: String
    public let severity: PdfRiskSeverity

    public init(
        kind: PdfMetadataFieldKind,
        rawKey: String,
        value: String,
        severity: PdfRiskSeverity? = nil
    ) {
        self.id = kind.rawValue
        self.kind = kind
        self.rawKey = rawKey
        self.value = value
        self.severity = severity ?? kind.defaultSeverity
    }
}

/// A single annotation, sticky-note comment, or external-link finding on a PDF page.
public struct PdfAnnotationFinding: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let pageIndex: Int
    public let annotationType: String
    public let contentsPreview: String?
    public let userName: String?
    public let hasExternalLink: Bool
    public let severity: PdfRiskSeverity

    public init(
        id: String? = nil,
        pageIndex: Int,
        annotationType: String,
        contentsPreview: String? = nil,
        userName: String? = nil,
        hasExternalLink: Bool = false,
        severity: PdfRiskSeverity
    ) {
        self.id = id ?? "p\(pageIndex)-\(annotationType)-\(contentsPreview ?? "")-\(userName ?? "")"
        self.pageIndex = pageIndex
        self.annotationType = annotationType
        self.contentsPreview = contentsPreview
        self.userName = userName
        self.hasExternalLink = hasExternalLink
        self.severity = severity
    }
}

/// Complete local inspection report for a PDF attachment.
public struct PdfPrivacyInspectionReport: Codable, Sendable, Equatable {
    public let filename: String
    public let pageCount: Int
    public let byteSize: Int
    public let isEncrypted: Bool
    public let metadataFields: [PdfMetadataField]
    public let annotationFindings: [PdfAnnotationFinding]
    public let outlineBookmarkCount: Int
    public let formFieldCount: Int
    public let overallSeverity: PdfRiskSeverity
    public let sensitiveFieldCount: Int
    public let isAlreadyClean: Bool
    public let isDemoSample: Bool

    public init(
        filename: String,
        pageCount: Int,
        byteSize: Int,
        isEncrypted: Bool,
        metadataFields: [PdfMetadataField],
        annotationFindings: [PdfAnnotationFinding],
        outlineBookmarkCount: Int,
        formFieldCount: Int,
        overallSeverity: PdfRiskSeverity,
        sensitiveFieldCount: Int,
        isAlreadyClean: Bool,
        isDemoSample: Bool = false
    ) {
        self.filename = filename
        self.pageCount = pageCount
        self.byteSize = byteSize
        self.isEncrypted = isEncrypted
        self.metadataFields = metadataFields
        self.annotationFindings = annotationFindings
        self.outlineBookmarkCount = outlineBookmarkCount
        self.formFieldCount = formFieldCount
        self.overallSeverity = overallSeverity
        self.sensitiveFieldCount = sensitiveFieldCount
        self.isAlreadyClean = isAlreadyClean
        self.isDemoSample = isDemoSample
    }
}

/// User-configurable scrubbing policy for PDF sanitization.
public struct PdfScrubOptions: Codable, Sendable, Equatable {
    public var stripAuthorAndSubject: Bool
    public var stripSoftwareIdentity: Bool
    public var stripTimestamps: Bool
    public var removeCommentAnnotations: Bool
    public var stripOutlineBookmarks: Bool
    public var stripFormFields: Bool

    public init(
        stripAuthorAndSubject: Bool = true,
        stripSoftwareIdentity: Bool = true,
        stripTimestamps: Bool = true,
        removeCommentAnnotations: Bool = true,
        stripOutlineBookmarks: Bool = false,
        stripFormFields: Bool = false
    ) {
        self.stripAuthorAndSubject = stripAuthorAndSubject
        self.stripSoftwareIdentity = stripSoftwareIdentity
        self.stripTimestamps = stripTimestamps
        self.removeCommentAnnotations = removeCommentAnnotations
        self.stripOutlineBookmarks = stripOutlineBookmarks
        self.stripFormFields = stripFormFields
    }

    /// True if at least one sanitization rule is enabled.
    public var hasAnyEnabled: Bool {
        stripAuthorAndSubject
            || stripSoftwareIdentity
            || stripTimestamps
            || removeCommentAnnotations
            || stripOutlineBookmarks
            || stripFormFields
    }
}

/// Output of a local PDF scrubbing operation including before/after re-inspection.
public struct PdfScrubResult: Sendable, Equatable {
    public let data: Data
    public let suggestedFilename: String
    public let before: PdfPrivacyInspectionReport
    public let after: PdfPrivacyInspectionReport
    public let removedMetadataCount: Int
    public let removedAnnotationCount: Int
    public let removedOutlineCount: Int
    public let removedFormFieldCount: Int

    public init(
        data: Data,
        suggestedFilename: String,
        before: PdfPrivacyInspectionReport,
        after: PdfPrivacyInspectionReport,
        removedMetadataCount: Int,
        removedAnnotationCount: Int,
        removedOutlineCount: Int,
        removedFormFieldCount: Int = 0
    ) {
        self.data = data
        self.suggestedFilename = suggestedFilename
        self.before = before
        self.after = after
        self.removedMetadataCount = removedMetadataCount
        self.removedAnnotationCount = removedAnnotationCount
        self.removedOutlineCount = removedOutlineCount
        self.removedFormFieldCount = removedFormFieldCount
    }
}
