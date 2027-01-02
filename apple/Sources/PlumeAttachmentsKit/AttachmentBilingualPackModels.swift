import Foundation
import PlumeModels

// MARK: - Selection Preset & Export Format

/// Quick-select preset for multi-attachment batch bilingual translation.
package enum AttachmentPackSelectionPreset: String, CaseIterable, Identifiable, Sendable {
    case allForeign = "all_foreign"
    case docsAndPdfs = "docs_and_pdfs"
    case latestFive = "latest_five"

    package var id: String { rawValue }

    package var systemImage: String {
        switch self {
        case .allForeign: "globe"
        case .docsAndPdfs: "doc.richtext"
        case .latestFive: "clock.arrow.circlepath"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        AttachmentBilingualPackL10n.string("bpack.preset.\(rawValue)", localeCode: localeCode)
    }
}

/// Supported dossier export formats for unified parallel bilingual output.
package enum AttachmentBilingualPackExportFormat: String, CaseIterable, Identifiable, Sendable {
    case markdown
    case html

    package var id: String { rawValue }

    package var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .html: "html"
        }
    }
}

// MARK: - Candidate Attachment Model

/// Wraps an `IndexedAttachmentItem` with its indexed or fallback text excerpt,
/// detected source language, and display metadata for batch translation selection.
package struct AttachmentPackItemCandidate: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let messageId: String
    package let filename: String
    package let contentType: String
    package let category: AttachmentCategory
    package let sizeBytes: Int64
    package let senderDisplay: String
    package let messageSubject: String
    package let messageDateTs: Int64
    package let excerpt: String
    package let isIndexedContent: Bool
    package let detectedLanguage: String

    package init(
        id: String,
        messageId: String,
        filename: String,
        contentType: String,
        category: AttachmentCategory,
        sizeBytes: Int64,
        senderDisplay: String,
        messageSubject: String,
        messageDateTs: Int64,
        excerpt: String,
        isIndexedContent: Bool,
        detectedLanguage: String
    ) {
        self.id = id
        self.messageId = messageId
        self.filename = filename
        self.contentType = contentType
        self.category = category
        self.sizeBytes = max(0, sizeBytes)
        self.senderDisplay = senderDisplay
        self.messageSubject = messageSubject
        self.messageDateTs = messageDateTs
        self.excerpt = excerpt
        self.isIndexedContent = isIndexedContent
        self.detectedLanguage = detectedLanguage
    }

    package func formattedSize(localeCode: String) -> String {
        AttachmentSizeFormatter.format(
            bytes: UInt64(max(0, sizeBytes)),
            localeCode: localeCode
        )
    }
}

// MARK: - Cross-Document Shared Term

/// Recurring domain term, acronym, or proper noun mined across selected attachments
/// so users can lock consistent translations into the Glossary before batch running.
package struct AttachmentPackSharedTerm: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let sourceTerm: String
    package let occurrenceCount: Int
    package let documentIds: [String]
    package let documentNames: [String]
    package var suggestedTarget: String
    package var preserveOriginal: Bool
    package var isLockedToGlossary: Bool

    package init(
        id: String? = nil,
        sourceTerm: String,
        occurrenceCount: Int,
        documentIds: [String],
        documentNames: [String],
        suggestedTarget: String,
        preserveOriginal: Bool = false,
        isLockedToGlossary: Bool = false
    ) {
        self.id = id ?? sourceTerm.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.sourceTerm = sourceTerm
        self.occurrenceCount = max(1, occurrenceCount)
        self.documentIds = documentIds
        self.documentNames = documentNames
        self.suggestedTarget = suggestedTarget
        self.preserveOriginal = preserveOriginal
        self.isLockedToGlossary = isLockedToGlossary
    }
}

// MARK: - Parallel Segment & Fact-Guard

/// One aligned source-to-target segment within a translated attachment.
package struct AttachmentPackParallelSegment: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let index: Int
    package let originalText: String
    package let translatedText: String
    package let note: String

    package init(
        id: String? = nil,
        index: Int,
        originalText: String,
        translatedText: String,
        note: String = ""
    ) {
        self.id = id ?? "seg-\(index)"
        self.index = max(1, index)
        self.originalText = originalText
        self.translatedText = translatedText
        self.note = note
    }
}

