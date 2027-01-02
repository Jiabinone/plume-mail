import Foundation
import PlumeModels

// MARK: - Parent Email Context

/// Lightweight parent-thread metadata passed from `IndexedAttachmentItem` and `AppStore`
/// into `ZipArchiveAiEngine` without leaking UI or store types into `PlumeAttachmentsKit`.
public struct ZipAiParentContext: Codable, Sendable, Equatable, Hashable {
    public var subject: String
    public var senderName: String
    public var senderEmail: String
    public var snippet: String

    public init(
        subject: String = "",
        senderName: String = "",
        senderEmail: String = "",
        snippet: String = ""
    ) {
        self.subject = subject
        self.senderName = senderName
        self.senderEmail = senderEmail
        self.snippet = snippet
    }
}

// MARK: - Drawer Tabs & Extraction Guidance

/// Top-level tab inside `ZipArchiveAiManifestDrawerView`.
public enum ZipAiDrawerTab: String, Codable, Sendable, CaseIterable, Identifiable {
    case audit
    case bilingual

    public var id: String { rawValue }

    public var l10nKey: String { "zip_ai.tab.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .audit: "checklist.checked"
        case .bilingual: "globe"
        }
    }
}

/// Overall extraction guidance synthesized from ZIP Threat Radar findings and parent email context.
public enum ZipAiExtractionGuidance: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case safeAll = "safe_all"
    case selectiveSafeOnly = "selective_safe_only"
    case quarantineReject = "quarantine_reject"

    public var id: String { rawValue }

    public var sortRank: Int {
        switch self {
        case .safeAll: 0
        case .selectiveSafeOnly: 1
        case .quarantineReject: 2
        }
    }

    public var l10nKey: String { "zip_ai.guidance.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .safeAll: "checkmark.shield.fill"
        case .selectiveSafeOnly: "exclamationmark.triangle.fill"
        case .quarantineReject: "xmark.shield.fill"
        }
    }
}

// MARK: - Manifest Brief & Deliverable Audit Models

/// Grouped deliverable category rollup inside an AI ZIP Manifest Brief.
public struct ZipAiCategoryRollup: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var categoryName: String
    public var fileCount: Int
    public var summary: String

    public init(
        id: String = UUID().uuidString,
        categoryName: String,
        fileCount: Int,
        summary: String
    ) {
        self.id = id
        self.categoryName = categoryName
        self.fileCount = fileCount
        self.summary = summary
    }
}

/// Plain-language forensic explanation for a flagged ZIP entry, linked back to `ZipEntryInfo.id`.
public struct ZipAiFindingInsight: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var entryId: Int?
    public var entryPath: String
    public var severity: ZipRiskSeverity
    public var plainExplanation: String
    public var recommendedAction: String

    public init(
        id: String = UUID().uuidString,
        entryId: Int?,
        entryPath: String,
        severity: ZipRiskSeverity,
        plainExplanation: String,
        recommendedAction: String
    ) {
        self.id = id
        self.entryId = entryId
        self.entryPath = entryPath
        self.severity = severity
        self.plainExplanation = plainExplanation
        self.recommendedAction = recommendedAction
    }
}

/// Verification state for an expected deliverable item inside the archive.
public enum ZipAiDeliverableStatus: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case present
    case missingSuspected = "missing_suspected"
    case needsReview = "needs_review"

    public var id: String { rawValue }

    public var l10nKey: String { "zip_ai.check_status.\(rawValue)" }

    public var sfSymbolName: String {
        switch self {
        case .present: "checkmark.circle.fill"
        case .missingSuspected: "questionmark.circle.fill"
        case .needsReview: "exclamationmark.circle.fill"
        }
    }
}

/// Single completeness or mismatch audit check derived from archive entries + parent email context.
public struct ZipAiDeliverableCheck: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var label: String
    public var status: ZipAiDeliverableStatus
    public var note: String
    public var matchedEntryId: Int?

    public init(
        id: String = UUID().uuidString,
        label: String,
        status: ZipAiDeliverableStatus,
        note: String,
        matchedEntryId: Int? = nil
    ) {
        self.id = id
        self.label = label
        self.status = status
        self.note = note
        self.matchedEntryId = matchedEntryId
    }
}

/// Complete AI Manifest Intelligence & Deliverable Audit brief for a ZIP archive.
public struct ZipAiManifestBrief: Codable, Sendable, Equatable {
    public var packageType: String
    public var headline: String
    public var summary: String
    public var extractionGuidance: ZipAiExtractionGuidance
    public var guidanceRationale: String
    public var detectedSourceLanguage: String
    public var categories: [ZipAiCategoryRollup]
    public var riskInsights: [ZipAiFindingInsight]
    public var deliverableChecks: [ZipAiDeliverableCheck]
    public var generatedAt: Date
    public var fromCache: Bool
    public var isHeuristicFallback: Bool

    public init(
        packageType: String,
        headline: String,
        summary: String,
        extractionGuidance: ZipAiExtractionGuidance,
        guidanceRationale: String,
        detectedSourceLanguage: String,
        categories: [ZipAiCategoryRollup],
        riskInsights: [ZipAiFindingInsight],
        deliverableChecks: [ZipAiDeliverableCheck],
        generatedAt: Date = Date(),
        fromCache: Bool = false,
        isHeuristicFallback: Bool = false
    ) {
        self.packageType = packageType
        self.headline = headline
        self.summary = summary
        self.extractionGuidance = extractionGuidance
        self.guidanceRationale = guidanceRationale
        self.detectedSourceLanguage = detectedSourceLanguage
        self.categories = categories
        self.riskInsights = riskInsights
        self.deliverableChecks = deliverableChecks
        self.generatedAt = generatedAt
        self.fromCache = fromCache
        self.isHeuristicFallback = isHeuristicFallback
    }
}