/// Deterministic Fact-Guard summary checking whether numbers, currencies, dates,
/// percentages, emails, and document IDs survived translation intact.
package struct AttachmentPackFactGuardSummary: Equatable, Codable, Sendable {
    package let checkedCount: Int
    package let preservedCount: Int
    package let missingTokens: [String]

    package var isAllPreserved: Bool {
        missingTokens.isEmpty
    }

    package init(
        checkedCount: Int,
        preservedCount: Int,
        missingTokens: [String]
    ) {
        self.checkedCount = max(0, checkedCount)
        self.preservedCount = min(max(0, preservedCount), max(0, checkedCount))
        self.missingTokens = missingTokens
    }
}

// MARK: - Per-Document Translation & Batch Progress

/// Completed bilingual translation result for a single attachment in the batch.
package struct AttachmentPackTranslationItem: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let attachmentId: String
    package let messageId: String
    package let filename: String
    package let category: AttachmentCategory
    package let sourceLanguage: String
    package let targetLanguage: TranslationTargetLanguage
    package let tone: TranslationTone
    package let translatedTitle: String
    package let executiveSummary: String
    package let parallelSegments: [AttachmentPackParallelSegment]
    package let matchedGlossaryTerms: [String]
    package let factGuardStatus: AttachmentPackFactGuardSummary
    package let latencyMs: Int
    package let isFromDemo: Bool

    package init(
        attachmentId: String,
        messageId: String,
        filename: String,
        category: AttachmentCategory,
        sourceLanguage: String,
        targetLanguage: TranslationTargetLanguage,
        tone: TranslationTone,
        translatedTitle: String,
        executiveSummary: String,
        parallelSegments: [AttachmentPackParallelSegment],
        matchedGlossaryTerms: [String],
        factGuardStatus: AttachmentPackFactGuardSummary,
        latencyMs: Int,
        isFromDemo: Bool
    ) {
        self.id = attachmentId
        self.attachmentId = attachmentId
        self.messageId = messageId
        self.filename = filename
        self.category = category
        self.sourceLanguage = sourceLanguage
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.translatedTitle = translatedTitle
        self.executiveSummary = executiveSummary
        self.parallelSegments = parallelSegments
        self.matchedGlossaryTerms = matchedGlossaryTerms
        self.factGuardStatus = factGuardStatus
        self.latencyMs = max(0, latencyMs)
        self.isFromDemo = isFromDemo
    }
}

/// Live progress snapshot during batch translation execution.
package struct AttachmentPackRunProgress: Equatable, Sendable {
    package var completedCount: Int
    package var totalCount: Int
    package var currentFilename: String
    package var isRunning: Bool
    package var wasCancelled: Bool

    package var fractionCompleted: Double {
        guard totalCount > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedCount) / Double(totalCount)))
    }

    package init(
        completedCount: Int = 0,
        totalCount: Int = 0,
        currentFilename: String = "",
        isRunning: Bool = false,
        wasCancelled: Bool = false
    ) {
        self.completedCount = max(0, completedCount)
        self.totalCount = max(0, totalCount)
        self.currentFilename = currentFilename
        self.isRunning = isRunning
        self.wasCancelled = wasCancelled
    }
}

/// Complete batch translation pack output including shared terms and consistency score.
package struct AttachmentBilingualPackResult: Equatable, Codable, Sendable {
    package let targetLanguage: TranslationTargetLanguage
    package let tone: TranslationTone
    package let sharedTermsApplied: [AttachmentPackSharedTerm]
    package let items: [AttachmentPackTranslationItem]
    package let consistencyScore: Int
    package let batchSummary: String
    package let generatedAt: Date

    package init(
        targetLanguage: TranslationTargetLanguage,
        tone: TranslationTone,
        sharedTermsApplied: [AttachmentPackSharedTerm],
        items: [AttachmentPackTranslationItem],
        consistencyScore: Int,
        batchSummary: String,
        generatedAt: Date = Date()
    ) {
        self.targetLanguage = targetLanguage
        self.tone = tone
        self.sharedTermsApplied = sharedTermsApplied
        self.items = items
        self.consistencyScore = min(100, max(0, consistencyScore))
        self.batchSummary = batchSummary
        self.generatedAt = generatedAt
    }
}