// MARK: - Bilingual Filename & Path Translation Models

/// Batch-translated ZIP entry paths keyed by `ZipEntryInfo.id`, preserving extensions and delimiters.
public struct ZipAiFilenameTranslation: Codable, Sendable, Equatable {
    public var targetLanguage: TranslationTargetLanguage
    public var translatedPathsByEntryId: [Int: String]
    public var glossaryTermsApplied: Int
    public var wasTruncated: Bool
    public var generatedAt: Date
    public var fromCache: Bool

    public init(
        targetLanguage: TranslationTargetLanguage,
        translatedPathsByEntryId: [Int: String],
        glossaryTermsApplied: Int = 0,
        wasTruncated: Bool = false,
        generatedAt: Date = Date(),
        fromCache: Bool = false
    ) {
        self.targetLanguage = targetLanguage
        self.translatedPathsByEntryId = translatedPathsByEntryId
        self.glossaryTermsApplied = glossaryTermsApplied
        self.wasTruncated = wasTruncated
        self.generatedAt = generatedAt
        self.fromCache = fromCache
    }
}

// MARK: - Cross-Language Archive Reply Studio Models

/// User intent when replying to the sender of a ZIP deliverable package.
public enum ZipAiReplyIntent: String, Codable, Sendable, CaseIterable, Identifiable {
    case confirmReceipt = "confirm_receipt"
    case requestMissing = "request_missing"
    case flagUnsafeReupload = "flag_unsafe_reupload"
    case clarifyVersion = "clarify_version"

    public var id: String { rawValue }

    public var l10nKey: String { "zip_ai.intent.\(rawValue)" }
    public var descL10nKey: String { "zip_ai.intent.\(rawValue).desc" }

    public var sfSymbolName: String {
        switch self {
        case .confirmReceipt: "checkmark.seal.fill"
        case .requestMissing: "doc.badge.plus"
        case .flagUnsafeReupload: "exclamationmark.shield.fill"
        case .clarifyVersion: "questionmark.folder.fill"
        }
    }
}

/// Stylistic register for cross-language ZIP reply drafts.
public enum ZipAiReplyTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case diplomatic
    case direct
    case complianceStrict = "compliance_strict"

    public var id: String { rawValue }

    public var l10nKey: String { "zip_ai.tone.\(rawValue)" }
}

/// Single fact token verified by the Manifest Fact Guard.
public struct ZipAiFactGuardToken: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var token: String
    public var isVerified: Bool

    public init(id: String = UUID().uuidString, token: String, isVerified: Bool) {
        self.id = id
        self.token = token
        self.isVerified = isVerified
    }
}

/// Verification result confirming that archive name and selected/flagged entry filenames survive verbatim.
public struct ZipAiFactGuardResult: Codable, Sendable, Equatable {
    public var verifiedTokens: [String]
    public var missingTokens: [String]

    public init(verifiedTokens: [String] = [], missingTokens: [String] = []) {
        self.verifiedTokens = verifiedTokens
        self.missingTokens = missingTokens
    }

    public var totalCount: Int { verifiedTokens.count + missingTokens.count }
    public var isAllVerified: Bool { !verifiedTokens.isEmpty && missingTokens.isEmpty }

    public var tokenItems: [ZipAiFactGuardToken] {
        let verified = verifiedTokens.enumerated().map { idx, tok in
            ZipAiFactGuardToken(id: "v-\(idx)-\(tok.prefix(16))", token: tok, isVerified: true)
        }
        let missing = missingTokens.enumerated().map { idx, tok in
            ZipAiFactGuardToken(id: "m-\(idx)-\(tok.prefix(16))", token: tok, isVerified: false)
        }
        return verified + missing
    }
}

/// Generated cross-language reply draft with live back-translation and Manifest Fact Guard status.
public struct ZipAiReplyDraft: Codable, Sendable, Equatable {
    public var intent: ZipAiReplyIntent
    public var tone: ZipAiReplyTone
    public var targetLanguage: TranslationTargetLanguage
    public var nativeLanguage: TranslationTargetLanguage
    public var recipientEmail: String
    public var subject: String
    public var body: String
    public var backTranslationSubject: String
    public var backTranslationBody: String
    public var factGuard: ZipAiFactGuardResult

    public init(
        intent: ZipAiReplyIntent,
        tone: ZipAiReplyTone,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage,
        recipientEmail: String,
        subject: String,
        body: String,
        backTranslationSubject: String,
        backTranslationBody: String,
        factGuard: ZipAiFactGuardResult
    ) {
        self.intent = intent
        self.tone = tone
        self.targetLanguage = targetLanguage
        self.nativeLanguage = nativeLanguage
        self.recipientEmail = recipientEmail
        self.subject = subject
        self.body = body
        self.backTranslationSubject = backTranslationSubject
        self.backTranslationBody = backTranslationBody
        self.factGuard = factGuard
    }
}
